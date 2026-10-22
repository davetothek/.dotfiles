# ~/.config/zsh/zshrc.d/56-ish.zsh
# SPDX-License-Identifier: MIT
# Keep ish-serve filling the index of the project tree inside a container.
#
# The server refreshes the tree and answers no query. Every client reads
# the index itself and leaves the refreshing to the server while its
# status file is fresh. A second server for the tree exits at once, so
# every new shell may start one.

if (( $+commands[ish-ensure] )) && [[ -f /.dockerenv && -d /Project ]]; then
  ( ish-ensure /Project >/dev/null 2>&1 & )
fi

return 0
# vim: set ft=zsh ts=2 sw=2:
