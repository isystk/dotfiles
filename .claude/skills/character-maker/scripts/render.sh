#!/usr/bin/env bash
# キャラ画像（透明 PNG）を書き出す。
# 使い方: render.sh <設定.json> <出力フォルダ> [--height 2048] ／ render.sh --list
set -euo pipefail

SKILL_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO="${CHARACTER_MAKER_DIR:-$HOME/.cache/character-maker}"
[ -d "$REPO/node_modules/@resvg/resvg-js" ] || { echo "環境がありません。先に bash $SKILL_DIR/setup.sh を実行してください" >&2; exit 1; }

# リポジトリの部品を読み込むため、dist/（Git 管理外）に写して bundle する
mkdir -p "$REPO/dist"
cp "$SKILL_DIR/render.tsx" "$REPO/dist/skill-render.tsx"
"$REPO/node_modules/.bin/esbuild" "$REPO/dist/skill-render.tsx" --bundle --platform=node --jsx=automatic --log-level=warning \
  --external:@resvg/resvg-js --outfile="$REPO/dist/skill-render.js"
exec node "$REPO/dist/skill-render.js" "$@"
