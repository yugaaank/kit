#!/usr/bin/env python3
"""Rewrite the blur / liquid-glass toggles in eswm's glass.lua.

Kit Settings calls this when either switch flips. The two `local` lines at
the top of ~/.config/eswm/glass.lua are kit's; everything below them (the
presets and layer map) is the user's. After rewriting, reload eswm so the
compositor picks the change up — best effort: on Hyprland there is no
eswm to reload and the file is simply kept in step for the next eswm boot.

Usage: eswm_glass.py <blur:true|false> <liquid:true|false>
"""
import os
import re
import subprocess
import sys


def main() -> int:
    if len(sys.argv) != 3:
        print("usage: eswm_glass.py <blur:true|false> <liquid:true|false>", file=sys.stderr)
        return 2
    blur, liquid = (a == "true" for a in sys.argv[1:3])
    home = os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config")
    path = os.path.join(home, "eswm", "glass.lua")
    if not os.path.isfile(path):
        return 0  # no eswm glass file on this machine; nothing to keep in step
    text = open(path).read()
    new = re.sub(r"(?m)^local blur_enabled = (?:true|false)$", f"local blur_enabled = {'true' if blur else 'false'}", text)
    new = re.sub(r"(?m)^local liquid_glass = (?:true|false)$", f"local liquid_glass = {'true' if liquid else 'false'}", new)
    if new == text:
        return 0
    with open(path, "w") as f:
        f.write(new)
    try:
        subprocess.run(["esctl", "reload"], timeout=10, capture_output=True)
    except Exception:
        pass  # eswm not running here (Hyprland session): file is ready for next boot
    return 0


if __name__ == "__main__":
    sys.exit(main())
