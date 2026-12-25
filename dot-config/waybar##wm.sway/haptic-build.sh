#!/usr/bin/env bash

# SPDX-License-Identifier: MIT
# Copyright David Kristiansen

# haptic-build.sh — compile haptic.c into the module that waybar loads.
#
# The build needs a C compiler and the GTK 3 headers (libgtk-3-dev on Ubuntu).
# Reload waybar after the build: pkill -USR2 -x waybar

set -euo pipefail

src="$(dirname "$(readlink -f "$0")")/haptic.c"
out="${1:-$HOME/.local/lib/waybar/haptic.so}"

mkdir -p "$(dirname "$out")"
read -ra flags <<< "$(pkg-config --cflags --libs gtk+-3.0)"

# A running waybar maps the module. The rename gives the new build its own
# inode, so the mapped file does not change.
cc -shared -fPIC -O2 -Wall -Wextra -o "$out.new" "$src" "${flags[@]}"
mv "$out.new" "$out"
printf 'haptic-build.sh: wrote %s\n' "$out"
