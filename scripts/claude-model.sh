#!/bin/bash
# Claude Code の接続先とモデルを選んで起動する。
# 使い方: run claude-model [プロファイル] [--cc-model モデル名] [claude の引数...]
# モデル一覧: ~/.config/claude-model/models.conf（provider|profile|main|small、無ければ既定一覧）
# 親シェルは変更できないため、このプロセスに env を設定して claude を exec する。

# select_from_list を使うため
if [ -f "$(dirname "$0")/utils.sh" ]; then
    source "$(dirname "$0")/utils.sh"
fi

set -euo pipefail

MODELS_CONF="${CLAUDE_MODEL_CONF:-$HOME/.config/claude-model/models.conf}"

DEFAULT_MODELS_CONF='claude|claude||
deepseek|deepseek|deepseek-flash|deepseek-flash
deepseek|deepseek-pro|deepseek-v4-pro|deepseek-flash
glm|glm|glm-5.4[1m]|glm-5.3-flash[1m]
glm|glm-flash|glm-5.3-flash[1m]|glm-5.3-flash[1m]'

MODEL_PROVIDERS=()
MODEL_PROFILES=()
MODEL_MAINS=()
MODEL_SMALLS=()

usage() {
    cat <<'EOF'
使い方: run claude-model [プロファイル] [--cc-model モデル名] [claude の引数...]

引数なしの場合は対話メニューから選択する。
プロファイル以外の引数（- で始まるオプション等）は claude へそのまま転送する。

プロファイル（既定）:
  claude        Anthropic 公式（前回の接続設定を除去して起動）
  deepseek      DeepSeek（https://api.deepseek.com/anthropic、deepseek-flash）
  deepseek-pro  DeepSeek 高精度（deepseek-v4-pro、サブエージェントは flash）
  glm           GLM / Z.AI（https://api.z.ai/api/anthropic、glm-5.4[1m]）
  glm-flash     GLM 低コスト（glm-5.3-flash[1m]）

モデル一覧の変更（コード修正は不要）:
  設定ファイル: ~/.config/claude-model/models.conf（CLAUDE_MODEL_CONF で変更可）
  形式: provider|profile|main-model|small-model （# はコメント、空行可）
  例:   deepseek|deepseek-fast|deepseek-flash|deepseek-flash
  ファイルが無い、または有効行が無い場合は上記の既定一覧を使う。
  環境変数によるモデル上書き（DEEPSEEK_MODEL / GLM_CC_MODEL など）は読まない。

APIキー:
  DEEPSEEK_API_KEY / DEEPSEEK_API_KEY_FILE   キー（既定: ~/.config/deepseek/api_key）
  ZAI_API_KEY / ZAI_API_KEY_FILE             キー（既定: ~/.config/zai/api_key）

例:
  run claude-model
  run claude-model deepseek
  run claude-model deepseek-pro --cc-model deepseek-v4-pro
  run claude-model glm -p "このファイルを要約して"
EOF
}

provider_label() {
    case "$1" in
        claude)   echo "Anthropic 公式" ;;
        deepseek) echo "DeepSeek" ;;
        glm)      echo "GLM (Z.AI)" ;;
        *)        echo "$1" ;;
    esac
}

# 標準入力からモデル一覧を読む。パイプだとサブシェルになり配列が消えるため、呼び出し側はリダイレクトで渡す
_parse_models() {
    local line provider profile field_main field_small i dup

    while IFS= read -r line || [ -n "$line" ]; do
        line="${line%$'\r'}"
        case "$line" in
            ""|"#"*) continue ;;
        esac
        IFS='|' read -r provider profile field_main field_small <<< "$line"

        case "$provider" in
            claude|deepseek|glm) ;;
            *)
                echo "警告: 未知の provider です（行を無視）: $line" >&2
                continue
                ;;
        esac
        case "$profile" in
            ""|*[[:space:]]*)
                echo "警告: profile 名が不正です（行を無視）: $line" >&2
                continue
                ;;
        esac
        dup=0
        i=0
        while [ "$i" -lt "${#MODEL_PROFILES[@]}" ]; do
            if [ "${MODEL_PROFILES[$i]}" = "$profile" ]; then
                dup=1
                break
            fi
            i=$((i + 1))
        done
        if [ "$dup" = 1 ]; then
            echo "警告: profile が重複しています（行を無視）: $profile" >&2
            continue
        fi
        if [ "$provider" != "claude" ] && [ -z "$field_main" ]; then
            echo "警告: main-model が空です（行を無視）: $line" >&2
            continue
        fi
        if [ -n "$field_main" ] && [ -z "$field_small" ]; then
            field_small="$field_main"
        fi

        MODEL_PROVIDERS+=("$provider")
        MODEL_PROFILES+=("$profile")
        MODEL_MAINS+=("$field_main")
        MODEL_SMALLS+=("$field_small")
    done
}

load_models() {
    if [ -f "$MODELS_CONF" ]; then
        _parse_models < "$MODELS_CONF"
        if [ "${#MODEL_PROFILES[@]}" -eq 0 ]; then
            echo "設定ファイルに有効な行がありません（既定一覧を使用）: $MODELS_CONF" >&2
        fi
    fi
    if [ "${#MODEL_PROFILES[@]}" -eq 0 ]; then
        _parse_models <<< "$DEFAULT_MODELS_CONF"
    fi
}

find_profile() {
    local name="$1" i=0
    while [ "$i" -lt "${#MODEL_PROFILES[@]}" ]; do
        if [ "${MODEL_PROFILES[$i]}" = "$name" ]; then
            echo "$i"
            return 0
        fi
        i=$((i + 1))
    done
    return 1
}

detect_provider() {
    case "${ANTHROPIC_BASE_URL:-}" in
        "") echo "claude" ;;
        *api.deepseek.com*) echo "deepseek" ;;
        *api.z.ai*|*bigmodel*) echo "glm" ;;
        *api.anthropic.com*) echo "claude" ;;
        *) echo "custom" ;;
    esac
}

build_menu() {
    local current="$1" i=0 out=""
    while [ "$i" -lt "${#MODEL_PROFILES[@]}" ]; do
        out+="${MODEL_PROFILES[$i]}  $(provider_label "${MODEL_PROVIDERS[$i]}")"
        if [ -n "${MODEL_MAINS[$i]}" ]; then
            out+=" ${MODEL_MAINS[$i]}"
        fi
        if [ "${MODEL_PROVIDERS[$i]}" = "$current" ] && [ "${MODEL_PROFILES[$i]}" = "${MODEL_PROVIDERS[$i]}" ]; then
            out+=" *"
        fi
        out+=$'\n'
        i=$((i + 1))
    done
    printf '%s' "$out"
}

# キーは出力にのみ使い、エラー文には含めない
resolve_key() {
    local value="$1" key_file="$2" label="$3" trimmed
    if [ -n "$value" ]; then
        printf '%s' "${value//[[:space:]]/}"
        return 0
    fi
    if [ -r "$key_file" ]; then
        value="$(< "$key_file")"
        trimmed="${value//[[:space:]]/}"
        if [ -n "$trimmed" ]; then
            printf '%s' "$trimmed"
            return 0
        fi
    fi
    echo "APIキーが見つかりません（$label）。環境変数で渡すか $key_file に保存してください。" >&2
    return 1
}

# 第三者モデルへ Bash ツール経由で機密が渡るのを防ぐ
scrub_secrets() {
    local name
    while IFS= read -r name; do
        case "$name" in
            ""|ANTHROPIC_*|CLAUDE_*) continue ;;
            *KEY*|*TOKEN*|*SECRET*|*PASSWORD*|*CREDENTIAL*) unset "$name" 2>/dev/null || true ;;
        esac
    done < <(compgen -e)
}

clear_anthropic_env() {
    unset ANTHROPIC_BASE_URL ANTHROPIC_MODEL \
          ANTHROPIC_DEFAULT_OPUS_MODEL ANTHROPIC_DEFAULT_SONNET_MODEL \
          ANTHROPIC_DEFAULT_HAIKU_MODEL ANTHROPIC_SMALL_FAST_MODEL \
          CLAUDE_CODE_SUBAGENT_MODEL 2>/dev/null || true
}

apply_profile() {
    local provider="$1" model_main="$2" model_small="$3" key="$4" prev_official="$5"

    clear_anthropic_env

    case "$provider" in
        claude)
            # 親が公式接続なら公式の認証情報を残す（第三者キーは持ち込まない）
            if [ "$prev_official" != "1" ]; then
                unset ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN 2>/dev/null || true
            fi
            ;;
        deepseek)
            unset ANTHROPIC_AUTH_TOKEN 2>/dev/null || true
            export ANTHROPIC_BASE_URL="https://api.deepseek.com/anthropic"
            export ANTHROPIC_API_KEY="$key"
            export ANTHROPIC_MODEL="$model_main"
            export ANTHROPIC_DEFAULT_OPUS_MODEL="$model_main"
            export ANTHROPIC_DEFAULT_SONNET_MODEL="$model_main"
            export ANTHROPIC_DEFAULT_HAIKU_MODEL="$model_small"
            export CLAUDE_CODE_SUBAGENT_MODEL="$model_small"
            ;;
        glm)
            unset ANTHROPIC_API_KEY 2>/dev/null || true
            export ANTHROPIC_BASE_URL="https://api.z.ai/api/anthropic"
            export ANTHROPIC_AUTH_TOKEN="$key"
            export ANTHROPIC_MODEL="$model_main"
            export ANTHROPIC_DEFAULT_OPUS_MODEL="$model_main"
            export ANTHROPIC_DEFAULT_SONNET_MODEL="$model_main"
            export ANTHROPIC_DEFAULT_HAIKU_MODEL="$model_small"
            export CLAUDE_CODE_SUBAGENT_MODEL="$model_small"
            ;;
        *)
            echo "未対応の provider です: $provider" >&2
            return 2
            ;;
    esac
}

main() {
    local profile="" cc_model="" key="" idx="" choice="" current=""

    if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
        usage
        return 0
    fi

    load_models

    # 第1引数がプロファイル名なら採用し、残りは claude へ転送する
    case "${1:-}" in
        "")
            ;;
        -*)
            ;;
        *)
            if idx="$(find_profile "$1")"; then
                profile="$1"
                shift
            else
                echo "不明なプロファイルです: $1" >&2
                echo "claude へ引数として渡す場合は、先にプロファイルを指定してください（例: run claude-model claude $1）" >&2
                usage >&2
                return 2
            fi
            ;;
    esac

    if [ "${1:-}" = "--cc-model" ]; then
        if [ -z "${2:-}" ]; then
            echo "--cc-model にはモデル名が必要です。" >&2
            return 2
        fi
        cc_model="$2"
        shift 2
        if [ -z "$profile" ]; then
            echo "--cc-model はプロファイル指定と併用してください（例: run claude-model deepseek --cc-model X）" >&2
            return 2
        fi
    fi

    if [ -z "$profile" ]; then
        if [ $# -gt 0 ]; then
            profile="claude"
            idx="$(find_profile "$profile")"
        else
            if [ ! -t 0 ]; then
                echo "対話メニューを使うには端末が必要です。プロファイル名を指定してください。" >&2
                usage >&2
                return 2
            fi
            current="$(detect_provider)"
            # ラベル中の * をパス名展開させない
            if ! choice="$(set -f; select_from_list "$(build_menu "$current")" "接続先を選択してください（* は現在の環境）")"; then
                echo "キャンセルしました。" >&2
                return 1
            fi
            profile="${choice%% *}"
            if ! idx="$(find_profile "$profile")"; then
                echo "選択を解釈できませんでした: $choice" >&2
                return 2
            fi
        fi
    fi

    if [ -z "$idx" ]; then
        if ! idx="$(find_profile "$profile")"; then
            echo "不明なプロファイルです: $profile" >&2
            return 2
        fi
    fi

    local provider="${MODEL_PROVIDERS[$idx]}"
    local model_main="${MODEL_MAINS[$idx]}"
    local model_small="${MODEL_SMALLS[$idx]}"

    if [ -n "$cc_model" ]; then
        model_main="$cc_model"
    fi

    if [ -f "$HOME/.setenv.local" ] && grep -qF '# >>> claude-deepseek >>>' "$HOME/.setenv.local" 2>/dev/null; then
        echo "注意: ~/.setenv.local に旧 claude-deepseek ブロックが残っています。不要なら削除してください（run claude-model では無視されますが、直接 claude を起動する場合は影響します）。" >&2
    fi

    case "$provider" in
        deepseek)
            if ! key="$(resolve_key "${DEEPSEEK_API_KEY:-}" "${DEEPSEEK_API_KEY_FILE:-$HOME/.config/deepseek/api_key}" "DeepSeek")"; then
                return 3
            fi
            ;;
        glm)
            if ! key="$(resolve_key "${ZAI_API_KEY:-}" "${ZAI_API_KEY_FILE:-$HOME/.config/zai/api_key}" "GLM (Z.AI)")"; then
                return 3
            fi
            ;;
    esac

    if ! type -P claude >/dev/null 2>&1; then
        echo "claude が見つかりません。Claude Code をインストールするか PATH を確認してください。" >&2
        return 127
    fi

    if [ "$provider" != "claude" ]; then
        scrub_secrets
    fi

    local prev_official=0
    case "${ANTHROPIC_BASE_URL:-}" in
        ""|*api.anthropic.com*) prev_official=1 ;;
    esac

    if ! apply_profile "$provider" "$model_main" "$model_small" "$key" "$prev_official"; then
        return 2
    fi

    echo "接続先: $provider (モデル: ${model_main:-既定})" >&2
    exec claude "$@"
}

main "$@"
