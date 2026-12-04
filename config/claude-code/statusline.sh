#!/bin/bash

# ============================================
# Claude Code Statusline - Alex.Dots
# ============================================
# Receives JSON via stdin from Claude Code
# Renders: dir | lines | model | context bar + cache details
# ============================================

# Colors (ANSI 256)
ACCENT='\033[38;5;179m'    # dorado/ámbar
SECONDARY='\033[38;5;146m' # azul gris
MUTED='\033[38;5;242m'     # gris
SUCCESS='\033[38;5;150m'   # verde
ERROR='\033[38;5;174m'     # rosa/rojo
COBALT='\033[38;5;75m'     # azul cobalto claro (Blade Liger)
WHITE='\033[38;5;252m'     # blanco/gris claro
BOLD='\033[1m'
NC='\033[0m'

# Read JSON and parse all fields in a single jq call
input=$(cat)
eval "$(echo "$input" | jq -r '
  @sh "MODEL=\(.model.display_name // "Claude")",
  @sh "DIR=\(.workspace.current_dir // "~")",
  @sh "ADDED=\(.cost.total_lines_added // 0)",
  @sh "REMOVED=\(.cost.total_lines_removed // 0)",
  @sh "CTX_PERCENT=\(.context_window.used_percentage // 0 | floor)",
  @sh "CTX_SIZE=\(.context_window.context_window_size // 200000)",
  @sh "TOTAL_USED=\((.context_window.current_usage.input_tokens // 0) + (.context_window.current_usage.cache_creation_input_tokens // 0) + (.context_window.current_usage.cache_read_input_tokens // 0))",
  @sh "RATE_5H=\(.rate_limits.five_hour.used_percentage // 0 | floor)",
  @sh "RATE_5H_RESET=\(.rate_limits.five_hour.resets_at // 0)"
')"

# Context is measured against the auto-compact window, not the model's full
# window: since v2.1.336 Claude Code's `used_percentage` is relative to it
# (default `auto` = ~400k on 1M-context models; full window if auto-compact is off).
# The window is not in the JSON, so resolve it:
#   1. CLAUDE_CODE_AUTO_COMPACT_WINDOW env var, if set
#   2. derived from TOTAL_USED / used_percentage once the percentage is precise
#      enough (>= 10%), snapped to the nearest 50k
#   3. default: 400k on 1M-context models, else the full window
SWEET_SPOT=200000  # community rule of thumb for "healthy" context, not official
if [ -n "$CLAUDE_CODE_AUTO_COMPACT_WINDOW" ] && [ "$CLAUDE_CODE_AUTO_COMPACT_WINDOW" -gt 0 ] 2>/dev/null; then
  WINDOW=$CLAUDE_CODE_AUTO_COMPACT_WINDOW
  [ "$WINDOW" -le 1000 ] && WINDOW=$((WINDOW * 1000))  # bare 100..1000 means thousands
elif [ "$CTX_PERCENT" -ge 10 ]; then
  WINDOW=$(( (TOTAL_USED * 100 / CTX_PERCENT + 25000) / 50000 * 50000 ))
elif [ "$CTX_SIZE" -ge 1000000 ]; then
  WINDOW=400000
else
  WINDOW=$CTX_SIZE
fi
[ "$WINDOW" -gt "$CTX_SIZE" ] && WINDOW=$CTX_SIZE
[ "$WINDOW" -le 0 ] && WINDOW=200000
[ "$CTX_PERCENT" -eq 0 ] && CTX_PERCENT=$((TOTAL_USED * 100 / WINDOW))

# Clamp context percentage
[ "$CTX_PERCENT" -gt 100 ] 2>/dev/null && CTX_PERCENT=100
[ "$CTX_PERCENT" -lt 0 ] 2>/dev/null && CTX_PERCENT=0

# Format tokens to human readable (1000 -> 1k, 1000000 -> 1M)
# Pure bash arithmetic: `bc` is not shipped with Git for Windows.
fmt_tokens() {
  local n=$1 unit div dec
  if [ "$n" -ge 1000000 ]; then unit=M div=1000000
  elif [ "$n" -ge 1000 ]; then unit=k div=1000
  else printf "%d" "$n"; return
  fi
  dec=$((n % div * 10 / div))
  if [ "$dec" -eq 0 ]; then printf "%d%s" "$((n / div))" "$unit"
  else printf "%d.%d%s" "$((n / div))" "$dec" "$unit"
  fi
}

USED_FMT=$(fmt_tokens "$TOTAL_USED")
SIZE_FMT=$(fmt_tokens "$WINDOW")

# Clean model name (remove context info like "1M context")
MODEL=$(echo "$MODEL" | sed 's/ *([^)]*context)//g')

# Progress line scaled to the auto-compact window:
#   gray = free, blue = used up to SWEET_SPOT, gold = used past SWEET_SPOT
BAR_WIDTH=20
FILLED=$((TOTAL_USED * BAR_WIDTH / WINDOW))
[ "$TOTAL_USED" -gt 0 ] && [ "$FILLED" -eq 0 ] && FILLED=1
[ "$FILLED" -gt "$BAR_WIDTH" ] && FILLED=$BAR_WIDTH
MARK=-1
[ "$SWEET_SPOT" -lt "$WINDOW" ] && MARK=$((SWEET_SPOT * BAR_WIDTH / WINDOW))

BAR=""
for ((i = 0; i < BAR_WIDTH; i++)); do
  if [ "$i" -lt "$FILLED" ]; then
    if [ "$MARK" -ge 0 ] && [ "$i" -ge "$MARK" ]; then BAR+="${ACCENT}━"; else BAR+="${COBALT}━"; fi
  else
    BAR+="${MUTED}─"
  fi
done
BAR+="${NC}"

# Directory name (basename only)
DIR_NAME=$(basename "$DIR")

# Git branch (if inside a repo)
GIT_BRANCH=$(git -C "$DIR" rev-parse --abbrev-ref HEAD 2>/dev/null)

# Separator
SEP=" ${SECONDARY}|${NC} "

# Build status line
LINE="${COBALT}  ${DIR_NAME}${NC}"
LINE+="${SEP}"
if [ -n "$GIT_BRANCH" ]; then
  LINE+="${ACCENT} ${GIT_BRANCH}${NC}"
  if [ "$ADDED" -gt 0 ] || [ "$REMOVED" -gt 0 ]; then
    LINE+=" ${SUCCESS}+${ADDED}${NC} ${ERROR}-${REMOVED}${NC}"
  fi
else
  if [ "$ADDED" -gt 0 ] || [ "$REMOVED" -gt 0 ]; then
    LINE+="${SUCCESS}+${ADDED}${NC} ${ERROR}-${REMOVED}${NC}"
  fi
fi
LINE+="${SEP}"
LINE+="${WHITE}󱚤  ${MODEL}${NC}"
LINE+="${SEP}"
LINE+="${BAR} ${WHITE}${CTX_PERCENT}%${NC}"
LINE+=" ${MUTED}(${USED_FMT}/${SIZE_FMT})${NC}"
# Rate limit with reset time
RATE_STR="${WHITE}  ${RATE_5H}%${NC}"
# Reset time is noise at low usage: only show it from RESET_THRESHOLD% on
RESET_THRESHOLD=70
if [ "$RATE_5H" -ge "$RESET_THRESHOLD" ] && [ "$RATE_5H_RESET" -gt 0 ] 2>/dev/null; then
  NOW=$(date +%s)
  REMAINING=$((RATE_5H_RESET - NOW))
  if [ "$REMAINING" -gt 0 ]; then
    HOURS=$((REMAINING / 3600))
    MINS=$(((REMAINING % 3600) / 60))
    if [ "$HOURS" -gt 0 ]; then
      RATE_STR+=" ${MUTED}(reset ${HOURS}h ${MINS}m)${NC}"
    else
      RATE_STR+=" ${MUTED}(reset ${MINS}m)${NC}"
    fi
  fi
fi
LINE+="${SEP}"
LINE+="${RATE_STR}"

echo -e "${LINE}\033[K"
