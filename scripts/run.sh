#! /bin/bash

set -e

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
BASE_DIR="${SCRIPT_DIR}/.."

confirm() {
    if [ "$FORCE" = true ]; then return 0; fi
    read -r -p "${1:-Are you sure?} [y/N]: " ans
    [[ $ans =~ ^[Yy] ]] && return 0 || return 1
}

# doctor / status 共通: install.sh が作る主要シンボリックリンク（"リンク|dotfiles内の実体"）
DOTFILE_LINKS=(
    "$HOME/.zshrc|.zshrc"
    "$HOME/.gitconfig|.gitconfig"
    "$HOME/.config/git|.config/git"
    "$HOME/.config/nvim|.config/nvim"
    "$HOME/.config/mise|.config/mise"
    "$HOME/.claude/CLAUDE.md|.claude/CLAUDE.md"
    "$HOME/.claude/settings.json|.claude/settings.json"
    "$HOME/.claude/hooks|.claude/hooks"
    "$HOME/.claude/skills|.claude/skills"
)

# $1=リンク $2=dotfiles内の実体(相対)。dotfilesを指す有効なリンクなら0
link_ok() {
    [ -L "$1" ] && [ "$(readlink -f "$1")" = "$(readlink -f "${BASE_DIR}/$2")" ]
}

usage() {
    awk '
        { lines[NR] = $0 }
        END {
            parent = ""
            desc = ""
            first = 1
            for (i = 1; i <= NR; i++) {
                line = lines[i]
                match(line, /^[[:space:]]*/); indent = RLENGTH

                # カテゴリ見出し（#[カテゴリ名]）
                if (line ~ /^[[:space:]]*#\[/) {
                    cat = line
                    sub(/^[[:space:]]*#\[/, "", cat)
                    sub(/\][[:space:]]*$/, "", cat)
                    printf "%s%s\n", (first ? "" : "\n"), cat
                    first = 0
                    parent = ""
                    desc = ""
                    continue
                }

                # 説明文の保持
                if (line ~ /^[[:space:]]*## /) {
                    desc = line
                    sub(/.*## /, "", desc)
                    continue
                }

                # 子階層の終了（親階層へ戻る）
                if (indent == 8 && line ~ /^[[:space:]]*esac/) {
                    parent = ""
                    continue
                }

                if (line ~ /^[[:space:]]*[a-zA-Z0-9_*| -]+\)/) {
                    cmd = line
                    sub(/^[[:space:]]*/, "", cmd)
                    sub(/\).*/, "", cmd)              # ")" 以降を削除
                    sub(/[[:space:]]*\|.*/, "", cmd)  # "|" があればそれ以降（*)など）を削除

                    # 次の兄弟コマンドが現れるまでの間に "case "${2}" in" があれば子階層を持つ親コマンド
                    if (indent == 4) {
                        is_parent = 0
                        for (j = i + 1; j <= NR; j++) {
                            line2 = lines[j]
                            match(line2, /^[[:space:]]*/); indent2 = RLENGTH
                            if (indent2 == 4 && line2 ~ /^[[:space:]]*[a-zA-Z0-9_*| -]+\)/) break
                            if (line2 ~ /case "\$\{2\}" in/) { is_parent = 1; break }
                        }
                        if (is_parent) {
                            parent = cmd
                            desc = ""
                            continue
                        }
                    }

                    if (desc != "") {
                        full = (parent != "" && cmd != parent) ? parent " " cmd : cmd
                        printf "  %-22s %s\n", full, desc
                        desc = ""
                    }
                }
            }
        }
    ' "$0"
}

case "${1:-help}" in

    #[AI]

    ## Claude Code の接続先とモデルを選んで起動
    claude-model)
        "${SCRIPT_DIR}/claude-model.sh" "${@:2}"
        ;;

    ## 音声読み上げ（on/off/toggle/status/say/stop/setup）
    tts)
        "${SCRIPT_DIR}/tts.sh" "${@:2}"
        ;;

    #[生成]

    ## 記事タイトルからサムネイル画像を生成
    blog-thumb)
        "${SCRIPT_DIR}/blog-thumb.sh" "${@:2}"
        ;;

    ## 文字列・URLからQRコードを生成
    qr)
        "${SCRIPT_DIR}/qr.py" "${@:2}"
        ;;

    ## PCのスピーカー出力（システム音声）を録音（Windows/WSL。--micで自分の声も合成／-s 秒数／Ctrl+C／stopで停止）
    audio-rec)
        "${SCRIPT_DIR}/audio_rec.py" "${@:2}"
        ;;

    ## 音声・動画ファイルをローカルWhisperで文字起こし（--srt／-m モデル／-l 言語）
    transcribe)
        "${SCRIPT_DIR}/transcribe.py" "${@:2}"
        ;;

    #[変換]

    ## 画像をWeb用に最適化（1200px・圧縮・EXIF削除）
    image-opt)
        "${SCRIPT_DIR}/image_opt.py" "${@:2}"
        ;;

    ## WebページをPNG・PDFに保存（--pdf／-o 出力先／--mobile／-w 幅）
    web-shot)
        "${SCRIPT_DIR}/web_shot.py" "${@:2}"
        ;;

    ## 2つのWebページ・画像を比べ、変わった部分を赤く表示（--ignore 除外範囲／--threshold 許容%）
    web-diff)
        "${SCRIPT_DIR}/web_diff.py" "${@:2}"
        ;;

    #[動画]

    ## YouTubeの字幕・ライブチャットを取得（--summary でAI要約／--json）
    yt-text)
        "${SCRIPT_DIR}/yt_text.py" "${@:2}"
        ;;

    ## YouTubeなどの動画・配信アーカイブを保存（-r 解像度／--audio 音声のみ／-o 保存先）
    yt-dl)
        "${SCRIPT_DIR}/yt_dl.py" "${@:2}"
        ;;

    ## 動画から静止画を抜き出し時刻とパスを表示（URL・ファイル／-n 上限／-w 幅／--start・--end）
    yt-frames)
        "${SCRIPT_DIR}/yt_frames.py" "${@:2}"
        ;;

    ## BGMの拍の時刻を推定してJSONに書き出す（<BGM> <出力.json>／librosa）
    beats)
        "${SCRIPT_DIR}/beats.py" "${@:2}"
        ;;

    #[GitHub]

    ## 差分からPR説明文を生成してPR作成
    pr-create)
        "${SCRIPT_DIR}/pr-create.sh"
        ;;

    ## PRを選択して開く／チェックアウト／マージ／AIレビュー
    github)
        "${SCRIPT_DIR}/ghs.sh" "${@:2}"
        ;;

    ## 複数リポジトリの状態を一括表示（fetch／ブランチ／未コミット／ahead・behind）
    repos)
        root="${REPOS_ROOT:-$HOME/projects}"
        do_fetch=true
        for a in "${@:2}"; do
            if [ "$a" = "--no-fetch" ]; then do_fetch=false; else root="$a"; fi
        done
        [ ! -d "$root" ] && echo "Error: $root not found." && exit 1
        repo_dirs=()
        for d in "$root"/*/; do
            [ -e "${d}.git" ] && repo_dirs+=("${d%/}")
        done
        if [ "${#repo_dirs[@]}" -eq 0 ]; then
            echo "Gitリポジトリがありません: $root"
            exit 0
        fi
        if [ "$do_fetch" = true ]; then
            echo "fetch中... (${#repo_dirs[@]} 件)"
            # 認証待ちで固まらないよう対話を無効化
            for r in "${repo_dirs[@]}"; do
                GIT_TERMINAL_PROMPT=0 GIT_SSH_COMMAND="${GIT_SSH_COMMAND:-ssh} -o BatchMode=yes" \
                    git -C "$r" fetch --quiet --prune </dev/null >/dev/null 2>&1 &
            done
            wait
        fi
        printf "%-32s %-28s %6s  %s\n" "REPO" "BRANCH" "DIRTY" "AHEAD/BEHIND"
        for r in "${repo_dirs[@]}"; do
            br="$(git -C "$r" branch --show-current)"
            dirty=$(( $(git -C "$r" status --short | wc -l) ))
            if counts="$(git -C "$r" rev-list --left-right --count '@{u}...HEAD' 2>/dev/null)"; then
                read -r behind ahead <<< "$counts"
                ab="ahead ${ahead} / behind ${behind}"
            else
                ab="-"
            fi
            printf "%-32s %-28s %6s  %s\n" "$(basename "$r")" "${br:-(detached)}" "$dirty" "$ab"
        done
        ;;

    ## マージ済みのローカルブランチを確認して削除
    branch-clean)
        git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "Error: Gitリポジトリ内で実行してください。" >&2; exit 1; }
        git fetch --quiet --prune || echo "WARN: fetch に失敗しました（ローカルの情報で続行）。"
        # 基準: origin/HEAD → main → master
        base="$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)"
        if [ -z "$base" ]; then
            for c in main master; do
                if git show-ref --verify --quiet "refs/remotes/origin/$c"; then base="origin/$c"; break; fi
            done
        fi
        [ -z "$base" ] && { echo "Error: 基準ブランチ(origin/HEAD, main, master)を特定できません。" >&2; exit 1; }
        current="$(git branch --show-current)"
        branches=$(git branch --merged "$base" --format='%(refname:short)' \
            | awk -v b="${base#*/}" -v c="$current" '$0!="main" && $0!="master" && $0!="develop" && $0!=b && $0!=c')
        if [ -z "$branches" ]; then
            echo "✅ 削除対象はありません。（基準: $base）"
            exit 0
        fi
        echo "🗑️  $base にマージ済みのローカルブランチ:"
        echo "$branches" | sed 's/^/  /'
        if confirm "削除しますか？（git branch -d。squashマージ済みは対象外）"; then
            while IFS= read -r b; do
                git branch -d -- "$b" || echo "  skip: $b"
            done <<< "$branches"
            echo "✨ 完了"
        else
            echo "中止"
        fi
        ;;

    #[データベース]

    ## MySQL操作（ログイン／インポート／エクスポート）
    mysql)
        "${SCRIPT_DIR}/mysql-ops.sh" "${@:2}"
        ;;

    #[Docker]

    docker)
        case "${2}" in

            ## 未使用リソースを確認して削除
            prune)
                echo "--- 削除対象のプレビュー ---"
                echo "[停止中のコンテナ]"
                docker ps -a -f status=exited -f status=created --format "{{.Names}} ({{.ID}})"
                echo -e "\n[未使用のイメージ]"
                docker images -f "dangling=true" --format "{{.Repository}}:{{.Tag}} ({{.ID}})"
                # docker volume prune は匿名ボリューム(名前が64桁の16進)のみ削除するため、プレビューも合わせる
                echo -e "\n[未使用の匿名ボリューム]"
                docker volume ls -qf dangling=true | grep -E '^[0-9a-f]{64}$' || true
                echo -e "\n--------------------------"
                if confirm "これらの未使用リソースをすべて削除しますか？"; then
                    echo "削除を開始します..."
                    docker container prune -f
                    docker image prune -f
                    docker volume prune -f
                    echo "クリーンアップが完了しました。"
                else
                    echo "キャンセルしました。"
                fi
                ;;

            ## コンテナ操作（入る／ログ／差分／再起動／削除）
            container | *)
                "${SCRIPT_DIR}/d-manage.sh"
                ;;
        esac
        ;;

    #[WordPress]

    ## WordPress管理（投稿一覧／表示／削除／カテゴリ）
    wordpress)
        "${SCRIPT_DIR}/wordpress.sh" "${@:2}"
        ;;

    #[ファイル]

    ## バックアップ対象リストを同期（push／pull／check-sync）
    backup)
        "${SCRIPT_DIR}/backup.sh" "${@:2}"
        ;;

    ## .DS_Store等のメタデータファイルを削除
    file-clean)
        target="${2:-.}"
        [ ! -d "$target" ] && echo "Error: $target not found." && exit 1
        # 読めないディレクトリがあっても find の非0終了で set -e 終了しない
        files=$(find "$target" \( -name "*:Zone.Identifier" -o -name ".DS_Store" \) -type f 2>/dev/null || true)
        if [ -z "$files" ]; then
            echo "✅ 削除対象はありません。"
        else
            echo "🗑️  削除対象:"
            echo "$files" | sed 's/^/  /'
            if confirm "実行しますか？"; then
                while IFS= read -r f; do rm -v -- "$f"; done <<< "$files"
                echo "✨ 完了"
            else
                echo "中止"
            fi
        fi
        ;;

    ## CRLFファイルを検出してLFへ変換
    file-crlf)
        target="${2:-.}"
        echo "Searching for files to convert in: $target"
        git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "Error: Gitリポジトリ内で実行してください。" >&2; exit 1; }
        # NUL区切りで渡し、ファイル名の引用符・空白で xargs が異常終了しないようにする
        files=$(git ls-files -z -c -o --exclude-standard -- "$target" | \
            xargs -0 -r grep -Il $'\r' 2>/dev/null || true)

        if [ -z "$files" ]; then
            echo "No CRLF files found."
            exit 0
        fi
        echo "--- Target Files (Git managed & Non-ignored) ---"
        echo "$files"
        echo "------------------------------------------------"
        if confirm "Convert these files to LF?"; then
            # ファイルリストをループして変換を実行
            while IFS= read -r f; do perl -pi -e 's/\r\n/\n/g' "$f"; done <<< "$files"
            echo "Conversion complete."
        else
            echo "Aborted."
        fi
        ;;

    ## ディレクトリをローカルHTTPサーバーで公開しブラウザで開く（127.0.0.1のみ。--no-openで抑止）
    serve)
        port=8000
        dir="."
        do_open=true
        pos=0
        for a in "${@:2}"; do
            if [ "$a" = "--no-open" ]; then
                do_open=false
            else
                pos=$((pos + 1))
                if [ "$pos" -eq 1 ]; then port="$a"; else dir="$a"; fi
            fi
        done
        [ ! -d "$dir" ] && echo "Error: $dir not found." && exit 1
        url="http://127.0.0.1:${port}/"
        echo "${url} で公開します（Ctrl+C で停止）: $(cd "$dir" && pwd)"
        if [ "$do_open" = true ]; then
            opener=""
            for c in open wslview xdg-open explorer.exe; do
                if command -v "$c" >/dev/null 2>&1; then opener="$c"; break; fi
            done
            [ -n "$opener" ] && { sleep 1; "$opener" "$url" >/dev/null 2>&1 || true; } &
        fi
        python3 -m http.server "$port" --bind 127.0.0.1 --directory "$dir"
        ;;

    #[エディタ]

    vscode)
        case "${2}" in

            ## VSCodeの設定ファイルをバックアップ
            backup)
                pushd "${BASE_DIR}/editors/VSCode"
                ./rsync.sh pull
                popd
                ;;

            ## VSCodeの設定ファイルをリストア
            restore)
                pushd "${BASE_DIR}/editors/VSCode"
                ./rsync.sh push
                popd
                ;;

            *)
                usage >&2
                exit 1
                ;;
        esac
        ;;

    #[メンテナンス]

    ## 依存コマンドを一括チェック
    doctor)
        missing=0
        check() {
            # $1=必須(req)/任意(opt)  $2=コマンド名  $3=用途
            if command -v "$2" >/dev/null 2>&1; then
                printf "  [OK]      %-12s %s\n" "$2" "$3"
            elif [ "$1" = req ]; then
                printf "  [MISSING] %-12s %s\n" "$2" "$3"
                missing=$((missing + 1))
            else
                printf "  [warn]    %-12s %s (任意)\n" "$2" "$3"
            fi
        }
        echo "依存コマンドをチェックします。"
        check req git        "バージョン管理"
        check req curl       "HTTP取得"
        check req rsync      "backup / エディタ設定同期"
        check req jq         "JSON処理"
        check req gh         "github / pr-create"
        check req docker     "docker / mysql / wordpress"
        check req python3    "各種Pythonスクリプト / serve"
        check req mise       "ツール管理"
        check req zip        "git archive-diff"
        check req perl       "file-crlf"
        check opt fzy        "enhancd (ディレクトリ選択)"
        check opt nvim       "エディタ"
        check opt xclip      "クリップボード連携"
        check opt git-secrets "コミット時の機密検査"
        check opt gitleaks   "コミット時の機密検査 / secrets-scan"
        check opt shellcheck "シェルスクリプト静的解析"
        check opt ffmpeg    "Claude Code スキル (動画・画面キャプチャ) / audio-rec (wav・mp3変換)"
        check opt uv        "transcribe / web-shot (初回セットアップ)"
        check opt ai-cli     "pr-create / blog-thumb"
        check opt claude     "Claude Code"
        check opt play       "tts (音声再生・SoX)"
        check opt mysql      "mysql"
        check opt avahi-browse "netsec devices (mDNS探索)"
        check opt dig        "netsec conns (ASN/DNSBL判定)"
        check opt ping       "netsec devices/ports (ホスト探索)"
        check opt tcpdump    "netsec dnswin (pcapng 解析)"
        check opt lsof       "port (Mac一覧・詳細表示)"
        if [ -n "$WSL_DISTRO_NAME" ]; then
            check req wsl.exe "WSL連携"
            check req fstrim  "wsl-compact"
            check opt netstat.exe "port (Windows側の一覧)"
            check opt tasklist.exe "port (Windows側のプロセス名)"
            check opt taskkill.exe "port (Windows側の終了)"
        fi

        echo -e "\nシンボリックリンクをチェックします。"
        for entry in "${DOTFILE_LINKS[@]}"; do
            link="${entry%%|*}"; src="${entry#*|}"
            if link_ok "$link" "$src"; then
                printf "  [OK]      %s\n" "$link"
            else
                printf "  [MISSING] %s (dotfiles/%s へのリンクが無効)\n" "$link" "$src"
                missing=$((missing + 1))
            fi
        done

        echo -e "\nグローバルGitフックをチェックします。"
        hooks_path="$(git config --global core.hooksPath || true)"
        hooks_path="${hooks_path/#\~/$HOME}"
        if [ -z "$hooks_path" ] || [ ! -d "$hooks_path" ]; then
            printf "  [warn]    core.hooksPath が未設定、またはディレクトリがありません (%s)\n" "${hooks_path:-未設定}"
        else
            for hook in "$hooks_path"/*; do
                [ -f "$hook" ] || continue
                if [ -x "$hook" ]; then
                    printf "  [OK]      %s\n" "$(basename "$hook")"
                else
                    printf "  [warn]    %s (実行権限なし)\n" "$(basename "$hook")"
                fi
            done
        fi

        if [ "$missing" -gt 0 ]; then
            echo -e "\n必須コマンドが ${missing} 個不足しています。"
            exit 1
        fi
        echo -e "\n必須コマンドはすべてそろっています。"
        ;;

    ## dotfilesの状態を一括表示（未コミット／上流との差／バックアップ同期／リンク）
    status)
        echo "=== dotfiles ($(readlink -f "$BASE_DIR")) ==="
        branch="$(git -C "$BASE_DIR" branch --show-current)"
        changed="$(git -C "$BASE_DIR" status --short | wc -l)"
        echo "ブランチ:       ${branch:-(detached)}"
        echo "未コミット変更: ${changed} 件"
        if counts="$(git -C "$BASE_DIR" rev-list --left-right --count '@{u}...HEAD' 2>/dev/null)"; then
            read -r behind ahead <<< "$counts"
            echo "上流との差:     ahead ${ahead} / behind ${behind}"
        else
            echo "上流との差:     上流未設定"
        fi
        last_sync_file="$HOME/.cache/dotfiles/last_backup"
        if [ -f "$last_sync_file" ]; then
            last_sync_epoch="$(cat "$last_sync_file")"
            if [ "$(uname)" = "Darwin" ]; then
                last_sync_str="$(date -r "$last_sync_epoch" '+%Y-%m-%d %H:%M:%S')"
            else
                last_sync_str="$(date -d "@$last_sync_epoch" '+%Y-%m-%d %H:%M:%S')"
            fi
            echo "最終バックアップ: ${last_sync_str}"
        else
            echo "最終バックアップ: 未同期"
        fi
        broken=0
        for entry in "${DOTFILE_LINKS[@]}"; do
            link_ok "${entry%%|*}" "${entry#*|}" || { echo "リンク無効:     ${entry%%|*}"; broken=$((broken + 1)); }
        done
        echo "リンク:         無効 ${broken} 件 / 全 ${#DOTFILE_LINKS[@]} 件"
        ;;

    ## 無効なシンボリックリンクを再作成（doctor／statusの検出結果を修復）
    link-fix)
        bad=()
        for entry in "${DOTFILE_LINKS[@]}"; do
            link_ok "${entry%%|*}" "${entry#*|}" || bad+=("$entry")
        done
        if [ "${#bad[@]}" -eq 0 ]; then
            echo "✅ 修復が必要なリンクはありません。"
            exit 0
        fi
        echo "🔧 修復対象:"
        for entry in "${bad[@]}"; do echo "  ${entry%%|*} -> dotfiles/${entry#*|}"; done
        if confirm "再作成しますか？（リンク以外の実体は .bak.日時 へ退避）"; then
            stamp="$(date +%Y%m%d%H%M%S)"
            for entry in "${bad[@]}"; do
                link="${entry%%|*}"; src="${entry#*|}"
                target="$(readlink -f "${BASE_DIR}/${src}")"
                if [ ! -e "$target" ]; then
                    echo "  skip: dotfiles/${src} が存在しません"
                    continue
                fi
                mkdir -p "$(dirname "$link")"
                if [ -e "$link" ] && [ ! -L "$link" ]; then
                    mv -v -- "$link" "$link.bak.$stamp"
                fi
                ln -sfn "$target" "$link"
                echo "  fixed: $link"
            done
            echo "✨ 完了"
        else
            echo "中止"
        fi
        ;;

    ## apt（Macはbrew）・mise・npm・AI CLIを一括更新
    update-all)
        step() { echo -e "\n=== $1 ==="; }
        if [ "$(uname)" = "Darwin" ]; then
            if command -v brew >/dev/null 2>&1; then
                step "brew"
                { brew update && brew upgrade; } || echo "WARN: brew の更新に失敗しました。"
            fi
        else
            step "apt"
            sudo apt update && sudo apt upgrade -y || echo "WARN: apt の更新に失敗しました。"
        fi
        if command -v mise >/dev/null 2>&1; then
            step "mise"
            mise upgrade || echo "WARN: mise の更新に失敗しました。"
        fi
        if command -v npm >/dev/null 2>&1; then
            step "npm (global)"
            npm update -g || echo "WARN: npm の更新に失敗しました。"
        fi
        if command -v claude >/dev/null 2>&1; then
            step "claude"
            claude update || echo "WARN: claude の更新に失敗しました。"
        fi
        echo -e "\n更新が完了しました。"
        ;;

    ## powershell.exe連携の応急処置（binfmt_misc再登録）
    wsl-interop)
        echo ':WSLInterop:M::MZ::/init:PF' | sudo tee /proc/sys/fs/binfmt_misc/register
        ;;

    ## WSLのext4.vhdx肥大化対策（fstrim＋sparse VHD）
    wsl-compact)
        if [ -z "$WSL_DISTRO_NAME" ]; then
            echo "Error: WSL環境でのみ実行できます。"
            exit 1
        fi
        echo "[1/2] 未使用ブロックを解放します (fstrim)"
        sudo fstrim -av
        echo "[2/2] sparse VHD を有効化します (wsl --shutdown → wsl --manage ${WSL_DISTRO_NAME} --set-sparse true)"
        echo "※ --set-sparse は停止中のディストロにしか実行できないため、Windows側の別PowerShellで実行します。"
        echo "※ WSLが停止し、このシェルも終了します。設定は一度のみで以降は自動で縮小されます。"
        if confirm "sparse VHD を有効化しますか？"; then
            powershell.exe -NoProfile -Command "Start-Process powershell -ArgumentList '-NoProfile','-Command','wsl --shutdown; wsl --manage ${WSL_DISTRO_NAME} --set-sparse true; Read-Host ''完了。Enterで閉じる'''"
        else
            echo "スキップしました。"
        fi
        ;;

    ## ディスク使用量を表示（ファイルシステム／上位ディレクトリ／docker）
    disk)
        target="${2:-$HOME}"
        [ ! -d "$target" ] && echo "Error: $target not found." && exit 1
        echo "=== ファイルシステム ==="
        # Mac の df は -x 非対応
        if df -h -x tmpfs / >/dev/null 2>&1; then
            df -h -x tmpfs -x devtmpfs 2>/dev/null || true
        else
            df -h
        fi
        echo -e "\n=== 上位ディレクトリ ($target) ==="
        du -xh -d 1 "$target" 2>/dev/null | sort -rh | head -15
        if command -v docker >/dev/null 2>&1; then
            echo -e "\n=== docker system df ==="
            docker system df 2>/dev/null || echo "(docker daemon に接続できません)"
        fi
        echo -e "\n整理: run docker prune / run wsl-compact"
        ;;

    ## 待受ポートを一覧表示（WSL・Windows・Mac。選択して詳細確認／終了）
    port)
        "${SCRIPT_DIR}/port-ops.sh" "${@:2}"
        ;;

    #[セキュリティ]

    ## 自宅ネットワークの簡易セキュリティ検査（引数なしで対話メニュー）
    netsec)
        "${SCRIPT_DIR}/netsec.sh" "${@:2}"
        ;;

    ## リポジトリの秘密情報を手動スキャン（gitleaks／git-secrets。値は伏せて表示）
    secrets-scan)
        target="${2:-.}"
        [ ! -d "$target" ] && echo "Error: $target not found." && exit 1
        in_git=false
        git -C "$target" rev-parse --is-inside-work-tree >/dev/null 2>&1 && in_git=true
        ran=false
        found=false
        if command -v gitleaks >/dev/null 2>&1; then
            ran=true
            echo "=== gitleaks ==="
            if [ "$in_git" = true ]; then
                gitleaks git --redact --no-banner -v "$target" || found=true
            else
                gitleaks dir --redact --no-banner -v "$target" || found=true
            fi
        fi
        if [ "$in_git" = true ] && command -v git-secrets >/dev/null 2>&1; then
            ran=true
            echo -e "\n=== git-secrets ==="
            (cd "$target" && git secrets --scan) || found=true
        fi
        if [ "$ran" = false ]; then
            echo "Error: gitleaks / git-secrets が見つかりません。どちらかを導入してください。" >&2
            exit 1
        fi
        if [ "$found" = true ]; then
            echo -e "\n⚠️  秘密情報の可能性がある検出があります。"
            exit 1
        fi
        echo -e "\n✅ 検出なし。"
        ;;

    #[その他]

    ## このヘルプを表示
    help|--help|-h)
        usage
        ;;

    *)
        usage >&2
        exit 1
        ;;
esac
