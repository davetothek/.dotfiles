# ~/.config/zsh/zshrc.d/86-help-fallback.zsh
# SPDX-License-Identifier: MIT
#
# Option completion from `--help` output, for commands with no completion
# function. Without this file, zsh completes only file names for them.
#
# The hook is a completer in front of the completer list, not a compdef for
# -default-. python3-argcomplete adds a post-pattern completion for "*". When
# a post-pattern completion runs, _dispatch skips -default-.
#
# _help_fallback acts only when all these conditions are true:
#   - The word at the cursor is an argument, and it starts with "-".
#   - The command is a name on PATH, not a path such as ./script.
#   - No completion function or pattern matches the command. The "*" pattern
#     of python3-argcomplete does not count.
#   - The Tab key started the completion. The completion strategy of
#     zsh-autosuggestions runs completion as you type, and must not run programs.
# In all other cases, it returns 1, and the next completer runs.
#
# _arguments keeps the parsed options for the life of the shell. Thus each
# command runs one time per shell. The command gets /dev/null as stdin and a
# 2-second limit, so a command that waits for input cannot stop the prompt.

(( $+commands[timeout] )) || return 0

_help_fallback() {
  local cmd=${words[1]} pat
  [[ $compstate[context] == command ]] && (( CURRENT > 1 )) || return 1
  [[ $PREFIX == -* && $cmd != */* ]] && (( $+commands[$cmd] )) || return 1
  # comppostfuncs holds this function name only inside the autosuggestions
  # capture widget.
  (( ${comppostfuncs[(I)_zsh_autosuggest_capture_postcompletion]} )) && return 1
  [[ -z ${_comps[$cmd]} ]] || return 1
  for pat in ${(k)_patcomps} ${(k)_postpatcomps}; do
    [[ $pat != '*' && $cmd == ${~pat} ]] && return 1
  done
  local _help_fallback_active=1
  _gnu_generic
}

# _call_program reads this style before it runs `<command> --help`. The leading
# "-" puts the value in front of the command. The style is empty, and thus has
# no effect, outside _help_fallback.
zstyle -e ':completion:*:options' command \
  '(( ${+_help_fallback_active} )) && reply=("-timeout -k 1 2 </dev/null") || reply=()'

# Put _help_fallback in front of the completer list from 10-completion.zsh.
() {
  local -a list
  zstyle -a ':completion:*' completer list
  zstyle ':completion:*' completer _help_fallback ${${list:#_help_fallback}:-_complete}
}

return 0
# vim: set ft=zsh ts=2 sw=2:
