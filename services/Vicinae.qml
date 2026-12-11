pragma Singleton

import Quickshell

/**
 * The app launcher is Vicinae, an outside program (its server is started by the
 * compositor session: hyprland/execs.lua, eswm config.lua, install.sh). Every entry
 * point that used to raise this shell's palette - Super tap, the bar's launcher
 * button, a screen corner, the `search` IPC, the dock's search button - goes
 * through here now, so the palette itself only remains for the workspace grid
 * (Super+Tab) and the keybinds sheet (Super+/), which Vicinae has no equal for.
 *
 * scripts/vicinae-launch.sh does the running, and the display check with it: the
 * server binds the display of the session that started it and stays bound, so
 * started under Hyprland it still opens its window there when the launcher is
 * asked for from eswm on another TTY (and the other way round). The script
 * restarts it (--replace) when it is bound to a different display than the
 * caller's, or starts it when it is not running, and exits silently on a machine
 * without vicinae. The compositor binds that do not go through this shell (eswm,
 * the Hyprland fallbacks) call the same script, so every entry point rebinds alike.
 */
Singleton {
    id: root

    readonly property string script: Quickshell.shellPath("scripts/vicinae-launch.sh")

    function run(args: var): void {
        Quickshell.execDetached(["bash", root.script].concat(args));
    }

    /** The launcher window, opened or closed: what a Super tap does. */
    function toggle(): void {
        root.run(["toggle"]);
    }

    /** The launcher window open, optionally on a query typed elsewhere. */
    function open(query): void {
        root.run(query ? ["open", "-q", query] : ["open"]);
    }

    function close(): void {
        root.run(["close"]);
    }

    /** One of Vicinae's commands by entrypoint id (`vicinae cmd ls` lists them). */
    function launch(entrypoint: string): void {
        root.run(["cmd", "launch", entrypoint]);
    }
}
