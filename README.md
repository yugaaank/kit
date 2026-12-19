# Kit

A standalone Quickshell shell for Hyprland or eswm: notch, bar, floating
dock, panels, lockscreen and a trimmed Settings app, with every piece of
session/OS integration stripped out. No Tacit session, packages, `bin/`
helpers or setup flow — `./install.sh` copies it to a prefix and wires it
into either compositor (the workspace bar is fed by a compositor backend
for each). Wallpapers are skwd-wall's job in both sessions (`Super+,`).

## Install

```sh
./install.sh            # copy to ~/.local/share/kit + wire Hyprland and/or eswm
./install.sh --help     # flags: --link, --prefix, --compositor, --start, --uninstall
```

The installer checks for the runtime tools, copies this repo (minus `.git`)
to the prefix, and adds only what's missing to the compositor configs:
autostart, `Super+,` (the skwd-wall picker), `Super+Shift+S` (select an area
with slurp and capture it with grim) and `Super+I` (Settings), plus `KIT_SHELL` for Hyprland's lua
layout. Both the dots-hyprland `custom/` lua layout and a classic
`hyprland.conf` are supported, as is eswm's Lua config. Re-running is safe;
`--uninstall` removes the copy and every line it added. Your config and
shell state are never touched.

Requirements: Hyprland or eswm, Quickshell (`qs` — `sudo pacman -S quickshell`
on Arch), and `grim`, `slurp`, `wl-clipboard`, `cliphist`, `imagemagick`,
`wtype` (on-screen keyboard typing), `xdg-user-dirs` and `python3`, plus
`xdg-desktop-portal` with the gtk and wlr backends (and `zenity`) for screen
sharing under eswm,
`skwd-wall-v2` for wallpaper picking/display. The installer warns about
anything missing instead of failing.

## Run

```sh
~/.local/share/kit/run.sh -d                  # start (daemonised)
qs kill -p ~/.local/share/kit/shell.qml       # stop
qs log -p ~/.local/share/kit/shell.qml        # logs
```

From a fresh clone without installing, `./run.sh -d` in this folder does
the same (stop uses that folder's `shell.qml` path, since it is the config
path `run.sh` registers). `run.sh` puts the folder on `QML_IMPORT_PATH`
and exports `KIT_SHELL`; the QML imports `qs.*` modules, registered by the
root `qs` symlink plus the per-directory `qmldir` files. Regenerate those
after adding or removing QML files:

```sh
python3 scripts/gen_qmldirs.py
```

## Own files, never Tacit's

- Config: `~/.config/kit/config.json` (created with defaults on first run)
- State: `~/.local/state/quickshell/kit/user/` (todo, notes, desktop icon order)

The palette is the built-in default colours in
`modules/common/Appearance.qml` — nothing is generated from the wallpaper
anymore, and nothing rewrites GTK/KDE/Hyprland/terminal themes. Game Mode /
Anti-Flashbang apply `hyprctl keyword`s at runtime instead of editing
config files.

## What's in it

Notch/island (calendar in the open sheet), the new bar, a floating dock
(hide modes: always / hover / smart, in Settings > Bar), desktop icons and
widgets, overview launcher, control panel (SidebarRight, with a clipboard
manager section), system drawers (network, Bluetooth, battery, brightness,
tray), volume/OSD, media controls, on-screen keyboard,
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
  gone as well (drops open files / copy text instead). Wallpaper management
  is gone too: no selector, changer or palette generation in Kit —
  skwd-wall (`Super+,`, its user daemon) draws and themes wallpapers in
  both sessions. Praxis, Pinax/Files,
  Graphis, Viewer, Activity, the store, setup/welcome/bootlock, the
  Hyprland/Niri session config, portal pickers, the equalizer, the old bars
  and the old screenshot region selector are deleted outright; `Super+Shift+S`
  uses the installed `scripts/screenshot.sh` helper.
- Coexistence notes: running this next to an installed Tacit is fine for
  testing (its bar sits below Tacit's reserved zone), but the second
  instance's Polkit agent and notification/tray watchers lose to the first.
