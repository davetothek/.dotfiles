#!/usr/bin/env sh
# ─────────────────────────────────────────────────────────────────────────────
#  Waybar custom/teams — right-click action menu (small floating terminal + fzf)
# ─────────────────────────────────────────────────────────────────────────────
#  Right-click pops a small centered floating ghostty (app_id=term.teams-menu →
#  caught by the sway for_window rule: floating, sticky, 320×190px, centered)
#  running fzf. Picking a row runs the action and the terminal closes.
#
#  teams-for-linux is a systemd *user* service (teams-for-linux.service) and
#  takes commands over the local mosquitto broker (teams/command). Its window
#  replaces the tray icon, so instead of a scratchpad it lives "docked" (tiled,
#  the left 76%, beside the 1Password/Cisco column) on workspace $DOCK_WS;
#  dock-layout.sh builds that layout at startup. Toggling flips Teams between
#  that dock and a floating window on whatever workspace you're looking at.
#
#  While Teams floats, a placeholder terminal (app_id=term.teams-placeholder)
#  holds its tiled slot in the dock, so the dock layout keeps its shape until
#  Teams swaps back in.
#
#  Roles in one file:
#    toggle         left-click (waybar on-click) / $mod+t → float-here ⇄ dock on W10
#    (no arg)       right-click (waybar on-click-right) → open the floating menu
#    --menu         running inside that terminal → show fzf, run the choice
#    --placeholder  running inside the dock stand-in terminal → message + sleep
# ─────────────────────────────────────────────────────────────────────────────

BROKER="${TEAMS_MQTT_BROKER:-localhost}"
PORT="${TEAMS_MQTT_PORT:-1883}"
APP_ID="${TEAMS_APP_ID:-teams-for-linux}"
MENU_ID="term.teams-menu"
PLACEHOLDER_ID="term.teams-placeholder"
DOCK_WS="${TEAMS_DOCK_WS:-10}"

teams_con_id() {
  swaymsg -t get_tree | jq -r --arg a "$APP_ID" \
    '[ .. | objects | select(.app_id? == $a) | .id ] | .[0]'
}

placeholder_exists() {
  swaymsg -t get_tree | jq -e --arg p "$PLACEHOLDER_ID" \
    'any(..; .app_id? == $p)' >/dev/null
}

mute()    { mosquitto_pub -h "$BROKER" -p "$PORT" -t teams/command \
              -m '{"action":"toggle-mute"}' -q 1; }
# dock: tile Teams onto workspace $DOCK_WS. A container moved to a workspace lands
#       on the right, so shuffle it left until it reaches the workspace's left edge,
#       then give it 76% of the width. Alone it's already leftmost and a lone tiled
#       window ignores the resize → it just fills the workspace (which is fine).
dock() {
  # A placeholder is holding Teams' old slot: tile Teams, swap it into the
  # slot (geometry comes along with the swap), close the placeholder, done.
  # If the swap fails the placeholder still dies and the classic path runs.
  if placeholder_exists; then
    tid=$(teams_con_id)
    swaymsg "[app_id=\"$APP_ID\"] floating disable" 2>/dev/null
    if swaymsg "[app_id=\"$PLACEHOLDER_ID\"] swap container with con_id $tid" 2>/dev/null; then
      swaymsg "[app_id=\"$PLACEHOLDER_ID\"] kill" 2>/dev/null
      return
    fi
    swaymsg "[app_id=\"$PLACEHOLDER_ID\"] kill" 2>/dev/null
  fi
  swaymsg "[app_id=\"$APP_ID\"] floating disable, \
           move container to workspace number $DOCK_WS" 2>/dev/null
  # A moved container lands on the right, and ws10's windows sit inside a
  # full-width column — so nudge Teams left until it's the workspace's first
  # top-level tile (each 'move left' pops it one step out/leftward). Alone it
  # becomes the sole tile and the 76% resize is a no-op → it fills the screen.
  guard=0
  while [ "$guard" -lt 12 ]; do
    first=$(swaymsg -t get_tree | jq -r --arg a "$APP_ID" '
      ( [ .. | objects | select(.type? == "workspace")
          | select([ .. | objects | select(.app_id? == $a) ] | length > 0) ] | .[0] ) as $w
      | if (($w.nodes[0]? // {}) | .app_id) == $a then "yes" else "no" end')
    [ "$first" = "yes" ] && break
    swaymsg "[app_id=\"$APP_ID\"] move left" >/dev/null 2>&1
    guard=$((guard + 1))
  done
  swaymsg "[app_id=\"$APP_ID\"] resize set width 76 ppt" 2>/dev/null
}
# floaty: pull Teams onto the current workspace as a centered floating window.
#         When Teams leaves a tiled slot, a placeholder terminal takes that
#         exact slot via swap, so the dock layout keeps its shape.
floaty() {
  swap=""
  if ! is_floating && ! placeholder_exists; then
    tid=$(teams_con_id)
    swaymsg "exec --no-startup-id ghostty --class=$PLACEHOLDER_ID \
             -e $HOME/.config/waybar/teams-menu.sh --placeholder" >/dev/null
    guard=0
    while [ "$guard" -lt 20 ] && ! placeholder_exists; do
      sleep 0.1
      guard=$((guard + 1))
    done
    # The new terminal opens on the focused workspace. The swap puts it into
    # the Teams slot and puts Teams into the slot of the terminal. If ghostty
    # does not open, Teams floats without a placeholder.
    placeholder_exists && \
      swap="[app_id=\"$PLACEHOLDER_ID\"] swap container with con_id $tid; "
  fi
  # Float Teams before the move, so that Teams never tiles on the focused
  # workspace. One swaymsg call commits the swap and the float as one
  # transaction, so sway draws no frame with Teams tiled in the swapped slot.
  swaymsg "${swap}[app_id=\"$APP_ID\"] floating enable, \
           move container to workspace current, \
           resize set 60 ppt 70 ppt, move position center, focus"
}
hide()    { dock; }   # menu "Hide window" now = send it back to the W$DOCK_WS dock
restart() { systemctl --user restart teams-for-linux.service; }
quit()    { systemctl --user stop    teams-for-linux.service; }

# True when Teams' window is currently floating (its con is a floating_con) — i.e.
# it's a "floaty", not tiled in the dock.
is_floating() {
  swaymsg -t get_tree | jq -e --arg a "$APP_ID" \
    '[ .. | objects | select(.app_id? == $a) | .type ] | any(. == "floating_con")' \
    >/dev/null
}

# Locate Teams by the workspace holding its window, then flip its state:
#   absent                → not running / no window → launch (single-instance safe).
#   floaty on this ws     → you're looking at the floaty → tile it back in the dock.
#   docked / on another ws → pull it here as a floating window (focus follows).
toggle() {
  ws=$(swaymsg -t get_tree | jq -r --arg a "$APP_ID" '
    [ .. | objects | select(.type? == "workspace")
      | select([ .. | objects | select(.app_id? == $a) ] | length > 0)
      | .name ] | .[0] // "absent"')
  focused=$(swaymsg -t get_workspaces | jq -r '.[] | select(.focused) | .name')

  if [ "$ws" = "absent" ]; then
    teams-for-linux
  elif [ "$ws" = "$focused" ] && is_floating; then
    dock
  else
    floaty
  fi
}

if [ "$1" = "toggle" ]; then
  toggle
  exit 0
fi

# ── inner role: the fzf menu, running inside the floating terminal ────────────
if [ "$1" = "--menu" ]; then
  choice=$(printf '%s\n' \
    "󰍬  Toggle mute" \
    "󰖰  Hide window" \
    "󰑓  Restart Teams" \
    "󰗼  Quit Teams" \
    | fzf --reverse --height 100% --info=hidden --border=none \
          --prompt 'Teams  ' --pointer '▶')

  case "$choice" in
    *"Toggle mute"*)   mute ;;
    *"Hide window"*)   hide ;;
    *"Restart Teams"*) restart ;;
    *"Quit Teams"*)    quit ;;
  esac
  exit 0
fi

# ── inner role: the dock stand-in, holding Teams' slot while it floats ────────
if [ "$1" = "--placeholder" ]; then
  printf '\n\n   󰊻  Teams is floating\n\n   Super+T docks it back into this slot\n'
  exec sleep infinity
fi

# ── outer role: open the centered floating terminal (positioned by the rule) ──
menu_exists() {
  swaymsg -t get_tree | jq -e --arg a "$MENU_ID" 'any(..; .app_id? == $a)' >/dev/null
}

# Already open (double right-click) → dismiss it instead of stacking a second.
if menu_exists; then
  swaymsg "[app_id=\"$MENU_ID\"] kill"
  exit 0
fi

exec swaymsg "exec --no-startup-id ghostty --class=$MENU_ID -e $HOME/.config/waybar/teams-menu.sh --menu"
