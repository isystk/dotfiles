#!/usr/bin/env bash
# Google スライドから書き出した PDF を画像にする。使い方: preview.sh deck.pdf 出力フォルダ
# 4枚ずつ並べた sheet-NN.png を作る（Pillow が無ければ 1枚ずつの page-NN.png のみ）。
set -euo pipefail
pdf="$1"
out="$2"
mkdir -p "$out"
rm -f "$out"/page-*.png "$out"/sheet-*.png
pdftoppm -r 55 -png "$pdf" "$out/page"
python3 -I - "$out" <<'PY' || echo "一覧画像は作れないため page-*.png を確認してください" >&2
import glob, sys
from PIL import Image, ImageDraw

out = sys.argv[1]
pages = sorted(glob.glob(out + "/page-*.png"))
for n in range(0, len(pages), 4):
    images = [Image.open(p).convert("RGB") for p in pages[n:n + 4]]
    w, h = images[0].size
    sheet = Image.new("RGB", (w * 2 + 8, (h + 20) * 2), (255, 0, 255))
    draw = ImageDraw.Draw(sheet)
    for i, image in enumerate(images):
        x, y = (i % 2) * (w + 8), (i // 2) * (h + 20)
        draw.text((x + 4, y + 4), f"page {n + i + 1}", fill=(0, 0, 0))
        sheet.paste(image, (x, y + 20))
    sheet.save(f"{out}/sheet-{n // 4 + 1:02d}.png")
PY
ls "$out"
