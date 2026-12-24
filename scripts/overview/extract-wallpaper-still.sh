#!/usr/bin/env bash
# Extract one still frame from a video wallpaper for surfaces that cannot embed
# the external video layer (the eswm overview backdrop).
# Usage: extract-wallpaper-still.sh <video-path> <output-jpg>
set -u
input=${1:-}
output=${2:-}
[[ -n $input && -e $input && -n $output ]] || exit 1
command -v ffmpeg >/dev/null 2>&1 || exit 1
mkdir -p "$(dirname "$output")" || exit 1
tmp="$output.tmp.jpg"
# Cap the still at 1920px wide: it is only a dimmed backdrop, and a full-size
# (e.g. 4K) frame decodes slowly enough to leave the overview bare on open.
scale="scale='min(1920,iw)':-2"
if ! ffmpeg -y -loglevel error -ss 1 -i "$input" -frames:v 1 -vf "$scale" -q:v 3 "$tmp" 2>/dev/null; then
    ffmpeg -y -loglevel error -i "$input" -frames:v 1 -vf "$scale" -q:v 3 "$tmp" 2>/dev/null || { rm -f "$tmp"; exit 1; }
fi
mv -f "$tmp" "$output"
