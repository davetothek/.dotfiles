#!/usr/bin/env bash
# idle-apps.sh — waybar indicator for apps that you have not focused for a while.
#   watch      record the time of each window focus (run once per sway session)
#   (no args)  emit JSON status for the custom/idle-apps module
#
# The module only reports. It never closes an app. The text is empty when no
# app is idle, so waybar hides the module. The tooltip lists each idle app with
# the time since its last focus. An app that has had no focus since the watcher
# started counts as idle since the watcher started.

STATE="${XDG_RUNTIME_DIR:-/tmp}/idle-apps"
IDLE_HOURS="${IDLE_APPS_HOURS:-4}"
# Apps that are meant to stay in the background.
IGNORE='^(term\.scratchpad|com\.onepassword\.OnePassword|com\.cisco\.secureclient\.gui|Spotify)$'

app_ids() {
  swaymsg -t get_tree | jq -r '.. | objects | select(.pid? and .type != "workspace") | .app_id // .window_properties.class // empty'
}

case "$1" in
  watch)
    mkdir -p "$STATE"
    touch "$STATE/.started"
    swaymsg -m -t subscribe '["window"]' |
      jq --unbuffered -r 'select(.change == "focus") | .container | .app_id // .window_properties.class // empty' |
      while read -r app; do
        touch "$STATE/${app//\//_}"
      done
    ;;
  *)
    if [[ ! -e "$STATE/.started" ]]; then
      printf '{"text":"","tooltip":"idle-apps: the watcher is not running"}\n'
      exit 0
    fi
    now=$(date +%s)
    limit=$((IDLE_HOURS * 3600))
    lines=()
    while read -r app; do
      [[ "$app" =~ $IGNORE ]] && continue
      f="$STATE/${app//\//_}"
      [[ -e "$f" ]] || f="$STATE/.started"
      idle=$((now - $(stat -c %Y "$f")))
      ((idle < limit)) && continue
      lines+=("$(printf '%-28s %3dh %02dm' "$app" $((idle / 3600)) $((idle % 3600 / 60)))")
    done < <(app_ids | sort -u)
    if ((${#lines[@]} == 0)); then
      printf '{"text":"","tooltip":""}\n'
    else
      tooltip=$(printf 'Not focused for %sh or more:\n%s' "$IDLE_HOURS" "$(printf '%s\n' "${lines[@]}")")
      jq -cn --arg t "󰒲 ${#lines[@]}" --arg tip "$tooltip" '{text: $t, tooltip: $tip, class: "idle"}'
    fi
    ;;
esac
