pragma ComponentBehavior: Bound

import qs
import qs.services
import QtQuick

MouseArea {
    required property Item host

    property bool miniature: false
    required property var entry
    preventStealing: true
    hoverEnabled: true
    cursorShape: host.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
    onPressed: mouse => {
        host.grabbed = entry;
        host.startPoint = mapToItem(host, mouse.x, mouse.y);
    }
    onPositionChanged: mouse => {
        if (!pressed || !host.grabbed) return;
        host.pointer = mapToItem(host, mouse.x, mouse.y);
        if (Math.hypot(host.pointer.x - host.startPoint.x, host.pointer.y - host.startPoint.y) > 7)
            host.dragging = true;
    }
    onCanceled: {
        host.dragging = false;
        host.grabbed = null;
    }
    onReleased: mouse => {
        const win = host.grabbed;
        host.pointer = mapToItem(host, mouse.x, mouse.y);
        const target = host.spaces[host.destination];
        const moved = host.dragging;
        host.dragging = false;
        host.grabbed = null;
        if (!win) return;
        if (moved) {
            if (target && target.id !== win.workspaceId)
                host.dropWindow(win, target);
        } else if (miniature) {
            WM.switchWorkspace(win.workspaceId);
        } else {
            WM.activateOverviewWindow(win.id);
            GlobalStates.overviewOpen = false;
        }
    }
}
