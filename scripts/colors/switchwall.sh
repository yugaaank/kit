#!/usr/bin/env bash
# Standalone palette generation: wallpaper -> generated/colors.json (+ lock
# variant, glass measurement and bar luminance) in this shell's own state
# dir. It also exports the palette to the user's GTK and KDE/Qt app themes.
# Called by services/Wallpapers.qml (--mode/--image) and modules/ii/lock/Lock.qml
# (--mode/--colors_lock/--image).
set -u

MODE="dark"
IMAGE=""
LOCK=0
SCHEME=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --mode) MODE="${2:-dark}"; shift 2 ;;
    --image) IMAGE="${2:-}"; shift 2 ;;
    --colors_lock) LOCK=1; shift ;;
    --type) SCHEME="${2:-}"; shift 2 ;;
    *) shift ;;
  esac
done

CONFIG_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/kit/config.json"
if [[ -z "$SCHEME" && -f "$CONFIG_FILE" ]]; then
  SCHEME="$(jq -r '.appearance.palette.type // empty' "$CONFIG_FILE" 2>/dev/null || true)"
fi
SCHEME="${SCHEME:-scheme-vibrant}"

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/kit"
GENERATED="$STATE_DIR/user/generated"
mkdir -p "$GENERATED"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# A python with PIL + materialyoucolor: the shell's venv if there is one,
# else system python3.
PY=""
for cand in "${ILLOGICAL_IMPULSE_VIRTUAL_ENV:-}/bin/python3" \
            "$HOME/.local/state/quickshell/.venv/bin/python3" \
            "$(command -v python3)"; do
  [[ -n "$cand" && -x "$cand" ]] || continue
  if "$cand" -c 'import PIL, materialyoucolor' 2>/dev/null; then PY="$cand"; break; fi
done
if [[ -z "$PY" ]]; then
  echo "switchwall.sh: no python3 with PIL + materialyoucolor found (see README)" >&2
  exit 1
fi

# No image (a colour-only call): keep the current wallpaper from our config.
if [[ -z "$IMAGE" || ! -f "$IMAGE" ]]; then
  IMAGE="$(python3 -c 'import json,os
p=os.path.expanduser("~/.config/kit/config.json")
try: print(json.load(open(p)).get("background",{}).get("wallpaperPath",""))
except Exception: pass' 2>/dev/null)"
fi
[[ -n "$IMAGE" && -f "$IMAGE" ]] || { echo "switchwall.sh: no image" >&2; exit 1; }

OUT="$GENERATED/colors.json"
[[ "$LOCK" == 1 ]] && OUT="$GENERATED/colors-lock.json"

if [[ "$SCHEME" == "auto" ]]; then
  SCHEME="$("$PY" "$SCRIPT_DIR/scheme_for_image.py" "$IMAGE" 2>/dev/null || true)"
  SCHEME="${SCHEME:-scheme-vibrant}"
fi

# Settings > Color generation > Terminal: the 16 terminal colours are
# harmonised towards the wallpaper accent, and these props tune how far.
# They land in colors.json as term0..term15 - keys the shell ignores, since
# they are no m3 role - and export_app_themes.sh writes them into kitty.
config_prop() {
  [[ -f "$CONFIG_FILE" ]] || return 0
  jq -r ".appearance.wallpaperTheming.terminalGenerationProps.${1} // empty" "$CONFIG_FILE" 2>/dev/null
}

SCSS_TMP="$(mktemp)"
trap 'rm -f "$SCSS_TMP"' EXIT
GEN_ARGS=(--path "$IMAGE" --mode "$MODE" --scheme "$SCHEME")
if [[ "$LOCK" != 1 ]]; then
  GEN_ARGS+=(--termscheme "$SCRIPT_DIR/terminal/scheme-base.json" --blend_bg_fg)
  harmony="$(config_prop harmony)"
  harmonize_threshold="$(config_prop harmonizeThreshold)"
  term_fg_boost="$(config_prop termFgBoost)"
  [[ -n "$harmony" ]] && GEN_ARGS+=(--harmony "$harmony")
  [[ -n "$harmonize_threshold" ]] && GEN_ARGS+=(--harmonize_threshold "$harmonize_threshold")
  [[ -n "$term_fg_boost" ]] && GEN_ARGS+=(--term_fg_boost "$term_fg_boost")
  [[ "$(config_prop forceDarkMode)" == "true" ]] && GEN_ARGS+=(--term_force_dark)
fi
if ! "$PY" "$SCRIPT_DIR/generate_colors_material.py" "${GEN_ARGS[@]}" > "$SCSS_TMP" 2>/dev/null || [[ ! -s "$SCSS_TMP" ]]; then
  echo "switchwall.sh: colour generation failed for $IMAGE" >&2
  exit 1
fi

# The generator prints SCSS `$name: #HEX;` lines; colors.json is the same
# mapping as JSON (what matugen's m3colors template used to render).
"$PY" - "$SCSS_TMP" "$OUT" <<'PYEOF'
import json, re, sys
colors = {}
for line in open(sys.argv[1]):
    m = re.match(r'\$(\w+):\s*(#[0-9A-Fa-f]{6,8})\s*;', line.strip())
    # The *_paletteKeyColor vars are generator internals matugen's m3colors
    # template never emitted; Appearance declares no m3*PaletteKeyColor
    # property, and assigning one throws in MaterialThemeLoader, aborting
    # the rest of the palette loop.
    if m and 'palettekeycolor' not in m.group(1).lower():
        colors[m.group(1)] = m.group(2)
with open(sys.argv[2], "w") as f:
    json.dump(colors, f, indent=2, sort_keys=True)
PYEOF

if [[ "$LOCK" != 1 ]]; then
  "$PY" "$SCRIPT_DIR/seethrough.py" "$IMAGE" "$OUT" >/dev/null 2>&1 || true
  "$PY" "$SCRIPT_DIR/bar_luminance.py" "$IMAGE" >/dev/null 2>&1 || true
  "$SCRIPT_DIR/export_app_themes.sh" "$OUT" >/dev/null 2>&1 || true
fi
