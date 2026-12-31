# guard-dangerous-bash.sh

PreToolUse フックで Bash コマンドを解析し、Allow / Deny / Ask を返します。細かい条件はフックとテストを参照してください。

## 判定の流れ

Deny が1つでもあればブロックし、次に固定リストの Ask、全コマンドが Allow なら許可します。それ以外は何も返さず、既定判定（auto mode など）に委ねます。

`bash -c`・`eval`・`xargs`・`find -exec`・コマンド置換の中身も再帰的に検査し、`cd` と `git -C` による移動先も考慮します。

`settings.json` には Bash 以外のルールと静的な `allow` / `deny` を置きます。`Bash(...)` の `ask` は接頭辞一致で漏れるため置きません。

## Allow（読み取り専用）

- ファイル参照系（`ls` `cat` `grep` `find` `jq` など）と `cd`。再帰的な読み取りは、ワークスペースか scratchpad の中で、秘密パスを含まないときだけ
- git の参照系（`status` `diff` `log` `show` など）。`archive` は標準出力に出すだけの形（`-o` `--output` `--remote` `--exec` `--add-file` や展開がない）のみ。`--format` `--prefix` は `=` でつなぎます
- データ送信もファイル出力もない HTTP(S) の GET/HEAD（curl）
- フォルダを開くだけの `open` / `explorer.exe`
- リダイレクトは `/dev/null` と scratchpad への書き込みだけ

標準の場所以外の実行ファイル、危険な環境変数の前置き、`xargs`、展開を含む引数などは Allow にしません。

## Deny

- 秘密情報: 環境変数の一覧表示、秘密パス（`~/.ssh` `~/.aws` `.env*` `*.pem` `*credentials*` など）へのアクセス
- 取得・復号した内容の直接実行（`curl | bash` など）
- リモート変更: `gh` の変更操作（PR の作成とレビューを除く）、curl の GET/HEAD 以外とデータ送信
- その他: `sudo`、`/tmp` とワークスペースの外（`.git` `.claude` を含む）の `rm -rf`、`chmod 777`、`mkfs`、`dd of=`、`nc` / `telnet` など

## Ask（固定リスト）

フック冒頭の `FORCED_ASK_RE` に一致する理由だけを確認します。変更するときはテストも更新します。

- 戻せない操作: `/tmp` とワークスペースの外を対象にする `rm` `mv`、`rmdir`、`find -delete`、ワークスペース外・`.git`・`.claude` へのリダイレクト
- git の参照系以外のサブコマンド、`GIT_*` を前置きした git
- `git push`、`gh pr create`、PR レビューの投稿。`git push` は `settings.json` に deny がなく、このフックだけが確認します
- 外部通信: `scp` `rsync` `sftp` `wget` など
- 検査できない実行: `source`、スクリプトファイルの実行、外部コマンドを実行しうる git 引数など

## 既定判定に委ねるもの

- 展開を含む引数など、解釈しきれない形（Deny の検査はかけます）
- `cp` `touch` `tee` `mkdir` などの変更コマンド
- python などのインタプリタ（中身は検査しません）
- auto mode のときだけ: スクリプトファイルの実行、シェルに渡す heredoc、ワークスペース外へのリダイレクト。スクリプトの中身にはこのフックが効きません

## テスト

```bash
mise -C ~/dotfiles run test
```

## Ask の記録

固定リストの Ask は `~/.claude/logs/guard-asks.log` に `日時 / 理由になったコマンド名 / 理由` で記録します。引数は記録しません。理由は次で集計できます。

```bash
cut -f3 ~/.claude/logs/guard-asks.log | tr '/' '\n' | sed 's/^ *//;s/ *$//' | sort | uniq -c | sort -rn
```
