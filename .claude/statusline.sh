#!/bin/bash
input=$(cat)

# --- ANSIカラー ---
CYAN='\033[36m' YELLOW='\033[33m' RED='\033[31m' GREEN='\033[32m' RESET='\033[0m'
SEP=" ${CYAN}│${RESET} "

# --- stdin JSON パース ---
eval "$(printf '%s' "$input" | jq -r '
  @sh "MODEL=\(.model.display_name // "Unknown")",
  @sh "EFFORT=\(.effort.level // "")",
  @sh "CTX_SIZE=\(.context_window.context_window_size // 200000)",
  @sh "CTX_USED_PCT=\(.context_window.used_percentage // 0 | floor)",
  @sh "CTX_INPUT=\(.context_window.current_usage.input_tokens // 0)",
  @sh "CTX_CACHE_CREATE=\(.context_window.current_usage.cache_creation_input_tokens // 0)",
  @sh "CTX_CACHE_READ=\(.context_window.current_usage.cache_read_input_tokens // 0)",
  @sh "CWD=\(.workspace.current_dir // ".")",
  @sh "LINES_ADD=\(.cost.total_lines_added // 0)",
  @sh "LINES_DEL=\(.cost.total_lines_removed // 0)",
  @sh "COST=\(.cost.total_cost_usd // "")",
  @sh "DURATION_MS=\(.cost.total_duration_ms // 0 | floor)",
  @sh "PR_NUMBER=\(.pr.number // "")",
  @sh "PR_STATE=\(.pr.review_state // "")",
  @sh "FIVE_PCT=\(.rate_limits.five_hour.used_percentage // "" | if . == "" then . else floor end)",
  @sh "SEVEN_PCT=\(.rate_limits.seven_day.used_percentage // "" | if . == "" then . else floor end)",
  @sh "FIVE_RESET=\(.rate_limits.five_hour.resets_at // "")",
  @sh "SEVEN_RESET=\(.rate_limits.seven_day.resets_at // "")"
' 2>/dev/null)"

# --- 1行目: ディレクトリ | ブランチ 増減 | PR ---
dir=${CWD:-.}
[[ $dir == "$HOME"* ]] && dir="~${dir#"$HOME"}"
line1="📁 ${dir}"

branch=$(git -C "${CWD:-.}" --no-optional-locks branch --show-current 2>/dev/null)
if [ -n "$branch" ]; then
  line1+="${SEP}🌿 ${branch} ${GREEN}+${LINES_ADD:-0}${RESET} ${RED}-${LINES_DEL:-0}${RESET}"
fi
if [ -n "$PR_NUMBER" ]; then
  line1+="${SEP}🔀 #${PR_NUMBER}${PR_STATE:+ ${PR_STATE}}"
fi

# --- 2行目: コンテキスト使用率 | モデル ---
total=$(( ${CTX_INPUT:-0} + ${CTX_CACHE_CREATE:-0} + ${CTX_CACHE_READ:-0} ))
if [ "$total" -gt 0 ] && [ "${CTX_SIZE:-0}" -gt 0 ]; then
  pct=$(( total * 100 / CTX_SIZE ))
else
  pct=${CTX_USED_PCT:-0}
fi
if   [ "$pct" -ge 80 ]; then color=$RED
elif [ "$pct" -ge 50 ]; then color=$YELLOW
else color=$RESET; fi

filled=$(( (pct + 2) / 5 ))
[ "$filled" -gt 20 ] && filled=20
full="████████████████████"
empty="░░░░░░░░░░░░░░░░░░░░"
line2="🧠 ${color}${full:0:filled}${empty:0:20-filled} ${pct}%${RESET}${SEP}💪 ${MODEL:-Unknown}${EFFORT:+ (${EFFORT})}"

# --- 3行目: コスト | キャッシュ有効率 ---
# USD→JPY は 1 日 1 回だけ取得してキャッシュ。失敗したら前回値を使い回し、1 度も取れてなければドル表示
# WSL は名前解決に約 5 秒かかるため、描画を止めないようバックグラウンドで取得する
rate_file="$HOME/.claude/usd_jpy_rate"
tried_file="$rate_file.tried"
today=$(date +%F)
rate=""
[ -r "$rate_file" ] && read -r rate < "$rate_file"
if [ "$(cat "$tried_file" 2>/dev/null)" != "$today" ]; then
  echo "$today" > "$tried_file"
  (
    new_rate=$(curl -sf -m 15 https://open.er-api.com/v6/latest/USD | jq -r '.rates.JPY // empty')
    [ -n "$new_rate" ] && echo "$new_rate" > "$rate_file"
  ) </dev/null >/dev/null 2>&1 &
fi

if [ -z "$COST" ]; then
  money="--"
elif [ -n "$rate" ]; then
  money="¥$(awk -v c="$COST" -v r="$rate" 'BEGIN{printf "%.0f", c*r}')"
else
  money=$(printf '$%.2f' "$COST")
fi

sec=$(( ${DURATION_MS:-0} / 1000 ))
if [ "$sec" -ge 3600 ]; then
  elapsed="$(( sec / 3600 ))時間$(( sec % 3600 / 60 ))分"
else
  elapsed="$(( sec / 60 ))分$(( sec % 60 ))秒"
fi

line3="💰 ${money}"
if [ "$total" -gt 0 ]; then
  line3+="${SEP}💾 $(( ${CTX_CACHE_READ:-0} * 100 / total ))% 有効"
fi

# --- 4行目: レート制限（5時間・週）と、リセットまでの残り時間 ---
# 使用率の表示（50% 以上は黄、80% 以上は赤、未取得は --）
limit_pct() {
  if   [ -z "$1" ]; then printf '%s' "--%"
  elif [ "$1" -ge 80 ]; then printf '%s' "${RED}$1%${RESET}"
  elif [ "$1" -ge 50 ]; then printf '%s' "${YELLOW}$1%${RESET}"
  else printf '%s' "$1%"
  fi
}
# リセット時刻（epoch 秒）から残り時間を「N日N時間N分」「N時間N分」「N分」で返す
remain() {
  [ -z "$1" ] && return
  local d=$(( $1 - $(date +%s) ))
  [ "$d" -lt 0 ] && d=0
  if   [ "$d" -ge 86400 ]; then printf '%s' "$(( d / 86400 ))日$(( d % 86400 / 3600 ))時間$(( d % 3600 / 60 ))分"
  elif [ "$d" -ge 3600 ];  then printf '%s' "$(( d / 3600 ))時間$(( d % 3600 / 60 ))分"
  else printf '%s' "$(( d / 60 ))分"
  fi
}
five_rem=$(remain "$FIVE_RESET"); seven_rem=$(remain "$SEVEN_RESET")
line3+="${SEP}🕒 ${elapsed}"
line4="⏳ 5時間 $(limit_pct "$FIVE_PCT")${five_rem:+ (${five_rem})}${SEP}📅 週 $(limit_pct "$SEVEN_PCT")${seven_rem:+ (${seven_rem})}"

printf '%b\n%b\n%b\n%b' "$line1" "$line2" "$line3" "$line4"
