pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services

// The dock's body: a floating pill at the bottom edge, adapted from
// Ambxst's DockContent (bottom position, floating theme) onto Kit's
// tokens. Reveal rules: pinned, hovered, or nothing open; a fullscreen
// window hides it unless hovered. Sliding in/out only — the layer
// window keeps one size and the content moves inside it.
Item {
    id: root

    required property ShellScreen screen
    property bool pinned: Config.options.dock.pinnedOnStartup

    readonly property bool hasWindows: WM.windowList.length > 0
    readonly property bool fullscreenHere: WM.fullscreenOnMonitor(screen?.name ?? "")
    readonly property string hideMode: Config.options.dock.hideMode
    readonly property int activeWsId: WM.activeWorkspaceForMonitor(screen?.name ?? "")?.id ?? -1
    // Smart hide: hidden while the focused window here is maximized (or anything is
    // fullscreen). Minimized windows never count (mapped is false for them), so
    // closing/minimizing the maximized window in front brings the dock back as
    // focus lands on a normal window.
    readonly property var hereWindows: WM.windowList.filter(w => w.workspaceId === root.activeWsId && w.mapped)
    readonly property bool focusedMaximizedHere: root.fullscreenHere
        || WM.windowList.some(w => w.focused && w.mapped && w.mode === "maximized" && w.workspaceId === root.activeWsId)

    // Hide modes: always (docked, pushes windows up via exclusiveZone), hover (reveal on
    // hover/pin/empty desktop), smart (hidden while the focused window here is
    // maximized/fullscreen; hover still reveals it then).
    readonly property bool reveal: {
        if (root.hideMode === "always")
            return true;
        if (root.hideMode === "smart")
            return (Config.options.dock.hoverToReveal && hitbox.containsMouse) || !root.focusedMaximizedHere;
        if (root.fullscreenHere)
            return Config.options.dock.hoverToReveal && hitbox.containsMouse;
        return root.pinned || !root.hasWindows
            || (Config.options.dock.hoverToReveal && hitbox.containsMouse);
    }

    readonly property int dockHeight: Config.options.dock.iconSize + 24

    // TEMP-DIAG: remove after smart-hide diagnosis
    onRevealChanged: {
        console.log("[DockDiag] reveal:", reveal, "mode:", root.hideMode, "focusedMax:", root.focusedMaximizedHere, "full:", root.fullscreenHere, "here:", root.hereWindows.map(w => `${w.appId}:${w.mode}:${w.mapped ? "m" : "-"}:f${w.focused ? 1 : 0}`).join(" "));
        settleTimer.restart();
    }
    Timer {
        id: settleTimer
        interval: 700
        onTriggered: console.log("[DockGeom] margin:", dockContainer.anchors.bottomMargin, "opacity:", dockContainer.opacity, "containerY:", dockContainer.y, "containerH:", dockContainer.height, "hitH:", hitArea.height, "hitW:", hitArea.width, "rootW:", root.implicitWidth, "rootH:", root.implicitHeight, "rowW:", contentRow.implicitWidth)
    }
    Component.onCompleted: console.log("[DockDiag] init reveal:", reveal, "mode:", root.hideMode, "focusedMax:", root.focusedMaximizedHere, "here:", root.hereWindows.map(w => `${w.appId}:${w.mode}:${w.mapped ? "m" : "-"}:f${w.focused ? 1 : 0}`).join(" "))
    readonly property int bottomMargin: Tacit.space.m

    implicitWidth: contentRow.implicitWidth + 32
    implicitHeight: dockHeight + bottomMargin + 4

    readonly property Item hitbox: hitArea

    MouseArea {
        id: hitArea
        hoverEnabled: true
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.reveal ? contentRow.implicitWidth + 32 : parent.width
        height: root.reveal ? root.implicitHeight : Math.max(8, Config.options.dock.hoverRegionHeight)

        Behavior on width {
            NumberAnimation {
                duration: Appearance.animationCurves.expressiveFastSpatialDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
            }
        }
        Behavior on height {
            NumberAnimation {
                duration: Appearance.animationCurves.expressiveFastSpatialDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
            }
        }

        Item {
            id: dockContainer
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: root.reveal ? root.bottomMargin : -(root.dockHeight + root.bottomMargin)
            width: contentRow.implicitWidth + 16
            height: root.dockHeight
            opacity: root.reveal ? 1 : 0

            Behavior on anchors.bottomMargin {
                NumberAnimation {
                    duration: root.reveal ? Appearance.animationCurves.expressiveFastSpatialDuration : 250
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: root.reveal ? Appearance.animationCurves.expressiveFastSpatial : Appearance.animationCurves.emphasizedDecel
                }
            }
            Behavior on opacity {
                NumberAnimation {
                    duration: Appearance.animationCurves.expressiveFastSpatialDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: Tacit.radius.panel
                visible: Config.options.dock.showBackground
                color: ColorUtils.applyAlpha(Appearance.m3colors.m3surfaceContainerHigh, 0.92)
                border.width: 1
                border.color: Tacit.hairline
            }

            RowLayout {
                id: contentRow
                anchors.centerIn: parent
                spacing: Tacit.space.xs

                Repeater {
                    model: ScriptModel {
                        values: TaskbarApps.apps
                        objectProp: "appId"
                    }

                    DockIconButton {
                        required property var modelData
                        appToplevel: modelData
                        Layout.alignment: Qt.AlignVCenter
                    }
                }

                Rectangle {
                    visible: Config.options.dock.showAppsButton
                    Layout.alignment: Qt.AlignVCenter
                    width: 1
                    height: 26
                    color: Tacit.hairline
                }

                // The launcher: our palette (search open, keyboard held by
                // Overview's Exclusive focus while open)
                Item {
                    visible: Config.options.dock.showAppsButton
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: 32
                    implicitHeight: 32

                    Rectangle {
                        anchors.fill: parent
                        radius: Tacit.radius.panel
                        color: appsHover.hovered ? ColorUtils.applyAlpha(Tacit.inkMain, Tacit.wash.hover) : "transparent"
                    }
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "search"
                        iconSize: 19
                        color: Tacit.inkMain
                    }
                    HoverHandler {
                        id: appsHover
                        cursorShape: Qt.PointingHandCursor
                    }
                    TapHandler {
                        onTapped: Quickshell.execDetached(["qs", "-p", Directories.shellFile, "ipc", "call", "search", "open"])
                    }
                }
            }
        }
    }
}
