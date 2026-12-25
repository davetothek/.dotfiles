# ~/.config/zsh/zshrc.d/85-stow-completions.zsh
# SPDX-License-Identifier: MIT
# Cached stow.sh completions (see 03-cached-eval.zsh). The script calls
# compdef, which ez-compinit queues until compinit runs.

if (( $+commands[stow.sh] )); then
  _cached_eval stow.sh stow.sh --completion zsh
fi

return 0
# vim: set ft=zsh ts=2 sw=2:
