pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions

/**
 * The focused window's exported menus (global menu), via the registrar
 * helper (scripts/globalmenu/registrar.py), which owns
 * com.canonical.AppMenu.Registrar and fetches layouts from apps over
 * com.canonical.dbusmenu. Matching is by the focused window's pid
 * (Hyprland); eswm's window snapshot has no pid, so there the helper
 * falls back to matching the registration's exe name against the appId.
 * No menus when nothing registers (no appmenu-gtk-module & friends):
 * the bar then keeps showing the window title, as before.
 */
Singleton {
    id: root

    property var menus: []              // [{ label, id, service, path }] of the focused window
    readonly property var focusedWindow: WM.windowList.find(w => w.focused) ?? null
    property string focusedKey: ""
    property int generation: 0
    property int seq: 0
    property var pending: ({})
    property var outbound: []
    property var sock: null

    signal submenuReady(var items, string service, string path, int generation, int level)

    // The helper is ours to keep alive: if it dies (crash, killed), bring
    // it back; the socket reconnect below picks the new one up.
    Process {
        id: helperProc
        running: true
        command: ["python3", `${Directories.scriptPath}/globalmenu/registrar.py`]
        onExited: restartTimer.start()
    }
    Timer {
        id: restartTimer
        interval: 1000
        onTriggered: helperProc.running = true
    }

    readonly property string socketPath: `${Quickshell.env("XDG_RUNTIME_DIR")}/kit-globalmenu.sock`

    Component {
        id: sockComp
        Socket {
            id: sock
            parser: SplitParser {
                onRead: line => root.onLine(line)
            }
            onConnectedChanged: {
                if (sock.connected) {
                    for (const line of root.outbound)
                        sock.write(line);
                    root.outbound = [];
                    sock.flush();
                    root.requestMenus();
                } else {
                    root.reconnect();
                }
            }
            onError: if (!sock.connected) root.reconnect()
        }
    }

    Timer {
        id: reconnectTimer
        interval: 1000
        onTriggered: root.ensureSocket()
    }

    function ensureSocket() {
        if (root.sock) {
            if (!root.sock.connected)
                root.sock.connected = true;
            return;
        }
        const s = sockComp.createObject(root, { "path": root.socketPath });
        root.sock = s;
        s.connected = true;
    }

    function reconnect() {
        const old = root.sock;
        root.sock = null;
        if (old)
            old.destroy();
        root.pending = ({});
        reconnectTimer.start();
    }

    function send(obj, callback) {
        root.seq++;
        obj["id"] = root.seq;
        if (callback)
            root.pending[root.seq] = callback;
        const line = JSON.stringify(obj) + "\n";  // the helper reads line-wise
        if (root.sock && root.sock.connected) {
            root.sock.write(line);
            root.sock.flush();
        } else {
            root.outbound.push(line);
        }
    }

    function onLine(line) {
        let data;
        try { data = JSON.parse(line); } catch (e) { return; }
        if (data.event === "registrations") {
            root.requestMenus();
            return;
        }
        const cb = root.pending[data.id];
        if (cb) {
            delete root.pending[data.id];
            cb(data);
        }
    }

    function requestMenus() {
        const w = root.focusedWindow;
        const gen = root.generation;
        root.send({ "cmd": "menus", "pid": w?.pid ?? 0, "appId": w?.appId ?? "" }, resp => {
            if (gen !== root.generation)
                return;
            root.menus = resp.menus ?? [];
        });
    }

    // level 1: a top-level bar menu; level 2: one of its submenu items
    function openTop(service, path, itemId, generation, level) {
        root.send({ "cmd": "submenu", "service": service, "path": path, "item": itemId }, resp => {
            root.submenuReady(resp.items ?? [], service, path, generation, level);
        });
    }

    function trigger(service, path, itemId) {
        root.send({ "cmd": "trigger", "service": service, "path": path, "item": itemId }, null);
    }

    onFocusedWindowChanged: {
        const w = root.focusedWindow;
        const key = w ? `${w.pid ?? 0}:${w.appId ?? ""}` : "";
        if (key === root.focusedKey)
            return;
        root.focusedKey = key;
        root.generation++;
        root.menus = [];
        if (key)
            requestMenus();
    }

    Component.onCompleted: ensureSocket()
}
