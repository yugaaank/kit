#!/usr/bin/env python3
"""Notify the shell when wallpaper files finish arriving or change."""
import argparse
import ctypes
import errno
import os
from pathlib import Path
import select
import struct

from sort_wallpapers import EXTENSIONS

CLOSE_WRITE = 0x00000008
MOVED_FROM = 0x00000040
MOVED_TO = 0x00000080
CREATE = 0x00000100
DELETE = 0x00000200
DELETE_SELF = 0x00000400
MOVE_SELF = 0x00000800
OVERFLOW = 0x00004000
IGNORED = 0x00008000
IS_DIR = 0x40000000
WATCH_MASK = CLOSE_WRITE | MOVED_FROM | MOVED_TO | CREATE | DELETE | DELETE_SELF | MOVE_SELF
EVENT = struct.Struct("iIII")

# inotify is part of Linux; this needs no watcher package or inotify-tools command.
libc = ctypes.CDLL(None, use_errno=True)
libc.inotify_init1.argtypes = [ctypes.c_int]
libc.inotify_init1.restype = ctypes.c_int
libc.inotify_add_watch.argtypes = [ctypes.c_int, ctypes.c_char_p, ctypes.c_uint32]
libc.inotify_add_watch.restype = ctypes.c_int


class WallpaperWatch:
    def __init__(self, source):
        self.source = Path(source).expanduser().resolve()
        self.source.mkdir(parents=True, exist_ok=True)
        self.fd = -1
        self.watches = {}
        self.refresh()

    def close(self):
        if self.fd >= 0:
            os.close(self.fd)
            self.fd = -1

    def refresh(self):
        descriptor = libc.inotify_init1(os.O_NONBLOCK | os.O_CLOEXEC)
        if descriptor < 0:
            error = ctypes.get_errno()
            raise OSError(error, os.strerror(error))
        watches = {}

        def add(path, required=False):
            wd = libc.inotify_add_watch(descriptor, os.fsencode(path), WATCH_MASK)
            if wd < 0:
                error = ctypes.get_errno()
                # A child can disappear while a folder is being copied or moved.
                if not required and error in (errno.ENOENT, errno.ENOTDIR):
                    return
                raise OSError(error, os.strerror(error), str(path))
            watches[wd] = path

        try:
            # Keep watching the parent if the library itself is renamed or replaced.
            add(self.source.parent, required=True)
            for base, dirs, _ in os.walk(self.source, followlinks=False):
                dirs[:] = [name for name in dirs if name != "By Theme" and not name.startswith(".")]
                add(Path(base))
        except BaseException:
            os.close(descriptor)
            raise
        self.close()
        self.fd, self.watches = descriptor, watches

    def changed(self, timeout=None):
        if not select.select([self.fd], [], [], timeout)[0]:
            return False
        data = os.read(self.fd, 65536)
        changed = refresh = False
        offset = 0
        while offset < len(data):
            wd, mask, _, size = EVENT.unpack_from(data, offset)
            offset += EVENT.size
            name = os.fsdecode(data[offset:offset + size].split(b"\0", 1)[0])
            offset += size
            if mask & OVERFLOW:
                changed = refresh = True
                continue
            base = self.watches.get(wd)
            if base is None:
                continue
            path = base / name if name else base
            if mask & (DELETE_SELF | MOVE_SELF | IGNORED):
                changed = refresh = True
                continue
            if base == self.source.parent and self.source != base and path != self.source:
                continue
            if mask & IS_DIR:
                if path != self.source and (name == "By Theme" or name.startswith(".")):
                    continue
                changed = refresh = True
            elif path.suffix.lower() in EXTENSIONS:
                # Creating a regular file starts a copy; CLOSE_WRITE marks its completion.
                # A symlink has no writer to close, so its creation is enough.
                if mask & (CLOSE_WRITE | MOVED_FROM | MOVED_TO | DELETE) or (
                        mask & CREATE and path.is_symlink()):
                    changed = True
        if refresh:
            self.refresh()
        return changed


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", required=True, type=Path)
    args = parser.parse_args()
    watch = None
    try:
        watch = WallpaperWatch(args.source)
        # Scan after watches are installed, including files added during startup.
        print("changed", flush=True)
        while True:
            if watch.changed():
                print("changed", flush=True)
    except OSError as error:
        parser.exit(1, f"watch-wallpapers: {error}\n")
    finally:
        if watch is not None:
            watch.close()


if __name__ == "__main__":
    main()
