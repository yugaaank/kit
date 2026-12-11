#!/usr/bin/env python3
"""AppMenu registrar + DBusMenu client for Kit's global menu bar.

Owns com.canonical.AppMenu.Registrar on the session bus, tracks which
service/object path each window registered (matched back to windows by
sender pid), and serves Kit (services/GlobalMenu.qml) over a Unix socket:

    {"id":N,"cmd":"menus","pid":123}          -> {"id":N,"menus":[{label,id,service,path}]}
    {"cmd":"menus","appId":"org.gtk.....app"}  -> same, matched by exe name (eswm fallback)
    {"cmd":"submenu","service":S,"path":P,"item":I} -> {"items":[{id,label,checked,enabled,separator,hasChildren}]}
    {"cmd":"trigger","service":S,"path":P,"item":I} -> {"ok":true}
    broadcast: {"event":"registrations"} on any change

All D-Bus client calls run async on the GLib main loop (sync calls from
worker threads deadlock on the shared connection); socket threads only
enqueue jobs and wait. Apps reach us via appmenu-gtk-module (GTK),
libdbusmenu-qt (Qt) or gmenudbusmenuproxy (GMenuModel/Gtk4); with none of
those installed nobody registers and Kit's bar simply keeps showing titles.
"""

import json
import os
import queue
import socket
import sys
import threading

import gi

gi.require_version("Gio", "2.0")
gi.require_version("GLib", "2.0")
from gi.repository import Gio, GLib

REGISTRAR_IFACE = """
<node>
  <interface name="com.canonical.AppMenu.Registrar">
    <method name="RegisterWindow">
      <arg type="u" name="window_id" direction="in"/>
      <arg type="s" name="service" direction="in"/>
      <arg type="o" name="menu_object_path" direction="in"/>
    </method>
    <method name="RegisterWindowEx">
      <arg type="u" name="window_id" direction="in"/>
      <arg type="s" name="service" direction="in"/>
      <arg type="o" name="menu_object_path" direction="in"/>
      <arg type="s" name="window_object_path" direction="in"/>
    </method>
    <method name="UnregisterWindow">
      <arg type="u" name="window_id" direction="in"/>
    </method>
    <method name="GetMenuForWindow">
      <arg type="u" name="window_id" direction="in"/>
      <arg type="s" name="service" direction="out"/>
      <arg type="o" name="menu_object_path" direction="out"/>
    </method>
    <method name="GetMenuForWindowEx">
      <arg type="u" name="window_id" direction="in"/>
      <arg type="as" name="patterns" direction="in"/>
      <arg type="s" name="service" direction="out"/>
      <arg type="o" name="menu_object_path" direction="out"/>
      <arg type="s" name="window_object_path" direction="out"/>
    </method>
    <signal name="WindowRegistered">
      <arg type="u" name="window_id"/>
      <arg type="s" name="service"/>
      <arg type="o" name="menu_object_path"/>
    </signal>
    <signal name="WindowUnregistered">
      <arg type="u" name="window_id"/>
    </signal>
  </interface>
</node>
"""

NAME = "com.canonical.AppMenu.Registrar"
SOCK_PATH = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "kit-globalmenu.sock")
CALL_TIMEOUT_MS = 800

# (window_id, unique_name) -> {"service", "path", "window_path", "pid", "exe"}
registrations = {}
clients = []
clients_lock = threading.Lock()
jobs = queue.Queue()
bus_proxy = None  # org.freedesktop.DBus proxy for pid lookups (main thread only)
proxies = {}  # (service, path) -> DBusProxy, main thread only
conn = None


def log(*args):
    print("[globalmenu]", *args, file=sys.stderr, flush=True)


def broadcast(obj):
    line = (json.dumps(obj) + "\n").encode()
    with clients_lock:
        dead = []
        for c in clients:
            try:
                c.sendall(line)
            except OSError:
                dead.append(c)
        for c in dead:
            clients.remove(c)


# ------------------------------------------------------------------ registrar

def exe_name(pid):
    if not pid:
        return ""
    try:
        return os.path.basename(os.readlink(f"/proc/{pid}/exe"))
    except OSError:
        try:
            with open(f"/proc/{pid}/cmdline", "rb") as f:
                return os.path.basename(f.read().split(b"\0")[0].decode(errors="replace"))
        except OSError:
            return ""


def resolve_pid(unique_name, key):
    def done(_proxy, async_result):
        try:
            pid = bus_proxy.call_finish(async_result).unpack()[0]
        except Exception:
            pid = 0
        reg = registrations.get(key)
        if reg is None:
            return
        reg["pid"] = pid
        reg["exe"] = exe_name(pid)
        broadcast({"event": "registrations"})

    bus_proxy.call(
        "GetConnectionUnixProcessID",
        GLib.Variant("(s)", (unique_name,)),
        Gio.DBusCallFlags.NONE,
        -1,
        None,
        done,
    )


def register(window_id, service, path, window_path, sender):
    key = (window_id, sender)
    registrations[key] = {
        "window_id": window_id,
        "service": service,
        "path": path,
        "window_path": window_path,
        "pid": 0,
        "exe": "",
    }
    resolve_pid(sender, key)
    log(f"registered window={window_id} service={service} path={path} from {sender}")


def unregister(window_id, sender):
    registrations.pop((window_id, sender), None)
    broadcast({"event": "registrations"})


def find_for_pid(pid):
    for reg in registrations.values():
        if pid and reg["pid"] == pid:
            return reg
    return None


def find_for_app(app_id):
    want = (app_id or "").lower()
    short = want.split(".")[-1]
    for reg in registrations.values():
        exe = reg["exe"].lower()
        if exe and (exe == want or exe == short or want.endswith(exe) or exe.endswith(short)):
            return reg
    return None


def on_method_call(_conn, sender, _path, _iface, method, params, invocation):
    args = params.unpack()
    if method == "RegisterWindow":
        register(args[0], args[1], args[2], "", sender)
        invocation.return_value(GLib.Variant("()", ()))
    elif method == "RegisterWindowEx":
        register(args[0], args[1], args[2], args[3] if len(args) > 3 else "", sender)
        invocation.return_value(GLib.Variant("()", ()))
    elif method == "UnregisterWindow":
        unregister(args[0], sender)
        invocation.return_value(GLib.Variant("()", ()))
    elif method == "GetMenuForWindow":
        by_id = [r for (wid, _s), r in registrations.items() if wid == args[0]]
        reg = by_id[0] if by_id else None
        service, path = (reg["service"], reg["path"]) if reg else ("", "/")
        invocation.return_value(GLib.Variant("(so)", (service, path)))
    elif method == "GetMenuForWindowEx":
        by_id = [r for (wid, _s), r in registrations.items() if wid == args[0]]
        reg = by_id[0] if by_id else None
        service, path, wpath = (
            (reg["service"], reg["path"], reg["window_path"]) if reg else ("", "/", "")
        )
        invocation.return_value(GLib.Variant("(sos)", (service, path, wpath)))
    else:
        invocation.return_dbus_error("org.freedesktop.DBus.UnknownMethod", method)


# ------------------------------------------------------------------ dbusmenu client (main loop)

def get_proxy(service, path):
    key = (service, path)
    if key not in proxies:
        proxies[key] = Gio.DBusProxy.new_sync(
            conn, Gio.DBusProxyFlags.NONE, None, service, path, "com.canonical.dbusmenu", None
        )
    return proxies[key]


def clean_label(s):
    return s.replace("_", "") if isinstance(s, str) else ""


def node_children(layout):
    """GetLayout payload -> [(id, props-dict)] for one level, shape-tolerant."""
    out = []
    for node in layout or []:
        if isinstance(node, GLib.Variant):
            node = node.get_variant().unpack()
        if isinstance(node, (tuple, list)) and len(node) >= 2:
            props = node[1].unpack() if isinstance(node[1], GLib.Variant) else dict(node[1])
            out.append((int(node[0]), props))
    return out


def finish_job(job, result):
    job["result"] = result
    job["done"].set()


def parse_layout(result):
    layout = result[1]
    if isinstance(layout, GLib.Variant):
        layout = layout.get_variant().unpack()
    return layout


def start_call(job, proxy, method, params, next_step):
    def done(_proxy, async_result):
        try:
            result = proxy.call_finish(async_result)
        except Exception as e:
            result = e
        next_step(job, result)

    proxy.call(method, params, Gio.DBusCallFlags.NONE, CALL_TIMEOUT_MS, None, done)


def step_menus(job, result):
    if isinstance(result, Exception):
        return finish_job(job, {"menus": []})
    menus = []
    for item_id, props in node_children(parse_layout(result.unpack())):
        if props.get("visible", True) is False:
            continue
        label = clean_label(props.get("label", ""))
        if label:
            menus.append(
                {
                    "label": label,
                    "id": item_id,
                    "service": job["req"]["service"],
                    "path": job["req"]["path"],
                }
            )
    finish_job(job, {"menus": menus})


def step_submenu_layout(job, result):
    if isinstance(result, Exception):
        return finish_job(job, {"items": []})
    items = []
    for child_id, props in node_children(parse_layout(result.unpack())):
        if props.get("visible", True) is False:
            continue
        items.append(
            {
                "id": child_id,
                "label": clean_label(props.get("label", "")),
                "checked": props.get("toggle-state", 0) == 2,
                "enabled": props.get("enabled", True) is not False,
                "separator": props.get("type") == "separator",
                "hasChildren": "children-display" in props,
            }
        )
    finish_job(job, {"items": items})


def step_about_to_show(job, _result):
    proxy = get_proxy(job["req"]["service"], job["req"]["path"])
    start_call(
        job,
        proxy,
        "GetLayout",
        GLib.Variant("(iias)", (job["req"]["item"], 1, [])),
        step_submenu_layout,
    )


def step_trigger_done(job, result):
    if isinstance(result, Exception):
        finish_job(job, {"error": str(result)})
    else:
        finish_job(job, {"ok": True})


def start_job(job):
    req = job["req"]
    cmd = req.get("cmd")
    try:
        if cmd == "menus":
            reg = find_for_pid(int(req.get("pid") or 0)) or find_for_app(req.get("appId", ""))
            if not reg:
                return finish_job(job, {"menus": []})
            job["req"] = {"service": reg["service"], "path": reg["path"]}
            proxy = get_proxy(reg["service"], reg["path"])
            start_call(
                job, proxy, "GetLayout", GLib.Variant("(iias)", (0, 1, [])), step_menus
            )
        elif cmd == "submenu":
            proxy = get_proxy(req["service"], req["path"])
            start_call(
                job,
                proxy,
                "AboutToShow",
                GLib.Variant("(i)", (int(req["item"]),)),
                lambda j, _r: (
                    step_about_to_show(j, _r)
                    if not isinstance(_r, Exception)
                    else start_call(
                        j,
                        get_proxy(j["req"]["service"], j["req"]["path"]),
                        "GetLayout",
                        GLib.Variant("(iias)", (j["req"]["item"], 1, [])),
                        step_submenu_layout,
                    )
                ),
            )
        elif cmd == "trigger":
            proxy = get_proxy(req["service"], req["path"])
            start_call(
                job,
                proxy,
                "Event",
                GLib.Variant("(isvu)", (int(req["item"]), "clicked", GLib.Variant("i", 0), 0)),
                step_trigger_done,
            )
        else:
            finish_job(job, {"error": f"unknown cmd {cmd!r}"})
    except Exception as e:
        log("job failed:", e)
        finish_job(job, {"error": str(e)})


def pump_jobs():
    try:
        job = jobs.get_nowait()
    except queue.Empty:
        return True
    start_job(job)
    return True


# ------------------------------------------------------------------ socket server (threads)

def serve_client(conn):
    f = conn.makefile("rwb")
    for raw in f:
        try:
            req = json.loads(raw)
        except ValueError:
            continue
        job = {"req": req, "done": threading.Event(), "result": None}
        jobs.put(job)
        if not job["done"].wait(timeout=5):
            resp = {"error": "timeout"}
        else:
            resp = job["result"] or {"error": "no result"}
        resp["id"] = req.get("id")
        try:
            f.write((json.dumps(resp) + "\n").encode())
            f.flush()
        except OSError:
            break
    with clients_lock:
        if conn in clients:
            clients.remove(conn)
    conn.close()


def socket_server():
    try:
        os.unlink(SOCK_PATH)
    except FileNotFoundError:
        pass
    srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    srv.bind(SOCK_PATH)
    srv.listen(4)
    log("listening on", SOCK_PATH)
    while True:
        conn_, _ = srv.accept()
        with clients_lock:
            clients.append(conn_)
        threading.Thread(target=serve_client, args=(conn_,), daemon=True).start()


# ------------------------------------------------------------------ main

def on_name_acquired(_conn, _name):
    log("owns", NAME)


def on_name_lost(_conn, _name):
    # Gio fires this spuriously once at startup even when we own the name
    # (verified against busctl); exiting on it was killing the registrar.
    # A real loss (another registrar) just means no menus register here.
    log("lost", NAME, "— staying alive; registrations may go elsewhere")


def main():
    global bus_proxy, conn
    # die with the shell that spawned us: qs does not forward signals to its
    # Process children, and an orphaned registrar keeps owning the name
    # while its socket is unreachable (observed live)
    try:
        import ctypes
        import signal

        libc = ctypes.CDLL("libc.so.6", use_errno=True)
        libc.prctl(1, signal.SIGTERM)  # PR_SET_PDEATHSIG
        if os.getppid() == 1:
            raise SystemExit("parent shell already gone")
    except (OSError, AttributeError):
        pass
    conn = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    bus_proxy = Gio.DBusProxy.new_sync(
        conn,
        Gio.DBusProxyFlags.NONE,
        None,
        "org.freedesktop.DBus",
        "/org/freedesktop/DBus",
        "org.freedesktop.DBus",
        None,
    )

    def on_name_owner_changed(_conn, _sender, _obj, _iface, _signal, params):
        args = params.unpack()
        name, _old, new = args
        if new == "" and name.startswith(":"):
            doomed = [k for k in registrations if k[1] == name]
            for k in doomed:
                del registrations[k]
            if doomed:
                broadcast({"event": "registrations"})

    conn.signal_subscribe(
        None,
        "org.freedesktop.DBus",
        "NameOwnerChanged",
        "/org/freedesktop/DBus",
        None,
        Gio.DBusSignalFlags.NONE,
        on_name_owner_changed,
    )

    node_info = Gio.DBusNodeInfo.new_for_xml(REGISTRAR_IFACE)
    conn.register_object(
        "/com/canonical/AppMenu/Registrar",
        node_info.interfaces[0],
        on_method_call,
        None,
        None,
    )
    Gio.bus_own_name(
        Gio.BusType.SESSION,
        NAME,
        Gio.BusNameOwnerFlags.NONE,
        on_name_acquired,
        on_name_lost,
    )
    threading.Thread(target=socket_server, daemon=True).start()
    GLib.timeout_add(30, pump_jobs)
    GLib.MainLoop().run()


if __name__ == "__main__":
    main()
