#!/usr/bin/env bash
# 安価な外部モデル（DeepSeek / GLM など）を作業員として Claude Code (claude -p) 経由で実行するラッパー。
# 使い方: run.sh <作業ディレクトリ> <read|edit|full> < 指示文(stdin)
#   read : Read/Grep/Glob のみ（調査・レビュー）
#   edit : read + Edit/Write（作業ディレクトリ内のファイル編集）
#   full : edit + Bash（許可コマンドのみ。使用前にユーザー確認）
# 環境変数:
#   WORKER_PROVIDER        プロバイダ (deepseek|glm。未設定時: deepseek＝後方互換)
#   WORKER_BASE_URL        Anthropic互換エンドポイントの直指定（プロバイダ設定より優先。未知プロバイダも可）
#   WORKER_API_KEY         APIキー（優先）
#   WORKER_API_KEY_FILE    APIキーのファイル
#   WORKER_MODEL           モデル名（プロバイダ既定より優先）
#   WORKER_MAX_USD         上限金額USD (既定: 1)
#   WORKER_BASH_ALLOW      full で許可する Bash パターンを ';' 区切りで指定（既定: テスト・lint・build・git 参照系のみ）
#                          例: 'npm test:*;git diff:*'。cat/curl/env 等は許可しない（秘密の読取・送信を防ぐ）
#   （後方互換: DEEPSEEK_API_KEY / DEEPSEEK_API_KEY_FILE / DEEPSEEK_MODEL / DEEPSEEK_MAX_USD も受け付ける。
#     WORKER_* が優先。DEEPSEEK_* は provider=deepseek が前提）
set -euo pipefail

workdir="${1:-}"
mode="${2:-read}"

if [[ -z "$workdir" || ! -d "$workdir" ]]; then
  echo "usage: run.sh <workdir> <read|edit|full> < prompt" >&2
  exit 2
fi

provider="${WORKER_PROVIDER:-deepseek}"

# プロバイダ別の既定値（Anthropic互換エンドポイントを公開しているサービスなら追加可能）
# glm: z.ai 公式 https://docs.z.ai/devpack/tool/claude（2026-12 時点。モデル名は要再確認）。
# モデル名は ~/dotfiles/scripts/claude-model.sh の実運用値（[1m] 付き）に合わせている
case "$provider" in
  deepseek)
    default_base_url="https://api.deepseek.com/anthropic"
    default_key="${DEEPSEEK_API_KEY:-}"
    default_key_file="${DEEPSEEK_API_KEY_FILE:-$HOME/.config/deepseek/api_key}"
    default_model="${DEEPSEEK_MODEL:-deepseek-flash}"
    default_fast_model="deepseek-flash"
    ;;
  glm)
    default_base_url="https://api.z.ai/api/anthropic"
    default_key="${ZAI_API_KEY:-}"
    default_key_file="${ZAI_API_KEY_FILE:-$HOME/.config/zai/api_key}"
    default_model="${GLM_MODEL:-glm-5.3-flash[1m]}"
    default_fast_model="glm-5.3-flash[1m]"
    ;;
  *)
    # 未知プロバイダは WORKER_BASE_URL 直指定時のみ許可する（モデル名などは WORKER_* で指定）
    if [[ -n "${WORKER_BASE_URL:-}" ]]; then
      default_base_url="$WORKER_BASE_URL"
      default_key=""
      default_key_file=""
      default_model=""
      default_fast_model=""
    else
      echo "WORKER_PROVIDER は deepseek|glm（WORKER_BASE_URL 直指定なら未知プロバイダも可）" >&2
      exit 2
    fi
    ;;
esac

base_url="${WORKER_BASE_URL:-$default_base_url}"

# APIキー: WORKER_API_KEY → プロバイダの環境変数（DEEPSEEK_API_KEY / ZAI_API_KEY）→ キーファイル
api_key="${WORKER_API_KEY:-$default_key}"
key_file="${WORKER_API_KEY_FILE:-$default_key_file}"
if [[ -z "$api_key" ]]; then
  if [[ -r "$key_file" ]]; then
    api_key="$(tr -d '[:space:]' < "$key_file")"
  fi
fi
if [[ -z "$api_key" ]]; then
  echo "APIキーが見つかりません: WORKER_API_KEY または provider=$provider 用のキー（環境変数またはキーファイル $key_file。SKILL.md のセットアップ参照）" >&2
  exit 3
fi

extra_deny=()
case "$mode" in
  read) tools=(Read Grep Glob) ;;
  edit) tools=(Read Grep Glob Edit Write) ;;
  full)
    # Bash 全許可にすると cat/curl/env で秘密の読取・外部送信ができてしまうため、パターン限定にする
    tools=(Read Grep Glob Edit Write)
    bash_allow="${WORKER_BASH_ALLOW:-npm test:*;npm run test:*;npm run lint:*;npm run build:*;git status:*;git diff:*;git log:*}"
    IFS=';' read -r -a bash_patterns <<< "$bash_allow"
    for pat in "${bash_patterns[@]}"; do
      [[ -n "$pat" ]] && tools+=("Bash($pat)")
    done
    # 許可した npm/git コマンドはリポジトリ定義のコード（npm scripts・git hooks/config）を実行する。
    # acceptEdits で自動承認される Edit/Write でそれらを書き換えて任意コマンドを実行されないよう、書込みを禁止する。
    extra_deny=(
      "Edit(**/package.json)" "Write(**/package.json)"
      "Edit(**/.npmrc)" "Write(**/.npmrc)"
      "Edit(**/.git/**)" "Write(**/.git/**)"
      "Edit(**/.husky/**)" "Write(**/.husky/**)"
      # git の出力先指定・外部 diff 実行オプション（任意ファイル書込み・任意コマンド実行）
      # オプションの順序を変えて回避されないよう、位置に依存しないパターンも併記する
      "Bash(git diff --output*)" "Bash(git diff --ext-diff*)" "Bash(git log --output*)" "Bash(git log --ext-diff*)"
      "Bash(*--output*)" "Bash(*--ext-diff*)"
      # --no-index は任意ファイルを読み取れるため禁止する
      "Bash(git diff *--no-index*)"
    )
    ;;
  *) echo "mode は read|edit|full" >&2; exit 2 ;;
esac

# read モードでは Edit/Write の自動承認（acceptEdits）を無効にする
permission_mode="acceptEdits"
[[ "$mode" == "read" ]] && permission_mode="default"

model="${WORKER_MODEL:-$default_model}"
max_usd="${WORKER_MAX_USD:-${DEEPSEEK_MAX_USD:-1}}"

cd "$workdir"

# 秘密ファイルの読み書きは禁止する（下の --disallowedTools）。
# ただし full モードは Bash 経由でファイルを読めるため補助的なガードにすぎない（環境変数は下の env -i で遮断）。
# --bare: フック・CLAUDE.md自動読込・keychain・auto-memory を無効化
# （親セッションのフックや社内ルールが作業員モデルへ流出しない・干渉しない）
# --bare では Anthropic 認証が ANTHROPIC_API_KEY（または apiKeyHelper）に限定される。
# ANTHROPIC_AUTH_TOKEN へ変えると --bare では認証されないので置き換えないこと。
# 親シェルの環境変数（GITHUB_TOKEN・AWS_*・他社APIキー等）を作業員へ渡さない。
# full モードでは Bash の env / printenv で読まれ、curl で外部送信されうるため、
# env -i で環境を空にし、動作に必要な最小限の変数だけ許可リストで引き継ぐ。
safe_env=()
for name in HOME PATH USER LOGNAME SHELL LANG LC_ALL LC_CTYPE TERM TMPDIR TZ \
            HTTP_PROXY HTTPS_PROXY NO_PROXY http_proxy https_proxy no_proxy \
            SSL_CERT_FILE SSL_CERT_DIR NODE_EXTRA_CA_CERTS; do
  [[ -n "${!name:-}" ]] && safe_env+=("$name=${!name}")
done

# 未知プロバイダではモデル未指定になりうるため、空の変数・オプションは渡さない
model_env=()
if [[ -n "$model" ]]; then
  model_env+=(
    ANTHROPIC_MODEL="$model"
    ANTHROPIC_DEFAULT_OPUS_MODEL="$model"
    ANTHROPIC_DEFAULT_SONNET_MODEL="$model"
  )
fi
if [[ -n "$default_fast_model" ]]; then
  model_env+=(
    ANTHROPIC_DEFAULT_HAIKU_MODEL="$default_fast_model"
    CLAUDE_CODE_SUBAGENT_MODEL="$default_fast_model"
  )
fi
model_args=()
[[ -n "$model" ]] && model_args=(--model "$model")

exec env -i "${safe_env[@]}" \
  ANTHROPIC_BASE_URL="$base_url" \
  ANTHROPIC_API_KEY="$api_key" \
  ${model_env[@]+"${model_env[@]}"} \
  claude -p --bare \
  ${model_args[@]+"${model_args[@]}"} \
  --allowedTools "${tools[@]}" \
  --disallowedTools \
    ${extra_deny[@]+"${extra_deny[@]}"} \
    "Read(**/.env*)" "Edit(**/.env*)" "Write(**/.env*)" \
    "Read(**/.setenv.local*)" "Edit(**/.setenv.local*)" "Write(**/.setenv.local*)" \
    "Read(**/*.pem)" "Edit(**/*.pem)" "Write(**/*.pem)" \
    "Read(**/*.key)" "Edit(**/*.key)" "Write(**/*.key)" \
    "Read(**/id_rsa*)" "Edit(**/id_rsa*)" "Write(**/id_rsa*)" \
    "Read(**/auth.json)" "Edit(**/auth.json)" "Write(**/auth.json)" \
    "Read(**/credentials*)" "Edit(**/credentials*)" "Write(**/credentials*)" \
  --permission-mode "$permission_mode" \
  --max-budget-usd "$max_usd" \
  --no-session-persistence \
  --output-format text
