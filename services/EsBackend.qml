pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

/**
 * The eswm backend for WM: same property/function surface as HyprlandBackend,
 * fed by eswm's own control and event sockets instead of Hyprland IPC.
 * Events are used as a change bell only — any window/workspace/monitor
 * event re-fetches the lists over the control socket (debounced),
 * so payload shapes cannot drift against this file.
 */
Scope {
    id: root
    property var windowList: []
    property var workspaces: []
    property var workspaceById: ({})
    property var activeWorkspace: null
    property var monitors: []
    property var focusedMonitor: null

    property var rawWindows: []
    property var rawOutputs: []
    // eswm's dock entries for the focused output (dock.entries): the
    // per-window list the taskbar/dock build from on eswm. Null until the
    // first reply lands (older eswm without dock.entries: stays null and
    // consumers fall back to the window list).
    property var dockEntries: null

    readonly property string sockName: Quickshell.env("WAYLAND_DISPLAY") || "eswm-test"
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property string ctlPath: `${root.runtimeDir}/eswm-${root.sockName}.sock`
    readonly property string evtPath: `${root.runtimeDir}/eswm-${root.sockName}.events.sock`

    function normalizeWindow(w) {
        return {
            id: w.id,
            address: String(w.id),
            captureId: w.ext_identifier ?? "",
            title: w.title,
            appId: w.app_id,
            workspaceId: w.workspace,
            focused: w.focused === true,
            mapped: w.mapped === true,
            minimized: w.minimized === true,
            mode: w.mode,
            rect: w.rect,
            targetRect: w.target_rect
        };
    }

    function normalizeDockEntry(e) {
        return {
            id: e.id,
            appId: e.app_id,
            title: e.title,
            minimized: e.minimized === true,
            focused: e.focused === true,
            output: e.output,
            rect: e.rect
        };
    }

    function focusWindow(id) { root.ctl("window.focus", { "id": Number(id) }); }
    // dock.activate: focus and un-minimize (window.focus alone leaves a
    // minimized window invisible-but-focused on eswm)
    function activateWindow(id) { root.ctl("dock.activate", { "id": Number(id) }); }
    function activateOverviewWindow(id) { root.ctl("overview.activate", { "id": Number(id) }); }
    function setWindowMinimized(id, minimized) {
        root.ctl("window.minimize", { "id": Number(id), "minimized": minimized === true });
    }
    function closeWindow(id) { root.ctl("window.close", { "id": Number(id) }); }
    function switchWorkspace(id) { root.ctl("workspace.focus", { "id": Number(id) }); }
    function switchWorkspaceRelative(direction) {
        root.ctl("workspace.focus", { "delta": direction === "next" ? 1 : -1 });
    }
    function moveWindowToWorkspace(id, wsId) {
        root.ctl("window.move", { "id": Number(id), "workspace": Number(wsId) });
    }

    function monitorFor(screen) {
        const name = typeof screen === "string" ? screen : screen?.name;
        const o = root.rawOutputs.find(o => o.name === name);
        return o ? {
            "name": o.name,
            "x": o.geometry?.x ?? 0, "y": o.geometry?.y ?? 0,
            "width": o.geometry?.width ?? 0, "height": o.geometry?.height ?? 0,
            "scale": 1
        } : null;
    }

    function activeWorkspaceForMonitor(monitorName) {
        const o = root.rawOutputs.find(o => o.name === monitorName);
        if (!o)
            return null;
        const ws = root.workspaces.find(w => w.id === o.active_workspace);
        return ws ? { "id": ws.id } : null;
    }

    function biggestWindowForWorkspace(wsId) {
        let best = null;
        let bestArea = -1;
        for (const w of root.rawWindows) {
            if (w.workspace !== wsId)
                continue;
            const r = w.target_rect ?? w.rect;
            const area = (r?.width ?? 0) * (r?.height ?? 0);
            if (area > bestArea) {
                bestArea = area;
                best = w;
            }
        }
        return best ? root.normalizeWindow(best) : null;
    }

    function fullscreenOnMonitor(monitorName) {
        const o = root.rawOutputs.find(o => o.name === monitorName);
        if (!o)
            return false;
        return root.rawWindows.some(w => w.workspace === o.active_workspace && w.mode === "fullscreen");
    }

    function monitorGeometry(screen) {
        return root.monitorFor(screen) ?? { "x": 0, "y": 0, "width": 0, "height": 0, "scale": 1 };
    }

    // --- control socket: persistent, requests queued until connected ---

    property int ctlSeq: 0
    property bool ctlBusy: false
    property bool ctlAgain: false
    property var ctlSock: null
    property var ctlPending: ({})
    property var outbound: []
    property var staged: ({})

    function ctl(cmd, args) {
        const id = ++root.ctlSeq;
        root.ctlPending[id] = {};
        root.ctlCmds[id] = cmd;
        const line = JSON.stringify({ "id": id, "cmd": cmd, "args": args ?? {} }) + "\n";
        if (root.ctlSock && root.ctlSock.connected) {
            root.ctlSock.write(line);
            root.ctlSock.flush();
        } else {
            root.outbound.push(line);
            if (!root.ctlSock)
                root.openCtl();
        }
        return id;
    }

    function openCtl() {
        const old = root.ctlSock;
        root.ctlSock = null;
        if (old)
            old.destroy();
        root.ctlSock = ctlSockComponent.createObject(root, { "path": root.ctlPath, "connected": true });
    }

    Component {
        id: ctlSockComponent
        Socket {
            id: sock
            parser: SplitParser {
                onRead: line => {
                    let reply;
                    try { reply = JSON.parse(line); } catch (e) { return; }
                    root.ctlReply(reply);
                }
            }
            onConnectedChanged: {
                if (sock.connected) {
                    for (const line of root.outbound)
                        sock.write(line);
                    root.outbound = [];
                    sock.flush();
                } else {
                    root.ctlGone();
                }
            }
            onError: if (!sock.connected) root.ctlGone()
        }
    }

    function ctlGone() {
        const sock = root.ctlSock;
        root.ctlSock = null;
        if (sock)
            sock.destroy();
        root.ctlBusy = false;
        root.ctlPending = ({});
        root.outbound = [];
        root.staged = ({});
        if (root.ctlAgain) {
            root.ctlAgain = false;
            root.refresh();
        }
    }

    function refresh() {
        if (root.ctlBusy) {
            root.ctlAgain = true;
            return;
        }
        root.ctlBusy = true;
        root.staged = ({});
        root.ctl("window.list", {});
        root.ctl("workspace.list", {});
        root.ctl("output.list", {});
        root.ctl("dock.entries", {});
        refreshDone.restart();
    }

    // Replies land asynchronously; the timer only bounds a lost reply so
    // the next event can retry instead of wedging on ctlBusy forever.
    Timer {
        id: refreshDone
        interval: 1500
        onTriggered: {
            if (root.ctlBusy)
                root.applyStaged();
        }
    }

    signal switcherEntries(int requestId, var snapshot)
    signal windowActivated(int id)
    signal altTabActivated(int id)

    function ctlReply(reply) {
        if (reply.id === undefined || reply.id === null)
            return;
        const cmd = root.ctlCmdById(reply.id);
        delete root.ctlPending[reply.id];
        delete root.ctlCmds[reply.id];
        if (cmd === "alt_tab.entries") root.switcherEntries(reply.id, reply.ok);
        if (cmd === "window.list" || cmd === "workspace.list" || cmd === "output.list" || cmd === "dock.entries") {
            // Stage list replies and apply them together: applying windows
            // before outputs left reveal computing against the previous
            // workspace (activeWsId/fullscreen from the old batch) — the dock
            // flashed or stuck visible after a workspace switch.
            if (reply.ok !== undefined)
                root.staged[cmd] = reply.ok;
            else if (cmd === "dock.entries")
                root.staged[cmd] = false; // older eswm: no dock.entries — apply the rest anyway
            if (root.staged["window.list"] !== undefined
                    && root.staged["workspace.list"] !== undefined
                    && root.staged["output.list"] !== undefined
                    && root.staged["dock.entries"] !== undefined)
                root.applyStaged();
            return;
        }
        if (reply.ok !== undefined)
            // a command reply (focus/close/switch/move): state follows via events
            // anyway, but refresh now so the UI answers the click at once.
            root.scheduleRefresh();
    }

    function applyStaged() {
        const staged = root.staged;
        root.staged = ({});
        if (staged["window.list"] !== undefined)
            root.applyWindows(staged["window.list"]);
        if (staged["workspace.list"] !== undefined)
            root.applyWorkspaces(staged["workspace.list"]);
        if (staged["output.list"] !== undefined)
            root.applyOutputs(staged["output.list"]);
        if (Array.isArray(staged["dock.entries"]))
            root.applyDockEntries(staged["dock.entries"]);
        root.ctlBusy = false;
        refreshDone.stop();
        if (root.ctlAgain) {
            root.ctlAgain = false;
            root.refresh();
        }
    }

    property var ctlCmds: ({})

    function ctlCmdById(id) {
        return root.ctlCmds[id] ?? "";
    }

    function applyWindows(list) {
        root.rawWindows = Array.isArray(list) ? list : [];
        root.windowList = root.rawWindows.map(root.normalizeWindow);
    }

    function applyWorkspaces(list) {
        root.workspaces = Array.isArray(list) ? list : [];
        const byId = {};
        let active = null;
        for (const ws of root.workspaces) {
            byId[ws.id] = ws;
            if (ws.active)
                active = ws;
        }
        root.workspaceById = byId;
        root.activeWorkspace = active;
    }

    function applyDockEntries(list) {
        root.dockEntries = list.map(root.normalizeDockEntry);
    }

    function applyOutputs(list) {
        root.rawOutputs = Array.isArray(list) ? list : [];
        root.monitors = root.rawOutputs;
        const focused = root.rawOutputs.find(o => o.focused);
        root.focusedMonitor = focused ? { "name": focused.name } : null;
    }

    // --- dock frontend rects: where the shell's bar/dock draws each entry
    // (global coordinates), reported so eswm's minimize/restore slides
    // travel to the entry wherever the bar/dock sits. Debounced snapshot:
    // layout changes (focus/order/bar position) re-send the whole map.
    property var frontendDockRects: ({})

    Timer {
        id: frontendRectTimer
        interval: 120
        repeat: false
        onTriggered: root.sendFrontendRects()
    }

    function setDockFrontendRect(id, rect) {
        if (id === undefined || id === null || !rect)
            return;
        const key = String(id);
        const rounded = {
            "x": Math.round(rect.x), "y": Math.round(rect.y),
            "width": Math.round(rect.width), "height": Math.round(rect.height)
        };
        const cur = root.frontendDockRects[key];
        if (cur && cur.x === rounded.x && cur.y === rounded.y
                && cur.width === rounded.width && cur.height === rounded.height)
            return;
        root.frontendDockRects[key] = rounded;
        frontendRectTimer.restart();
    }

    function clearDockFrontendRect(id) {
        const key = String(id);
        if (key in root.frontendDockRects) {
            delete root.frontendDockRects[key];
            frontendRectTimer.restart();
        }
    }
    // Clear only if the stored rect is still the caller's own: two taskbar
    // containers (strip centre / bottom pill) flip ownership of the same
    // window ids on a bar-position flip, and the outgoing one's clear must
    // not wipe the incoming one's fresh rect.
    function clearDockFrontendRectIf(id, rect) {
        if (id === undefined || id === null || !rect)
            return;
        const key = String(id);
        const cur = root.frontendDockRects[key];
        if (cur && cur.x === Math.round(rect.x) && cur.y === Math.round(rect.y)
                && cur.width === Math.round(rect.width) && cur.height === Math.round(rect.height)) {
            delete root.frontendDockRects[key];
            frontendRectTimer.restart();
        }
    }

    function sendFrontendRects() {
        const rects = [];
        for (const key in root.frontendDockRects) {
            const r = root.frontendDockRects[key];
            rects.push({ "id": Number(key), "x": r.x, "y": r.y, "width": r.width, "height": r.height });
        }
        root.ctl("dock.set_frontend_rects", { "rects": rects });
    }

    // The shell's dock/bar is the frontend: take the built-in dock strip
    // out of the way (height 0) so eswm does not draw its own dock over
    // the same edge or reserve its strip from the work area.
    property bool dockHeightTakenOver: false
    function maybeTakeOverDock() {
        if (root.dockHeightTakenOver || !Config.ready)
            return;
        if (Config.options.bar.show) {
            root.dockHeightTakenOver = true;
            root.ctl("dock.set_height", { "height": 0 });
        }
    }

    Connections {
        target: Config
        function onReadyChanged() { root.maybeTakeOverDock(); }
    }
    Connections {
        target: Config.options.bar
        function onShowChanged() { root.maybeTakeOverDock(); }
    }

    // --- events socket: subscribe-on-connect, used as a change bell ---

    property var evtSock: null

    readonly property var relevantKinds: [
        "window_open", "window_close", "window_active", "window_title",
        "window_class", "window_mode", "window_workspace",
        "workspace_active", "workspace_created",
        "monitor_added", "monitor_removed", "monitor_active", "monitor_layout"
    ]

    function connectEvents() {
        const old = root.evtSock;
        root.evtSock = null;
        if (old)
            old.destroy();
        root.evtSock = evtSockComponent.createObject(root, { "path": root.evtPath, "connected": true });
    }

    Component {
        id: evtSockComponent
        Socket {
            id: sock
            parser: SplitParser {
                onRead: line => {
                    let frame;
                    try { frame = JSON.parse(line); } catch (e) { return; }
                    if (frame.kind === "window_active" && frame.data?.id !== undefined)
                        root.windowActivated(Number(frame.data.id));
                    if (frame.kind === "alt_tab" && frame.data?.id !== undefined)
                        root.altTabActivated(Number(frame.data.id));
                    if (root.relevantKinds.indexOf(frame.kind) !== -1)
                        root.scheduleRefresh();
                }
            }
            onConnectedChanged: {
                if (!sock.connected && sock === root.evtSock)
                    evtRetry.restart();
            }
            onError: if (!sock.connected && sock === root.evtSock) evtRetry.restart()
        }
    }

    Timer {
        id: evtRetry
        interval: 2000
        onTriggered: root.connectEvents()
    }

    Timer {
        id: refreshDebounce
        interval: 80
        onTriggered: root.refresh()
    }

    // Poll fallback: the events socket is the primary refresh trigger, but
    // its deliveries are unreliable in practice (most toggle events never
    // arrive here, though an external subscriber sees them all) — the
    // window list then freezes and smart-hide surfaces stay hidden past a
    // minimize or mode change. Polling every 300ms bounds staleness to
    // ~0.3s; events still refresh instantly when they do arrive. Three
    // small local queries per poll, and refresh() itself no-ops while a
    // round is in flight.
    Timer {
        interval: 300
        repeat: true
        running: true
        onTriggered: root.refresh()
    }

    function scheduleRefresh() {
        refreshDebounce.restart();
    }

    Component.onCompleted: {
        connectEvents();
        refresh();
    }
}
