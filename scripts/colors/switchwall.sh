#!/usr/bin/env bash
# Apply the selected preset. Wallpaper measurements never change its colours.
set -euo pipefail

IMAGE=""
LOCK=0
THEME_ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --image) IMAGE="${2:?missing image}"; shift 2 ;;
    --theme) THEME_ARGS=(--theme "${2:?missing theme}"); shift 2 ;;
    --colors_lock) LOCK=1; shift ;;
    --mode|--type) shift 2 ;; # Older launchers pass these; every preset is dark.
    --noswitch) shift ;;
    *) echo "switchwall.sh: unsupported argument: $1" >&2; exit 1 ;;
  esac
done

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/kit"
GENERATED="$STATE_DIR/user/generated"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mkdir -p "$GENERATED"
# The desktop and lock can ask at the same time. Exports belong to the same palette write.
exec 9>"$GENERATED/.palette.lock"
flock 9
OUT="$GENERATED/colors.json"
[[ "$LOCK" == 1 ]] && OUT="$GENERATED/colors-lock.json"
python3 "$SCRIPT_DIR/presets.py" "${THEME_ARGS[@]}" --output "$OUT"

if [[ "$LOCK" != 1 ]]; then
  config_file="${XDG_CONFIG_HOME:-$HOME/.config}/kit/config.json"
  if [[ -z "$IMAGE" && -f "$config_file" ]]; then
    IMAGE="$(jq -r '.background.wallpaperPath // empty' "$config_file")"
  fi
  # Glass contrast also depends on the new ground, even when the picture stays the same.
  if [[ -n "$IMAGE" && -f "$IMAGE" ]]; then
    bash "$SCRIPT_DIR/image-python.sh" "$SCRIPT_DIR/seethrough.py" "$IMAGE" "$OUT" >/dev/null 2>&1 || true
  fi
  "$SCRIPT_DIR/export_app_themes.sh" "$OUT"
fi
