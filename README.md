# tacit-shell

A standalone Quickshell shell for a plain Hyprland desktop: the Tacit shell
(notch, bar, panels, lockscreen, trimmed Settings) with the OS integration
stripped out. No Tacit session, packages, `bin/` helpers or setup flow — it
runs from this folder against any Hyprland session.

## Run

```sh
./run.sh -d                                   # start (daemonised)
qs kill -p ~/Projects/tacit-shell/shell.qml   # stop
qs log -p ~/Projects/tacit-shell/shell.qml    # logs
```

Stop uses the `shell.qml` path because that is the config path `run.sh`
registers; if the folder moves, update the commands (or run
`qs kill -p "$PWD"` from inside the folder).

Requirements: Hyprland, Quickshell (`qs`), and — only for wallpaper colour
generation — a `python3` with `Pillow` and `materialyoucolor`. `run.sh`
puts this folder on `QML_IMPORT_PATH` and exports `TACIT_SHELL`; the QML
imports `qs.*` modules, registered by the root `qs` symlink plus the
per-directory `qmldir` files. Regenerate those after adding or removing
QML files:

```sh
python3 scripts/gen_qmldirs.py
```

## Own files, never Tacit's

- Config: `~/.config/tacit-shell/config.json`
- Generated palette and measurements:
  `~/.local/state/quickshell/tacit-shell/user/generated/`
  (`colors.json`, `colors-lock.json`, `seethrough.json`, `bar_luminance.json`)

Wallpaper colours come from the bundled minimal
`scripts/colors/switchwall.sh` — it writes only those JSON files. Nothing
rewrites GTK/KDE/Hyprland/terminal themes, and Game Mode / Anti-Flashbang
apply `hyprctl keyword`s at runtime instead of editing config files.

## What's in it

Notch/island, the new bar, desktop background and icons, overview launcher,
notification centre, control panel (SidebarRight), system drawers (network,
Bluetooth, battery, brightness, tray), volume/OSD, media controls, on-screen
keyboard, wallpaper selector, the lockscreen (`WlrLock` + PAM, via
`qs ipc call lock activate`), session screen, and a trimmed Settings app
(Quick, General, Notch, Bar, Network, Bluetooth, Desktop, Interface, About —
full Wi-Fi and Bluetooth pages).

IPC, against the `shell.qml` path above:

```sh
qs -p <path>/shell.qml ipc call sidebarRight open|close
qs -p <path>/shell.qml ipc call search open|close
qs -p <path>/shell.qml ipc call lock activate
scripts/settings/open.sh [page]   # or --toggle
```

## What's stubbed or gone

- `services/Claude.qml` and `services/AgentSessions.qml` are inert stubs:
  the island code paths that mention agent sessions compile and simply
  never trigger. Praxis (the agent app), Pinax/Files, Graphis, Viewer,
  Activity, the store, setup/welcome/bootlock, the Hyprland/Niri session
  config, portal pickers, the equalizer, the old bars and the screenshot
  region selector are deleted outright.
- Coexistence notes: running this next to an installed Tacit is fine for
  testing (its bar sits below Tacit's reserved zone), but the second
  instance's Polkit agent and notification/tray watchers lose to the first.
