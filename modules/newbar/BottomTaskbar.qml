pragma ComponentBehavior: Bound
// The taskbar as a floating rounded rectangle docked to the bottom edge. Shown only
// while the menu bar sits at the top: the bar then carries the notch in
// its centre and the taskbar keeps the bottom edge on its own. (With the
// bar at the bottom the taskbar stays inside it, as in BarStrip.)
// One rounded rectangle (bar.pillRadius corners, Settings > Bar) holds every entry,
// pinned then running, with a simple hairline separator between each
// pair; its width follows its content, so it grows and shrinks as apps
// come and go. The layer window itself never changes size (a resized
// layer surface gets animated by the compositor): it stays full-width
// and fixed-height, the rectangle moves and resizes inside it, and the
// mask is the rectangle alone (plus the bottom-edge hot zone below).
// Hide mode (Settings > Bar > Taskbar hide): never (always shown, the
// pill's height reserved), always (hidden, revealed by hovering the
// bottom edge), smart (hidden while a maximized/fullscreen window is
// focused on this screen, revealed the same way). Hidden, the pill
// slides down out of the window; in the hide modes nothing is reserved,
// so it overlays windows on reveal, as the bar's own hide modes do.
// The pill wears the bar's ground (colBarFrost, the 6 % wash) while the
// bar background is shown, and the dock's solid ground otherwise, so the
// entries stay readable on the wallpaper either way.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.modules.common
import qs.modules.common.functions
import qs.services

Scope {
    id: bottomTaskbar

    Variants {
        model: Quickshell.screens

        LazyLoader {
            id: taskbarLoader
            active: true
            required property ShellScreen modelData

            component: PanelWindow {
                id: stripWin
                screen: taskbarLoader.modelData

                WlrLayershell.namespace: "quickshell:newbar"
                WlrLayershell.layer: WlrLayer.Top
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                // Never-hide reserves the pill's height plus its breathing
                // room so windows start above it and never cover it, as the
                // bar reserves its own edge (on eswm 3px taller). The hide
                // modes reserve nothing: the pill overlays on reveal.
                readonly property string hideMode: Config.options.bar.taskbarHideMode ?? "never"
                readonly property bool focusedMaximizedHere: WM.isFocusedMaximized(stripWin.screen?.name ?? "")
                readonly property bool wantHidden: hideMode === "always"
                    || (hideMode === "smart" && focusedMaximizedHere)
                property bool hotHovered: false
                readonly property bool hidden: wantHidden && !hotHovered
                // Slides the pill down out of the window while hidden; the
                // window itself never moves or resizes.
                property real hideOffset: hidden ? stripWin.implicitHeight : 0

                Behavior on hideOffset {
                    NumberAnimation {
                        duration: stripWin.hidden ? 450 : Appearance.animationCurves.expressiveFastSpatialDuration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: stripWin.hidden ? Appearance.animationCurves.emphasizedDecel : Appearance.animationCurves.expressiveFastSpatial
                    }
                }

                exclusionMode: ExclusionMode.Normal
                exclusiveZone: hideMode === "never"
                    ? Appearance.sizes.baseBarHeight + Tacit.space.s * 2 + (WM.compositor === "eswm" ? 3 : 0) : 0
                color: "transparent"

                anchors {
                    bottom: true
                    left: true
                    right: true
                }
                implicitHeight: Appearance.sizes.baseBarHeight + Tacit.space.s * 2
                // The pill's rect (following its slide), plus a hot zone along
                // the bottom edge while a hide mode wants it hidden: that is
                // what the pointer can reach to reveal it (the mask is the
                // pill alone while shown, as before).
                mask: Region {
                    Region {
                        x: pill.x
                        y: pill.y
                        width: pill.width
                        height: pill.height
                    }
                    Region {
                        y: stripWin.implicitHeight - (stripWin.wantHidden ? Tacit.space.m : 0)
                        width: stripWin.width
                        height: stripWin.wantHidden ? Tacit.space.m : 0
                    }
                }

                HoverHandler {
                    onHoveredChanged: stripWin.hotHovered = hovered
                }

                Rectangle {
                    id: pill
                    x: (stripWin.width - width) / 2
                    y: (stripWin.implicitHeight - height) / 2 + stripWin.hideOffset
                    width: taskRow.shownApps.length > 0 ? taskRow.implicitWidth + Tacit.space.s * 2 : 0
                    height: Appearance.sizes.baseBarHeight
                    radius: Config.options.bar.pillRadius
                    visible: taskRow.shownApps.length > 0
                    color: Config.options.bar.showBackground ? Appearance.colors.colBarFrost : Appearance.colors.colDockSurface
                    border.width: 1
                    border.color: Appearance.colors.colLayer0Border

                    Behavior on width {
                        NumberAnimation {
                            duration: Appearance.animationCurves.expressiveFastSpatialDuration
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: Config.options.bar.pillRadius
                        visible: Config.options.bar.showBackground
                        color: ColorUtils.applyAlpha(Tacit.inkMain, Tacit.wash.action)
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: Config.options.bar.pillRadius
                        visible: Config.options.bar.showBackground && Appearance.colors.colBarVeil.a > 0
                        color: Appearance.colors.colBarVeil
                    }

                    // Pinned apps, then the running ones, each pair split by
                    // one hairline. The row's implicit width is the pill's
                    // content width, so the pill is exactly as wide as its
                    // entries (plus its end padding).
                    RowLayout {
                        id: taskRow
                        anchors.centerIn: parent
                        spacing: 0

                        readonly property var pinnedApps: (TaskbarApps.apps ?? []).filter(a => a.pinned)
                        readonly property var runningApps: (TaskbarApps.apps ?? []).filter(a => !a.pinned && a.toplevels.length > 0)
                        readonly property var shownApps: pinnedApps.concat(runningApps)

                        Repeater {
                            model: ScriptModel {
                                values: taskRow.shownApps
                                objectProp: "appId"
                            }

                            // One entry cell: the separator slot (every entry
                            // but the first) plus the entry itself.
                            Item {
                                id: cell
                                required property var modelData
                                required property int index
                                readonly property bool needsSep: index > 0
                                readonly property real sepSlot: 1 + Tacit.space.xs * 2

                                implicitWidth: (needsSep ? sepSlot : 0) + button.implicitWidth
                                implicitHeight: button.implicitHeight
                                Layout.alignment: Qt.AlignVCenter

                                Rectangle {
                                    visible: cell.needsSep
                                    anchors.left: parent.left
                                    anchors.leftMargin: Tacit.space.xs
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 1
                                    height: 20
                                    color: ColorUtils.transparentize(Appearance.colors.colLayer0Border, 0.5)
                                }

                                BarTaskButton {
                                    id: button
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    appToplevel: cell.modelData
                                    barBottom: true
                                    screen: stripWin.screen
                                    windowHeight: stripWin.implicitHeight
                                    inkMain: Tacit.inkMain
                                    inkSec: Tacit.inkSec
                                    inkFaint: Tacit.inkFaint
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
