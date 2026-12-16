#!/usr/bin/env bash
set -euo pipefail

pictures="$(xdg-user-dir PICTURES 2>/dev/null || true)"
pictures="${pictures:-$HOME/Pictures}"
dir="$pictures/Screenshots"
mkdir -p "$dir"

geometry="$(slurp)" || exit 0
[ -n "$geometry" ] || exit 0

out="$dir/screenshot-$(date +%Y-%m-%d_%H-%M-%S).png"
grim -g "$geometry" "$out"
wl-copy < "$out"
