## 完全コマンドリファレンス

### 1. エディタ操作 (Neovim)

標準的なVim操作をベースにしつつ、Windowsのショートカットや挿入モードでの利便性を高める設定。

| 分類             | キー操作                    | 内容 / 挙動                                           |
|----------------|-------------------------|---------------------------------------------------|
| **Windows風**   | `Ctrl + a`              | **全選択** (ノーマルモード)                                 |
|                | `Ctrl + z` / `Ctrl + y` | **元に戻す (Undo)** / **やり直し (Redo)** ※挿入モード可         |
|                | `Ctrl + c` / `Ctrl + x` | コピー / 切り取り (ビジュアルモード)                             |
|                | `Ctrl + v`              | 貼り付け (挿入モードでもペースト可能)                              |
|                | `Ctrl + q`              | 矩形選択 (Visual Block) 開始                             |
|                | `p` / `Shift + p` (ビジュアル) | レジスタを上書きせず貼り付け（元の選択内容はレジスタへ退避）                 |
| **カーソル移動**     | `h/j/k/l`               | 上下左右に移動                                           |
|                | `gg` / `G`              | ファイルの最上端 / 最下端へ移動                                 |
|                | `Ctrl + u/d`            | 半画面分 上にスクロール / 下にスクロール                            |
|                | `Ctrl + h/j/k/l`        | **挿入モードのまま** 上下左右に移動                              |
|                | `Ctrl + a` / `e`        | **挿入モードのまま** 行頭 / 行末へ移動 (Emacs風)                  |
|                | `Tab`                   | 対応するカッコ `()` `{}` `[]` `<>` へのジャンプ                |
|                | `Ctrl + ←` / `Ctrl + →` | ジャンプリストを 戻る / 進む                                  |
|                | `Shift + Tab` (ノーマル)   | ウィンドウ切替 (`Ctrl-w w` 相当)                            |
| **単語移動**       | `w` / `b`               | 次の単語の先頭 / 前の単語の先頭へ移動                              |
|                | `e` / `ge`              | 単語の末尾 / 前の単語の末尾へ移動                                |
| **行内ジャンプ**     | `f [文字]` / `t [文字]`     | 指定文字まで右へジャンプ / その手前へジャンプ                          |
|                | `0` / `^` / `$`         | 行頭 / 行の最初の文字 / 行末へ移動                              |
| **検索・選択**      | `*` / `#`               | カーソル下の単語を次検索 / 前検索                                |
|                | `Tab` (選択中)             | 選択範囲を右へインデント（**選択状態を維持**）                         |
|                | `Esc Esc`               | 検索ハイライトを解除                                        |
| **置換**         | `:%s/A/B/g`             | ファイル全体の A を B に一括置換                               |
|                | `:%s/A/B/gc`            | 確認しながら一括置換                                        |
|                | `Ctrl + r` (ノーマル)      | `:%s//gc` 置換プロンプトをカーソル位置付きで起動                    |
|                | `Ctrl + r` (ビジュアル)     | 選択範囲を検索欄にセットして置換プロンプト起動                          |
| **テキストオブジェクト** | `ciw` / `diw` / `viw`   | **単語内**を消して挿入 / 削除 / 選択 (Inner Word)              |
| (範囲指定)         | `ci"` / `ci(` / `cit`   | **"..."内** / **(...)内** / **HTMLタグ内** を書き換え       |
|                | `ca"` / `ca(` / `cat`   | 囲み記号（" や ( や タグ）を**含めて**書き換え                      |
| **繰り返し操作**  | `.` (ピリオド)              | 直前の編集を繰り返す: 文字の削除・変更などを再実行 |
| **マクロ (記録)**   | `q[a-z]`                | **録画開始**: `qa` でレジスタ `a` に記録開始（左下に「Recording」と表示） |
|                | `q`                     | **録画終了**: 記録中に `q` を押すと保存                         |
| **マクロ (再生)**   | `@[a-z]`                | **録画再生**: `@a` でレジスタ `a` に記録した操作を実行               |
|                | `@@`                    | **直前のマクロを再実行**: 連続して使う場合に便利                       |
|                | `[数字]@[a-z]`            | **回数指定実行**: `10@a` で一気に10回繰り返す                    |

---

### 2. Neovim プラグイン操作

`init.lua` に設定した各プラグイン (Laravel.nvim / neo-tree.nvim / claudecode.nvim / lazygit.nvim / Telescope / Trouble / LSP) のキーマップ。

| 分類            | キー操作                    | 内容 / 挙動                                                |
|---------------|-------------------------|---------------------------------------------------------|
| **Laravel**   | `gf`                    | カーソル位置が Laravel のリソース（Controller のビュー名等）なら **Blade ファイルへジャンプ**、それ以外は通常の `gf` |
|               | `<leader>la`            | Artisan コマンドピッカー                                       |
|               | `<leader>lr`            | ルート(Routes)ピッカー                                        |
|               | `<leader>lo`            | 関連ファイル(Related)ピッカー                                    |
| **neo-tree**  | `<C-n>` / `<leader>e`   | ファイルツリー(neo-tree)の開閉                                   |
|               | `<leader>ts` (neo-tree内) | カーソル位置ファイルのパスをターミナルへ入力（実行はしない）                           |
|               | `<leader>as` (neo-tree内) | カーソル位置ファイルを **ClaudeCode パネルへパス入力**（ClaudeCodeTreeAdd） |
|               | `a` / `A`               | ファイル追加 / ディレクトリ追加                                      |
|               | `d` / `r`               | 削除 / リネーム                                              |
|               | `c` / `x` / `p`         | コピー / カット / 貼り付け                                       |
|               | `y`                     | クリップボードへコピー                                            |
|               | `R`                     | ツリー更新(Refresh)                                         |
|               | `?`                     | ヘルプ表示                                                  |
| **ClaudeCode** | `<leader>ac`            | ClaudeCode パネルの切替（herdr 内で起動中は herdr の右ペインで起動 / フォーカス。§6 参照） |
|               | `<leader>af`            | ClaudeCode パネルへフォーカス                                   |
|               | `<leader>as` (visual)   | 選択範囲を ClaudeCode へ送信                                   |
|               | `<leader>aa` / `<leader>ad` | 差分を承認(Accept) / 却下(Deny)                              |
| **ターミナル**    | `<leader>tc`            | ターミナル切替                                                |
|               | `<leader>ts` (visual)   | 選択範囲をターミナルへ送信                                          |
| **lazygit**   | `<leader>g` / `,st`     | LazyGit 起動                                             |
|               | `<leader>G`             | LazyGit 起動（現在ファイルの履歴に絞り込み）                            |
| **LSP**       | `gd` / `K`              | 定義元へジャンプ / hover 表示                                    |
|               | `gr`                    | 参照箇所を表示                                                |
|               | `<leader>rn`            | リネーム                                                   |
|               | `<leader>ca`            | コードアクション                                               |
|               | `[d` / `]d`             | 前 / 次の診断へジャンプ                                          |
| **検索(Telescope)** | `<leader>fg`         | 全文検索                                                   |
|               | `<leader>fb`            | バッファ一覧                                                 |
|               | `<leader>fr`            | 最近使ったファイル                                              |
| **診断(Trouble)** | `<leader>xx`           | 診断一覧                                                   |
|               | `<leader>xr`            | 参照一覧                                                   |
| **検索置換(grug-far)** | `<leader>sr`       | プロジェクト横断の検索/置換パネルを開く                                 |
| **パンくず(dropbar)** | `<leader>;`         | パンくずをジャンプ選択                                            |
| **キー候補(which-key)** | `<leader>` 等を押して待つ | 300ms 後に続きのキー候補をポップアップ表示（グループ: a=Claude / f=検索 / l=Laravel / s=置換 / t=ターミナル / x=診断） |
|               | `<leader>/`             | 現在バッファで有効なキーマップを一覧表示                                   |
| **ヘルプ**       | `<leader>?`             | このチートシートをフローティングウィンドウで表示                                |

---

### 3. Git 操作 (git [コマンド])

`.gitconfig` のエイリアス。日常的なソース管理を爆速にします。

| 分類        | コマンド                 | 内容 / 元の命令                         |
|-----------|----------------------|-----------------------------------|
| **基本操作**  | `st` / `ad`          | 状態確認 / ステージング                     |
|           | `ca` / `cr`          | 直前コミット修正 / 作成者・日時を現在に更新して修正       |
|           | `cm`                 | **【AI】** 差分からメッセージを生成しVimで編集      |
|           | `co` / `sw`          | ブランチ切替 (`checkout` / `switch`)     |
|           | `cb`                 | 新規ブランチ作成（リモートにあれば追跡）              |
|           | `sa`                 | 未追跡・無視ファイルも含め全スタッシュ               |
|           | `rmc`                | Gitの管理対象から除外する                    |
|           | `root` / `alias`     | リポジトリのルート表示 / エイリアス一覧             |
| **取り消し**  | `undo`               | 直前のコミットを取り消し、変更はステージに残す (`reset --soft HEAD~`) |
|           | `unstage` / `discard` | ステージから外す / 作業ツリーの変更を破棄            |
|           | `fixup <commit>`     | 指定コミットへのfixupを作り autosquash で即統合   |
|           | `wip`                | 作業途中の内容を一時コミット (`--no-verify`)      |
| **同期**    | `up`                 | 同期,up,最新の取得と再配置 (`pull --rebase`) |
| **ブランチ**  | `ba` / `br` / `bv`   | 全ブランチ / リモートのみ / 追跡先付き表示          |
|           | `recent`             | 最近コミットしたブランチ15件を新しい順に表示           |
|           | `bd`                 | ローカルブランチを強制削除                     |
|           | `gone`               | リモートで削除済み (`[gone]`) のローカルブランチを一括削除 |
|           | `cleanup`            | `main` にマージ済みのローカルブランチを削除         |
| **確認・ログ** | `ll` / `ls`          | **グラフ付き詳細ログ** / 統計付き1行ログ          |
|           | `lp`                 | 変更内容（差分）付きのログ                     |
|           | `last`               | 直前のコミットの概要 (`log -1 --stat`)       |
|           | `lu` / `lf`          | 作成者でログを検索 / ファイル名でログを検索           |
|           | `bl`                 | 空白差分・移動/コピー元を考慮した `blame`         |
|           | `ta` / `tr`          | 全タグ表示 / リモートタグのみ表示                |
|           | `ranking` / `-all`   | 今月のコミット数ランキング / 全期間ランキング (著者別) |
| **差分・修正** | `di` / `dn`          | 差分表示 / 差分のあるファイル名のみ表示             |
|           | `dc` / `dw`          | ステージ済みの差分 / 単語単位の差分（日本語向け）        |
|           | `d1` 〜 `d5`          | 直近 1 〜 5 つ前のコミットとの比較              |
|           | `r1` 〜 `r5`          | 直近 1 〜 5 つのコミットを `rebase -i`      |
|           | `edit` / `-unmerged` | 変更あり（または衝突中）ファイルを一括Vim展開          |
|           | `resolve-conflict`   | **【AI】** Claude Code を使ってGitコンフリクトを自動解消  |
|           | `archive-diff`       | 比較元との差分をZIP化（納品用等）                |

---

### 4. Shell & OS 操作 (zsh)

`.zshrc` の操作。

| 分類              | コマンド / キー                         | 内容 / 実行例                                            |
|-----------------|-----------------------------------|-----------------------------------------------------|
| **ディレクトリ**      | `ll` / `...` / `....`             | 詳細リスト表示 / 2階層上へ / 3階層上へ                             |
|                 | `[dir]` / `cd [dir]`              | ディレクトリ名のみで移動 / **【enhancd】** 曖昧検索移動                 |
| **編集・AI**       | `vi` / `nvim-ide`                 | Neovim起動（Neo-tree非表示、`<C-n>`/`<leader>e`で手動表示） / パネル展開モードでNeovim起動（ClaudeCode+ターミナル+Neo-tree表示） |
|                 | `history`                         | 日時付き履歴表示                                          |
| **比較**          | `diff` / `zdiff`                  | 標準的な差分表示 / zip内ファイルの差分表示                            |
| **出力・連携**       | **`copy`**                        | コマンドの結果をクリップボードへコピー<br/>例：`echo "text" \| copy`     |
|                 | **`open`**                        | URL をブラウザで、フォルダをファイルマネージャーで開く（引数なしはカレントディレクトリ）<br/>例：`open https://www.google.com` / `open .` |
| **キー操作**        | `Ctrl + r`                        | 履歴からコマンドを検索                                         |
|                 | `Tab` / `→`                       | 強力な入力補完 / オートサジェストを確定                               |

---

### 5. 独自スクリプト (run [コマンド])

AI 連携や GitHub CLI のラッパー機能。

| 分類               | コマンド                | 内容 / 実行例                                                  |
|------------------|---------------------|-----------------------------------------------------------|
| **AI**           | `claude-model`      | Claude Code の接続先とモデルを選んで `claude` を起動（引数なしでメニュー、`*` は現在の接続先）。既定プロファイル：`claude`（Anthropic 公式）/ `deepseek`（`deepseek-flash`）/ `deepseek-pro`（`deepseek-v4-pro`、サブエージェントは flash）/ `glm`（`glm-5.4[1m]`）/ `glm-flash`（`glm-5.3-flash[1m]`）。プロファイル以外の引数は `claude` へ転送<br/>例：`run claude-model` / `run claude-model deepseek` / `run claude-model glm -p "要約して"` / `run claude-model deepseek --cc-model <モデル名>`<br/>モデル一覧：`~/.config/claude-model/models.conf`（`provider|profile|main|small`。無ければコード内の既定一覧。新モデルは 1 行追加で対応）<br/>キー：`DEEPSEEK_API_KEY` または `~/.config/deepseek/api_key`、`ZAI_API_KEY` または `~/.config/zai/api_key` |
|                  | `tts`               | 音声読み上げ（VOICEVOX）。引数なしは状態表示。`on` / `off` / `toggle` で Claude Code の読み上げを切り替え、`say` で任意の文字列を読み上げる（OFF 中でも読む）。`stop` で再生停止、`setup` でエンジン構築<br/>例：`run tts say 'ビルドが終わったのだ'` / `echo 'テスト' \| run tts say --speed 1.2`<br/>オプション：`--speaker N` / `--speed X` / `--max N` / `--bg`（裏で再生） / `--out FILE`（再生せず `.wav` / `.mp3` に保存） |
| **生成**           | `blog-thumb`        | 記事タイトルからサムネイル画像を生成<br/>例：`run blog-thumb 'タイトル' out.png` |
|                  | `qr`                | 文字列・URL から QR コードを生成。出力ファイル（`.png` / `.svg`）を省略すると端末に表示（暗い背景向け）<br/>例：`run qr 'https://example.com' out.png` / `run qr 'https://example.com'`<br/>オプション：`-s` 1 モジュールの大きさ（既定10）。要 `segno`（`python3 -m pip install segno`） |
|                  | `audio-rec`         | PC のスピーカー出力（システム音声）を録音。WSL から `powershell.exe` 経由で Windows の WASAPI loopback を使う（追加 exe・DLL 不要、既定の再生デバイスのみ）。**Mac は未対応**<br/>例：`run audio-rec out.wav -s 10`（10 秒録音） / `run audio-rec out.mp3`（停止するまで録音） / `run audio-rec stop`（別端末から停止） / `run audio-rec meet.mp3 --mic`（会議を相手と自分の声ごと録音）<br/>`-m/--mic`：既定のマイクも同時録音して合成（Meet 等の会議向け）。**ヘッドホン推奨**（スピーカーだと相手の声がマイクにも回り込み二重に入る）<br/>停止：`-s` 秒数 / `Ctrl+C` / `run audio-rec stop`。出力は `.wav`（16bit）か `.mp3`、省略時は `rec-日時.wav`（カレントに書けなければ `~`）。要 `ffmpeg`。起動から録音開始まで 1〜2 秒かかる |
|                  | `transcribe`        | 音声・動画ファイルをローカル Whisper（faster-whisper）で文字起こし。セグメントごとに `[mm:ss] テキスト` で表示し、入力と同じ場所に `<名前>.txt` を出力<br/>例：`run transcribe rec.wav` / `run transcribe meet.mp3 --srt` / `run transcribe video.mp4 -o out/`<br/>オプション：`-o/--out` 出力先ディレクトリ `--srt` SRT 字幕も出力 `-m/--model`（既定 `small`。`tiny` / `base` / `small` / `medium` / `large-v3` 等） `-l/--language`（既定 `ja`。`auto` で自動判定） `--setup` 依存のインストールのみ<br/>初回実行時に `~/.local/share/transcribe/venv` へ faster-whisper を自動導入（`uv` を優先し、無ければ `python3 -m venv` + `pip`）し、モデルを `~/.cache/transcribe/models` にダウンロードする |
| **変換**           | `image-opt`         | 画像を Web 用に最適化（1200px・圧縮・EXIF 削除）。既定は元ファイルを残し同フォルダに `_web` 付きで出力<br/>例：`run image-opt ~/pics/a.jpg ~/pics/`<br/>オプション：`-w` 最大幅（既定1200） `-q` 品質（既定82） `-o` 出力先 `-i/--in-place` 元ファイルを上書き `-f/--format` 保存形式（`keep`/`jpg`/`webp`/`png`、拡張子は保存形式に合わせて補正）<br/>例（サムネイルを上書きJPEG化）：`run image-opt -i -f jpg -w 1200 -q 85 a.png` → `a.jpg` |
|                  | `web-shot`          | Web ページを画像（PNG）または PDF（A4・文字の選択可）に保存。遅延読み込みの画像も含めてページ全体を撮る<br/>例：`run web-shot example.com` / `run web-shot example.com --pdf` / `run web-shot example.com -o out.pdf` / `run web-shot URL1 URL2 -o ~/shots/`<br/>オプション：`-o/--out` 出力ファイル（`.png` / `.pdf`）かフォルダ（省略時はカレントに `ドメイン_日時.png`） `-w/--width` 画面幅（既定 1280） `--mobile` スマホ表示 `--viewport-only` 最初に見える範囲だけ `--wait 秒` 追加の待ち時間 `--setup` 導入のみ<br/>初回実行時に `~/.local/share/web-shot/venv` へ Playwright、`~/.cache/ms-playwright` へ Chromium を自動導入（計約 470MB）。ログインが必要なページは対象外。1件でも失敗すると終了コード 1 |
|                  | `web-diff`          | 2つの Web ページ（または画像）の見た目を比べ、変わった部分を赤く示した画像を保存。撮影は `web-shot` を使う。差がなければ画像は作らない<br/>例：`run web-diff https://example.com http://localhost:3000` / `run web-diff before.png after.png` / `run web-diff before.png https://example.com --threshold 0.5`<br/>オプション：`-o/--out` 出力ファイル（`.png`。省略時はカレントに `web-diff_日時.png`） `--ignore X,Y,幅,高さ` 比較から除く範囲（複数回指定可） `--threshold 割合` 差なしとみなす上限（%、既定 0） `-w/--width` `--mobile` `--viewport-only` `--wait 秒`（`web-shot` と同じ）<br/>終了コード：差なし 0 / 差あり 1 / エラー 2。要 `Pillow`（`python3 -m pip install pillow`）<br/>注意：途中に要素が増えて下がずれると、それ以降もすべて差になる。日時・広告・アニメーションは `--ignore` か `--threshold` で除く。`--ignore` は画像上のピクセルで指定する（`--mobile` の画像は 3 倍の解像度） |
| **動画**           | `yt-text`           | YouTube の字幕（手動を優先し、無ければ自動生成）とライブチャットを取得して表示。動画の要約・文字起こし・チャット分析に使う<br/>例：`run yt-text <URL>` / `run yt-text <URL> --summary`（`ai-cli` で要約。字幕とチャットを設定先の AI へ送信する） / `run yt-text <URL> --json --no-chat`<br/>オプション：`--langs ja,en` 字幕言語の優先順 `--no-subs` `--no-chat` `--chat-limit N` 表示件数の上限 `--chat-seconds N` 配信中のチャットを捕捉する秒数（既定 60） `--json` `--out DIR` 作業フォルダ（既定 `~/.cache/yt-text/<ID>`） `--cookies FILE` / `--cookies-from-browser SPEC`<br/>制約：チャットはライブ配信（アーカイブ含む）だけにある。配信終了直後の処理中は取得できない。自動字幕は誤変換を含む。字幕が無い動画は `run yt-dl <URL> --audio` → `run transcribe` で文字起こしする<br/>失敗時：`Sign in to confirm you're not a bot` は Cookie を渡す。`HTTP Error 429` は時間を置く。抽出の失敗は `mise upgrade pipx:yt-dlp` |
|                  | `yt-dl`             | YouTube などの動画・配信アーカイブを `yt-dlp` で保存（yt-dlp が対応するほかのサイトも可）。既定は 1080p 以下の MP4（H.264 + AAC を優先）で、カレントに `投稿日_題名_ID.mp4` を作る<br/>例：`run yt-dl <URL>` / `run yt-dl <URL> -r 720 -o ~/Downloads` / `run yt-dl <URL> --audio`（MP3）<br/>オプション：`-r/--resolution` 解像度 `--audio` 音声のみ `-o/--out` 保存先フォルダ `--live-from-start` 配信中のライブを最初から保存 `-F` 選べる形式を一覧表示 `--dry-run` コマンドの表示だけ `--cookies FILE`（WSL から Windows のブラウザの Cookie は読めないことが多いので、書き出したファイルを使う。認証情報なので Git 管理下に置かない） `--cookies-from-browser SPEC`<br/>再生リスト付きの URL でも、その動画だけを保存する。DRM で保護された動画は保存できない。要 `yt-dlp`・`ffmpeg` |
|                  | `yt-frames`         | 動画から静止画を抜き出し、`[時刻] 画像パス` を表示する。AI に画面の内容を確認させるときに使う（字幕は `yt-text`）。URL は `yt-dlp` で 720p 以下を保存してから処理し、手元の動画ファイルも渡せる<br/>例：`run yt-frames <URL>` / `run yt-frames out.mp4 -w 1024 --start 1:00 --end 2:00`<br/>オプション：`-n/--max-frames` 上限枚数（既定 30） `-w/--width` 画像の幅（既定 512） `--start` `--end` 範囲 `-o/--out` 出力先（既定 `~/.cache/yt-frames/<対象ごと>`。保存した動画もここに残る） `--cookies FILE` / `--cookies-from-browser SPEC`<br/>制約：場面の切り替わりと一定間隔で抜き出すため、短い表示や細かい文字の変化は拾えないことがある。要 `ffmpeg`（URL は `yt-dlp` も） |
|                  | `beats`             | BGM の拍の時刻（秒）を librosa で推定して JSON の配列に書き出し、BPM・拍の数・平均間隔（30fps のフレーム数）を表示する。動画の切り替えを拍に合わせるときに使う<br/>例：`run beats bgm.mp3 beats.json`<br/>制約：自動推定なので耳でも確認する。要 `uv`（librosa は初回実行時に取得） |
| **GitHub**         | `pr-create`         | 差分から PR 説明文を生成して PR 作成                                  |
|                  | `github`            | PR を選択して開く／チェックアウト／マージ／AI レビュー                          |
|                  | `repos`             | `~/projects` 配下の全リポジトリを並列 fetch し、ブランチ・未コミット件数・ahead/behind を 1 行ずつ一覧表示（`status` の複数リポジトリ版）<br/>例：`run repos` / `run repos --no-fetch` / `run repos ~/work`<br/>ルート：既定 `~/projects`。環境変数 `REPOS_ROOT` か引数で変更。`--no-fetch` で fetch を省略。上流未設定のブランチは `-` 表示 |
|                  | `branch-clean`      | カレントリポジトリのマージ済みローカルブランチを一覧し、確認後に削除（`git branch -d`）<br/>基準は `origin/HEAD`（無ければ `origin/main` → `origin/master`）。現在のブランチと main / master / develop は対象外<br/>注意：squash / rebase マージ済みブランチは検出されない（手動で `git branch -D`） |
| **データベース**    | `mysql`             | MySQL 操作（ログイン／インポート／エクスポート）                            |
|                  | `mysql query`       | 指定 SQL を実行                                               |
| **Docker**         | `docker`            | コンテナ操作（入る／ログ／差分／再起動／削除）                                |
|                  | `docker prune`      | 未使用のコンテナ・イメージ・ボリュームを確認して削除                             |
| **WordPress**      | `wordpress`         | WordPress 管理（投稿一覧／表示／削除／カテゴリ）                           |
| **セキュリティ**    | `netsec`            | 引数なしで検査項目を対話メニューから選択。引数付きなら直接実行（`run netsec devices` 等） |
|                  | `netsec devices`    | LAN 接続デバイス一覧（IP/MAC/ベンダー/**端末種別**/ホスト名）。前回実行時との差分で「新規」「IP変更」を表示<br/>種別は MACベンダー・ホスト名・開いているポート（62078=iOS、88/445/548/5900/3283=macOS共有）から推定。62078 を過去に検出した機器は記憶して表示<br/>オプション：`--deep [秒]` Mac/iOS の判定待ち（省略時30秒） `--no-probe` 種別推定なし（高速） `--no-vendor` ベンダー照会なし `--no-save` ベースライン更新なし |
|                  | `netsec ports`      | LAN 内機器の危険ポート露出検査（Telnet/SMB/RDP/VNC/Docker API/DB 等）<br/>例：`run netsec ports --timeout 0.3` |
|                  | `netsec conns`      | 外向き通信の一覧と宛先の評判判定（ASN・国・PTR・Spamhaus DNSBL）。0.0.0.0 待ち受けポートも表示 |
|                  | `netsec arp`        | ARP テーブル異常検知（同一MAC複数IP・ゲートウェイの MAC 変化＝スプーフィング兆候）        |
|                  | `netsec upnp`       | SSDP でルーター（IGD）を検出し、外部公開ポートマッピングを確認                        |
|                  | `netsec audit`      | 上記全項目を実行して Markdown レポートを出力（メニューからは既定名 `~/net-audit-YYYYMMDD.md`）<br/>例：`run netsec audit --out ~/net-audit.md` |
|                  | `netsec dnswin`     | Windows 側 `pktmon` で DNS を取得し WSL で解析（dnsTunneling 有効でも可）<br/>例：`run netsec dnswin --seconds 30`（UAC 承認が必要。`--keep` で pcapng を残す） |
|                  | `netsec capture`    | Windows 側 `pktmon` でパケットを取得し pcapng 保存＋要約（通信相手ランキング・プロトコル内訳・DNS）。既定 30 秒<br/>例：`run netsec capture --ip 192.0.2.116 --port 443 --open`（UAC 承認要。`--open` で Windows の Wireshark に渡す）<br/>保存先：`%USERPROFILE%\netsec-captures\capture-YYYYmmdd-HHMMSS.pcapng`（`--out` で変更可）<br/>`--read <pcapng>` で保存済みファイルを要約だけやり直せる。件数は pktmon が同一パケットを複数コンポーネントで記録するため実数より多い（実測 5〜8 倍。順位は有効）。全パケット 30 秒で約 270 MB → `--pkt-size 128` で軽くなる<br/>`--sites` で「接続したサイト（ドメイン単位）」一覧を出す（DNS 応答＋TLS SNI、Wireshark 同梱 `tshark.exe` を使用）。例：`run netsec capture --seconds 60 --pkt-size 128 --sites`<br/>**調べ方の型**：①取得開始 → ②調べたい操作を1つだけ行う → ③`PEER` とサイト一覧を読む。URL のパス・検索語は暗号化で不可（ページ履歴はブラウザ履歴で見る） |
|                  | `netsec external`   | 公開IPを取得し、第三者スキャンDB（Shodan InternetDB）から「外から見えるポート」を確認。自前スキャンはしない |
|                  | `secrets-scan`      | リポジトリの秘密情報を手動スキャン。`gitleaks`（Git 履歴含む。Git 管理外はファイル走査）と `git-secrets` のうち導入済みのものを実行。値は `--redact` で伏せて表示<br/>例：`run secrets-scan` / `run secrets-scan ~/projects/foo`（既定はカレント）<br/>検出ありなら終了コード 1。どちらも未導入ならエラー |
| **ファイル**        | `backup push`       | （WSL専用）`~/.backup-files`記載のパスを同期先ディレクトリへバックアップ（BACKUP_DEST未設定時は`/mnt/c/Users/{ユーザー}/backups`） |
|                  | `backup pull`       | 同期先ディレクトリからローカルへリストア                                      |
|                  | `backup check-sync` | 最後の同期日時を表示し、必要ならバックアップを実行（Zshログイン時にWSLのみ自動実行）        |
|                  | `file-clean`        | .DS_Store 等のメタデータファイルを削除                                 |
|                  | `file-crlf`         | CRLF ファイルを検出して LF へ変換                                    |
|                  | `serve`             | ディレクトリをローカル HTTP サーバーで公開し、ブラウザで開く（`web-shot` や Marp の確認用）<br/>例：`run serve`（カレント・8000）/ `run serve 8080 ./dist` / `run serve --no-open`<br/>引数：`[ポート] [ディレクトリ] [--no-open]`。ブラウザは `open`（Mac）→ `wslview` → `xdg-open` → `explorer.exe`（WSL）の順で最初に見つかったもので開く。無ければ開かない。`127.0.0.1` のみに bind（LAN には公開しない）。Ctrl+C で停止 |
| **エディタ**        | `vscode backup / restore`      | VSCode の設定ファイルをバックアップ / リストア                     |
| **メンテナンス**    | `doctor`            | 依存コマンドの有無を一括チェック（必須が不足なら終了コード1）                        |
|                  | `status`            | dotfiles の状態を一括表示（未コミット・上流との差・最終バックアップ・リンク切れ）                |
|                  | `link-fix`          | `doctor` / `status` が検出した無効なシンボリックリンクを確認後に再作成（対象は `run.sh` の `DOTFILE_LINKS`）<br/>リンク以外の実体が居座っている場合は `*.bak.日時` へ退避してからリンクを張る。dotfiles 側に実体が無いものはスキップ |
|                  | `update-all`        | apt（Mac は brew）・mise・npm グローバル・AI CLI をまとめて更新                         |
|                  | `wsl-interop`       | powershell.exe 連携が壊れた際の応急処置（binfmt_misc 再登録）               |
|                  | `wsl-compact`       | WSL の ext4.vhdx 肥大化対策。`fstrim`後、別 PowerShell で`wsl --shutdown`→`--set-sparse true`を実行（WSLが停止する。初回のみ） |
|                  | `disk`              | ディスク使用量を表示（ファイルシステム別／上位ディレクトリ 15 件／`docker system df`）。`wsl-compact` や `docker prune` の前段確認用<br/>例：`run disk` / `run disk /var` （既定は `$HOME`） |
|                  | `port`              | 待受（LISTEN）ポートの一覧を表示し、選択して操作する。行頭のラベルで環境を判別：`[WSL]` WSL 内 / `[Win]` Windows 側（WSL から `netstat.exe`・`tasklist.exe` 経由）/ `[Mac]` / `[Linux]`<br/>操作：**詳細を見る**（プロセス情報・接続数・開いているソケット・Windows はコマンドライン）、**接続元を見る**（接続中の相手 IP:ポートを件数付きで表示。TCP の行のみ表示）、**終了する**（SIGTERM / Windows は `taskkill`）、**強制終了する**（SIGKILL / `taskkill /F`）。終了系は y/N 確認。操作後は一覧へ戻る<br/>例：`run port`（一覧から選択）、`run port 6006`（ポート直接指定）<br/>注意：Docker 公開ポートは kill せず `docker stop <コンテナ>` を案内。他ユーザー所有のプロセスは、パスワード不要の sudo が使えるときだけ名前を表示（無ければ `-`、操作は詳細のみ）。Windows の保護・管理者プロセスは昇格せず、管理者 PowerShell で実行するコマンドを案内 |

---

### 6. herdr (AI コーディングエージェント用ターミナルワークスペース)

mise でインストール（`.config/mise/config.toml`）。`herdr` はセッション永続型で、各ペインの Claude Code の状態（作業中 / 承認待ち）を検出する。

| 分類            | コマンド                                  | 内容 / 挙動                                                  |
|---------------|---------------------------------------|----------------------------------------------------------|
| **起動・状態**    | `herdr`                               | 永続セッションを起動 / アタッチ                                       |
|               | `herdr status`                        | クライアント / サーバーの稼働状態を表示                                   |
|               | `herdr server stop`                   | 稼働中のサーバーを停止                                              |
|               | `herdr server reload-config`          | 稼働中サーバーへ `config.toml` を再読込                              |
|               | `herdr update`                        | 最新版へ更新                                                   |
| **設定**        | `herdr config check`                  | `~/.config/herdr/config.toml` を検証して診断表示                  |
|               | `herdr config reset-keys`             | `config.toml` をバックアップしカスタムキーバインドを削除                      |
| **ペイン・エージェント** | `herdr pane list` / `split` / `focus` | ペインの一覧 / 分割 / フォーカス                                      |
|               | `herdr agent list` / `focus`          | エージェントの一覧 / フォーカス                                        |
|               | `herdr agent start <名前> --kind claude --pane <ID>` | 既存ペインで Claude を起動（シェル準備完了を待つため `pane run` より確実）    |
| **Neovim 連携** | `<leader>ac`                          | herdr 内（`HERDR_ENV=1`）の nvim から実行すると、herdr の右ペインで Claude を起動し、起動済みならフォーカスのみ。herdr 外では従来の nvim 内ターミナル。claudecode.nvim は IDE 連携（diff 表示・選択範囲送信）のみ担当 |
|               | `Ctrl+右クリック`                       | herdr 内の nvim で右クリックメニュー（PopUp）を開く。素の右クリックは herdr が消費して nvim に届かないため、`~/.config/herdr/config.toml` の `[ui] right_click_passthrough_modifier = "ctrl"` で Ctrl 付きのみ素通しにしている（変更後は `herdr server reload-config`） |
| **Claude Code 連携** | `.claude/hooks/herdr-agent-state.sh` | SessionStart フックで herdr へセッションを通知（herdr 管理ファイル。直接編集しない）  |

---

### 7. Claude Code スキル (dotfiles 管理)

`.claude/skills/`（`~/.claude/skills` のリンク先）にあるスキル。全プロジェクトで使える。依頼文に近い言い方をすると自動で選ばれる。名前を指定するときは `/スキル名`。
一覧の確認: `ls ~/.claude/skills`。スキルを追加・削除・改名したら、この表も更新する。プロジェクト固有のスキルは各リポジトリの `.claude/skills/` にあり、ここには含めない。

| 分類                | スキル                        | 内容 / 使うとき                                                        |
|-------------------|----------------------------|------------------------------------------------------------------|
| **GitHub / レビュー** | `github-pr-create`         | プルリクエストを作成する                                                     |
|                   | `github-pr-review`         | PR をレビューし、MUST / IMO / NITS / ASK のラベル付きでインラインコメントを投稿                |
|                   | `github-pr-respond`        | PR の未解決レビュー指摘を修正して push し、各スレッドへ返信                              |
|                   | `github-pr-knowledge`      | マージ済み PR とレビュー指摘から知見を抽出し、`CLAUDE.local.md` に蓄積                    |
|                   | `pre-pr`                   | PR 前の確認。3観点のレビュー・テスト・フォーマットを、それぞれ確認してから実行                   |
|                   | `impact-review`            | 変更の影響範囲と考慮漏れをレビュー（未コミット差分・コミット・PR）                             |
|                   | `herdr-reviewr-open`       | 作業中、または別リポジトリの編集差分を herdr の reviewr プラグインで表示                    |
|                   | `knowledge-keep`           | 作業で得た知見を `.claude/rules/*.local.md` に保存し、古いものを整理する（コード変更後に自動で実行） |
| **計画・設計・文書**      | `grill-me`                 | 計画や設計について、共通理解になるまで一問一答で詰める                                      |
|                   | `rule-template-sync`       | `rule-templates/` から、対象プロジェクトに必要なルールを選んで `.claude/rules/` に配置     |
|                   | `issue-summary`            | チケットの URL などを読み、「要件・課題と対応案」の箇条書きを固定の書式でまとめる（チケット・報告用）           |
|                   | `japanese-infographic`     | 日本語のインフォグラフィックを HTML / SVG で組んで PNG に書き出す（自動検査付き。画像にする依頼全般）      |
|                   | `gslides-maker`            | Google スライドで編集できる演出付きのプレゼン資料を、キャッチフレーズと構成の検討から作る            |
|                   | `frontend-design`          | UI を新規に作る・作り直すときの、見た目の方向性・タイポグラフィの指針                             |
|                   | `script-writer`            | 台本（解説・ドラマ・司会・応対）と短編小説を、裏取りと担当別レビューつきで作る            |
|                   | `mindmap-maker`            | テーマの説明をマインドマップと台本にする（ローカルツール mindmap-studio、未導入なら導入）      |
| **セッション運用**       | `handover`                 | セッション終了時に `HANDOVER.md` へ引き継ぎ内容を記録（`/handover`）                  |
|                   | `takeover`                 | 新しいセッションの開始時に `HANDOVER.md` を読み、要約して既読にする                        |
|                   | `tts`                      | 音声読み上げの ON / OFF・状態確認・指定テキストの読み上げ・VOICEVOX の構築        |
|                   | `find-skills`              | 目的に合うスキルを探し、`npx skills add` で導入する                               |
|                   | `serena`                   | 複数ファイルのシンボル改名など、Serena MCP が必要なときだけ使う                           |
| **調査・取得**         | `notebooklm-mcp-ops`       | NotebookLM を MCP 経由で操作（ノートブック作成、ソース追加、Deep Research）            |
|                   | `tradingview-capture`      | agent-browser のブラウザで TradingView を操作し、チャートの PNG / MP4 を撮る         |
|                   | `colab-video-gen`          | Google Colab の GPU（Wan2.2）で短い動画素材（音声なし）を生成                       |
|                   | `agent-browser`            | agent-browser CLI でブラウザを操作する（ログイン済みプロファイルを使用）                    |
|                   | `reverse-engineer-anything`| バイナリ・Electron・Web・APK などを REA で解析する                              |
|                   | `find-free-asset`          | 認証なしで取得できる画像・効果音・BGM を集め、出典とライセンスを記録する                       |
| **動画制作**          | `remotion-video-studio`    | JSON の設定から縦型・横型・正方形の動画を作る（Remotion + VOICEVOX + Docker）    |
|                   | `motion-graphics-kit`      | Remotion の動画に、矢印・強調枠・テロップなどの動きの部品を足す                          |
|                   | `character-maker`          | 解説動画や資料で使うキャラクター画像（背景が透明の PNG）を作る                              |
| **点検・保守**         | `privacy-review`           | 個人情報・プロジェクト固有データ・秘匿ファイルの混入を確認（秘密情報の検査は gitleaks）                    |
|                   | `skill-fix`                | 使ったスキルの誤りや手順の抜けの修正案を示し、承認後に直す（`/skill-fix`）                    |
|                   | `os-update-check`          | OS パッケージ・開発ツール（winget / brew / mise / npm / pip）の更新有無を確認            |
|                   | `worker-ops`               | DeepSeek・GLM（z.ai）など安価モデルに作業（下書き・実装の叩き台・大量ファイルの機械的編集）を委任。機密情報を含む作業には使わない        |
| **発信・マーケ**        | `x-post-writer`            | ブログ記事や文章を、X 用の単一ツイート（500文字以内）に整形                                |
|                   | `marketing-psychology`     | マーケティングに心理学を応用する（購買行動・価値の感じ方の整理）                                |
|                   | `marketing-ideas`          | ソフトウェア製品の集客・成長施策のアイデア出し                                          |
|                   | `content-strategy`         | 何を書くか・どれを優先するかのコンテンツ計画                                           |
|                   | `copywriting`              | ホームページ・LP・料金ページ等の文章と見出しの作成・改稿                                   |
|                   | `seo-audit`                | SEO の点検と、流入減・順位が上がらない原因の診断                                      |
