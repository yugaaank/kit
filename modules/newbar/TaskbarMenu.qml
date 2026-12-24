pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services

// A taskbar name's context menu: the app's open windows,
// a new window, pin state and close-all - the tray menu's dress
// (colLayer0, window rounding, hairline) at bar scale. Anchored above
// the name; a click elsewhere or on an item puts it away.
PanelWindow {
    id: root

    required property var appToplevel
    required property var toplevels
    required property string label
    required property bool pinned
    signal launchNew()
    signal togglePin()
    signal focusWindow(var id)
    signal closeWindow(var id)
    signal menuClosed()

    color: "transparent"
    visible: true
    required property real menuX
    required property bool barBottom
    required property int barHeight
    readonly property real menuWidth: menuColumn.implicitWidth + 16

    // Cover the output for click-away even on compositors without a grab.
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    Component.onCompleted: GlobalFocusGrab.addDismissable(root)

    function closeMenu() {
        if (!root.visible)
            return;
        root.visible = false;
        GlobalFocusGrab.removeDismissable(root);
        root.menuClosed();
    }

    Component.onDestruction: GlobalFocusGrab.removeDismissable(root)

    // Click-away and Esc put it away, like every click-opened surface.
    Connections {
        target: GlobalFocusGrab
        function onDismissed() { root.closeMenu(); }
    }
    Connections {
        target: IslandController
        function onCollapseExpansion() { if (root.visible) root.closeMenu(); }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: root.closeMenu()
        focus: true
        Keys.onEscapePressed: root.closeMenu()
    }

    MouseArea {
        x: root.menuX
        y: root.barBottom ? root.height - root.barHeight - height : root.barHeight
        width: root.menuWidth
        height: menuColumn.implicitHeight + 16
        acceptedButtons: Qt.BackButton | Qt.RightButton
        onPressed: event => {
            if (event.button === Qt.RightButton)
                root.closeMenu();
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: 4
            radius: Appearance.rounding.windowRounding
            color: Appearance.colors.colLayer0
            border.width: 1
            border.color: Appearance.colors.colLayer0Border
            clip: true

            ColumnLayout {
                id: menuColumn
                anchors.fill: parent
                anchors.margins: 4
                spacing: 0

                Repeater {
                    model: root.toplevels

                    RippleButton {
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 32
                        buttonRadius: Appearance.rounding.card - 4
                        downAction: () => {
                            root.focusWindow(modelData.id);
                            root.closeMenu();
                        }
                        contentItem: StyledText {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            verticalAlignment: Text.AlignVCenter
                            text: modelData.title ?? root.label
                            elide: Text.ElideRight
                            font.pixelSize: Tacit.size.meta
                            color: Tacit.inkMain
                        }
                    }
                }

                Rectangle {
                    visible: root.toplevels.length > 0
                    Layout.fillWidth: true
                    implicitHeight: 1
                    Layout.topMargin: 4
                    Layout.bottomMargin: 4
                    color: ColorUtils.transparentize(Appearance.colors.colLayer0Border, 0.35)
                }

                RippleButton {
                    Layout.fillWidth: true
                    implicitHeight: 32
                    buttonRadius: Appearance.rounding.card - 4
                    downAction: () => {
                        root.launchNew();
                        root.closeMenu();
                    }
                    contentItem: StyledText {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        verticalAlignment: Text.AlignVCenter
                        text: Translation.tr("New Window")
                        font.pixelSize: Tacit.size.meta
                        color: Tacit.inkMain
                    }
                }
                RippleButton {
                    Layout.fillWidth: true
                    implicitHeight: 32
                    buttonRadius: Appearance.rounding.card - 4
                    downAction: () => {
                        root.togglePin();
                        root.closeMenu();
                    }
                    contentItem: StyledText {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        verticalAlignment: Text.AlignVCenter
                        text: root.pinned ? Translation.tr("Unpin from Taskbar") : Translation.tr("Pin to Taskbar")
                        font.pixelSize: Tacit.size.meta
                        color: Tacit.inkMain
                    }
                }
                RippleButton {
                    visible: root.toplevels.length > 0
                    Layout.fillWidth: true
                    implicitHeight: 32
                    buttonRadius: Appearance.rounding.card - 4
                    downAction: () => {
                        for (const w of root.toplevels)
                            root.closeWindow(w.id);
                        root.closeMenu();
                    }
                    contentItem: StyledText {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        verticalAlignment: Text.AlignVCenter
                        text: Translation.tr("Close All Windows")
                        font.pixelSize: Tacit.size.meta
                        color: Tacit.inkMain
                    }
                }
            }
        }
    }
}
