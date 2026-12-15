pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.modules.common
import qs.services

// The dock, one per screen: a floating bar at the bottom edge, shown on
// hover (or pinned), hidden otherwise. Adapted from Ambxst's dock
// (modules/dock) onto Kit's tokens and data (TaskbarApps, AppScope).
// Never takes the keyboard: hover-opened surfaces don't grab keys, and
// its buttons only launch/focus — the launcher palette it opens holds
// keys itself. In the always hide-mode it does reserve its height
// (exclusiveZone, constant while docked) so windows sit above it.
Scope {
    id: root

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: dockWindow

            required property ShellScreen modelData
            screen: modelData

            anchors.bottom: true
            anchors.left: true
            anchors.right: true
            exclusiveZone: Config.options.dock.hideMode === "always" ? dockContent.implicitHeight : 0
            exclusionMode: ExclusionMode.Ignore

            implicitWidth: dockContent.implicitWidth
            implicitHeight: dockContent.implicitHeight

            WlrLayershell.namespace: "quickshell:dock"
            WlrLayershell.layer: WM.fullscreenOnMonitor(modelData.name) ? WlrLayer.Overlay : WlrLayer.Top
            color: "transparent"

            mask: Region {
                item: dockContent.hitbox
            }

            DockContent {
                id: dockContent
                anchors.fill: parent
                screen: dockWindow.screen
            }
        }
    }
}
