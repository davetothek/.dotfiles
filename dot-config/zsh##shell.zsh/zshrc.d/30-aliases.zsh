# ~/.config/zsh/zshrc.d/30-aliases.zsh
# SPDX-License-Identifier: MIT
# Copyright David Kristiansen

# --- editor shorthands -------------------------------------------------------
# Detect VS Code integrated terminal
if [[ -n "$VSCODE_IPC_HOOK_CLI" || "$TERM_PROGRAM" == "vscode" ]]; then
  alias vim="code"
  alias :e="code"
  alias e="code"
else
  if [[ -n "$EDITOR" ]]; then
    alias vim="$EDITOR"
    alias :e="$EDITOR"
    alias e="$EDITOR"
  fi
fi
alias :q='exit'
alias :Q=':q'

# --- safer rm to trash if available -----------------------------------------
if command -v trash >/dev/null 2>&1; then
  alias rm='trash'
fi

# --- bat-enhanced coreutils (guarded) ---------------------------------------
if command -v bat >/dev/null 2>&1; then
  alias cat='bat --theme gruvbox-dark --color auto --decorations auto'

  # Keep real grep (incompatible flags/regex with batgrep); expose batgrep as bgrep.
  alias grep='grep --color=auto'
  command -v batgrep >/dev/null 2>&1 && \
    alias bgrep='batgrep --terminal-width="${COLUMNS:-80}"'

  command -v batman   >/dev/null 2>&1 && alias man='batman'
  # batpipe is a LESSOPEN preprocessor for less, not a pager. Its colors need -R,
  # so the variables stay in the alias: a less that a script starts has no -R.
  (( $+commands[batpipe] )) && \
    alias less="LESSOPEN='|${commands[batpipe]} %s' BATPIPE=color less -R"
  # Keep real watch (different flag surface); expose batwatch as bwatch.
  command -v batwatch >/dev/null 2>&1 && alias bwatch='batwatch'
else
  alias grep='grep --color=auto'
fi

# --- ls / eza ----------------------------------------------------------------
if command -v eza >/dev/null 2>&1; then
  alias ls='eza --color=auto --icons=auto'
  alias ll='eza --total-size --long --changed --sort modified --reverse --all --header --group-directories-first'
  alias tree='eza --tree'
else
  alias ls='ls --color=auto'
  alias ll='ls -lahb'
fi
alias la='ls -a'
alias l='ls'

# --- clipboard (WSL compatibility) ------------------------------------------
command -v clip.exe >/dev/null 2>&1 && alias clip='clip.exe'

# --- sudo with env -----------------------------------------------------------
# alias sudo='sudo -E'

# --- ssh wrapper: cleanup terminal after exit -------------------------------
ssh() {
  command ssh "$@"
  local rc=$?
  # Restore terminal defaults after exiting a remote session. Only on a
  # terminal: the escape codes would corrupt redirected output.
  [[ -t 1 ]] && setterm -default -clear reset 2>/dev/null
  return rc
}

# --- wget, tmux, svn with XDG paths -----------------------------------------
alias wget='wget --hsts-file="$XDG_CACHE_HOME/wget-hsts"'
alias tmux='tmux -u -f "$XDG_CONFIG_HOME/tmux/tmux.conf"'
alias svn='svn --config-dir "$XDG_CONFIG_HOME/subversion"'

# --- workmux ----------------------------------------------------------------
(( $+commands[workmux] )) && alias wm='workmux'

# `workmux add <branch>` looks only at local branches. When only origin has the
# branch, workmux creates a new empty branch from the base and ignores the
# remote one. This wrapper asks origin first. When origin has the branch and
# the local repo does not, it fetches the branch and passes origin/<branch>.
# The worktree then starts at the remote commit and tracks it.
# The wrapper does not change --pr, --count, and --foreach runs, where the
# positional argument is not a plain branch name.
if (( $+commands[workmux] )); then
  workmux() {
    if [[ $1 != add ]]; then
      command workmux "$@"
      return
    fi
    local -a args=("${@:2}")
    # Options of `workmux add` that take a separate value.
    local -a valued=(--pr --forge --base --name --target-name --parent-session
      -p --prompt -P --prompt-file -a --agent -n --count --foreach
      --branch-template --max-concurrent -l --layout --mode)
    local -i i=1 pos=0 skip=0
    local arg
    for arg in "${args[@]}"; do
      case $arg in
        --pr|--pr=*|-n|--count|--count=*|--foreach|--foreach=*) skip=1 ;;
      esac
    done
    while (( i <= $#args )); do
      case ${args[i]} in
        --) (( i < $#args )) && pos=$(( i + 1 )); break ;;
        -*) (( ${valued[(Ie)${args[i]}]} )) && (( i++ )) ;;
        *) pos=$i; break ;;
      esac
      (( i++ ))
    done
    if (( pos && ! skip )); then
      local branch=${args[pos]}
      if [[ $branch != origin/* ]] \
        && ! git show-ref --verify --quiet "refs/heads/$branch" \
        && git ls-remote --exit-code origin "refs/heads/$branch" >/dev/null 2>&1; then
        print -u2 "workmux: origin has $branch, so the worktree tracks origin/$branch"
        git fetch --quiet origin "refs/heads/${branch}:refs/remotes/origin/${branch}" || return
        args[pos]=origin/$branch
      fi
    fi
    command workmux add "${args[@]}"
  }
fi

# --- dotfiles helper ---------------------------------------------------------
alias dotfiles='/usr/bin/git -C "$DOT_DIR"'

# --- devcontainer helpers ----------------------------------------------------
# dce [workspace-folder] [session-name] [-- custom command...]
#   workspace-folder : path to project (default: $PWD)
#   session-name     : tmux session name (default: basename of workspace-folder)
#   -- command...    : run this instead of the default tmux attach-or-new,
#                      e.g. `dce -- zsh`, `dce -- herdr`, `dce -- nvim .`
#
# With a TTY the command runs through docker exec -it, so it gets the same
# terminal treatment as the tmux default (terminfo seeding, TERM, COLORTERM).
# Without a TTY (pipes, scripts) it falls back to devcontainer exec.
#
# Ensures the container is running (devcontainer up) before exec-ing into it.
dce() {
  local ws_folder session
  local -a cmd

  # ── parse arguments ──────────────────────────────────────────────────
  # Everything after a bare "--" becomes the custom command.
  local arg parsing_opts=true
  local positional=()
  for arg in "$@"; do
    if $parsing_opts && [[ "$arg" == "--" ]]; then
      parsing_opts=false
      continue
    fi
    if $parsing_opts; then
      positional+=("$arg")
    else
      cmd+=("$arg")
    fi
  done

  ws_folder="${positional[1]:-$PWD}"
  session="${positional[2]:-${ws_folder:t}}"   # :t = basename in zsh

  # ── dotfiles provisioning (only used when creating a new container) ───
  local -a dotfiles_args=(
    --dotfiles-repository "https://github.com/davetothek/.dotfiles.git"
    --dotfiles-install-command "bootstrap"
    --dotfiles-target-path '$HOME/.dotfiles'
  )

  # ── ensure container is running ───────────────────────────────────────
  # Try to reuse an already-running container (e.g. one started by VS Code)
  # before falling back to creating a new one.
  # NOTE: devcontainer up may exit non-zero even when the container starts
  # successfully (e.g. a failing postStartCommand), so we always capture
  # the output and check for a container id rather than relying on the
  # exit code alone.
  local up_output
  up_output="$(devcontainer up --expect-existing-container --workspace-folder="$ws_folder" 2>/dev/null)"
  if [[ $? -ne 0 ]] || ! printf '%s' "$up_output" | command grep -q '"containerId"'; then
    up_output="$(devcontainer up "${dotfiles_args[@]}" --workspace-folder="$ws_folder" 2>&1)"
  fi

  # ── extract container id and remote user from JSON output ────────────
  local container_id remote_user
  container_id="$(printf '%s' "$up_output" | command grep -o '"containerId":"[^"]*"' | head -1 | cut -d'"' -f4)"
  remote_user="$(printf '%s' "$up_output" | command grep -o '"remoteUser":"[^"]*"' | head -1 | cut -d'"' -f4)"

  if [[ -z "$container_id" ]]; then
    echo "dce: devcontainer up failed — no container id in output"
    printf '%s\n' "$up_output"
    return 1
  fi

  # ── exec into container ──────────────────────────────────────────────
  # No TTY (piped/scripted): use devcontainer exec, which handles env
  # probing. Still forward the colour environment so tools that colourise
  # their piped output on request behave the same as interactively.
  if [[ ! -t 0 || ! -t 1 ]]; then
    local -a remote_env=(--remote-env TERM="$TERM")
    [[ -n "$COLORTERM" ]] && remote_env+=(--remote-env COLORTERM="$COLORTERM")
    devcontainer exec "${remote_env[@]}" --workspace-folder="$ws_folder" \
      "${cmd[@]:-zsh}"
    return $?
  fi

  # Interactive: use docker exec -it for proper TTY allocation.
  #
  # Seed the host TERM's terminfo into the container when it's missing.
  # Terminals like ghostty (TERM=xterm-ghostty) ship an entry the
  # container's ncurses db usually lacks, which makes tmux abort with
  # "missing or unsuitable terminal". Fall back to xterm-256color if we
  # can't install it (e.g. no tic/infocmp in a minimal image).
  local term="$TERM"
  if ! command docker exec "$container_id" infocmp "$term" >/dev/null 2>&1; then
    if ! infocmp -x "$term" 2>/dev/null \
         | command docker exec -i "$container_id" tic -x - >/dev/null 2>&1; then
      term="xterm-256color"
    fi
  fi

  local -a docker_exec=(
    docker exec -it
    -e TERM="$term"
    -e LANG="${LANG}"
    -e LC_ALL="${LC_ALL}"
  )
  # 24-bit colour is advertised via COLORTERM, not TERM — without it nvim,
  # tmux, delta, bat & co. fall back to a 256-colour palette. This matters
  # most when the terminfo seeding above downgraded $term.
  [[ -n "$COLORTERM" ]] && docker_exec+=(-e COLORTERM="$COLORTERM")
  [[ -n "$remote_user" ]] && docker_exec+=(-u "$remote_user")

  # A custom command replaces the tmux default entirely.
  if (( ${#cmd} )); then
    "${docker_exec[@]}" "$container_id" "${cmd[@]}"
    return $?
  fi

  "${docker_exec[@]}" "$container_id" \
    tmux attach-session -t "$session" 2>/dev/null \
    || "${docker_exec[@]}" "$container_id" \
      tmux new-session -s "$session"
}

# --- lazy helpers for git/docker --------------------------------------------
git() {
  if [[ -z "$1" ]] && (( $+commands[lazygit] )); then
    command lazygit
  else
    command git "$@"
  fi
}

docker() {
  if [[ -z "$1" ]] && (( $+commands[lazydocker] )); then
    command lazydocker
  else
    command docker "$@"
  fi
}

# --- quick todo --------------------------------------------------------------
# to        : open todo in tmux float (or nvim if not in tmux)
# ta <task> : add item to inbox
to() {
  if [[ -n "$TMUX" ]]; then
    tmux display-popup -E -b rounded \
      -S "fg=colour142" -s "bg=colour235" \
      -T " 󰄬 Todo " -w 60% -h 70% \
      "$HOME/.local/bin/tmux-todo"
  else
    "$HOME/.local/bin/tmux-todo"
  fi
}

ta() {
  local todo_file="${XDG_DATA_HOME:-$HOME/.local/share}/vault/32 Tasks/todo.md"
  if [[ -z "$*" ]]; then
    echo "usage: ta <task description>"
    return 1
  fi
  sed -i "/^## Inbox$/a - [ ] $*" "$todo_file"
  echo "added: $*"
}


extract() {
 # Extract files from mime types
  local file="$1"
  [[ -f "$file" ]] || { echo "extract: '$file' is not a valid file"; return 1; }

  local mime
  mime=$(\file --brief --mime-type -- "$file")

  case "$mime" in
    application/zip) unzip "$file" ;;
    application/x-7z-compressed) 7z x "$file" ;;
    application/x-rar|application/vnd.rar) unrar x "$file" ;;
    application/x-tar) tar -xf "$file" ;;
    application/gzip) tar -xzf "$file" ;;
    application/x-bzip2) tar -xjf "$file" ;;
    application/x-xz) tar -xJf "$file" ;;
    application/zstd|application/x-zstd) tar --use-compress-program=unzstd -xf "$file" ;;
    application/x-compress) uncompress "$file" ;;
    application/vnd.debian.binary-package) ar x "$file" ;;
    *) echo "extract: unsupported file type '$mime'" ;;
  esac
}

return 0
# vim: set ft=zsh ts=2 sw=2:

