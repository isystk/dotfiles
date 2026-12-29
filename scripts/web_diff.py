#!/usr/bin/env python3
"""2つの Web ページ（または画像）の見た目を比べ、変わった部分を赤く示した画像を保存する。

ページの撮影は web_shot.py に任せる。
終了コードは diff と同じで、差なし 0 / 差あり 1 / エラー 2。
"""
import argparse
import math
import subprocess
import sys
import tempfile
from datetime import datetime
from pathlib import Path

try:
    from PIL import Image, ImageChops, ImageFilter
except ImportError:
    print("❌ Pillow が未インストールです。次のコマンドで導入してください:", file=sys.stderr)
    print("   python3 -m pip install pillow", file=sys.stderr)
    sys.exit(2)

WEB_SHOT = Path(__file__).resolve().parent / "web_shot.py"
IMAGE_SUFFIXES = {".png", ".jpg", ".jpeg", ".webp"}
# 文字の輪郭などのわずかな色の違いを差とみなさないための許容値（0〜255）
COLOR_TOLERANCE = 16
# 細い線の差も見えるように、赤い部分を広げる大きさ（奇数）
HIGHLIGHT_SIZE = 7
HIGHLIGHT_COLOR = (230, 0, 0)


class DiffError(Exception):
    pass


def open_image(path):
    """画像を RGB で開く。透過部分は白とみなす。"""
    try:
        with Image.open(path) as img:
            rgba = img.convert("RGBA")
    except (OSError, Image.DecompressionBombError) as e:
        raise DiffError(f"画像を開けません: {path}: {e}") from e
    background = Image.new("RGBA", rgba.size, "white")
    return Image.alpha_composite(background, rgba).convert("RGB")


def load(source, shot_path, shot_options):
    """画像ファイルならそのまま開き、それ以外は URL とみなして撮影する。"""
    path = Path(source).expanduser()
    if path.is_file():
        return open_image(path)
    if "://" not in source and path.suffix.lower() in IMAGE_SUFFIXES:
        raise DiffError(f"画像が見つかりません: {source}（URL の場合は https:// から指定してください）")

    print(f"撮影中: {source}", file=sys.stderr)
    command = [sys.executable, str(WEB_SHOT), *shot_options, "-o", str(shot_path), "--", source]
    if subprocess.run(command, stdout=subprocess.DEVNULL).returncode != 0:
        raise DiffError(f"ページを撮影できませんでした: {source}")
    return open_image(shot_path)


def compare(before, after, ignores):
    """差のある画素を 255 にしたマスクを返す。片方にしかない部分も差とみなす。"""
    size = (max(before.width, after.width), max(before.height, after.height))
    canvases, coverages = [], []
    for img in (before, after):
        canvas = Image.new("RGB", size, "white")
        canvas.paste(img)
        canvases.append(canvas)
        coverage = Image.new("L", size, 0)
        coverage.paste(255, (0, 0, *img.size))
        coverages.append(coverage)

    red, green, blue = ImageChops.difference(*canvases).split()
    strongest = ImageChops.lighter(ImageChops.lighter(red, green), blue)
    mask = strongest.point([0] * (COLOR_TOLERANCE + 1) + [255] * (255 - COLOR_TOLERANCE))
    mask = ImageChops.lighter(mask, ImageChops.difference(*coverages))
    for x, y, width, height in ignores:
        mask.paste(0, (x, y, x + width, y + height))
    return mask


def highlight(after, mask):
    """変更後の画面を薄い灰色にし、差のある部分を赤く重ねる。"""
    canvas = Image.new("RGB", mask.size, "white")
    canvas.paste(after)
    faded = Image.blend(canvas.convert("L").convert("RGB"), Image.new("RGB", mask.size, "white"), 0.5)
    area = mask.filter(ImageFilter.MaxFilter(HIGHLIGHT_SIZE)).point(lambda v: v * 6 // 10)
    faded.paste(HIGHLIGHT_COLOR, (0, 0, *mask.size), area)
    return faded


def format_percent(percent):
    return "0.01% 未満" if 0 < percent < 0.01 else f"{percent:.2f}%"


def ignore_box(value):
    try:
        x, y, width, height = (int(v) for v in value.split(","))
    except ValueError:
        raise argparse.ArgumentTypeError("X,Y,幅,高さ の整数で指定してください（例: 0,120,300,250）")
    if x < 0 or y < 0 or width < 1 or height < 1:
        raise argparse.ArgumentTypeError("X と Y は 0 以上、幅と高さは 1 以上で指定してください")
    return x, y, width, height


def percentage(value):
    number = float(value)
    if not math.isfinite(number) or not 0 <= number <= 100:
        raise argparse.ArgumentTypeError("0〜100 で指定してください")
    return number


def resolve_output(out, sources):
    if not out:
        return Path(f"web-diff_{datetime.now():%Y%m%d-%H%M%S}.png")
    path = Path(out).expanduser()
    if path.suffix.lower() != ".png":
        raise DiffError(f"出力ファイルは .png で指定してください: {out}")
    if any(path.resolve() == Path(s).expanduser().resolve() for s in sources):
        raise DiffError(f"比較する画像と同じファイルには出力できません: {out}")
    return path


def run(args, shot_options):
    sources = (args.before, args.after)
    output = resolve_output(args.out, sources)
    with tempfile.TemporaryDirectory(prefix="web-diff-") as tmp:
        before, after = (load(s, Path(tmp) / f"{i}.png", shot_options) for i, s in enumerate(sources))

    if before.size != after.size:
        print(f"⚠️  大きさが違います: {before.width}x{before.height} → {after.width}x{after.height}", file=sys.stderr)
    mask = compare(before, after, args.ignore)
    box = mask.getbbox()
    if box is None:
        print("✅ 差はありません")
        return 0

    percent = mask.histogram()[255] / (mask.width * mask.height) * 100
    left, top, right, bottom = box
    print(f"差の割合: {format_percent(percent)}（範囲 X,Y,幅,高さ: {left},{top},{right - left},{bottom - top}）")
    try:
        output.parent.mkdir(parents=True, exist_ok=True)
        highlight(after, mask).save(output)
    except OSError as e:
        raise DiffError(f"保存できませんでした: {output}: {e}") from e
    print(f"保存: {output.resolve()}")
    if percent <= args.threshold:
        print(f"✅ 許容範囲（{args.threshold:g}%）以内です")
        return 0
    print("❌ 差があります")
    return 1


def main():
    parser = argparse.ArgumentParser(
        prog="run web-diff", description="2つの Web ページ（または画像）を比べ、変わった部分を赤く示した画像を保存する",
        epilog="終了コード: 差なし 0 / 差あり 1 / エラー 2")
    parser.add_argument("before", help="変更前の URL または画像ファイル")
    parser.add_argument("after", help="変更後の URL または画像ファイル")
    parser.add_argument("-o", "--out", help="出力ファイル（.png。省略時はカレントに web-diff_日時.png）")
    parser.add_argument("--ignore", type=ignore_box, action="append", default=[], metavar="X,Y,幅,高さ",
                        help="比較から除く範囲（画像上のピクセル。複数回指定可）")
    parser.add_argument("--threshold", type=percentage, default=0, metavar="割合",
                        help="差なしとみなす割合の上限（%%。既定 0）")
    size = parser.add_mutually_exclusive_group()
    size.add_argument("-w", "--width", type=int, help="撮影する画面幅（web-shot と同じ）")
    size.add_argument("--mobile", action="store_true", help="スマホ表示で撮影する")
    parser.add_argument("--viewport-only", action="store_true", help="最初に見える範囲だけを比べる")
    parser.add_argument("--wait", type=float, metavar="秒", help="撮影前に追加で待つ秒数")
    args = parser.parse_intermixed_args()

    shot_options = []
    if args.width is not None:
        shot_options += ["--width", str(args.width)]
    if args.mobile:
        shot_options.append("--mobile")
    if args.viewport_only:
        shot_options.append("--viewport-only")
    if args.wait is not None:
        shot_options += ["--wait", str(args.wait)]

    try:
        sys.exit(run(args, shot_options))
    except DiffError as e:
        print(f"❌ {e}", file=sys.stderr)
        sys.exit(2)


if __name__ == "__main__":
    main()
