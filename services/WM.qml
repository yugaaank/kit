pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // Hyprland, or eswm when the session is eswm (it announces itself as
    // XDG_CURRENT_DESKTOP=eswm at startup). The backend carries the same
    // surface either way; the Hyprland-only branches elsewhere key off
    // this name and turn off correctly under eswm.
    readonly property bool isEs: (Quickshell.env("XDG_CURRENT_DESKTOP") ?? "").split(":").indexOf("eswm") !== -1
    readonly property string compositor: isEs ? "eswm" : "hyprland"
    property QtObject backend: null

    function switchWorkspaceRelative(direction) { backend?.switchWorkspaceRelative(direction) }

    Component { id: hyprlandComp; HyprlandBackend {} }
    Component { id: esComp; EsBackend {} }

    Component.onCompleted: backend = (root.isEs ? esComp : hyprlandComp).createObject(root)

    // Proxies
    readonly property var windowList: backend?.windowList ?? []
    readonly property var workspaces: backend?.workspaces ?? []
    readonly property var workspaceById: backend?.workspaceById ?? ({})
    readonly property var activeWorkspace: backend?.activeWorkspace ?? null
    readonly property var monitors: backend?.monitors ?? []
    readonly property var focusedMonitor: backend?.focusedMonitor ?? null

    function focusWindow(id) { backend?.focusWindow(id) }
    // dock.activate semantics (focus + un-minimize); Hyprland has no
    // backend method and callers there use focusWindow + toplevel state
    function activateWindow(id) { backend?.activateWindow?.(id) }
    function activateOverviewWindow(id) { backend?.activateOverviewWindow?.(id) }
    function minimizeWindow(id, minimized) { backend?.setWindowMinimized?.(id, minimized) }
    function closeWindow(id) { backend?.closeWindow(id) }
    function switchWorkspace(id) { backend?.switchWorkspace(id) }
    function moveWindowToWorkspace(id, wsId) { backend?.moveWindowToWorkspace(id, wsId) }
    function monitorFor(screen) { return backend?.monitorFor(screen) ?? null }
    function activeWorkspaceForMonitor(monitorName) { return backend?.activeWorkspaceForMonitor(monitorName) ?? null }
    function biggestWindowForWorkspace(wsId) { return backend?.biggestWindowForWorkspace(wsId) ?? null }
    function fullscreenOnMonitor(monitorName) { return backend?.fullscreenOnMonitor(monitorName) ?? false }
    // The focused window on this screen is maximized (or any window is
    // fullscreen): the one check behind every surface's smart hide (dock,
    // bar, notch). Minimized windows never count.
    function isFocusedMaximized(screenName) {
        if (root.fullscreenOnMonitor(screenName))
            return true;
        const wsId = root.activeWorkspaceForMonitor(screenName)?.id ?? -1;
        return root.windowList.some(w => w.focused && w.mapped && !w.minimized && w.mode === "maximized" && w.workspaceId === wsId);
    }
    // A tiled window also reaches the taskbar edge on eswm, even though it is
    // not protocol-maximized. Keep this separate from isFocusedMaximized so
    // the bar's smart mode retains its maximized/fullscreen meaning.
    function isFocusedTaskbarOccluding(screenName) {
        if (root.fullscreenOnMonitor(screenName))
            return true;
        const wsId = root.activeWorkspaceForMonitor(screenName)?.id ?? -1;
        return root.windowList.some(w => w.focused && w.mapped && !w.minimized
            && (w.mode === "maximized" || w.mode === "tiled")
            && w.workspaceId === wsId);
    }
    function monitorGeometry(screen) { return backend?.monitorGeometry(screen) ?? { x: 0, y: 0, scale: 1 } }
}
