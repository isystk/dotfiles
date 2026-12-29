#!/usr/bin/env python3
"""YouTube の字幕（自動生成含む）とライブチャット（リプレイ）を取得する。

yt-dlp をサブプロセスで呼び出し、json3 字幕 / VTT 字幕 / ライブチャット JSONL を
解析して読みやすいテキスト（または JSON）で標準出力に出す。--summary では ai-cli に渡して要約する。
"""

import argparse
import json
import os
import re
import shutil
import signal
import subprocess
import sys
from pathlib import Path

ID_RE = re.compile(r"(?:v=|youtu\.be/|shorts/|live/|embed/|/v/)([A-Za-z0-9_-]{11})")
BARE_ID_RE = re.compile(r"^[A-Za-z0-9_-]{11}$")
CJK_RE = re.compile(r"[぀-ヿ㐀-鿿＀-￯]")
SENT_END = "。．！？!?."
SUMMARY_TEMPLATE = "yt-summary"


def find_ytdlp():
    found = None
    for cand in (Path.home() / ".local/bin/yt-dlp", Path("/usr/local/bin/yt-dlp")):
        if cand.is_file() and os.access(cand, os.X_OK):
            found = str(cand)
            break
    if not found:
        found = shutil.which("yt-dlp")
    if not found:
        die(
            "yt-dlp が見つかりません。次でインストールしてください:\n"
            '  mise install（または uv tool install "yt-dlp[default]"）'
        )
    return found


def die(msg, code=1):
    print(f"エラー: {msg}", file=sys.stderr)
    sys.exit(code)


def normalize_id(target):
    m = ID_RE.search(target)
    if m:
        return m.group(1)
    if BARE_ID_RE.match(target.strip()):
        return target.strip()
    die(f"YouTube の URL または 11 文字の動画IDを指定してください: {target}")


def ts(seconds):
    seconds = int(seconds)
    h, rem = divmod(seconds, 3600)
    m, s = divmod(rem, 60)
    return f"{h:d}:{m:02d}:{s:02d}" if h else f"{m:d}:{s:02d}"


def parse_timecode(value):
    """VTT の 'HH:MM:SS.mmm' / 'MM:SS.mmm' を秒に変換。"""
    parts = value.split(":")
    try:
        secs = float(parts[-1])
        mins = int(parts[-2]) if len(parts) >= 2 else 0
        hours = int(parts[-3]) if len(parts) >= 3 else 0
    except ValueError:
        return 0.0
    return hours * 3600 + mins * 60 + secs


def ytdlp_base(ytdlp, cookies, cookies_from_browser):
    cmd = [ytdlp, "--no-playlist", "--js-runtimes", "node", "--no-warnings"]
    if cookies:
        cmd += ["--cookies", cookies]
    if cookies_from_browser:
        cmd += ["--cookies-from-browser", cookies_from_browser]
    return cmd


def classify_error(stderr):
    text = stderr.lower()
    if "sign in to confirm" in text or "not a bot" in text:
        return (
            "YouTube に bot と判定されました。Cookie を渡して再実行してください:\n"
            "  --cookies-from-browser 'chrome:/mnt/c/Users/<user>/AppData/Local/Google/Chrome/User Data'\n"
            "  またはブラウザ拡張で書き出した cookie.txt を --cookies で指定"
        )
    if "this live stream recording is not available" in text:
        return "ライブ配信のアーカイブがまだ処理中です。処理完了後に再実行してください"
    if "video unavailable" in text:
        return "動画が非公開・削除済み・地域制限のいずれかです"
    if "429" in text or "too many requests" in text:
        return "YouTube 側のレート制限（429）。時間を置いて再実行してください"
    return None


def run(cmd, timeout=None):
    """コマンド実行。timeout 秒で SIGINT を送り部分結果を活かす。"""
    proc = subprocess.Popen(
        cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True
    )
    try:
        out, err = proc.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        proc.send_signal(signal.SIGINT)
        try:
            out, err = proc.communicate(timeout=20)
        except subprocess.TimeoutExpired:
            proc.kill()
            out, err = proc.communicate()
    return proc.returncode, out, err


def get_metadata(ytdlp, url, cookies, cookies_from_browser):
    cmd = ytdlp_base(ytdlp, cookies, cookies_from_browser) + [
        "-J", "--skip-download", url,
    ]
    rc, out, err = run(cmd)
    if rc != 0 or not out.strip():
        hint = classify_error(err)
        die(hint or f"メタデータ取得に失敗しました:\n{err.strip()[-800:]}")
    try:
        return json.loads(out)
    except json.JSONDecodeError:
        die("yt-dlp の出力を JSON として解釈できませんでした")


def pick_language(meta, langs):
    manual = meta.get("subtitles") or {}
    auto = meta.get("automatic_captions") or {}
    for lang in langs:
        if lang in manual:
            return lang, "manual"
    for lang in langs:
        if lang in auto:
            return lang, "auto"
        for key in auto:
            if key == f"{lang}-orig" or key.startswith(f"{lang}-"):
                return key, "auto"
    if manual:
        return next(iter(manual)), "manual"
    if auto:
        return next(iter(auto)), "auto"
    return None, None


def clear_files(workdir, patterns):
    for pattern in patterns:
        for path in workdir.glob(pattern):
            try:
                path.unlink()
            except OSError:
                pass


def download_subtitles(ytdlp, url, workdir, lang, cookies, cookies_from_browser):
    clear_files(workdir, ["*.json3", "*.vtt"])
    cmd = ytdlp_base(ytdlp, cookies, cookies_from_browser) + [
        "--skip-download",
        "-P", str(workdir),
        "-o", "%(id)s.%(ext)s",
        "--write-subs", "--write-auto-subs",
        "--sub-langs", lang,
        "--sub-format", "json3/vtt/best",
        url,
    ]
    _rc, _out, err = run(cmd)
    files = sorted(workdir.glob("*.json3")) + sorted(workdir.glob("*.vtt"))
    if not files:
        hint = classify_error(err)
        if hint:
            die(hint)
        return []
    path = files[0]
    if path.suffix == ".json3":
        return parse_json3(path.read_text(encoding="utf-8", errors="replace"))
    return parse_vtt(path.read_text(encoding="utf-8", errors="replace"))


def parse_json3(text):
    try:
        data = json.loads(text)
    except json.JSONDecodeError:
        return []
    entries = []
    for event in data.get("events") or []:
        segs = event.get("segs")
        if not segs:
            continue
        chunk = "".join(s.get("utf8", "") for s in segs if isinstance(s, dict))
        chunk = chunk.replace("\n", " ").strip()
        if not chunk:
            continue
        entries.append((event.get("tStartMs", 0) / 1000.0, chunk))
    return dedupe(entries)


def parse_vtt(text):
    entries = []
    for block in re.split(r"\n\s*\n", text):
        lines = [l for l in block.splitlines() if l.strip()]
        time_idx = next((i for i, l in enumerate(lines) if "-->" in l), None)
        if time_idx is None:
            continue
        start = lines[time_idx].split("-->")[0].strip()
        body = " ".join(
            l for l in lines[time_idx + 1:]
            if not re.match(r"^(align|position|line|vertical|size):", l)
        )
        body = re.sub(r"<[^>]+>", "", body).strip()
        if body:
            entries.append((parse_timecode(start), body))
    return dedupe(entries)


def overlap_len(prev, cur):
    """prev の末尾と cur の先頭の最長一致（4文字以上のみ採用）。"""
    for k in range(min(len(prev), len(cur)), 3, -1):
        if prev.endswith(cur[:k]):
            return k
    return 0


def dedupe(entries):
    """自動字幕のローリング重複を除去する。"""
    out = []
    prev_raw = ""
    for ms, text in entries:
        raw = text.strip()
        if not raw:
            continue
        new = raw
        if prev_raw:
            if raw.startswith(prev_raw):
                new = raw[len(prev_raw):].strip()
            elif raw == prev_raw:
                new = ""
            else:
                k = overlap_len(prev_raw, raw)
                if k:
                    new = raw[k:].strip()
        if new:
            out.append((ms, new))
        prev_raw = raw
    return out


def ends_sentence(text):
    return bool(text) and text[-1] in SENT_END


def join_piece(current, piece):
    if not current:
        return piece
    if CJK_RE.search(current[-1]) or CJK_RE.search(piece[0]):
        return piece
    return " " + piece


def merge_entries(entries, max_len=120, gap=3.0):
    """細かい断片を文単位にまとめる。"""
    merged = []
    cur_ms = None
    cur_text = ""
    last_ms = 0.0
    for ms, text in entries:
        if not cur_text:
            cur_ms, cur_text, last_ms = ms, text, ms
            continue
        if ms - last_ms > gap or len(cur_text) + len(text) > max_len or ends_sentence(cur_text):
            merged.append((cur_ms, cur_text))
            cur_ms, cur_text = ms, text
        else:
            cur_text += join_piece(cur_text, text)
        last_ms = ms
    if cur_text:
        merged.append((cur_ms, cur_text))
    return merged


def download_chat(ytdlp, url, workdir, live, chat_seconds, cookies, cookies_from_browser):
    clear_files(workdir, ["*.live_chat.json*"])
    cmd = ytdlp_base(ytdlp, cookies, cookies_from_browser) + [
        "--skip-download",
        "-P", str(workdir),
        "-o", "%(id)s.%(ext)s",
        "--write-subs", "--sub-langs", "live_chat", "--sub-format", "json",
        url,
    ]
    if live:
        rc, out, err = run(cmd, timeout=chat_seconds)
    else:
        rc, out, err = run(cmd)
    files = sorted(workdir.glob("*.live_chat.json*"))
    if not files:
        hint = classify_error(err)
        if hint:
            print(f"警告: チャット取得失敗: {hint}", file=sys.stderr)
        return []
    return parse_chat(files[0])


def runs_text(node):
    if not isinstance(node, dict):
        return ""
    if "simpleText" in node:
        return node["simpleText"]
    return "".join(
        r.get("text", "") for r in node.get("runs", []) if isinstance(r, dict) and isinstance(r.get("text"), str)
    )


def extract_renderer(key, val):
    author = runs_text(val.get("authorName"))
    text = runs_text(val.get("message"))
    if key == "liveChatTextMessageRenderer":
        return {"author": author, "text": text, "kind": "text"} if text else None
    if key in ("liveChatPaidMessageRenderer", "liveChatPaidStickerRenderer"):
        amount = runs_text(val.get("purchaseAmountText"))
        return {"author": author, "text": text or "[スーパーチャット]", "kind": "superchat", "amount": amount}
    if key in ("liveChatMembershipItemRenderer", "liveChatSponsorshipsGiftPurchaseAnnouncementRenderer"):
        body = text or runs_text(val.get("headerSubtext")) or "[メンバーシップ]"
        return {"author": author, "text": body, "kind": "membership"}
    return None


def parse_chat(path):
    out = []
    with open(path, encoding="utf-8", errors="replace") as fh:
        for line in fh:
            line = line.strip()
            if not line:
                continue
            try:
                obj = json.loads(line)
            except json.JSONDecodeError:
                continue
            replay = obj.get("replayChatItemAction") or {}
            try:
                ms = int(replay.get("videoOffsetTimeMsec") or 0)
            except (TypeError, ValueError):
                ms = 0
            for action in replay.get("actions") or []:
                item = (action.get("addChatItemAction") or {}).get("item") or {}
                for key, val in item.items():
                    if not key.endswith("Renderer") or not isinstance(val, dict):
                        continue
                    rec = extract_renderer(key, val)
                    if rec:
                        rec["ms"] = ms
                        out.append(rec)
    return out


def summarize(result):
    """字幕とチャットを ai-cli に渡して要約を表示し、終了コードを返す。"""
    if not result["subtitles"]:
        die("字幕がないため要約できません。音声から文字起こしする場合:\n"
            "  run yt-dl <URL> --audio\n"
            "  run transcribe <保存した mp3>")
    if not shutil.which("ai-cli"):
        die("ai-cli が見つかりません。install.sh を実行してください")
    lines = [f"タイトル: {result['title']}", f"チャンネル: {result['uploader'] or '-'}", "", "# 字幕"]
    lines += [f"[{row['t']}] {row['text']}" for row in result["subtitles"]]
    if result["chat"]:
        lines += ["", "# チャット"]
        lines += [f"[{row['t']}] {row['author'] or '?'}: {row['text']}" for row in result["chat"]]
    print("AI で要約中...", file=sys.stderr)
    return subprocess.run(["ai-cli", "-t", SUMMARY_TEMPLATE], input="\n".join(lines), text=True).returncode


def main():
    parser = argparse.ArgumentParser(prog="run yt-text", description="YouTube の字幕とライブチャットを取得する")
    parser.add_argument("target", help="YouTube の URL または動画ID")
    parser.add_argument("--langs", default="ja,en", help="字幕言語の優先順（カンマ区切り、既定 ja,en）")
    parser.add_argument("--no-subs", action="store_true", help="字幕を取得しない")
    parser.add_argument("--no-chat", action="store_true", help="チャットを取得しない")
    parser.add_argument("--chat-seconds", type=int, default=60, help="進行中ライブのチャット捕捉秒数（既定60）")
    parser.add_argument("--chat-limit", type=int, default=0, help="表示するチャット件数の上限（0=全件）")
    parser.add_argument("--json", action="store_true", help="JSON で標準出力")
    parser.add_argument("--summary", action="store_true", help="AI で要約する（字幕とチャットを ai-cli の設定先へ送信する）")
    parser.add_argument("--out", help="作業ディレクトリ（既定 ~/.cache/yt-text/<id>）")
    parser.add_argument("--cookies", help="Netscape 形式の Cookie ファイル")
    parser.add_argument("--cookies-from-browser", help="yt-dlp の --cookies-from-browser に渡す値")
    args = parser.parse_args()
    if args.summary and (args.json or args.no_subs):
        parser.error("--summary は --json / --no-subs と同時に指定できません")

    video_id = normalize_id(args.target)
    url = f"https://www.youtube.com/watch?v={video_id}"
    ytdlp = find_ytdlp()
    workdir = Path(args.out).expanduser() if args.out else Path.home() / ".cache" / "yt-text" / video_id
    workdir.mkdir(parents=True, exist_ok=True)

    meta = get_metadata(ytdlp, url, args.cookies, args.cookies_from_browser)
    live_status = meta.get("live_status") or "unknown"
    live = live_status == "is_live"

    result = {
        "id": video_id,
        "url": url,
        "title": meta.get("title"),
        "uploader": meta.get("uploader") or meta.get("channel"),
        "duration": meta.get("duration"),
        "live_status": live_status,
        "workdir": str(workdir),
        "subtitle": None,
        "subtitles": [],
        "chat_available": "live_chat" in (meta.get("subtitles") or {}),
        "chat": [],
    }

    langs = [l.strip() for l in args.langs.split(",") if l.strip()]
    if not args.no_subs:
        lang, kind = pick_language(meta, langs)
        if not lang:
            print("警告: 字幕トラックがありません（自動字幕なし）。音声から文字起こしする場合は run yt-dl --audio と run transcribe を使ってください", file=sys.stderr)
        else:
            entries = download_subtitles(ytdlp, url, workdir, lang, args.cookies, args.cookies_from_browser)
            merged = merge_entries(entries)
            result["subtitle"] = {"lang": lang, "kind": kind}
            result["subtitles"] = [{"t": ts(ms), "text": text} for ms, text in merged]

    if not args.no_chat:
        if not result["chat_available"]:
            print("警告: この動画にチャットはありません（通常動画、またはチャット無効の配信）", file=sys.stderr)
        else:
            chat = download_chat(
                ytdlp, url, workdir, live, args.chat_seconds,
                args.cookies, args.cookies_from_browser,
            )
            if live:
                print(f"進行中ライブのため {args.chat_seconds} 秒分のみ取得しました", file=sys.stderr)
            if args.chat_limit > 0:
                chat = chat[: args.chat_limit]
            result["chat"] = [
                {"t": ts(c["ms"] / 1000.0), "author": c["author"], "text": c["text"], "kind": c["kind"], "amount": c.get("amount", "")}
                for c in chat
            ]

    if args.summary:
        sys.exit(summarize(result))

    if args.json:
        print(json.dumps(result, ensure_ascii=False, indent=2))
        return

    print(f"# {result['title']}")
    print(f"ID: {video_id}  チャンネル: {result['uploader'] or '-'}  状態: {live_status}")
    if result["duration"]:
        print(f"長さ: {ts(result['duration'])}")
    print(f"作業ディレクトリ: {workdir}")

    if result["subtitles"]:
        info = result["subtitle"]
        label = "手動" if info["kind"] == "manual" else "自動生成"
        print(f"\n## 字幕（{info['lang']} / {label}）")
        for row in result["subtitles"]:
            print(f"[{row['t']}] {row['text']}")
    elif not args.no_subs:
        print("\n## 字幕\n（なし）")

    if not args.no_chat:
        print(f"\n## チャット（{len(result['chat'])} 件）")
        if not result["chat"]:
            print("（なし）")
        for row in result["chat"]:
            amount = f" ({row['amount']})" if row["kind"] == "superchat" and row["amount"] else ""
            print(f"[{row['t']}] {row['author'] or '?'}: {row['text']}{amount}")


if __name__ == "__main__":
    main()
