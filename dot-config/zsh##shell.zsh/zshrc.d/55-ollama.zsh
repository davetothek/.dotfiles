# ~/.config/zsh/zshrc.d/55-ollama.zsh
# SPDX-License-Identifier: MIT
# Start Ollama inside a container, where no init system does it.
#
# ish embeds through Ollama, and a devcontainer has no systemd to keep
# `ollama serve` alive. Outside a container the user service owns it, so
# this file does nothing there. The check runs in the background: a shell
# never waits on a curl, and a server that is already up costs one probe.

if (( $+commands[ollama-ensure] )) && [[ -f /.dockerenv ]]; then
  ( ollama-ensure >/dev/null 2>&1 & )
fi

return 0
# vim: set ft=zsh ts=2 sw=2:
