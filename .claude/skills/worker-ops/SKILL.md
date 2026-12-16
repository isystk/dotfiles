---
name: worker-ops
description: Claude Codeを司令塔にして、DeepSeek・GLM（z.ai）などの安価な外部モデルを作業員として動かすスキル。各社のAnthropic互換エンドポイントに接続した別プロセスの `claude -p` を起動し、ファイルの読み書きを伴う作業（下書き作成、コード実装の叩き台、大量ファイルの調査・要約・機械的編集）を委任する。「ディープシークにやらせて」「DeepSeekで作業して」「GLMで作業して」「安いモデルに任せて」「ワーカーに委任」等の依頼で使用する。機密情報を含む作業には使わない。
---

# Worker Operations Skill（安価モデル作業員への委任）

## Goal

Claude Code（司令塔）が作業を分解し、定型・大量・下書き系の作業を安価な外部モデル（作業員）に委任する。
結果の検収・統合・最終判断は必ず司令塔（Claude）が行う。

## 仕組み

- 対応プロバイダは「Anthropic 互換エンドポイント」を公開しているサービス。
  `scripts/run.sh` が環境変数を差し替えて別プロセスの `claude -p --bare` を起動する。
  親セッションの環境は変えない。
- `WORKER_PROVIDER` で接続先を選ぶ（未設定時は `deepseek`＝後方互換）:

| provider | BASE_URL | キー環境変数 | キーファイル既定 | 既定モデル（flash相当） | 高精度モデル |
|---|---|---|---|---|---|
| `deepseek` | `https://api.deepseek.com/anthropic` | `DEEPSEEK_API_KEY` | `~/.config/deepseek/api_key` | `deepseek-flash` | `DEEPSEEK_MODEL=deepseek-v4-pro` |
| `glm` | `https://api.z.ai/api/anthropic` | `ZAI_API_KEY` | `~/.config/zai/api_key` | `glm-5.3-flash[1m]` | `GLM_MODEL=glm-5.4[1m]` |

  - glm の URL・モデル名は z.ai 公式（https://docs.z.ai/devpack/tool/claude 。2026-12 時点確認）。
    仕様は変わりうるので動かないときは公式ドキュメントで再確認する。
  - `WORKER_BASE_URL` / `WORKER_API_KEY` / `WORKER_API_KEY_FILE` / `WORKER_MODEL` を直指定すれば、
    表に無いプロバイダ（Anthropic 互換エンドポイントを持つ任意のサービス）でも使える。
- `--bare` によりフック・CLAUDE.md自動読込・keychain・auto-memory は無効。
  親の社内ルールや認証情報は作業員モデルに渡らない。必要な文脈は指示文に明記して渡す。
- `--bare` では Anthropic 認証が `ANTHROPIC_API_KEY`（または apiKeyHelper）に限定される。
  `run.sh` が `ANTHROPIC_API_KEY` を使うのはこのため。`ANTHROPIC_AUTH_TOKEN` へ変えると
  `--bare` では認証されないので置き換えない。
- モデル既定は各プロバイダの flash 相当。高精度が必要なときのみ pro 相当モデルへ（料金は高い）。
- 後方互換: `DEEPSEEK_API_KEY` / `DEEPSEEK_MODEL` / `DEEPSEEK_MAX_USD` も受け付ける
  （`WORKER_*` 変数が優先。`DEEPSEEK_*` は provider=deepseek が前提）。

## セットアップ（初回のみ。Claude は自動実行しない）

使いたいプロバイダぶんだけ案内し、ユーザーが行ってから止まる。

### DeepSeek

1. https://platform.deepseek.com でAPIキーを取得（要チャージ）。
2. `~/.setenv.local`（Git管理外）に `export DEEPSEEK_API_KEY=キー` を追記する
   （雛形は `~/dotfiles/.setenv.local.example`。`.zshrc` が `~/.setenv.local` を source する）。キー文字列をチャットに貼らない。
   モデルも同じファイルで指定できる: `export DEEPSEEK_MODEL=deepseek-v4-pro`（未設定時は `deepseek-flash`）。
3. 代替: 環境変数を使わない場合は `~/.config/deepseek/api_key`（権限600）にキーのみを保存しても動く。

### GLM（z.ai 国際版）

1. https://z.ai のオープンプラットフォームでAPIキーを取得（個人プラン／チームプランで取得場所が異なる）。
2. `~/.setenv.local` に `export ZAI_API_KEY=キー` を追記する（キー文字列をチャットに貼らない）。
   モデル指定は `export GLM_MODEL=glm-5.4[1m]`（未設定時は `glm-5.3-flash[1m]`）。
3. 代替: `~/.config/zai/api_key`（権限600）にキーのみを保存しても動く。

### 共通

- 環境変数が設定されていればキーファイルより優先する。
- 追記後、シェルを再読込し、Claude Code を再起動する（環境変数は起動時に継承されるため）。
- Claude はキーの値を読まない・表示しない。環境変数の一覧表示（`env` 等）もしない。

## 送信前チェック（必須）

DeepSeek・Zhipu（GLM）はいずれも中国企業のサービス。送信内容は同社のサーバーに渡る。
未知のプロバイダを使うときは、運営元・データ取り扱いを確認してから委任する。次を含む作業は委任しない。

- 顧客情報・個人情報・従業員管理配下・健康情報
- APIキー・トークン・`.env`・本番の接続情報
- 社外秘の財務数値・未公開の契約情報

`run.sh` は `.env*`・`.setenv.local*`・`*.pem`・`*.key`・`id_rsa*`・`auth.json`・`credentials*` の読み書きを禁止している（`--disallowedTools`）。
ただしこれは補助であり、他の秘密ファイルが作業ディレクトリにないかは委任前に確認する。
`full` モードの Bash は許可パターン限定（既定: `npm test`・`npm run test|lint|build`・`git status|diff|log`。`WORKER_BASH_ALLOW` で `;` 区切り変更可）。`cat`・`curl`・`env` 等は通らない。許可を広げる場合は秘密ファイル・外部送信の経路にならないか確認する。
`full` は自作コードなど信頼できる入力に対してだけ使う（外部の文書・リポジトリを読ませない）。

作業ディレクトリは、委任に必要な最小範囲に限定する（リポジトリ全体ではなく対象サブディレクトリ）。
不安なときは `check-privacy-and-secrets` スキルで先に確認する。

## 実行手順

1. 委任する作業を決め、完了条件・対象ファイル・禁止事項を含む指示文を書く。
2. プロバイダを選ぶ（依頼文の指定が無ければ既定の `deepseek`。依頼で「GLMで」と言われたら `WORKER_PROVIDER=glm`）。
3. 権限モードを最小で選ぶ。
   - `read`: 調査・レビュー・要約（ファイル変更なし）
   - `edit`: 作業ディレクトリ内のファイル編集
   - `full`: 許可パターンのコマンド（テスト・lint・build・git 参照系）も実行可。使う前に毎回ユーザーへ確認する
4. 実行（指示文は stdin）:

```bash
WORKER_PROVIDER=deepseek bash ~/.claude/skills/worker-ops/scripts/run.sh <作業ディレクトリ> <read|edit|full> <<'EOF'
（指示文）
EOF
```

- 上限金額は既定 1 USD（`WORKER_MAX_USD` または旧 `DEEPSEEK_MAX_USD` で変更）。
- `edit` / `full` の後は必ず `git diff` で変更内容を検収する。範囲外の変更は元に戻す。
- 長時間になりうる作業は `run_in_background` で実行する。ハングに備える場合は `timeout 300 bash ...` のように前置する。

## 司令塔の責務

- 作業員モデルの出力は「作業員の成果物」として扱い、検証（テスト・diff確認）してから採用する。
- 事実確認が必要な内容は鵜呑みにしない（ハルシネーションの可能性）。
- 成果物に転記する場合は出典に「（作業員モデル作成・Claude検収）」と明記する。
- 設計判断・仕様の確定・コミット・外部公開は Claude とユーザーが行う。作業員モデルに任せない。

## 向き・不向き

- 向く: 大量ファイルの機械的編集、翻訳、下書き、定型コード生成、広範囲の読み取り調査。
- 不向き: 機密を含む作業、複雑な設計判断、日本語の最終文面の品質が重要な成果物、セキュリティ関連の変更。

## トラブル対応

- `APIキーが見つかりません`（メッセージに provider 名が出る）→ セットアップ手順を案内。`WORKER_PROVIDER` とキー変数の組み合わせ（deepseek=`DEEPSEEK_API_KEY` / glm=`ZAI_API_KEY`）を確認する。
- `[claude-code:unrecognized_model] ...` が stderr に出る → エンドポイント側でモデル名を解決するため実害なし。無視してよい。
- 400エラー（model not supported）→ モデル名を各プロバイダの表（「仕組み」参照）に合わせる。
  glm で動かない場合は z.ai 公式ドキュメントで現行モデル名を再確認する。
- 認証エラー → キーの失効・残高不足を疑い、ユーザーに各プロバイダの管理画面の確認を依頼する。
  なお glm（z.ai）を `--bare` ＋ `ANTHROPIC_API_KEY` で起動した実績はまだ無い（2026-12 実装時点）。
  Claude Code 本体の起動ツール `~/dotfiles/scripts/claude-model.sh` は z.ai に `ANTHROPIC_AUTH_TOKEN` を渡す実績がある
  （ただし同ツールは `--bare` 無しで起動する）。`--bare` で通らない場合は z.ai 公式の設定方法
  （`ANTHROPIC_AUTH_TOKEN` 等）と run.sh の `--bare` 認証制約を突き合わせて調査する。
- 最新の変数名・モデル名は各社の公式ページで再確認する（仕様は変わりうる）。
