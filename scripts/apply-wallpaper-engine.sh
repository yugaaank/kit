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

apply_log="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/kit/wallpaper-apply.log"

# skwd-paper-v2 apply is fire-and-forget: the renderer may still be starting, or a
# racing apply (rapid picker clicks) may have replaced ours. Verify via status:
#   exit 0 = our path is ready, exit 2 = a different path is ready (a newer apply
#   superseded us; do not fight it), exit 1 = nothing ready yet (retry the apply).
wallpaper_state() {
  python3 - "$IMAGE" <<'PYEOF' 2>/dev/null
import json, subprocess, sys
try:
    out = subprocess.run(["skwd-paper-v2", "status"], capture_output=True, text=True, timeout=10).stdout
    assignments = json.loads(out)["result"]["assignments"]
except Exception:
    sys.exit(1)
want = sys.argv[1]
ready = [a for a in assignments if a.get("ready")]
if any(a.get("source", {}).get("path") == want for a in ready):
    sys.exit(0)
sys.exit(2 if ready else 1)
PYEOF
}

applied=0
for attempt in 1 2 3; do
  skwd-paper-v2 apply '*' "$IMAGE" --layer background --replace-all >/dev/null 2>&1 || true
  for _ in 1 2 3 4 5 6; do
    sleep 0.5
    wallpaper_state
    case $? in
      0) applied=1; break 2 ;;
      2) applied=1; break 2 ;;  # superseded by a newer apply; leave it in place
    esac
  done
done
if [[ $applied -ne 1 ]]; then
  mkdir -p "$(dirname "$apply_log")" 2>/dev/null || true
  printf '%s apply failed for %s after retries\n' "$(date '+%F %T')" "$IMAGE" >> "$apply_log" 2>/dev/null || true
  exit 1
fi

case "${IMAGE##*.}" in
  jpg|jpeg|png|webp|avif|bmp|svg)
    colors_dir="$(dirname "$0")/colors"
    colors_file="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/kit/user/generated/colors.json"
    bash "$colors_dir/image-python.sh" "$colors_dir/seethrough.py" "$IMAGE" "$colors_file" >/dev/null 2>&1 || true
    bash "$colors_dir/image-python.sh" "$colors_dir/bar_luminance.py" "$IMAGE" >/dev/null 2>&1 || true
    ;;
  mp4|webm|mkv|mov)
    # Keep a still frame for surfaces that cannot embed the video layer (eswm overview).
    # The name mangling ('/' -> '_') must match EsOverviewWidget.qml's stillPath.
    # Must match Directories.cache in QML (StandardPaths CacheLocation + "/kit",
    # i.e. ~/.cache/quickshell/kit for this shell), not ~/.cache/kit.
    still_dir="${XDG_CACHE_HOME:-$HOME/.cache}/quickshell/kit/overview-wallpaper"
    still_name="$(printf '%s' "$IMAGE" | tr '/' '_').jpg"
    "$(dirname "$0")/overview/extract-wallpaper-still.sh" "$IMAGE" "$still_dir/$still_name" || true
    ;;
esac
