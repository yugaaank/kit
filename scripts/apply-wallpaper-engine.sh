#!/usr/bin/env bash
set -u

MODE="dark"
IMAGE=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --mode) MODE="${2:-dark}"; shift 2 ;;
    --image) IMAGE="${2:-}"; shift 2 ;;
    *) shift ;;
  esac
done

[[ -n "$IMAGE" && -e "$IMAGE" ]] || exit 1
command -v skwd-paper-v2 >/dev/null 2>&1 || {
  echo "apply-wallpaper-engine.sh: skwd-paper-v2 is not installed" >&2
  exit 1
}

skwd-paper-v2 apply '*' "$IMAGE" --layer background --replace-all >/dev/null || exit 1

case "${IMAGE##*.}" in
  jpg|jpeg|png|webp|avif|bmp|svg)
    "$(dirname "$0")/colors/switchwall.sh" --mode "$MODE" --image "$IMAGE" || true
    ;;
esac
