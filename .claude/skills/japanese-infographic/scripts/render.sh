#!/bin/bash
# infographic.html を PNG に書き出し、レイアウトを自動検査する（ブラウザ操作は agent-browser CLI。検査と書き出しは render.cjs）
# 使い方: render.sh <HTMLのあるフォルダ> [出力PNG名]
#   例: render.sh tmp/infographic/login-fix login-fix.png
# 検査エラーがあれば終了コード 1（PNG と qa.json は出力する）
# 環境変数:
#   JP_FONT_REGULAR / JP_FONT_BOLD         日本語フォントのパス（未指定なら自動で探す。Bold が無ければ Regular で代用）
set -euo pipefail

DIR=${1:?"HTML のあるフォルダを指定してください"}
OUT=${2:-infographic.png}
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
ASSETS_DIR=$(cd "$SCRIPT_DIR/../assets" && pwd)
FONT_DIRS=(/usr/share/fonts /usr/local/share/fonts "$HOME/.fonts" "$HOME/.local/share/fonts" "$HOME/Library/Fonts" /Library/Fonts)

[ -f "$DIR/infographic.html" ] || { echo "$DIR/infographic.html がありません" >&2; exit 1; }
DIR=$(cd "$DIR" && pwd)
command -v agent-browser >/dev/null || { echo "agent-browser が使えません" >&2; exit 1; }
command -v node >/dev/null || { echo "node が使えません" >&2; exit 1; }

# 日本語フォントの候補を優先順に出す（Noto Sans CJK の定位置 → 各フォント置き場の Noto Sans CJK/JP → fc-list の日本語フォント）
font_candidates() {
  local w=$1 d
  printf '%s\n' \
    "/usr/share/fonts/opentype/noto/NotoSansCJK-$w.ttc" \
    "/usr/share/fonts/noto-cjk/NotoSansCJK-$w.ttc" \
    "/usr/share/fonts/google-noto-cjk/NotoSansCJK-$w.ttc" \
    "/usr/share/fonts/truetype/noto/NotoSansCJK-$w.ttc"
  for d in "${FONT_DIRS[@]}"; do
    [ -d "$d" ] && { find "$d" -type f \( -iname 'NotoSansCJK*' -o -iname 'NotoSansJP*' \) 2>/dev/null | sort || true; }
  done
  if command -v fc-list >/dev/null; then
    fc-list :lang=ja file 2>/dev/null | sed 's/:[[:space:]]*$//' | sort || true
  fi
}

# $1: Regular か Bold。見つかったパスを1つ出す（無ければ何も出さない）
find_font() {
  local w=$1 f name
  while IFS= read -r f; do
    [ -f "$f" ] || continue
    name=$(basename "$f" | tr '[:upper:]' '[:lower:]')
    if [ "$w" = Bold ]; then
      case $name in *bold*) echo "$f"; return 0 ;; esac
    else
      case $name in *bold*|*black*|*thin*|*light*|*medium*|*demi*) continue ;; esac
      echo "$f"; return 0
    fi
  done < <(font_candidates "$w")
  return 0
}

REG=${JP_FONT_REGULAR:-$(find_font Regular)}
if [ -z "$REG" ] || [ ! -f "$REG" ]; then
  {
    echo "日本語フォントが見つかりません。探した場所: ${FONT_DIRS[*]} と fc-list"
    echo "Noto Sans CJK を入れる（例: sudo apt install fonts-noto-cjk）か、JP_FONT_REGULAR=<フォントのパス> を指定してください"
  } >&2
  exit 1
fi
BOLD=${JP_FONT_BOLD:-$(find_font Bold)}
{ [ -n "$BOLD" ] && [ -f "$BOLD" ]; } || BOLD=$REG

# 見つけたフォントを file:// で参照する @font-face を fonts.css に書く（OS のフォント設定に依存しない）
FACE_R="file://$REG"
FACE_B="file://$BOLD"
if [ "$FACE_B" = "$FACE_R" ]; then
  # Bold が別ファイルで無い場合は、同じフォント（可変フォントなら全ウェイト）を 100〜900 に当てる
  printf '@font-face { font-family:"NotoJP"; src:url("%s"); font-weight:100 900; }\n' "$FACE_R" > "$DIR/fonts.css"
else
  cat > "$DIR/fonts.css" <<EOF
@font-face { font-family:"NotoJP"; src:url("$FACE_R"); font-weight:400; }
@font-face { font-family:"NotoJP"; src:url("$FACE_B"); font-weight:700; }
EOF
fi
# スタイルはスキル側が正。作業フォルダの base.css は毎回上書きされる（調整は HTML 内の <style> に書く）
cp "$ASSETS_DIR/base.css" "$DIR/base.css"
echo "日本語フォント: $REG (Bold: $BOLD)"

rc=0
WORK_DIR="$DIR" ICONS_DIR="$ASSETS_DIR/icons" OUT_NAME="$OUT" node "$SCRIPT_DIR/render.cjs" || rc=$?

echo "出力: $DIR/$OUT（検査結果: $DIR/qa.json）"
exit $rc
