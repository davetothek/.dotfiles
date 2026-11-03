# ~/.config/zsh/zshrc.d/57-sshd.zsh
# SPDX-License-Identifier: MIT
# Keep a user sshd running inside a container, so a client outside can
# log in to it directly. The script exits at once if one runs.

if (( $+commands[sshd-ensure] )) && [[ -f /.dockerenv ]]; then
  ( sshd-ensure >/dev/null 2>&1 & )
fi

return 0
# vim: set ft=zsh ts=2 sw=2:
