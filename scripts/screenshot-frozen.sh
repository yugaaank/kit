#!/usr/bin/env bash
# Frozen-frame region screenshot: capture first, show the still fullscreen,
# select over it with slurp, crop the capture. The live screen keeps running
# underneath (hover effects included) but is covered, so selection happens
# over the frame as it was when the key was pressed.
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
D="$(mktemp -d /tmp/kit-shot.XXXXXX)"
QPID=""

cleanup() {
    [ -n "$QPID" ] && kill "$QPID" 2>/dev/null
    rm -rf "$D"
}
trap cleanup EXIT

grim "$D/frozen.png" || exit 1

FROZEN_PNG="$D/frozen.png" qs -p "$SCRIPT_DIR/freeze.qml" >/dev/null 2>&1 &
QPID=$!
sleep 0.4

sel="$(slurp)" || exit 0
[ -n "$sel" ] || exit 0

mkdir -p "$HOME/Pictures/Screenshots"
out="$HOME/Pictures/Screenshots/screenshot-$(date +%Y-%m-%d_%H-%M-%S).png"
geo="${sel%% *}"
size="${sel##* }"
magick "$D/frozen.png" -crop "${size}+${geo}" +repage "$out" || exit 1
wl-copy < "$out"
