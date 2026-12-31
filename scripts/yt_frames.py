#!/usr/bin/env python3
"""動画から静止画を抜き出し、時刻とファイルパスを表示する。AI に映像を確認させるために使う。

URL は yt-dlp で保存してから処理する。手元の動画ファイルもそのまま渡せる。外部の AI には何も送らない。
"""
import argparse
import hashlib
import math
import re
import shutil
import subprocess
import sys
from pathlib import Path

from yt_text import classify_error, die, find_ytdlp, parse_timecode, ts, ytdlp_base

DEFAULT_MAX_FRAMES = 30
DEFAULT_WIDTH = 512
RESOLUTION = 720
SCENE_THRESHOLD = 0.3
MIN_INTERVAL = 2.0  # 場面が切り替わらなくても、この秒数（長い動画では尺÷上限）ごとに候補を取る
PTS_RE = re.compile(r"pts_time:\s*([0-9.]+)")


def positive_int(value):
    number = int(value)
    if number < 1:
        raise argparse.ArgumentTypeError("1 以上で指定してください")
    return number


def download(url, workdir, cookies, cookies_from_browser):
    cmd = ytdlp_base(find_ytdlp(), cookies, cookies_from_browser) + [
        "-S", f"res:{RESOLUTION},vcodec:h264", "--merge-output-format", "mp4",
        "-P", str(workdir), "-o", "video_%(id)s.%(ext)s",
        "--no-simulate", "--print", "after_move:filepath",
        "--", url,
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True)
    path = Path(proc.stdout.strip().splitlines()[-1]) if proc.stdout.strip() else None
    if proc.returncode != 0 or not path or not path.is_file():
        die(classify_error(proc.stderr) or f"動画を保存できませんでした:\n{proc.stderr.strip()[-800:]}")
    return path


def duration_of(video):
    proc = subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", str(video)],
        capture_output=True, text=True,
    )
    try:
        return float(proc.stdout.strip())
    except ValueError:
        die(f"動画の長さを取得できませんでした: {video}\n{proc.stderr.strip()[-800:]}")


def extract(video, outdir, start, end, max_frames, width):
    """(元動画の秒, 画像パス) のリストを返す。"""
    for old in outdir.glob("frame_*.jpg"):
        old.unlink()
    interval = max((end - start) / max_frames, MIN_INTERVAL)
    # ほぼ同じ画像は mpdecimate が除く
    filters = (
        f"select='isnan(prev_selected_t)+gt(scene,{SCENE_THRESHOLD})+gte(t-prev_selected_t,{interval:.3f})',"
        f"scale={width}:-2,mpdecimate,showinfo"
    )
    proc = subprocess.run(
        ["ffmpeg", "-hide_banner", "-nostats", "-ss", str(start), "-t", str(end - start), "-i", str(video),
         "-an", "-vf", filters, "-vsync", "vfr", "-q:v", "3", str(outdir / "frame_%05d.jpg")],
        capture_output=True, text=True, errors="replace",
    )
    if proc.returncode != 0:
        die(f"静止画を抜き出せませんでした:\n{proc.stderr.strip()[-800:]}")
    times = [start + float(t) for t in PTS_RE.findall(proc.stderr)]
    return list(zip(times, sorted(outdir.glob("frame_*.jpg"))))


def thin(frames, limit):
    """上限を超える場合は、最初と最後を残して均等に間引き、残りの画像を消す。"""
    if len(frames) <= limit:
        return frames
    step = (len(frames) - 1) / (limit - 1) if limit > 1 else 0
    keep = {math.floor(i * step + 0.5) for i in range(limit)}
    for index, (_, path) in enumerate(frames):
        if index not in keep:
            path.unlink()
    return [frame for index, frame in enumerate(frames) if index in keep]


def main():
    parser = argparse.ArgumentParser(prog="run yt-frames", description="動画から静止画を抜き出して時刻とパスを表示する")
    parser.add_argument("target", help="動画の URL またはファイルパス")
    parser.add_argument("-n", "--max-frames", type=positive_int, default=DEFAULT_MAX_FRAMES,
                        help=f"画像の上限枚数（既定 {DEFAULT_MAX_FRAMES}）")
    parser.add_argument("-w", "--width", type=positive_int, default=DEFAULT_WIDTH,
                        help=f"画像の幅（既定 {DEFAULT_WIDTH}。文字を読むなら 1024）")
    parser.add_argument("--start", help="開始位置（秒 / MM:SS / HH:MM:SS）")
    parser.add_argument("--end", help="終了位置（同上）")
    parser.add_argument("-o", "--out", help="出力先（既定 ~/.cache/yt-frames/<対象ごと>）")
    parser.add_argument("--cookies", help="Netscape 形式の Cookie ファイル")
    parser.add_argument("--cookies-from-browser", help="yt-dlp の --cookies-from-browser に渡す値")
    args = parser.parse_args()

    if not shutil.which("ffmpeg") or not shutil.which("ffprobe"):
        die("ffmpeg が見つかりません。インストールしてください")
    is_url = "://" in args.target
    local = None if is_url else Path(args.target).expanduser().resolve()
    if local and not local.is_file():
        die(f"動画ファイルが見つかりません: {args.target}")

    key = hashlib.sha256((args.target if is_url else str(local)).encode()).hexdigest()[:12]
    outdir = Path(args.out).expanduser() if args.out else Path.home() / ".cache" / "yt-frames" / key
    outdir = outdir.resolve()
    outdir.mkdir(parents=True, exist_ok=True)
    video = download(args.target, outdir, args.cookies, args.cookies_from_browser) if is_url else local

    duration = duration_of(video)
    start = parse_timecode(args.start) if args.start else 0.0
    end = min(parse_timecode(args.end), duration) if args.end else duration
    if start >= end:
        die(f"範囲が不正です（動画の長さは {ts(duration)}）")

    frames = thin(extract(video, outdir, start, end, args.max_frames, args.width), args.max_frames)
    if not frames:
        die("静止画を抜き出せませんでした（指定範囲に映像がありません）")
    print(f"動画: {video}")
    print(f"長さ: {ts(duration)}  画像: {len(frames)} 枚")
    for seconds, path in frames:
        print(f"[{ts(seconds)}] {path}")


if __name__ == "__main__":
    main()
