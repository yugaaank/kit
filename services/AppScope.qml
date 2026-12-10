pragma Singleton

import Quickshell

/**
 * Starting apps (dock, launcher, palette, notifications). Tacit's version ran
 * each app through its systemd-scope runner (~/.local/bin/app-scope) with a
 * plain-exec fallback, and carried the Store's bundle reporting on an IPC
 * handler. This standalone shell ships no runner and no Store: the runner
 * test below simply misses on a machine without one and the app starts
 * unisolated, as it did before scopes. (The strip deleted this file
 * outright; every launch path then died on a missing singleton — the dock,
 * palette and notifications all called AppScope.launch into the void.)
 */
Singleton {
    id: root

    readonly property string runner: `${Quickshell.env("TACIT_BIN") || Quickshell.env("HOME") + "/.local/bin"}/app-scope`

    /** A DesktopEntry or one of its DesktopActions. A terminal app keeps the caller's own path. */
    function launch(entry) {
        if (!entry)
            return;
        const command = entry.command ?? [];
        if (command.length === 0) {
            entry.execute();
            return;
        }
        // Positional, so nothing is quoted twice: with the runner, it takes
        // the entry id and the command; without it, shift drops the runner
        // path and exec runs the command itself.
        const context = { command: ["bash", "-c", '[ -x "$0" ] && exec "$0" "$@"; shift; exec "$@"',
            root.runner, entry.id || command[0]].concat(command) };
        if ((entry.workingDirectory ?? "").length)
            context.workingDirectory = entry.workingDirectory;
        Quickshell.execDetached(context);
    }
}
