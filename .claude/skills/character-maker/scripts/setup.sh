#!/usr/bin/env bash
# character-maker を取得し、依存を入れて検査する。再実行すると最新にする
set -euo pipefail

REPO="${CHARACTER_MAKER_DIR:-$HOME/.cache/character-maker}"
URL=https://github.com/isystk/character-maker.git

for cmd in git node npm; do
  command -v "$cmd" >/dev/null || { echo "$cmd がありません。インストールしてください" >&2; exit 1; }
done
[ "$(node -p 'process.versions.node.split(".")[0]')" -ge 22 ] || { echo "Node.js 22 以上が必要です（現在 $(node -v)）" >&2; exit 1; }

if [ -d "$REPO/.git" ]; then
  git -C "$REPO" pull --ff-only --quiet
else
  git clone --quiet "$URL" "$REPO"
fi

cd "$REPO"
npm ci --no-audit --no-fund
# 透明 PNG への変換に使う。リポジトリの package.json は変えない
npm install --no-save --no-audit --no-fund @resvg/resvg-js@2.6.2
bash character_maker.sh check

echo "準備ができました: $REPO"
