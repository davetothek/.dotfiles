#!/usr/bin/env bash
# mirror.sh — waybar screen-mirror control for sway-mirror.
#   (no args)  emit JSON status for the custom/mirror module
#   toggle     stop the mirror, or mirror eDP-1 onto every other output
#   pick       choose the source output in wofi, then mirror it
#
# sway-mirror runs detached so it outlives this script. `sway-mirror --stop`
# ends it and moves the workspaces back to their outputs.

DEFAULT_SOURCE=eDP-1

running() { pgrep -x sway-mirror >/dev/null; }

start() {
  running && sway-mirror --stop >/dev/null 2>&1
  setsid -f sway-mirror "$1" >/dev/null 2>&1
}

case "$1" in
  toggle)
    if running; then
      sway-mirror --stop >/dev/null 2>&1
    else
      start "$DEFAULT_SOURCE"
    fi
    ;;
  pick)
    src=$(swaymsg -t get_outputs -r | jq -r '.[] | select(.active) | .name' \
      | wofi --dmenu --prompt 'Mirror source')
    [ -n "$src" ] && start "$src"
    ;;
  *)
    if running; then
      src=$(pgrep -ax sway-mirror | awk '{print $3}')
      printf '{"text":"󰍺","class":"on","tooltip":"Mirroring %s (click to stop)"}\n' "$src"
    else
      printf '{"text":"󰍺","class":"off","tooltip":"Mirror off\\nClick: mirror %s\\nRight-click: pick source"}\n' "$DEFAULT_SOURCE"
    fi
    ;;
esac

# vim: set ft=sh ts=2 sw=2:
