# Kit

A standalone Quickshell shell for Hyprland or eswm: notch, bar, floating
dock, panels, lockscreen and a trimmed Settings app, with every piece of
session/OS integration stripped out. No Tacit session, packages, `bin/`
helpers or setup flow — it runs from this folder against either compositor
(the workspace bar is fed by a compositor backend for each).

## Run

```sh
./run.sh -d                                   # start (daemonised)
qs kill -p ~/Projects/kit/shell.qml   # stop
qs log -p ~/Projects/kit/shell.qml    # logs
```

Stop uses the `shell.qml` path because that is the config path `run.sh`
registers; if the folder moves, update the commands (or run
`qs kill -p "$PWD/shell.qml"` from inside the folder).

Requirements: Hyprland or eswm, Quickshell (`qs`), `cliphist` (the clipboard
manager and history), and — only for wallpaper colour generation — a
`python3` with `Pillow` and `materialyoucolor`. `run.sh`
puts this folder on `QML_IMPORT_PATH` and exports `KIT_SHELL`; the QML
imports `qs.*` modules, registered by the root `qs` symlink plus the
per-directory `qmldir` files. Regenerate those after adding or removing
QML files:

```sh
python3 scripts/gen_qmldirs.py
```

## Own files, never Tacit's

- Config: `~/.config/kit/config.json`
- Generated palette and measurements:
  `~/.local/state/quickshell/kit/user/generated/`
  (`colors.json`, `colors-lock.json`, `seethrough.json`, `bar_luminance.json`)

Wallpaper colours come from the bundled minimal
`scripts/colors/switchwall.sh` — it writes only those JSON files. Nothing
rewrites GTK/KDE/Hyprland/terminal themes, and Game Mode / Anti-Flashbang
apply `hyprctl keyword`s at runtime instead of editing config files.

## What's in it

Notch/island (calendar in the open sheet), the new bar, a floating dock
(hide modes: always / hover / smart, in Settings > Bar), desktop background
and icons, overview launcher, control panel (SidebarRight, with a clipboard
manager section), system drawers (network, Bluetooth, battery, brightness,
tray), volume/OSD, media controls, on-screen keyboard, wallpaper selector,
the lockscreen (`WlrLock` + PAM, via `qs ipc call lock activate`), session
screen, and a trimmed Settings app (Quick, General, Notch, Bar — including
dock icon size, background and hide mode — Network, Bluetooth, Desktop,
Interface, About; full Wi-Fi and Bluetooth pages).

IPC, against the `shell.qml` path above:

```sh
qs -p <path>/shell.qml ipc call sidebarRight open|close
qs -p <path>/shell.qml ipc call search open|close
qs -p <path>/shell.qml ipc call lock activate
scripts/settings/open.sh [page]   # or --toggle
```

## What's stubbed or gone

- AI agents are gone entirely: no Claude/AgentSessions services, no ask
  sheet, no sign-in flow, no session rows, no hand-offs. Notifications are
  gone too by design: no toasts, no notification centre, no notch alerts —
  history lives quietly in the control panel. The file-parking shelf is
  gone as well (drops open files / copy text instead). Praxis, Pinax/Files,
  Graphis, Viewer, Activity, the store, setup/welcome/bootlock, the
  Hyprland/Niri session config, portal pickers, the equalizer, the old bars
  and the screenshot region selector are deleted outright.
- Coexistence notes: running this next to an installed Tacit is fine for
  testing (its bar sits below Tacit's reserved zone), but the second
  instance's Polkit agent and notification/tray watchers lose to the first.
