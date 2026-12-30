pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: root
    property var entries: []
    property int index: 0
    property int offset: 0
    property int requestId: -1
    property bool active: false
    property var probe: null
    readonly property bool showName: Config.options.overview.switcherNames
    readonly property var choice: entries[index]
    readonly property int pitch: Math.min(106, Math.max(68, Math.floor(((panel.screen?.width ?? 1440) * 0.82 - 28) / Math.max(1, entries.length))))
    readonly property int capacity: Math.max(1, Math.floor(((panel.screen?.width ?? 1440) * 0.82 - 28) / pitch))

    Component.onCompleted: {
        if (!WM.isEs) return;
        const component = Qt.createComponent("file://" + Quickshell.shellPath("scripts/overview/SwitchKeys.qml"));
        if (component.status === Component.Ready)
            probe = component.createObject(root);
        else
            console.warn("Alt release probe unavailable", component.errorString());
    }

    function step(direction) {
        if (!WM.isEs || !WM.backend || GlobalStates.screenLocked) return;
        if (active) {
            index = (index + direction + entries.length) % entries.length;
            checkRelease.restart();
            return;
        }
        offset += direction;
        if (requestId >= 0) return;
        GlobalStates.overviewOpen = false;
        const screen = Quickshell.screens.find(s => s.name === WM.focusedMonitor?.name);
        if (screen) panel.screen = screen;
        requestId = WM.backend.ctl("alt_tab.entries", {});
        responseTimeout.restart();
    }

    // EsBackend's normalised rows carry appId/workspaceId; raw alt_tab snapshots
    // carry app_id/workspace. Accept both so icons resolve on either path.
    function appIdOf(w) { return w?.appId || w?.app_id || ""; }
    function workspaceOf(w) { return w?.workspaceId ?? w?.workspace; }

    function nativeActivated(id) {
        if (GlobalStates.screenLocked) return;
        const current = WM.activeWorkspaceForMonitor(panel.screen?.name)?.id ?? WM.activeWorkspace?.id;
        const windows = WM.windowList.filter(w => workspaceOf(w) === current);
        const selected = windows.findIndex(w => Number(w.id) === Number(id));
        if (selected < 0) return;
        entries = windows;
        index = selected;
        active = true;
        checkRelease.restart();
    }

    function present(id, snapshot) {
        if (id !== requestId) return;
        responseTimeout.stop();
        requestId = -1;
        const current = WM.activeWorkspaceForMonitor(panel.screen?.name)?.id ?? WM.activeWorkspace?.id;
        const windows = (snapshot?.windows ?? []).filter(w => workspaceOf(w) === current);
        const delta = offset;
        offset = 0;
        if (!windows.length || GlobalStates.screenLocked) {
            WM.backend.ctl("alt_tab.commit", {});
            return;
        }
        entries = windows;
        const origin = windows.findIndex(w => w.id === snapshot.selected);
        const start = origin >= 0 ? origin : (delta > 0 ? -1 : 0);
        index = ((start + delta) % windows.length + windows.length) % windows.length;
        active = true;
        checkRelease.restart();
    }

    function finish(accept, selected = choice) {
        if (!active && requestId < 0) return;
        active = false;
        checkRelease.stop();
        responseTimeout.stop();
        requestId = -1;
        offset = 0;
        entries = [];
        // Only the shell's highlight moved. End the snapshot before focusing.
        if (!WM.isEs)
            WM.backend?.ctl("alt_tab.commit", {});
        if (accept && selected && !GlobalStates.screenLocked && !WM.isEs)
            WM.activateOverviewWindow(selected.id);
    }

    IpcHandler {
        target: "windowSwitcher"
        function next(): void { root.step(1); }
        function previous(): void { root.step(-1); }
    }
    Connections {
        target: WM.backend
        ignoreUnknownSignals: true
        function onSwitcherEntries(id, snapshot) { root.present(id, snapshot); }
        function onAltTabActivated(id) { root.nativeActivated(id); }
    }
    Connections {
        target: GlobalStates
        function onScreenLockedChanged() { if (GlobalStates.screenLocked) root.finish(false); }
        function onOverviewOpenChanged() { if (GlobalStates.overviewOpen) root.finish(false); }
    }
    Timer {
        id: responseTimeout
        interval: 900
        onTriggered: root.finish(false)
    }
    Timer {
        id: checkRelease
        interval: root.probe ? 120 : 1000
        onTriggered: {
            if (!root.probe || !root.probe.altHeld()) root.finish(true);
            else restart();
        }
    }

    PanelWindow {
        id: panel
        visible: root.active
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "quickshell:windowSwitcher"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        implicitWidth: Math.min(root.capacity, Math.max(1,root.entries.length)) * root.pitch + 28
        implicitHeight: root.pitch + (root.showName ? 54 : 28)

        Rectangle {
            anchors.fill: parent
            focus: true
            radius: Appearance.rounding.large
            color: Appearance.colors.colPanelFrost
            border.width: 1
            border.color: Appearance.colors.colLayer0Border
            Keys.onReleased: event => {
                if (event.key === Qt.Key_Alt && !event.isAutoRepeat) {
                    event.accepted = true;
                    root.finish(true);
                }
            }
            Keys.onPressed: event => {
                event.accepted = true;
                if (event.key === Qt.Key_Escape) root.finish(false);
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.finish(true);
                else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) root.step(-1);
                else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) root.step(1);
            }
            Item {
                x: 14
                y: 14
                width: parent.width - 28
                height: root.pitch
                clip: true
                readonly property int start: Math.max(0, Math.min(root.entries.length - root.capacity, root.index - Math.floor(root.capacity / 2)))
                Row {
                    x: -parent.start * root.pitch
                    Repeater {
                        model: root.entries
                        delegate: Rectangle {
                            id: tile
                            required property int index
                            required property var modelData
                            width: root.pitch
                            height: width
                            radius: Appearance.rounding.normal
                            color: root.index === index
                                ? ColorUtils.transparentize(Appearance.colors.colOnLayer1, 0.74)
                                : hit.containsMouse
                                    ? ColorUtils.transparentize(Appearance.colors.colOnLayer1, 0.91)
                                    : "transparent"
                            Image {
                                anchors.centerIn: parent
                                width: Math.round(tile.width * 0.77)
                                height: width
                                sourceSize: Qt.size(width * 2, height * 2)
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                                mipmap: true
                                source: Quickshell.iconPath(AppSearch.guessIcon(root.appIdOf(tile.modelData)), "application-x-executable")
                            }
                            MouseArea {
                                id: hit
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.finish(true, tile.modelData)
                            }
                        }
                    }
                }
            }
            Text {
                visible: root.showName
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.pitch + 19
                width: parent.width - 32
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                elide: Text.ElideRight
                color: Tacit.inkMain
                font.pixelSize: 14
                font.weight: Font.Medium
                text: root.choice?.title || root.appIdOf(root.choice) || ""
            }
        }
    }
}
