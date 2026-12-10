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
    readonly property bool maximizedHere: root.fullscreenHere
        || WM.windowList.some(w => w.mode === "maximized" && w.workspaceId === root.activeWsId)

    // Hide modes: always (docked, pushes windows up via exclusiveZone), hover (reveal on
    // hover/pin/empty desktop), smart (like hover, but a maximized window on this
    // workspace hides it even when nothing is hovered). Fullscreen always hides to hover.
    readonly property bool reveal: {
        if (root.hideMode === "always")
            return true;
        if (root.fullscreenHere)
            return Config.options.dock.hoverToReveal && hitbox.containsMouse;
        if (root.hideMode === "smart" && root.maximizedHere)
            return Config.options.dock.hoverToReveal && hitbox.containsMouse;
        return root.pinned || !root.hasWindows
            || (Config.options.dock.hoverToReveal && hitbox.containsMouse);
    }

    readonly property int dockHeight: Config.options.dock.height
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

                // Pin the dock open (the rotated pin is Ambxst's cue, kept)
                Item {
                    visible: Config.options.dock.showPinButton && root.hideMode !== "always"
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: 32
                    implicitHeight: 32

                    Rectangle {
                        anchors.fill: parent
                        radius: Tacit.radius.panel
                        color: root.pinned ? ColorUtils.applyAlpha(Tacit.accent, 0.18)
                            : pinHover.hovered ? ColorUtils.applyAlpha(Tacit.inkMain, Tacit.wash.hover)
                            : "transparent"
                    }
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "keep"
                        iconSize: 16
                        color: root.pinned ? Tacit.accent : Tacit.inkMain
                        rotation: root.pinned ? 0 : 45

                        Behavior on rotation {
                            NumberAnimation {
                                duration: Appearance.animationCurves.expressiveFastSpatialDuration
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
                            }
                        }
                    }
                    HoverHandler {
                        id: pinHover
                        cursorShape: Qt.PointingHandCursor
                    }
                    TapHandler {
                        onTapped: root.pinned = !root.pinned
                    }
                }

                Rectangle {
                    visible: Config.options.dock.showPinButton && root.hideMode !== "always"
                    Layout.alignment: Qt.AlignVCenter
                    width: 1
                    height: 26
                    color: Tacit.hairline
                }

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
                        text: "apps"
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
