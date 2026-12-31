#!/bin/bash

DOT_VSC_DIR="$(cd "$(dirname "$0")"; pwd)"

if [[ "$OSTYPE" == "darwin"* ]]; then
    # macOS の設定
    VSCODE_USER_DIR="$HOME/Library/Application Support/Code/User"
    VSCODE_DOT_VSC_DIR="$HOME/.vscode"
    CODE_CMD=$(which code)
    if [ -z "$CODE_CMD" ]; then
        CODE_CMD="/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code"
    fi
else
    # Windows (WSL) の設定
    WIN_USER=$(powershell.exe -c "echo \$env:USERNAME" | tr -d '\r')
    VSCODE_USER_DIR="/mnt/c/Users/${WIN_USER}/AppData/Roaming/Code/User"
    VSCODE_DOT_VSC_DIR="/mnt/c/Users/${WIN_USER}/.vscode"
    CODE_CMD=$(which code)
    if [ -z "$CODE_CMD" ]; then
        CODE_CMD="/mnt/c/Users/${WIN_USER}/AppData/Local/Programs/Microsoft VS Code/bin/code"
    fi
fi

# WSL から Windows の Code.exe を起動すると、時々 interop がタイムアウトして
# 約24秒待った後に失敗する (accept4 failed 110) ため、タイムアウトと再試行を付ける。
if command -v timeout >/dev/null 2>&1; then
    TIMEOUT_CMD="timeout"
elif command -v gtimeout >/dev/null 2>&1; then
    TIMEOUT_CMD="gtimeout"
else
    TIMEOUT_CMD=""
fi

# run_code <タイムアウト秒> <code の引数...>
run_code() {
    local secs="$1" attempt
    shift
    for attempt in 1 2 3; do
        if [ -n "$TIMEOUT_CMD" ]; then
            "$TIMEOUT_CMD" "$secs" "$CODE_CMD" "$@" </dev/null && return 0
        else
            "$CODE_CMD" "$@" </dev/null && return 0
        fi
        echo "  code の実行に失敗 (試行 ${attempt}/3)" >&2
    done
    return 1
}

# 未インストールの拡張機能だけを、code の1回の呼び出しでまとめて入れる。
# (code ラッパーは1回の呼び出しで Code.exe を2回起動するため、1本ずつだと起動回数が増える)
install_extensions() {
    local list="$DOT_VSC_DIR/extensions.txt" installed="" ext
    local -a missing=() args=()
    [ -f "$list" ] || return 0

    if ! installed=$(run_code 90 --list-extensions); then
        echo "  インストール済み一覧を取得できないため、全件を対象にします" >&2
        installed=""
    fi
    installed=$(printf '%s\n' "$installed" | tr -d '\r' | tr 'A-Z' 'a-z')

    while IFS= read -r ext || [ -n "$ext" ]; do
        ext=$(printf '%s' "$ext" | tr -d '\r')
        [ -z "$ext" ] && continue
        if printf '%s\n' "$installed" | grep -qxF "$(printf '%s' "$ext" | tr 'A-Z' 'a-z')"; then
            continue
        fi
        missing+=("$ext")
    done < "$list"

    if [ "${#missing[@]}" -eq 0 ]; then
        echo "  All extensions are already installed."
        return 0
    fi

    echo "Installing ${#missing[@]} extensions: ${missing[*]}"
    for ext in "${missing[@]}"; do
        args+=(--install-extension "$ext")
    done
    run_code 600 "${args[@]}"
}

case "$1" in
    "push")
        echo "Pushing settings to VSCode..."
        mkdir -p "$VSCODE_USER_DIR"
        mkdir -p "$VSCODE_DOT_VSC_DIR"

        [ -f "$DOT_VSC_DIR/settings.json" ]    && cp "$DOT_VSC_DIR/settings.json"    "$VSCODE_USER_DIR/settings.json"
        [ -f "$DOT_VSC_DIR/keybindings.json" ] && cp "$DOT_VSC_DIR/keybindings.json" "$VSCODE_USER_DIR/keybindings.json"
        [ -f "$DOT_VSC_DIR/argv.json" ]        && cp "$DOT_VSC_DIR/argv.json"        "$VSCODE_DOT_VSC_DIR/argv.json"

        if install_extensions; then
            echo "Applied dotfiles to VSCode."
        else
            echo "Applied settings, but extension installation failed. Re-run to retry." >&2
            exit 1
        fi
        ;;

    "pull")
        echo "Pulling settings from VSCode..."
        [ -f "$VSCODE_USER_DIR/settings.json" ]    && cp "$VSCODE_USER_DIR/settings.json"    "$DOT_VSC_DIR/settings.json"
        [ -f "$VSCODE_USER_DIR/keybindings.json" ] && cp "$VSCODE_USER_DIR/keybindings.json" "$DOT_VSC_DIR/keybindings.json"
        
        if [ -f "$VSCODE_DOT_VSC_DIR/argv.json" ]; then
            cp "$VSCODE_DOT_VSC_DIR/argv.json" "$DOT_VSC_DIR/argv.json"
            echo "  Successfully pulled argv.json"
        else
            echo "  Warning: argv.json not found in $VSCODE_DOT_VSC_DIR"
        fi

        "$CODE_CMD" --list-extensions > "$DOT_VSC_DIR/extensions.txt"
        echo "  Pulled all settings and extensions list."
        ;;
    *)
        echo "Usage: ./rsync.sh [push|pull]"
        ;;
esac
