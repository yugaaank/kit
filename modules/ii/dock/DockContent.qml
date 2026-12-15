pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import qs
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
    readonly property bool focusedMaximizedHere: WM.isFocusedMaximized(screen?.name ?? "")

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

    // icon + its button's padding (DockIconButton: iconSize + 16) with the
    // same 8px air above and below as the pill keeps at its ends
    readonly property int dockHeight: Config.options.dock.iconSize + 32
    // unpinned apps whose windows are all minimized: shown after the
    // separator at the dock's right end, clicking one restores it
    readonly property var minimizedApps: (TaskbarApps.apps ?? []).filter(a => !a.pinned && a.toplevels.length > 0 && a.toplevels.every(t => !t.mapped))
    // one step under the drawers' verylarge: a squarer pill than a full capsule
    readonly property int pillRadius: Appearance.rounding.large

    // above the bottom bar when the bar sits at the bottom and shows;
    // the bar's own reserve keeps windows clear of both
    readonly property int bottomMargin: Tacit.space.m
        + ((Config.options.bar.show && Config.options.bar.bottom && GlobalStates.barVisible)
            ? Appearance.sizes.baseBarHeight + (WM.compositor === "eswm" ? 3 : 0) : 0)

    implicitWidth: contentRow.implicitWidth + 32
    implicitHeight: dockHeight + bottomMargin + 4

    readonly property Item hitbox: hitArea

    // The pointer's x in the icon row's own (resting) coordinates, -1 away:
    // DockIconButton's magnification bell reads it. Scale transforms do not
    // move layout centres, so the bell is measured against resting centres
    // and cannot jitter as icons grow.
    property real pointerX: -1

    MouseArea {
        id: hitArea
        hoverEnabled: true

        // a handler, not the MouseArea's own moves: the buttons' MouseAreas
        // would take the move events over themselves, stalling the bell
        // exactly on the icons it measures
        HoverHandler {
            onPointChanged: root.pointerX = contentRow.mapFromItem(hitArea, point.position.x, point.position.y).x
            onHoveredChanged: if (!hovered) root.pointerX = -1
        }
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

            // The notch's own surface: same ground (bar material when the bar is
            // shown, dock material otherwise), one step under the drawers'
            // corner token (pillRadius above) — the compositor's frost quad
            // rounds to match. The hairline is the floating drawers'
            // (BarDrawerBackground): without it the pill vanishes into a
            // window of the same ground behind it.
            // the pill's soft shadow, and the glass sheen along its top edge:
            // the floating-dock material the unixporn rices ship (frosted
            // pill, light from above), over the same body colour and corner
            RectangularShadow {
                anchors.fill: parent
                anchors.topMargin: 6
                radius: root.pillRadius
                blur: 22
                offset: Qt.vector2d(0, 6)
                // neutral shadow, as on the notch: the palette tint glows
                // over a saturated wallpaper instead of shading
                color: Qt.rgba(0, 0, 0, 0.35)
                visible: Config.options.dock.showBackground
            }
            Rectangle {
                anchors.fill: parent
                radius: root.pillRadius
                visible: Config.options.dock.showBackground
                color: IslandController.bodyColor
                border.width: 1
                border.color: Appearance.colors.colLayer0Border

                Behavior on color {
                    ColorAnimation {
                        duration: Appearance.animationCurves.expressiveDefaultEffectsDuration
                    }
                }
            }
            Rectangle {
                anchors.fill: parent
                radius: root.pillRadius
                visible: Config.options.dock.showBackground
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0.0; color: ColorUtils.transparentize(Tacit.inkMain, 0.90) }
                    GradientStop { position: 0.45; color: "transparent" }
                }
            }

            RowLayout {
                id: contentRow
                anchors.centerIn: parent
                spacing: Tacit.space.xs

                // Pinned and running apps; an unpinned app whose windows are
                // all minimized moves to the section after the separator
                // (the macOS Dock's right end), so it never shows twice.
                Repeater {
                    model: ScriptModel {
                        values: (TaskbarApps.apps ?? []).filter(a => a.pinned || a.toplevels.length === 0 || a.toplevels.some(t => t.mapped))
                        objectProp: "appId"
                    }

                    DockIconButton {
                        required property var modelData
                        appToplevel: modelData
                        pointerX: root.pointerX
                        screen: root.screen
                        windowHeight: root.implicitHeight
                        Layout.alignment: Qt.AlignVCenter
                    }
                }

                Rectangle {
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: 1
                    implicitHeight: 32
                    visible: root.minimizedApps.length > 0
                    color: ColorUtils.transparentize(Appearance.colors.colLayer0Border, 0.35)
                }

                Repeater {
                    model: ScriptModel {
                        values: root.minimizedApps
                        objectProp: "appId"
                    }

                    DockIconButton {
                        required property var modelData
                        appToplevel: modelData
                        pointerX: root.pointerX
                        screen: root.screen
                        windowHeight: root.implicitHeight
                        Layout.alignment: Qt.AlignVCenter
                    }
                }

            }
        }
    }
}
