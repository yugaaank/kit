pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services

// A dock icon's context menu (macOS Dock menus): the app's open windows,
// a new window, pin state and close-all - the tray menu's dress
// (colLayer0, window rounding, hairline) at dock scale. Anchored above
// the icon; a click elsewhere or on an item puts it away.
PopupWindow {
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
    implicitWidth: menuColumn.implicitWidth + 16
    implicitHeight: menuColumn.implicitHeight + 16

    // Created by a Loader in DockIconButton only while open, and opened
    // on completion, as the tray menu is: a PopupWindow kept alive and
    // merely unhidden does not take its anchor (it mapped at the screen's
    // left edge), and the anchor itself is set at the instantiation site,
    // where the icon's window is known — from in here QsWindow.window is
    // the popup itself.
    Component.onCompleted: root.openMenu()

    function openMenu() {
        root.visible = true;
        GlobalFocusGrab.addDismissable(root);
    }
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
                        text: root.pinned ? Translation.tr("Unpin from Dock") : Translation.tr("Pin to Dock")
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
