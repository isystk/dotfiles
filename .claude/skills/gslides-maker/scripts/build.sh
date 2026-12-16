#!/usr/bin/env bash
# 依存が無ければ導入してから pptx を生成する。使い方: build.sh outline.json deck.pptx
set -euo pipefail
dir="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
# 導入が途中で止まった場合に備え、成功したときだけ印を残す
if [ ! -f "$dir/node_modules/.installed" ]; then
  (cd "$dir" && npm ci --no-audit --no-fund >&2)
  mkdir -p "$dir/node_modules"
  touch "$dir/node_modules/.installed"
fi
exec node "$dir/build.js" "$@"
