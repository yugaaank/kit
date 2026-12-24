"""Ask Kit to lock on lid close, including when logind suspends immediately."""

import os
import sys

from gi.repository import Gio, GLib


MANAGER = "org.freedesktop.login1.Manager"


class LidWatch:
    def __init__(self, manager):
        self.manager = manager
        self.delay = None
        self.waiting = False
        manager.connect("g-properties-changed", self.changed)
        manager.connect("g-signal", self.signal)
        self.arm()
        if self.closed():
            print("lock", flush=True)

    def closed(self):
        value = self.manager.get_cached_property("LidClosed")
        return value is not None and value.get_boolean()

    def arm(self):
        if self.delay is not None:
            return
        try:
            reply, fds = self.manager.call_with_unix_fd_list_sync(
                "Inhibit", GLib.Variant("(ssss)", (
                    "sleep", "Kit", "Lock the screen on lid close", "delay"
                )), Gio.DBusCallFlags.NONE, 2000, None, None
            )
            self.delay = fds.get(reply.unpack()[0])
        except GLib.Error as error:
            # Still handle lid events if the session cannot delay sleep.
            print(error, file=sys.stderr, flush=True)

    def release(self):
        self.waiting = False
        if self.delay is not None:
            os.close(self.delay)
            self.delay = None

    def changed(self, manager, changes, invalidated):
        if changes.unpack().get("LidClosed"):
            print("lock", flush=True)

    def signal(self, manager, sender, name, params):
        if name != "PrepareForSleep":
            return
        if not params.unpack()[0]:
            self.release()
            self.arm()
            return
        # PrepareForSleep can precede the cached LidClosed update.
        try:
            closed = manager.call_sync(
                "org.freedesktop.DBus.Properties.Get",
                GLib.Variant("(ss)", (MANAGER, "LidClosed")),
                Gio.DBusCallFlags.NONE, 1000, None
            ).unpack()[0]
        except GLib.Error:
            closed = self.closed()
        if closed:
            self.waiting = True
            print("lock-before-sleep", flush=True)
        else:
            self.release()

    def acknowledge(self, stream, condition):
        line = stream.readline()
        if not line:
            raise SystemExit
        if self.waiting and line.strip() == "secure":
            self.release()
        return True


if __name__ == "__main__":
    proxy = Gio.DBusProxy.new_for_bus_sync(
        Gio.BusType.SYSTEM, Gio.DBusProxyFlags.NONE, None,
        "org.freedesktop.login1", "/org/freedesktop/login1", MANAGER, None
    )
    watch = LidWatch(proxy)
    GLib.io_add_watch(sys.stdin, GLib.PRIORITY_DEFAULT, GLib.IO_IN | GLib.IO_HUP, watch.acknowledge)
    GLib.MainLoop().run()
