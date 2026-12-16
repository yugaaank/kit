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

# Freeze overlay by default; KIT_SCREENSHOT_FREEZE=0 skips it (plain
# grim+slurp+crop over the live desktop).
if [ "${KIT_SCREENSHOT_FREEZE:-1}" = "1" ]; then
    FROZEN_PNG="$D/frozen.png" qs -p "$SCRIPT_DIR/freeze.qml" >"$D/ready.log" 2>/dev/null &
    QPID=$!
    # wait until the freeze window is actually mapped (cold starts vary);
    # the timeout only bounds a freeze that never comes up — slurp then runs
    # over the live desktop as before
    for _ in $(seq 1 50); do
        grep -q READY "$D/ready.log" 2>/dev/null && break
        sleep 0.1
    done
fi

sel="$(slurp)" || exit 0
[ -n "$sel" ] || exit 0

mkdir -p "$HOME/Pictures/Screenshots"
out="$HOME/Pictures/Screenshots/screenshot-$(date +%Y-%m-%d_%H-%M-%S).png"
geo="${sel%% *}"
size="${sel##* }"
# slurp prints "x,y WxH"; ImageMagick geometry wants "+x+y" — a comma
# silently ends the offset there (y becomes 0: crops came from the top)
geo="+${geo/,/+}"
magick "$D/frozen.png" -crop "${size}${geo}" +repage "$out" || exit 1
wl-copy < "$out"
