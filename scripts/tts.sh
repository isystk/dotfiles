#!/usr/bin/env bash
# 音声読み上げ（VOICEVOX）の操作。`run tts <サブコマンド>` と Stop フック tts-speak.sh から使う
#   第1候補: VOICEVOX（ずんだもん）で合成し、afplay か SoX の play で再生
#   第2候補: エンジン不達なら Windows SAPI (WSL の powershell.exe 経由) / macOS の say
# 読み: reading_dict.txt / tts_dict.txt を VOICEVOX ユーザー辞書へ自動同期（voicevox-sync-dict.sh）
# 調整(環境変数): VOICEVOX_URL(未指定なら 50022 → 50021 の順で疎通した方)
#                 VOICEVOX_SPEAKER(既定3=ずんだもん ノーマル) / VOICEVOX_SPEED(既定1.5, 範囲0.5〜2.0) / TTS_RATE(SAPI用, 既定1)

set -uo pipefail

# macOS 標準の readlink は -f 非対応なので、失敗時はディレクトリ解決で代替する
SELF="$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null || true)"
if [ -z "$SELF" ]; then
    SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
fi
SCRIPT_DIR="$(dirname "$SELF")"
DICT_DIR="${SCRIPT_DIR%/scripts}/.config/voicevox"
FLAG="$HOME/.claude/tts-off"
# 状態ファイルはユーザー専用ディレクトリに置く（共有の /tmp 直下を避ける）
STATE_DIR="${XDG_RUNTIME_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/claude-tts}"
PID_FILE="$STATE_DIR/claude-tts.pid"
CONTAINER=voicevox_engine_tts
IMAGE=voicevox/voicevox_engine:cpu-ubuntu20.04-latest
MAC_APP=/Applications/VOICEVOX.app
mkdir -p "$STATE_DIR"

usage() {
    cat <<'EOF'
使い方: run tts <サブコマンド>
  status                       読み上げの ON/OFF・エンジン・再生状態を表示（既定）
  on | off | toggle            Claude Code の読み上げを切り替える（off はエンジンも停止）
  say [オプション] [テキスト]  テキスト（省略時は標準入力）を読み上げる。OFF 中でも読む
      --speaker N   話者ID（既定3=ずんだもん）
      --speed X     話速（0.5〜2.0、既定1.5）
      --max N       N文字以内の文末で切る
      --bg          裏で再生してすぐ終了する
      --out FILE    再生せず FILE(.wav / .mp3) に保存する（mp3 は ffmpeg が必要。上書き）
  stop                         再生を止める
  setup [-y]                   VOICEVOX エンジンを構築・起動して試し再生（-y は確認を省略）
EOF
}

die() {
    echo "tts: $1" >&2
    exit 1
}

# --- エンジン ---

# 応答するエンジンの URL を出力する（無ければ非0）
engine_url() {
    local url
    for url in ${VOICEVOX_URL:-http://localhost:50022 http://localhost:50021}; do
        if curl -s -m 1 "$url/version" >/dev/null 2>&1; then
            echo "$url"
            return 0
        fi
    done
    return 1
}

wait_engine() { # $1=最大秒数
    local end=$((SECONDS + $1))
    while [ "$SECONDS" -lt "$end" ]; do
        engine_url >/dev/null && return 0
        sleep 1
    done
    return 1
}

has_container() {
    command -v docker >/dev/null 2>&1 &&
        [ -n "$(docker ps -aq --filter "name=^/${CONTAINER}\$" 2>/dev/null)" ]
}

# 起動済み、または既存コンテナ / macOS アプリを起動できれば 0
start_engine() {
    engine_url >/dev/null && return 0
    if has_container; then
        docker start "$CONTAINER" >/dev/null || return 1
    elif [ -d "$MAC_APP" ]; then
        open -a VOICEVOX || return 1
    else
        return 1
    fi
    wait_engine 60
}

# --- 再生 ---

# 再生中のプロセスグループID（PIDファイルの中身）。1以下や数字以外は使わない
recorded_pid() {
    local pid
    pid="$(cat "$PID_FILE" 2>/dev/null)"
    [[ "$pid" =~ ^[0-9]+$ ]] && [ "$pid" -gt 1 ] && echo "$pid"
}

stop_playback() {
    local pid
    if pid="$(recorded_pid)"; then
        kill -- "-$pid" 2>/dev/null || kill "$pid" 2>/dev/null || true
    fi
    rm -f "$PID_FILE"
}

# 読み上げ前の整形: 空白の圧縮、英単語のカタカナ化、--max での切り詰め
prepare_text() {
    TEXT_FILE="$TEXT_FILE" DICT_DIR="$DICT_DIR" python3 -c '
import os, re
path = os.environ["TEXT_FILE"]
text = open(path, encoding="utf-8", errors="replace").read()
text = re.sub(r"[ \t\r]+", " ", text).strip()
# 英単語をカタカナ化（辞書登録済みの語と全大文字の略語は VOICEVOX 側に任せる）
try:
    import alkana, e2k
    c2k = e2k.C2K()
    known = set()
    for fn in ("reading_dict.txt", "tts_dict.txt"):
        try:
            for ln in open(os.path.join(os.environ["DICT_DIR"], fn), encoding="utf-8"):
                m = re.match(r"^\s*-\s*(.+?)\s*→", ln)
                if m:
                    known.update(w.lower() for w in re.findall(r"[A-Za-z0-9]+", m.group(1)))
        except Exception:
            pass
    def kana(m):
        w = m.group(0)
        if w.lower() in known or (w.isupper() and len(w) <= 6):
            return w
        # camelCase / PascalCase を分割して語ごとに変換
        parts = re.findall(r"[A-Z]+(?![a-z])|[A-Z]?[a-z]+", w)
        out = []
        for part in parts:
            lw = part.lower()
            if lw in known or (part.isupper() and len(part) <= 6):
                out.append(part)
            else:
                out.append(alkana.get_kana(lw) or c2k(lw))
        return "".join(out) if out else w
    text = re.sub(r"[A-Za-z]{2,}", kana, text)
except Exception:
    pass
limit = int(os.environ.get("TTS_SAY_MAX") or 0)
if limit and len(text) > limit:
    cut = text[:limit]
    idx = max(cut.rfind("。"), cut.rfind("．"), cut.rfind("."))
    text = cut[: idx + 1] if idx > 20 else cut
open(path, "w", encoding="utf-8").write(text)
' >/dev/null 2>&1
}

# 文ごとに合成し、再生しながら次の文を合成する。終了コード 2 = 1文も合成できなかった
# $2 を指定すると再生せず、全文を結合した WAV を書き出す（1文でも失敗したら非0）
play_voicevox() { # $1=エンジンURL $2=出力WAV
    local player="play -q"
    command -v afplay >/dev/null 2>&1 && player=afplay
    VOICEVOX_URL="$1" PLAYER="$player" TEXT_FILE="$TEXT_FILE" OUT_WAV="${2:-}" python3 -c '
import io, os, re, json, queue, threading, subprocess, tempfile, urllib.request, urllib.parse, sys, wave
base = os.environ["VOICEVOX_URL"]
spk = os.environ.get("VOICEVOX_SPEAKER") or "3"
speed = float(os.environ.get("VOICEVOX_SPEED") or 1.5)
text = open(os.environ["TEXT_FILE"], encoding="utf-8").read()
sents = [x for x in re.findall(r"[^。！？!?．\n]+[。！？!?．]?", text) if x.strip()]
q = queue.Queue()
def synth(t):
    qs = urllib.parse.urlencode({"text": t, "speaker": spk})
    query = json.load(urllib.request.urlopen(urllib.request.Request(f"{base}/audio_query?{qs}", method="POST"), timeout=5))
    query["speedScale"] = speed
    req = urllib.request.Request(f"{base}/synthesis?speaker={spk}", data=json.dumps(query).encode(),
                                 headers={"Content-Type": "application/json"}, method="POST")
    return urllib.request.urlopen(req, timeout=20).read()
out = os.environ["OUT_WAV"]
if out:
    with wave.open(out, "wb") as dst:
        for i, t in enumerate(sents):
            with wave.open(io.BytesIO(synth(t)), "rb") as src:
                if i == 0:
                    dst.setparams(src.getparams())
                dst.writeframes(src.readframes(src.getnframes()))
    sys.exit(0)
def producer():
    for t in sents:
        try:
            wav = synth(t)
        except Exception:
            q.put(None); return
        fd, path = tempfile.mkstemp(suffix=".wav"); os.write(fd, wav); os.close(fd)
        q.put(path)
    q.put("")
threading.Thread(target=producer, daemon=True).start()
first = True
while True:
    item = q.get()
    if item is None:
        sys.exit(2 if first else 0)
    if item == "":
        break
    first = False
    subprocess.run(os.environ["PLAYER"].split() + [item], stderr=subprocess.DEVNULL)
    os.remove(item)
' >/dev/null 2>&1
}

# エンジンが使えないときの OS 標準の読み上げ
play_fallback() {
    if command -v say >/dev/null 2>&1; then
        say -v Kyoko -f "$TEXT_FILE" >/dev/null 2>&1
    elif command -v powershell.exe >/dev/null 2>&1; then
        local win_path
        win_path="$(wslpath -w "$TEXT_FILE")"
        powershell.exe -NoProfile -Command "
Add-Type -AssemblyName System.Speech
\$s = New-Object System.Speech.Synthesis.SpeechSynthesizer
try { \$s.SelectVoice('Microsoft Haruka Desktop') } catch {}
\$s.Rate = ${TTS_RATE:-1}
\$s.Speak([System.IO.File]::ReadAllText('$win_path', [System.Text.Encoding]::UTF8))
" </dev/null >/dev/null 2>&1
    else
        return 1
    fi
}

sync_dict() { # $1=エンジンURL
    local stamp="$HOME/.claude/state/voicevox-dict.stamp"
    if [ ! -f "$stamp" ] || [ "$DICT_DIR/reading_dict.txt" -nt "$stamp" ] || [ "$DICT_DIR/tts_dict.txt" -nt "$stamp" ]; then
        mkdir -p "$(dirname "$stamp")"
        (VOICEVOX_URL="$1" bash "$SCRIPT_DIR/voicevox-sync-dict.sh" >/dev/null 2>&1 && touch "$stamp") &
    fi
}

# 切り離して実行する本体（エンジン起動の待ちがあっても呼び出し元を止めない）
worker() { # $1=テキストファイル
    TEXT_FILE="$1"
    # 終了時に後片付けする（新しいワーカーが書いた PID ファイルは消さない）
    trap '[ "$(cat "$PID_FILE" 2>/dev/null)" = "$$" ] && rm -f "$PID_FILE"; rm -f "$TEXT_FILE"' EXIT
    prepare_text
    [ -s "$TEXT_FILE" ] || exit 0

    local url rc=2
    if ! url="$(engine_url)" && has_container; then
        docker start "$CONTAINER" >/dev/null 2>&1 && wait_engine 30 && url="$(engine_url)"
    fi
    if [ -n "$url" ]; then
        sync_dict "$url"
        play_voicevox "$url"
        rc=$?
    fi
    if [ "$rc" -eq 2 ]; then
        play_fallback
        rc=$?
    fi
    exit "$rc"
}

# 再生せずファイルへ保存する。再生中の音声は止めない
save_audio() { # $1=テキストファイル $2=出力先
    local out="$2" url wav
    TEXT_FILE="$1"
    # EXIT trap は関数を抜けた後に動くので、後片付けするパスはグローバルに持つ
    # BSD の mktemp はテンプレート末尾が X でないと失敗するため、拡張子は後から付ける
    TMP_WAV="$(mktemp "$STATE_DIR/claude-tts.XXXXXX")"
    TMP_WAV="$TMP_WAV.wav"
    TMP_MP3="${TMP_WAV%.wav}.mp3"
    trap 'rm -f "$TEXT_FILE" "$TMP_WAV" "$TMP_MP3"' EXIT
    wav="$TMP_WAV"
    prepare_text
    [ -s "$TEXT_FILE" ] || die "読み上げるテキストがありません"
    if ! url="$(engine_url)" && has_container; then
        docker start "$CONTAINER" >/dev/null 2>&1 && wait_engine 30 && url="$(engine_url)"
    fi
    [ -n "$url" ] || die "エンジンに接続できません。run tts setup を実行してください"
    sync_dict "$url"
    play_voicevox "$url" "$wav" || die "音声の合成に失敗しました"
    if [[ "$out" == *.[mM][pP]3 ]]; then
        ffmpeg -nostdin -loglevel error -y -i "$wav" "$TMP_MP3" || die "mp3 への変換に失敗しました"
        wav="$TMP_MP3"
    fi
    # 合成に成功してから書き込む（失敗時は既存ファイルを残す）
    cat "$wav" >"$out" || die "保存できませんでした: $out"
    echo "保存しました: $out"
}

# --- サブコマンド ---

cmd_say() {
    local bg=0 max=0 text="" out=""
    local -a words=()
    while [ $# -gt 0 ]; do
        case "$1" in
            --speaker)
                [[ "${2:-}" =~ ^[0-9]+$ ]] || die "--speaker には整数を指定してください"
                export VOICEVOX_SPEAKER="$2"
                shift 2
                ;;
            --speed)
                [[ "${2:-}" =~ ^[0-9]+(\.[0-9]+)?$ ]] || die "--speed には数値を指定してください"
                export VOICEVOX_SPEED="$2"
                shift 2
                ;;
            --max)
                [[ "${2:-}" =~ ^[0-9]+$ ]] || die "--max には整数を指定してください"
                max="$2"
                shift 2
                ;;
            --out)
                [[ "${2:-}" =~ \.([wW][aA][vV]|[mM][pP]3)$ ]] || die "--out には .wav か .mp3 のファイルを指定してください"
                out="$2"
                shift 2
                ;;
            --bg) bg=1; shift ;;
            --) shift; words+=("$@"); break ;;
            --*) die "不明なオプションです: $1" ;;
            *) words+=("$1"); shift ;;
        esac
    done
    if [ -n "$out" ]; then
        [ "$bg" -eq 0 ] || die "--out と --bg は同時に指定できません"
        [ -d "$(dirname -- "$out")" ] || die "保存先のフォルダがありません: $(dirname -- "$out")"
        [[ "$out" != *.[mM][pP]3 ]] || command -v ffmpeg >/dev/null 2>&1 || die "mp3 の保存には ffmpeg が必要です"
    fi

    if [ ${#words[@]} -gt 0 ]; then
        text="${words[*]}"
    elif [ -t 0 ]; then
        die "読み上げるテキストを引数か標準入力で指定してください"
    else
        text="$(cat)"
    fi
    [[ "$text" =~ [^[:space:]] ]] || return 0

    local text_file pid
    text_file="$(mktemp "$STATE_DIR/claude-tts.XXXXXX")"
    printf '%s' "$text" >"$text_file"
    export TTS_SAY_MAX="$max"

    if [ -n "$out" ]; then
        save_audio "$text_file" "$out"
        return
    fi

    # 前回の再生が残っていれば停止してから、独立したプロセスグループで起動する
    stop_playback
    if command -v setsid >/dev/null 2>&1; then
        setsid nohup bash "$SELF" __worker "$text_file" </dev/null >/dev/null 2>&1 &
    else
        # macOS: setsid コマンドが無いため perl で新セッション化する
        nohup perl -MPOSIX -e 'setsid(); exec @ARGV' bash "$SELF" __worker "$text_file" </dev/null >/dev/null 2>&1 &
    fi
    pid=$!
    echo "$pid" >"$PID_FILE"
    if [ "$bg" -eq 1 ]; then
        disown 2>/dev/null || true
        return 0
    fi

    # ワーカーは端末の Ctrl+C が届かないため、ここで中継する
    trap 'kill -- "-'"$pid"'" 2>/dev/null; exit 130' INT TERM HUP
    local rc=0
    wait "$pid" 2>/dev/null || rc=$?
    trap - INT TERM HUP
    # 128超は stop による停止
    if [ "$rc" -ne 0 ] && [ "$rc" -le 128 ]; then
        die "再生に失敗しました。run tts status で確認してください"
    fi
}

cmd_status() {
    local url pid
    if [ -e "$FLAG" ]; then echo "読み上げ: OFF"; else echo "読み上げ: ON"; fi
    if url="$(engine_url)"; then
        echo "エンジン: 起動中 ($url, version $(curl -s -m 1 "$url/version" | tr -d '"'))"
    else
        echo "エンジン: 停止"
    fi
    if pid="$(recorded_pid)" && kill -0 -- "-$pid" 2>/dev/null; then
        echo "再生: 再生中"
    else
        echo "再生: なし"
    fi
    # 未導入だと英単語が未変換のまま渡り、VOICEVOX が1文字ずつ読む
    if python3 -c 'import alkana, e2k' 2>/dev/null; then
        echo "英単語のカタカナ化: 有効"
    else
        echo "英単語のカタカナ化: 無効（python3 -m pip install alkana e2k で有効化）"
    fi
}

cmd_on() {
    rm -f "$FLAG"
    start_engine || echo "tts: エンジンを起動できません。run tts setup を実行してください" >&2
    cmd_status
}

cmd_off() {
    mkdir -p "$(dirname "$FLAG")"
    touch "$FLAG"
    stop_playback
    if has_container; then
        docker stop "$CONTAINER" >/dev/null || echo "tts: コンテナを停止できませんでした" >&2
    fi
    if [ "$(uname)" = Darwin ] && pgrep -x VOICEVOX >/dev/null; then
        osascript -e 'quit app "VOICEVOX"'
    fi
    cmd_status
}

cmd_setup() {
    local ans
    if ! start_engine; then
        if has_container || [ -d "$MAC_APP" ]; then
            die "エンジンが応答しません。docker logs $CONTAINER などで確認してください"
        fi
        command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1 ||
            die "Docker が使えません。Docker を起動するか、macOS なら brew install --cask voicevox を実行してください"
        echo "VOICEVOX エンジンのコンテナを作成します（初回はイメージ取得で数分かかります）"
        if [ "${1:-}" != "-y" ]; then
            read -r -p "実行しますか？ [y/N]: " ans || ans=""
            [[ "$ans" =~ ^[Yy] ]] || die "中止しました"
        fi
        docker run -d --name "$CONTAINER" --restart unless-stopped -p 127.0.0.1:50022:50021 "$IMAGE" ||
            die "コンテナの作成に失敗しました"
        wait_engine 60 || die "エンジンが応答しません。docker logs $CONTAINER で確認してください"
    fi
    command -v afplay >/dev/null 2>&1 || command -v play >/dev/null 2>&1 ||
        die "再生コマンドがありません。Linux/WSL は SoX を入れてください (sudo apt install sox)"
    cmd_say "音声読み上げの準備ができたのだ"
    cmd_status
}

case "${1:-status}" in
    status) cmd_status ;;
    on) cmd_on ;;
    off) cmd_off ;;
    toggle) if [ -e "$FLAG" ]; then cmd_on; else cmd_off; fi ;;
    say) shift; cmd_say "$@" ;;
    stop) stop_playback ;;
    setup) shift; cmd_setup "$@" ;;
    __worker) worker "$2" ;;
    help | --help | -h) usage ;;
    *) usage >&2; exit 1 ;;
esac
