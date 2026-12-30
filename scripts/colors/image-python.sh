#!/usr/bin/env bash
# The existing image helpers need Pillow, which may live in the shell's venv.
set -eu
for candidate in "${ILLOGICAL_IMPULSE_VIRTUAL_ENV:-}/bin/python3" \
                 "$HOME/.local/state/quickshell/.venv/bin/python3" \
                 "$(command -v python3)"; do
  [[ -x "$candidate" ]] || continue
  if "$candidate" -c 'import PIL' 2>/dev/null; then
    exec "$candidate" "$@"
  fi
done
echo "Wallpaper tools require the existing Pillow dependency" >&2
exit 1
