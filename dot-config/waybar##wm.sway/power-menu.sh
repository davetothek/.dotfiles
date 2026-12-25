#!/usr/bin/env bash
# Sway power menu — a swaynag bar with confirmable actions.
# Triggered by the Waybar power button. Re-running closes the previous one.
# Waybar starts it through sway. As a child of waybar.service it would stop with
# that unit, before Logout reaches sway and while swaylock still runs.

pkill -x swaynag 2>/dev/null

exec swaynag \
  -t warning \
  -m '  Power' \
  -b '  Lock'      '~/.local/bin/lock.sh -- -f' \
  -b '  Logout'    'systemctl --user stop sway-session.target; swaymsg exit' \
  -b '  Suspend'   'systemctl suspend' \
  -b '  Reboot'    'systemctl reboot' \
  -b '  Shutdown'  'systemctl poweroff'

# vim: set ft=sh ts=2 sw=2:
