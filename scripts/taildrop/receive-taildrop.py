#!/usr/bin/env python3
"""Receive one Taildrop batch, keeping clipboard payloads out of Downloads."""
import ctypes
import os
from pathlib import Path
import signal
import subprocess
import sys

# Die with the shell (and take `tailscale file get` with us), so a shell
# restart doesn't leave old receivers racing over the staging dir.
_libc = ctypes.CDLL(None, use_errno=True)


def _die_with_parent():
    _libc.prctl(1, signal.SIGTERM)  # PR_SET_PDEATHSIG


_die_with_parent()

home = Path.home()
staging = Path(os.environ.get("XDG_STATE_HOME", home / ".local/state")) / "quickshell" / "taildrop"
downloads = home / "Downloads"
staging.mkdir(mode=0o700, parents=True, exist_ok=True)
downloads.mkdir(parents=True, exist_ok=True)


def notify(title, body):
    subprocess.run([
        "busctl", "--user", "call", "org.freedesktop.Notifications",
        "/org/freedesktop/Notifications", "org.freedesktop.Notifications", "Notify",
        "susssasa{sv}i", "Taildrop", "0", "", title, body, "0", "0", "5000",
    ], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)


def save_unique(source):
    destination = downloads / source.name
    number = 1
    while True:
        try:
            # Exclusive creation avoids overwriting an existing download.
            with source.open("rb") as src, destination.open("xb") as dst:
                import shutil
                shutil.copyfileobj(src, dst)
            source.unlink()
            return
        except FileExistsError:
            destination = downloads / f"{source.stem} ({number}){source.suffix}"
            number += 1


# Process any batch left behind if the shell stopped during a previous receive.
if not any(staging.iterdir()):
    result = subprocess.run(["tailscale", "file", "get", "--wait", "--conflict=rename", str(staging)], preexec_fn=_die_with_parent)
    if result.returncode:
        sys.exit(result.returncode)

received = []
for path in sorted(staging.iterdir()):
    if not path.is_file() or path.is_symlink():
        continue
    if path.name == "clipboard.txt":
        with path.open("rb") as content:
            result = subprocess.run(["wl-copy", "--type", "text/plain;charset=utf-8"], stdin=content, check=False)
        if result.returncode == 0:
            path.unlink()
            notify("Clipboard received", "Copied to clipboard")
            continue
        # Preserve the file if clipboard access fails.
        save_unique(path)
        notify("Clipboard could not be copied", "Saved clipboard.txt to Downloads")
    else:
        save_unique(path)
        received.append(path.name)

# One toast per batch.
if len(received) == 1:
    notify("File received", f"{received[0]} saved to Downloads")
elif received:
    notify("Files received", f"{len(received)} files saved to Downloads")
