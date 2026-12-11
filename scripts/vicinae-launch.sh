#!/usr/bin/env bash
# Run a vicinae command (toggle, open, close, cmd launch <entrypoint>, ...)
# against a server bound to THIS session's display.
#
# The vicinae server binds the Wayland display of the session that started it and
# stays bound: started under Hyprland, it opens its window there even when asked
# from eswm on another TTY, and the other way round. So before acting: start the
# server if it is not running, or restart it (--replace, backgrounded, then wait
# for its socket) when it is bound to a different display than ours. The session
# autostarts (hyprland/execs.lua, eswm config.lua) already restart it at login;
# this covers switching TTY between two live sessions without a new login.
#
# Every launcher entry point goes through here so they all rebind the same way:
# the shell (services/Vicinae.qml), the eswm binds, and the Hyprland fallbacks
# in port/hyprland/keybinds.lua. A machine without vicinae exits silently.
command -v vicinae >/dev/null || exit 0
srv=$(pgrep -x vicinae-server | head -n 1)
bound=""
[ -n "$srv" ] && bound=$(tr '\0' '\n' < "/proc/$srv/environ" 2>/dev/null | sed -n 's/^WAYLAND_DISPLAY=//p' | head -n 1)
if [ -z "$srv" ] || { [ -n "$bound" ] && [ -n "$WAYLAND_DISPLAY" ] && [ "$bound" != "$WAYLAND_DISPLAY" ]; }; then
    vicinae server --replace >/dev/null 2>&1 &
    for i in $(seq 1 50); do vicinae ping >/dev/null 2>&1 && break; sleep 0.1; done
fi
exec vicinae "$@"
