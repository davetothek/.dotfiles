#!/usr/bin/env bash
# idle-apps.sh — waybar indicator for apps and processes that sit unused.
#   watch      record the time of each window focus (run once per sway session)
#   (no args)  emit JSON status for the custom/idle-apps module
#
# The module only reports. It never closes an app or stops a process. The text
# is empty when nothing is idle, so waybar hides the module. The tooltip lists:
# - each app with no window focus for IDLE_HOURS. An app that has had no focus
#   since the watcher started counts as idle since the watcher started.
# - each idle background process (see idle_procs). A process shows from the
#   second check on, because the CPU use is measured between two checks.

STATE="${XDG_RUNTIME_DIR:-/tmp}/idle-apps"
IDLE_HOURS="${IDLE_APPS_HOURS:-4}"
# Apps that are meant to stay in the background.
IGNORE='^(term\.scratchpad|com\.onepassword\.OnePassword|com\.cisco\.secureclient\.gui|Spotify)$'

PROC_MIN_MB="${IDLE_APPS_PROC_MB:-300}"
# CPU time (seconds) a process may use between two checks and still be idle.
PROC_MAX_CPU_S=1
SHELLS='^(zsh|bash|sh|fish|tmux: server)$'

app_ids() {
  swaymsg -t get_tree | jq -r '.. | objects | select(.pid? and .type != "workspace") | .app_id // .window_properties.class // empty'
}

# Print the background processes that are idle: own processes older than
# IDLE_HOURS, with PROC_MIN_MB of memory or more, that used no more than
# PROC_MAX_CPU_S of CPU since the last check. A process is background when its
# ancestors reach a shell before a window, so the helpers of an app (browser
# tabs, renderers) do not count, but a program started from a terminal does.
# Processes of systemd user units are skipped: the session needs them.
idle_procs() {
  local -A ppid comm win prev
  local pid pp c etimes rss ticks now_ticks hz cg p
  hz=$(getconf CLK_TCK)
  while read -r pid pp c; do
    ppid[$pid]=$pp
    comm[$pid]=$c
  done < <(ps -e -o pid=,ppid=,comm=)
  for pid in $(swaymsg -t get_tree | jq -r '.. | objects | .pid? // empty'); do
    win[$pid]=1
  done
  [[ -e "$STATE/cpu" ]] && while read -r pid ticks; do prev[$pid]=$ticks; done <"$STATE/cpu"
  : >"$STATE/cpu.new"

  while read -r pid etimes rss; do
    ((etimes < IDLE_HOURS * 3600 || rss < PROC_MIN_MB * 1024)) && continue
    cg=$(cut -d: -f3 "/proc/$pid/cgroup" 2>/dev/null) || continue
    [[ "$cg" == *.service ]] && continue
    [[ "${comm[$pid]}" =~ $SHELLS || -n "${win[$pid]}" ]] && continue
    p=${ppid[$pid]}
    while [[ -n "$p" && "$p" != 1 && "$p" != 0 ]]; do
      [[ "${comm[$p]}" =~ $SHELLS ]] && break
      [[ -n "${win[$p]}" ]] && continue 2
      p=${ppid[$p]}
    done
    now_ticks=$(awk '{ sub(/.*\) /, ""); print $12 + $13 }' "/proc/$pid/stat" 2>/dev/null) || continue
    echo "$pid $now_ticks" >>"$STATE/cpu.new"
    [[ -n "${prev[$pid]}" ]] || continue
    (((now_ticks - prev[$pid]) > PROC_MAX_CPU_S * hz)) && continue
    printf '%-20s %5d MB %3dh  pid %d\n' "${comm[$pid]}" $((rss / 1024)) $((etimes / 3600)) "$pid"
  done < <(ps -u "$(id -un)" -o pid=,etimes=,rss=)

  mv "$STATE/cpu.new" "$STATE/cpu"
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

    procs=()
    while read -r line; do
      procs+=("$line")
    done < <(idle_procs)

    count=$((${#lines[@]} + ${#procs[@]}))
    if ((count == 0)); then
      printf '{"text":"","tooltip":""}\n'
    else
      tooltip=""
      ((${#lines[@]})) && tooltip+=$(printf 'Not focused for %sh or more:\n%s\n' "$IDLE_HOURS" "$(printf '%s\n' "${lines[@]}")")
      ((${#procs[@]})) && tooltip+=$(printf '\nBackground, idle, %s MB or more:\n%s' "$PROC_MIN_MB" "$(printf '%s\n' "${procs[@]}")")
      jq -cn --arg t "󰒲 $count" --arg tip "$tooltip" '{text: $t, tooltip: $tip, class: "idle"}'
    fi
    ;;
esac
