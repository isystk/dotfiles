# guard-dangerous-bash.sh

PreToolUse フックで Bash コマンドを解析し、Allow / Deny / Ask を返します。

## 役割分担

- `settings.json`
  - Bash 以外のツールルール（`Read(...)` の deny、WebFetch など）
  - Bash の静的な `allow` / `deny` 一覧
  - `Bash(...)` の `ask` ルールは置かない（接頭辞一致では `git -C` などに一致しないため）
- `guard-dangerous-bash.sh`
  - ラッパー（`bash -c`・`eval`・`xargs`・`find -exec`）やコマンド置換（`$()`・バッククォート）の中身を再帰的に検査する
  - `git -C` などのグローバルオプションを解釈してから判定する
  - 1 つでも Deny があればブロック、次に固定リストの Ask、全セグメントが Allow なら許可、それ以外は何も返さず既定判定（auto mode の判定、`acceptEdits` では確認）に委ねる。Ask は固定リストだけで、判定できない形を Ask にはしない

## 判定方針

### Allow（読み取り専用）

- ファイル参照系: `ls` `cat` `head` `tail` `wc` `grep` `stat` `file` `pwd` `jq` `cut` `tr` `sed`（`-n 範囲p` と `s/a/b/gIip` の形だけ。`-i` や、`s` の `e` `w` フラグ、その他のスクリプトは除く） `sort`（`-o` は除く） `uniq`（出力先の指定は除く） `basename` `dirname` `realpath` `test` `du` `df` `echo` `printf`、`find`（`-exec` 等は中身を再帰検査）、`cd`（後続の相対パス基準を更新）
- 再帰的な読み取り（`grep -r`、中身を出力するコマンドを渡す `find -exec`）は、起点がワークスペースか scratchpad の中にあり、配下の読まれうるファイルに秘密パスがないときだけ許可する。`--include` `--exclude` `--exclude-dir` と `find -name` の絞り込みは考慮する。調べる量は 1 回の判定で 50,000 件・1 秒までとし、超えたら既定判定に委ねる。`git grep` の `--no-index` `--untracked` と、リポジトリの外のディレクトリを読む `git diff` も既定判定に委ねる
- `cd` は成否と `&&` `||` `;` `|` `&`・サブシェルをたどり、後続のコマンドが動きうるディレクトリすべてで検査する（`cd X; rm -rf y` は、X が実在しなければ元のディレクトリでも検査する）。同じコマンドの中で削除・移動をした後は、`cd` が失敗する場合も検査する。glob・展開・`~-`・複数の引数を含む `cd` は、行き先が分からないものとして扱う
- 次の形は、コマンドが上の一覧にあっても Allow にせず既定判定に委ねる（Deny と Ask は引き続きかける）
  - `/bin` `/usr/bin` `/usr/local/bin` `/opt/homebrew/bin` 以外のパスを指定した実行ファイル（`./ls` など）
  - `TZ` `LANG` `LANGUAGE` `LC_*` `NO_COLOR` `COLUMNS` 以外の環境変数の前置き（`PATH=./bin ls` など）。コマンドを伴わない代入は、小文字の通常の変数か、固定的な置換の値を `PATH` `HOME` `IFS` などでない変数に入れる形だけ許可する。`printf -v` も同じ扱い
  - `xargs`（実際の引数が標準入力から来るため、渡し先が何でも許可しない）
  - `env` の `-C` `-a`、`exec -a`、`time -o` / `-f` など、前置きコマンドの表示以外のオプション
  - 長いオプションの省略形は完全な形と同じに扱う（`sort --outp=`、`file --comp` など）
- git の読み取り: `status` `diff` `log` `show` `blame` `describe` `rev-parse` `ls-files` `ls-tree` `show-ref` `cat-file` `merge-base` `name-rev` `shortlog` `whatchanged` `grep` `check-ignore` `rev-list` `for-each-ref` `count-objects` `diff-tree` `diff-index` `diff-files` `check-attr` `check-ref-format` `check-mailmap` `cherry` `range-diff` `show-branch` `annotate` `version`、参照の形の `reflog`（引数なし・`show`・オプション始まり）`worktree list` `stash show`、`apply`（`--check` `--stat` `--numstat` `--summary` のいずれかがあり、ほかのオプションが `-v` `--verbose` だけで、展開や glob を含まない形）（`-C` による別ディレクトリも許可。移動先のリポジトリ設定は信頼する前提。`--output`・`--ext-diff` などは Ask。サブコマンドの前に知らないオプションがあれば既定判定に委ね、その後ろに `push` があれば Deny）
- `for 変数 in 固定の語...; do 本体; done`（コマンドの末尾にある 1 段のループ）: 語ごとに変数（小文字始まりの名前のみ。`PATH` `HOME` `IFS` などの大文字や、zsh で `PATH` と連動する `path` などは除く）を具体値へ置き換えた通常のコマンド列として検査する。語は英数字と `_./@%+=:,-` だけ（引用符・展開・glob は不可）、最大 20 個。入れ子、`cd` を含む本体、変数名の再代入（`read` `printf -v` など）は展開せず既定判定に委ねる
- curl: `http://` `https://`（スキームの省略を含む）への GET/HEAD で、データ送信なし・ファイル出力なし（`-w` の `%output{}` と `@file` を含む）・変数展開なしのもの
- パイプは全セグメントが Allow なら許可。リダイレクトは `/dev/null` と scratchpad（`/tmp/claude-<uid>/**/scratchpad/`）への書き込みのみ許可
- 値が固定的なコマンド置換（`$(date +%F)`（書式は `%` 指定のみ。`TZ=` 前置可）・`$(pwd)`・`$(whoami)`・`$(hostname)`）と、それを `NAME=$(...)` で代入した変数の参照は、読み取り専用コマンド（`cat` `ls` `head` `tail` `echo` など）の引数としてのみ許可する。実行位置や変更系コマンドへの引き渡しは Allow にせず既定判定に委ねる
- `open`（`.zshrc` のエイリアス。WSL では `Start-Process` を呼ぶ）、`explorer.exe`: 引数が実在するフォルダ 1 つ（`open` は引数なしも可）（`.`・Linux パス・`\\wsl.localhost\...`・`C:\...`）のときだけ許可。ファイル・URL・オプションは既定判定に委ねる（関連付けられたプログラムが起動するため Allow にしない）
- 引用符の外のコマンド置換や変数展開を含む引数は Allow にしない（確認も強制せず、既定判定に委ねる。単一引用符の中の `$` は文字として扱う）。`$?` `$$` `$#` `$!` `$-` は展開として数えない
- 引用符やバックスラッシュで囲んだ `;` `<` `(` などは、区切りやリダイレクトではなく普通の引数として扱う（`find … \;`、`grep '>'` など）。`eval` と、`ssh` のような未分類のコマンドに渡したときは、後ろの語もコマンドとして検査する
- 改行は `;` と同じ区切りとして各コマンドを検査する（解釈しきれない形でも、後続の行を Block 判定にかけるため改行を区切りとして扱う）。heredoc の本体は、区切り語が引用符付きならデータとして無視し、引用符なしなら展開（`$` ・コマンド置換）を検査する。語頭の `#` コメントは無視する

### 既定判定に委ねる（確認を強制せず、auto mode などの判定に任せる）

`ask()` は、後述の固定リストに一致する理由だけ人間への確認を強制する。それ以外の理由は何も返さず既定判定へ渡す。新しい書き方が出ても、確認が増えるのではなく委譲される。

- 変数展開・コマンド置換を含む引数、改行・`#` を含むコマンド、解釈しきれない形（`$'...'`、二重引用符内のコマンド置換、括弧内の heredoc、終端のない heredoc、`\r`）。Block 判定は引き続きかける。展開で秘密パスを組み立てる攻撃は、Block の秘密パス検査と既定判定の二段で防ぐ
- git 参照系のうち Allow にしないもの: `fetch`（通信して参照を更新する）、`branch` の表示系、`tag` の表示系、`remote` の表示系、`stash list`、`config --get/--list`
- 削除・移動以外のファイル変更コマンド: `cp` `touch` `tee` `mkdir` `chmod` `chown`（場所を問わない。`chmod 777` は Deny）
- ワークスペース（フックに渡された cwd。ホームとその親、`.git` と `.claude` の中は除く。`.claude/worktrees/<名前>` の中は含む）配下か scratchpad に閉じたパスへのリダイレクト書き込み（`.git` と `.claude` 配下は除く）
- python: 中身を検査せず、すべて委譲する（`-c`、heredoc、`.py`、`-m` を問わない）。秘密パスを引数に含むものは Deny のまま
- python 以外のインタプリタ（`node` `perl` `ruby` `php` など）: python と同じ扱い。`awk` は、リテラルの行範囲を抜き出す形だけ Allow にし、ほかは委譲する
- auto mode（入力の `permission_mode` が `auto`）のときだけ、次の 3 つも委譲する。それ以外の値や値がないときは Ask
  - スクリプトファイルの実行と読み込み（`bash x.sh`、`bash run`、`source x.sh`。`bash` に前置できるフラグは `-e` `-u` `-x` `-v` `-n`）。中身は検査しないため、スクリプト内の操作にはこのフックの Deny と Ask が効かない。`/dev/stdin` のような標準入力と、展開や glob でファイルが決まらない形（`.sh` で終わる `bash` `source` の引数は除く）は Ask のまま。`source` の後は現在地が不明になるため、後ろの相対パスの `rm -rf` は Deny
  - `bash` `sh` `zsh` `dash` `ksh` に渡す heredoc（`bash <<'EOF'`）。本体を通常のコマンドと同じく検査し、Deny と Ask の対象がなければ委譲する。次の形は Ask のまま
    - フックが中身を見分けられない本体: `then git push`、`timeout 5 git push`、`$G push`、二重引用符の中のコマンド置換、プロセス置換など
    - 本体だけが標準入力になるとは言えない形: パイプの後ろ、複数の入力リダイレクト、展開を含む引用符なしの heredoc
  - ワークスペース外・`.git`・`.claude`・展開を含むパスへのリダイレクト書き込み。`.claude/hooks` や `.git/hooks` への書き込みもフックでは止まらない

### Deny

- 秘匿情報: `env` `printenv` `export -p`、`/proc/*/environ`、秘密パス（`~/.ssh` `~/.aws` `~/.gnupg` `~/.config/gh` `~/.config/deepseek` `~/.setenv.local`、`.env*` と `*.env`（`.env.example` 等の雛形は除外。glob は実在するファイルに展開して検査）、`*.pem` `*.p12` `*.pfx` `*.key` `id_rsa*` `id_ed25519*` `*_ecdsa*` `*credentials*`、`secrets/` の中、`.netrc` `.npmrc` `.pgpass` `.kube/config` `.docker/config.json`）へのアクセス、curl の変数展開。パスは書かれた形に加え、`cd` や `git -C` の移動先を基準に、リンクと `..` を解決した形でも照合する
- プロンプトインジェクション経路: 取得・復号した内容の直接実行（`curl | bash`、`echo x | base64 -d | sh`、`bash <(curl ...)`、`eval "$(curl ...)"` など）
- リモート変更: `git push` 全形、`gh` のリモートを変える動詞（`create` `merge` `close` `delete` `fork` `run` `rerun` `set` `add` など。`pr` `issue` `release` `repo` `workflow` `secret` `project` 等の各グループが対象で、`config` `auth` `alias` などのローカル系グループ、`repo set-default`、Ask の対象の PR レビューは除く）、`gh api` の GET/HEAD/POST 以外・PR レビューの投稿先以外への書き込み（`graphql` への POST や `--input` を含む）・`graphql` の mutation と、`query` 全体をファイル（`@`）・変数・コマンド置換で渡す形、curl の GET/HEAD 以外・`--data`/`-F`/`-T`/`--upload-file`/`--json`、`file:` `telnet:` `gopher:` URL、`-H @file`
- その他: `/tmp` 配下でもワークスペース内でもない対象（展開・glob・波括弧展開を含む、`.git`・`.claude` 配下、ワークスペース自体を含む）の `rm -rf`、`jq` による環境変数参照、`sudo`、フォークボム、`/dev/sd*` 等への書き込み、`mkfs`、`dd of=`、`chmod 777`、`nc`/`ncat`/`telnet`、`git -c` による危険な設定上書き（`alias.*` など）、`env -S` / `--split-string`、`xargs` に渡す `rm -rf`（対象を確認できないため）

### Ask（固定リスト）

`FORCED_ASK_RE`（フック冒頭）に一致する理由だけが本当の Ask になる。基準は「戻せない」「履歴・設定を変える」「外部へ出る」「中身を検査できない実行」。

- 戻せない操作: `rm` と `mv`（対象がすべて `/tmp` 配下かワークスペース内の具体的なパスなら確認しない。`mv` の `-t` `-S` `--backup` などは対象外で Ask）、`rmdir`、`find -delete`、ワークスペース外・`.git`・`.claude`・展開を含むパスへのリダイレクト書き込み（auto mode では委譲）
- git のローカル変更: 参照系の一覧にないサブコマンドはすべて Ask（`add` `rm` `commit` `merge` `cherry-pick` `revert` `switch` `checkout` `reset` `clean` `restore` `pull` `rebase` `clone` `worktree` など、別名を含む）。`branch` / `tag` の作成・変更・削除、`stash`（`list` 以外）、`remote` の変更、`config` の書き込みも Ask。`GIT_*` 環境変数を前置きした git（`GIT_SSH_COMMAND=… git fetch` など）も Ask
- 外部通信: `scp` `rsync` `sftp` `ftp` `socat` `wget`、curl の設定ファイル読み込み（`-K` `--config` `--netrc`。Deny 対象のデータ送信などを含められるため）、curl の HTTP 以外の通信（`ftp:` `smtp:` など。`{}` `[]` で通信先が決まらない URL と `--url @file` を含む）。curl のファイル出力（`-o` `-O` など）、`find -fprint*`、`sort -o` は既定判定に委ねる（`ssh` は対象外で、未分類として既定判定に委ねる）
- PR レビューの投稿: `gh pr review`（サブコマンドの前に置けるオプションは `-R` `--repo` `--hostname` のみ）、`gh api` の `repos/{owner}/{repo}/pulls/{number}/reviews` と `.../reviews/{id}/events` への POST（`-X POST`、または `-f`/`-F`/`--input` による暗黙の POST）。`--input` や `--body-file` のファイルの中身は確認画面に出ないため、承認する前に確認する
- 検査できない実行: `source` / `.`、`-c` を伴わないシェル実行（どちらも、auto mode ではファイルを指定した形と、検査できた heredoc を委譲。`… | bash`、`bash <(…)`、`bash <<<`、`xargs bash` は Ask のまま）、外部コマンドを実行しうる git 引数（`--upload-pack`・`--ext-diff`・`--exec-path=`・`ext::`・既知の安全なキー以外の `git -c`）、`sort --compress-program`、`env` の未知のオプション、`xargs` の渡し先が `find` `curl` `gh` `eval` `xargs`・シェル・Allow にしない git サブコマンドの形と、渡し先のコマンドが標準入力から来る形（`xargs nohup` など）。`xargs` の `rm` `mv` `rmdir` は、対象を確認できないため上の削除の基準で Ask か Deny

固定リストを変えるときは `FORCED_ASK_RE` を編集し、テストを更新する。

## テスト

```bash
mise -C ~/dotfiles run test
```

`.claude/tests/test_guard_dangerous_bash.py` がフックに JSON を渡し、判定結果と `settings.json` のルールを検証します。

## Ask の記録

固定リストの Ask を返したときは `~/.claude/logs/guard-asks.log`（Git 管理外）に `日時 / 先頭のコマンド名 / 理由` を追記する。引数は記録しない。何が確認に回りやすいかは次で集計できる。

```bash
cut -f3 ~/.claude/logs/guard-asks.log | tr '/' '\n' | sed 's/^ *//;s/ *$//' | sort | uniq -c | sort -rn
```
