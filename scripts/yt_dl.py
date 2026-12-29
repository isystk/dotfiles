#!/usr/bin/env python3
"""yt-dlp で動画・配信アーカイブを MP4（または音声だけの MP3）として保存する。

YouTube 以外でも、yt-dlp が対応するサイトなら使える。
"""
import argparse
import shlex
import shutil
import subprocess
import sys
from pathlib import Path

from yt_text import die, find_ytdlp, ytdlp_base

DEFAULT_RESOLUTION = 1080
PARALLEL_FRAGMENTS = 4
FILENAME = "%(upload_date,release_date|unknown)s_%(title).80B_%(id)s.%(ext)s"


def positive_int(value):
    number = int(value)
    if number < 1:
        raise argparse.ArgumentTypeError("1 以上で指定してください")
    return number


def build_command(args):
    cookies = str(Path(args.cookies).expanduser()) if args.cookies else None
    cmd = ytdlp_base(find_ytdlp(), cookies, args.cookies_from_browser)
    if args.list_formats:
        return [*cmd, "-F", "--", *args.urls]

    if args.audio:
        cmd += ["-f", "ba/b", "-x", "--audio-format", "mp3"]
    else:
        # res は短辺が基準なので、縦動画にもそのまま使える
        resolution = args.resolution or DEFAULT_RESOLUTION
        cmd += ["-S", f"res:{resolution},vcodec:h264,acodec:aac", "--merge-output-format", "mp4"]
    if args.live_from_start:
        cmd.append("--live-from-start")
    cmd += [
        "-N", str(PARALLEL_FRAGMENTS),
        "-P", str(Path(args.out).expanduser()),
        "-o", FILENAME,
        "--progress", "--print", "after_move:✅ 保存: %(filepath)s",
    ]
    return [*cmd, "--", *args.urls]


def main():
    parser = argparse.ArgumentParser(prog="run yt-dl", description="YouTube などの動画・配信アーカイブを保存する（yt-dlp）")
    parser.add_argument("urls", nargs="+", metavar="URL", help="動画の URL（複数指定可）")
    parser.add_argument("-o", "--out", default=".", help="保存先フォルダ（既定はカレント）")
    kind = parser.add_mutually_exclusive_group()
    kind.add_argument("-r", "--resolution", type=positive_int,
                      help=f"解像度の上限の目安（既定 {DEFAULT_RESOLUTION}。以下のものが無ければ、それより大きいものを選ぶ）")
    kind.add_argument("--audio", action="store_true", help="音声だけを MP3 で保存する")
    parser.add_argument("--live-from-start", action="store_true", help="配信中のライブを最初から保存する（対応サイトのみ）")
    parser.add_argument("--cookies", help="Netscape 形式の Cookie ファイル（認証が必要な動画用）")
    parser.add_argument("--cookies-from-browser", help="yt-dlp の --cookies-from-browser に渡す値")
    parser.add_argument("-F", "--list-formats", action="store_true", help="保存せず、選べる形式を一覧表示する")
    parser.add_argument("--dry-run", action="store_true", help="実行せず、yt-dlp のコマンドを表示する")
    args = parser.parse_args()

    cmd = build_command(args)
    if args.dry_run:
        print(shlex.join(cmd))
        return
    if not args.list_formats and not shutil.which("ffmpeg"):
        die("ffmpeg が見つかりません。インストールしてください")

    try:
        code = subprocess.run(cmd).returncode
    except KeyboardInterrupt:
        sys.exit(130)
    if code != 0:
        print("❌ 保存できなかった動画があります。`mise upgrade pipx:yt-dlp` で更新してから再実行してください。\n"
              "   形式の問題なら -F で一覧を確認し、ログインが必要な動画なら --cookies を指定します。", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
