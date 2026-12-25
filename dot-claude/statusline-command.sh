#!/bin/bash
# Claude Code status line.
#
# Shows, in order: the model display name, the basename of the session's
# working directory, the context window use, and the 5-hour and 7-day plan
# usage with the time to the next reset. A usage window whose reset time is
# past shows "reset ✓", because the limit is free again.
#
# When a window resets, the script sends one alert for that reset. Inside
# tmux, it writes an OSC 777 notification to the pane tty, wrapped for tmux
# passthrough (allow-passthrough on). The sequence goes through ssh and the
# devcontainer to the local terminal, and Ghostty shows it as a desktop popup.
# Outside tmux, it uses notify-send. A stamp file per window holds the reset
# time that it alerted for, so a refresh does not repeat the alert. The script
# writes the stamp only after a successful send, so a failed alert is sent again
# at the next refresh.
#
# The script does not call git. A git status takes index.lock and collides
# with git add and git commit in the session.

input=$(cat)

command -v jq >/dev/null 2>&1 || { printf 'Claude (install jq for the status line)'; exit 0; }

j() { printf '%s' "$input" | jq -r "$1 // empty" 2>/dev/null; }

model=$(j '.model.display_name')
cwd=$(j '.workspace.current_dir // .cwd')
ctx=$(j '.context_window.used_percentage')

[ -z "$model" ] && model="Claude"
[ -z "$cwd" ] && cwd="$PWD"

out="$model | $(basename -- "$cwd")"

[ -n "$ctx" ] && out="$out | ctx $(printf '%.0f' "$ctx")%"

now=$(date +%s)
stamp_dir="${XDG_CACHE_HOME:-$HOME/.cache}/claude-statusline"

# Sends the reset alert for one window once per reset time.
alert_reset() {
  local label=$1 resets=$2 stamp="$stamp_dir/$1"
  [ "$(cat "$stamp" 2>/dev/null)" = "$resets" ] && return
  local msg="The $label usage limit has reset."
  local tty
  if [ -n "$TMUX" ] && tty=$(tmux display -p -t "${TMUX_PANE:-}" '#{pane_tty}' 2>/dev/null) && [ -w "$tty" ]; then
    printf '\ePtmux;\e\e]777;notify;Claude Code;%s\a\e\\' "$msg" >"$tty" || return
  else
    notify-send -t 10000 "Claude Code" "$msg" 2>/dev/null || return
  fi
  mkdir -p "$stamp_dir" && printf '%s' "$resets" >"$stamp"
}

# Prints " | <label> <used>% ↻<time to reset>" for one rate-limit window.
window() {
  local label=$1 key=$2 used resets left
  used=$(j ".rate_limits.$key.used_percentage")
  resets=$(j ".rate_limits.$key.resets_at")
  [ -z "$used" ] && return
  if [ -n "$resets" ]; then
    left=$((${resets%.*} - now))
    if [ "$left" -le 0 ]; then
      printf ' | %s reset ✓' "$label"
      alert_reset "$label" "${resets%.*}" >/dev/null 2>&1 </dev/null &
    elif [ "$left" -ge 86400 ]; then
      printf ' | %s %.0f%% ↻%dd%dh' "$label" "$used" $((left / 86400)) $((left % 86400 / 3600))
    else
      printf ' | %s %.0f%% ↻%dh%02dm' "$label" "$used" $((left / 3600)) $((left % 3600 / 60))
    fi
  else
    printf ' | %s %.0f%%' "$label" "$used"
  fi
}

out="$out$(window 5h five_hour)$(window 7d seven_day)"

printf '%s' "$out"
