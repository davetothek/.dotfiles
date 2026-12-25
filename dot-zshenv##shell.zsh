# SPDX-License-Identifier: MIT

: "${XDG_CONFIG_HOME:=$HOME/.config}"

# ----- Runtime dir -----
# XDG_RUNTIME_DIR comes from the login session (pam_systemd), never from this
# repo -- but a devcontainer inherits the *host* value (/run/user/$UID) while
# /run/user inside the container stays root-owned and empty. The path is both
# unwritable and unfixable: no process running as us can create it. Anything
# that opens a socket there fails, and Neovim is the loud one -- serverstart()
# refuses with "Please make sure 'XDG_RUNTIME_DIR' is writeable", which takes
# fzf-lua's whole setup down with it. `su`/`ssh` sessions with no seat land in
# the same hole, so this is not gated on /.dockerenv.
# $UID is a zsh *and* bash builtin (no fork), and the -w test short-circuits the
# mkdir on every shell after the first, so the common path stays fork-free.
_zshenv_uid="${UID:-$(id -u)}"
: "${XDG_RUNTIME_DIR:=/run/user/$_zshenv_uid}"
if [ ! -w "$XDG_RUNTIME_DIR" ]; then
  XDG_RUNTIME_DIR="${TMPDIR:-/tmp}/xdg-runtime-$_zshenv_uid"
  # 0700 is required by the XDG spec: the runtime dir must not be group- or
  # world-accessible, since it holds sockets and other live session state.
  [ -d "$XDG_RUNTIME_DIR" ] || mkdir -p -m 700 -- "$XDG_RUNTIME_DIR" 2>/dev/null
  # The path is predictable, so another user can create it first. Accept only
  # a real directory that this user owns, and set its mode. An empty value
  # fails the -w test below.
  if [ -L "$XDG_RUNTIME_DIR" ] || [ ! -O "$XDG_RUNTIME_DIR" ] ||
    ! chmod 700 -- "$XDG_RUNTIME_DIR" 2>/dev/null; then
    XDG_RUNTIME_DIR=
  fi
fi
if [ -w "$XDG_RUNTIME_DIR" ]; then
  export XDG_RUNTIME_DIR
else
  # Unset beats pointing at a broken path: most tools then pick their own
  # TMPDIR fallback (Neovim uses /tmp/nvim.$USER) instead of hard-failing.
  unset XDG_RUNTIME_DIR
fi
unset _zshenv_uid

# Source environment variables from environment.d (if any)
if [ -d "$XDG_CONFIG_HOME/environment.d" ]; then
  for env_file in "$XDG_CONFIG_HOME"/environment.d/*.conf; do
    [ -r "$env_file" ] || continue
    # The wayland conf steers the GUI toolkits to a compositor. A session
    # without one — an SSH login or a container — has no WAYLAND_DISPLAY,
    # and the values then make every Qt program abort at start. Load the
    # conf only when a compositor is present.
    # The session conf names a sway session, which a container and an SSH
    # login do not have. It does not depend on WAYLAND_DISPLAY, because sway
    # can start from a login shell that needs these values.
    case "$env_file" in
      *-wayland.conf) [ -n "${WAYLAND_DISPLAY-}" ] || continue ;;
      *-session.conf)
        [ ! -f /.dockerenv ] && [ -z "${SSH_CONNECTION-}" ] || continue
        ;;
    esac
    _zshenv_old=$PATH
    set -o allexport
    . "$env_file"
    set +o allexport
    # Keep only the new directories that a conf puts in front of PATH. A child
    # shell then has the order of its parent, and an active venv stays first.
    case "$PATH" in
      ?*":$_zshenv_old")
        _zshenv_rest=${PATH%"$_zshenv_old"}
        _zshenv_add=
        while [ -n "$_zshenv_rest" ]; do
          _zshenv_dir=${_zshenv_rest%%:*}
          _zshenv_rest=${_zshenv_rest#*:}
          case ":$_zshenv_old:" in
            *":$_zshenv_dir:"*) ;;
            *) _zshenv_add=$_zshenv_add$_zshenv_dir: ;;
          esac
        done
        PATH=$_zshenv_add$_zshenv_old
        unset _zshenv_rest _zshenv_add _zshenv_dir
        ;;
    esac
  done
  unset _zshenv_old
fi

# MISE_GLOBAL_CONFIG_FILE replaces the whole mise global config set, conf.d
# included, so every conf.d tool disappears outside $HOME. Nothing in this
# setup may set it; drop a value inherited from a long-lived parent.
unset MISE_GLOBAL_CONFIG_FILE

export ZDOTDIR="$XDG_CONFIG_HOME/zsh"

# Completion dump belongs in the cache dir. Defined here (not only in the
# interactive rc) so any zsh that runs compinit — including a non-interactive
# `zsh -c` from tooling — never falls back to ~/.zcompdump. $HOST is a zsh
# builtin (no fork), and %%.* trims any domain to match `hostname -s`.
export ZSH_CACHE_DIR="${ZSH_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/zsh}"
# Two-step expansion (not zsh's nested ${${...}}) so bash can source this file
# too.
_zshenv_host="${HOST:-${HOSTNAME:-host}}"
export ZSH_COMPDUMP="${ZSH_COMPDUMP:-$ZSH_CACHE_DIR/.zcompdump-${_zshenv_host%%.*}}"
unset _zshenv_host

# NOTE: do not set TERM here. The terminal emulator (and tmux) set the correct
# TERM; forcing xterm-256color clobbers truecolor/italics-capable values such as
# xterm-kitty / alacritty / tmux-256color, and .zshenv runs for non-interactive
# shells too.

# ----- Devcontainer goodies -----
: "${DEVCONTAINER_ENV_FILE:=$XDG_CONFIG_HOME/devcontainer_environment/environment_variables}"

if [ -f /.dockerenv ]; then
  # $TTY is a zsh builtin parameter — no `tty` fork. Default guards bash
  # sourcing under `set -u`, where TTY doesn't exist.
  if [ -n "${TTY:-}" ]; then
    export GPG_TTY="$TTY"
  fi
  # The container writes its own environment to /etc/environment at start.
  # A docker exec shell gets that environment from docker. A login through the
  # user sshd does not, because the sshd runs without PAM and pam_env never
  # reads the file, and a tmux pane gets the environment of the tmux server,
  # whatever its client. Import each variable that the shell does not have, and
  # put the PATH entries that it does not have in front. The last PATH line
  # applies, as in pam_env. A shell that has the full environment stays the
  # same. Nested shells inherit the result and skip the import.
  if [ -z "${_ZSHENV_ETC_ENV:-}" ] && [ -r /etc/environment ]; then
    _zshenv_path=
    while IFS= read -r _zshenv_line || [ -n "$_zshenv_line" ]; do
      _zshenv_key=${_zshenv_line%%=*}
      case $_zshenv_key in
        '' | [0-9]* | *[!A-Za-z0-9_]*) continue ;;
      esac
      _zshenv_val=${_zshenv_line#*=}
      _zshenv_val=${_zshenv_val#\"}
      _zshenv_val=${_zshenv_val%\"}
      if [ "$_zshenv_key" = PATH ]; then
        _zshenv_path=$_zshenv_val
      elif eval "[ -z \"\${$_zshenv_key+x}\" ]"; then
        export "$_zshenv_key=$_zshenv_val"
      fi
    done </etc/environment
    _zshenv_add=
    _zshenv_rest=$_zshenv_path:
    while [ -n "$_zshenv_rest" ]; do
      _zshenv_dir=${_zshenv_rest%%:*}
      _zshenv_rest=${_zshenv_rest#*:}
      case ":$PATH:" in
        *":$_zshenv_dir:"*) ;;
        *) [ -n "$_zshenv_dir" ] && _zshenv_add=$_zshenv_add$_zshenv_dir: ;;
      esac
    done
    export PATH="$_zshenv_add$PATH"
    export _ZSHENV_ETC_ENV=1
    unset _zshenv_path _zshenv_line _zshenv_key _zshenv_val _zshenv_add _zshenv_rest _zshenv_dir
  fi
  if [ -r "$DEVCONTAINER_ENV_FILE" ]; then
    set -a
    . "$DEVCONTAINER_ENV_FILE"
    set +a
  fi
  # The dynamic environment file overrides the static file above. The image's
  # /etc/zsh/zshenv defines _dynamic_env_apply and runs it before this file, so
  # apply it again here. A shell with no prompt, such as the VS Code environment
  # probe (zsh -lic), never runs the precmd hook that applies it later. The
  # ZSH_VERSION guard skips the zsh-only test when bash sources this file.
  if [ -n "${ZSH_VERSION:-}" ] && (( $+functions[_dynamic_env_apply] )); then
    _dynamic_env_apply
  fi
fi

# Rustup/cargo environment (guarded: not every box has a rust toolchain)
[ -r "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"

# ----- Local secrets -----
# Personal API tokens (Jira and similar) live outside this file so that the
# shell configuration stays shareable. `set -a` exports every assignment, so
# the file holds plain NAME=value lines and needs no `export` keyword.
if [ -d "$HOME/.secrets" ]; then
  # zsh stops with an error when a pattern matches no file, and bash keeps the
  # pattern as text. With nomatch off, both do the same, and -r skips the text.
  [ -n "${ZSH_VERSION-}" ] && setopt no_nomatch
  set -a
  for _zshenv_secret in "$HOME"/.secrets/*.env; do
    [ -r "$_zshenv_secret" ] && . "$_zshenv_secret"
  done
  set +a
  [ -n "${ZSH_VERSION-}" ] && setopt nomatch
  unset _zshenv_secret
fi

# vim: set ft=sh ts=2 sw=2:
