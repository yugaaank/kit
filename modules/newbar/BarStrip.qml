pragma ComponentBehavior: Bound
import QtQuick.Controls
import QtQuick.Effects

// The top bar: a full-width strip docked to the top edge, standing in for the notch.
// It follows Tacit Design (design.tacitos.co):
//   Materials - frost (colPanelFrost) lifted by a 6 % wash of the main ink, never a solid grey patch.
//               The frost's amount is Settings > Appearance's see-through (Solid, Frosted, Clear), so
//               the bar, the notch and the panels change look together.
//   Shape     - the panel's corner is Tacit.radius.panel (14); a strip flush to both edges has no free corner
//   Colour    - text is ranked by ink (inkMain, inkSec, inkMeta, inkFaint), never text with opacity
//   Actions   - the right-hand buttons are IconButton from the kit (square at the bar's height, a wash on hover)
//
// Zones: left (workspaces, active window), centre (taskbar app names), right (indicators, control centre, notifications).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import Tacit.Kit as K


Item {
    id: root
    // var, not ShellScreen: the window's screen is unset for a moment at
    // creation, and every read here already guards with ?.name
    required property var screen
    readonly property Item maskItem: barMask
    implicitHeight: Appearance.sizes.baseBarHeight + (hideMode === "always" ? 0 : 8)

                // Pilled style (Settings > Bar): no strip ground; the left and
                // right groups carry their own pill ground, so their inks are
                // the plain Tacit inks on that ground, whatever the wallpaper
                // contrast or the background setting say. The centre keeps the
                // wallpaper-contrast inks (its ground is whatever is behind).
                readonly property bool pilled: Config.options.bar.style === "pilled"
                // Uniform space above/below the pills: inset from the strip's edges;
                readonly property real pillHeight: Appearance.sizes.baseBarHeight - Tacit.space.xs * 2
                readonly property bool barGround: Config.options.bar.showBackground && !root.pilled
                readonly property color leftInkMain: pilled ? Tacit.inkMain : BarContrast.inkMain("left")
                readonly property color leftInkSec: pilled ? Tacit.inkSec : BarContrast.inkSec("left")
                readonly property color centreInkMain: BarContrast.inkMain("center")
                readonly property color centreInkSec: BarContrast.inkSec("center")
                readonly property color centreInkFaint: BarContrast.inkFaint("center")
                readonly property color rightInkMain: pilled ? Tacit.inkMain : BarContrast.inkMain("right")
                readonly property color rightInkSec: pilled ? Tacit.inkSec : BarContrast.inkSec("right")
                readonly property color rightInkMeta: pilled ? Tacit.inkMeta : BarContrast.inkMeta("right")

                // Hide modes, as the drawers' reveal: always
                // shown; hover only at the top edge; smart hidden while a
                // maximized/fullscreen window is focused here. Any open
                // drawer holds the strip up - they hang off its buttons.
                readonly property string hideMode: Config.options.bar.hideMode
                readonly property bool focusedMaximizedHere: WM.isFocusedMaximized(screen?.name ?? "")
                readonly property bool anyDrawerOpen: GlobalStates.volumeOpen || GlobalStates.networkOpen
                    || GlobalStates.batteryOpen || GlobalStates.brightnessOpen || GlobalStates.trayOpen
                    || GlobalStates.sidebarRightOpen || GlobalStates.notificationCenterOpen
                property bool hotHovered: false
                readonly property bool barHidden: hideMode === "hover"
                    ? (!hotHovered && !anyDrawerOpen)
                    : hideMode === "smart" ? (focusedMaximizedHere && !hotHovered && !anyDrawerOpen) : false

                Binding {
                    target: GlobalStates
                    property: "barVisible"
                    value: !root.barHidden
                }

                // the window's input area: the strip, plus the hot zone
                // below it in the hide modes (maskItem follows the window)
                Item {
                    id: barMask
                    anchors.fill: parent
                }
                HoverHandler {
                    onHoveredChanged: root.hotHovered = hovered
                }

                // Everything visual, slid up out of the window when hidden:
                // the window never resizes (a layer surface that resizes gets
                // animated by the compositor), the content moves inside it.
                Item {
                    id: barContent
                    // docked top, or bottom when the bar sits at the bottom
                    anchors.top: Config.options.bar.bottom ? undefined : parent.top
                    anchors.bottom: Config.options.bar.bottom ? parent.bottom : undefined
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: Appearance.sizes.baseBarHeight
                    // a margin, not y: anchored, y is the anchor's to manage.
                    // Hidden slides the strip out through the docked edge's
                    // opposite side: up off the top bar, down off the bottom.
                    anchors.topMargin: Config.options.bar.bottom ? 0 : (root.barHidden ? -Appearance.sizes.baseBarHeight : 0)
                    anchors.bottomMargin: Config.options.bar.bottom ? (root.barHidden ? -Appearance.sizes.baseBarHeight : 0) : 0

                    Behavior on anchors.topMargin {
                        NumberAnimation {
                            duration: root.barHidden ? 450 : Appearance.animationCurves.expressiveFastSpatialDuration
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: root.barHidden ? Appearance.animationCurves.emphasizedDecel : Appearance.animationCurves.expressiveFastSpatial
                        }
                    }
                    Behavior on anchors.bottomMargin {
                        NumberAnimation {
                            duration: root.barHidden ? 450 : Appearance.animationCurves.expressiveFastSpatialDuration
                            easing.type: Easing.BezierSpline
                            easing.bezierCurve: root.barHidden ? Appearance.animationCurves.emphasizedDecel : Appearance.animationCurves.expressiveFastSpatial
                        }
                    }

                // The ground: the frost wearing the colour scheme (colBarFrost), then the main ink
                // at the wash's 6 % over it. The wash is drawn rather than mixed so the picture's
                // hue still comes through.
                Rectangle {
                    id: strip
                    anchors.fill: parent
                    color: root.barGround ? Appearance.colors.colBarFrost : "transparent"
                }
                Rectangle {
                    anchors.fill: parent
                    visible: root.barGround
                    color: ColorUtils.applyAlpha(Tacit.inkMain, Tacit.wash.action)
                }
                // Clear's blur arrives at full strength and so do the picture's colours. The veil
                // takes the colour out of them and leaves the picture in place (Clear only).
                Rectangle {
                    anchors.fill: parent
                    visible: root.barGround && Appearance.colors.colBarVeil.a > 0
                    color: Appearance.colors.colBarVeil
                }
                // The docked bar's depth cue (Apple's material separator):
                // one hairline on its free edge. No shadow or sheen - those
                // are for floating surfaces; a flush bar separates by its
                // material and this line alone.
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    y: Config.options.bar.bottom ? 0 : Appearance.sizes.baseBarHeight - 1
                    height: 1
                    visible: root.barGround
                    color: Appearance.colors.colLayer0Border
                }

                // No-background readability: a soft gradient behind each zone, dark where
                // the wallpaper there is dark (light ink), light where it is light (dark
                // ink) — enough edge for glyphs without bringing the surface back.
                Repeater {
                    model: ["left", "center", "right"]

                    delegate: Rectangle {
                        id: zoneScrim
                        required property string modelData
                        required property int index
                        // Pilled: the outer zones have their own pill ground; only the
                        // centre (no ground of its own) keeps the readability scrim.
                        visible: (root.pilled ? (modelData === "center" && !Config.options.bar.showBackground)
                            : !Config.options.bar.showBackground) && Config.options.bar.showShadow
                        x: parent.width * index / 3
                        width: parent.width / 3
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom

                        readonly property color scrim: BarContrast.isLight(modelData) ? Qt.rgba(1, 1, 1, 0.45) : Qt.rgba(0, 0, 0, 0.5)

                        gradient: Gradient {
                            // strong at the docked edge, fading into the
                            // screen: down from a top bar, up from a bottom one
                            GradientStop { position: 0.0; color: Config.options.bar.bottom ? "transparent" : zoneScrim.scrim }
                            GradientStop { position: 0.6; color: Qt.rgba(zoneScrim.scrim.r, zoneScrim.scrim.g, zoneScrim.scrim.b, zoneScrim.scrim.a * 0.55) }
                            GradientStop { position: 1.0; color: Config.options.bar.bottom ? zoneScrim.scrim : "transparent" }
                        }
                    }
                }

                // Three equal zones. Each takes a third of the width, so the centre stays the
                // centre of the screen whatever the outer zones carry.
                RowLayout {
                    anchors {
                        fill: parent
                        leftMargin: Tacit.space.m
                        rightMargin: Tacit.space.s
                    }
                    spacing: 0

                    // --- Left: workspaces, then the active window ---
                    Item {
                        id: leftZone
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        // Pilled style: the group's own ground, width following its
                        // content, inset from the strip's top and bottom edges by
                        // Tacit.space.xs (buttons shrink to the pill's height).
                        Rectangle {
                            visible: root.pilled
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: leftRow.implicitWidth > 0 ? leftRow.implicitWidth + Tacit.space.m * 2 : 0
                            height: root.pillHeight
                            radius: Config.options.bar.pillRadius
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
                        }

                        RowLayout {
                            id: leftRow
                            anchors {
                                left: parent.left
                                leftMargin: root.pilled ? Tacit.space.m : 0
                                verticalCenter: parent.verticalCenter
                            }
                            spacing: Tacit.space.m

                            // Placeholder: a circle mark that opens the app launcher.
                            // The launcher is the supershell launcher now
                            // (modules/ii/superLauncher); the shell's workspace grid
                            // is Super+Tab's own window, beside it in Overview.qml.
                            BarActionButton {
                                id: circlePlaceholderButton
                                buttonHeight: root.pilled ? root.pillHeight : Appearance.sizes.baseBarHeight
                                // The right-hand buttons' ink, so its hover wash matches
                                // theirs even when the zones contrast differently.
                                ink: root.rightInkMain
                                barBottom: Config.options.bar.bottom
                                symbol: "ring"
                                label: Translation.tr("App launcher")
                                onActivated: {
                                    GlobalStates.searchKind = "launcher";
                                    GlobalStates.searchQuery = "";
                                    GlobalStates.searchOpen = !GlobalStates.searchOpen;
                                }
                            }

                            Row {
                                id: workspaceRow
                                spacing: Tacit.space.xs

                                // Only the workspaces that hold a window; the one in use is always
                                // listed too, so the bar still says where you are after switching to
                                // an empty workspace.
                                readonly property var shownWorkspaces: {
                                    const activeId = WM.activeWorkspaceForMonitor(root.screen?.name)?.id ?? -1;
                                    return WM.workspaces
                                        .filter(ws => ws.id === activeId || WM.windowList.some(w => w.workspaceId === ws.id))
                                        .sort((a, b) => a.id - b.id);
                                }

                                Repeater {
                                    model: workspaceRow.shownWorkspaces

                                    Item {
                                        id: chip
                                        required property var modelData
                                        readonly property bool active: modelData.id === (WM.activeWorkspaceForMonitor(root.screen?.name)?.id ?? -1)

                                        width: Math.max(20, number.implicitWidth + 10)
                                        height: 20

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: height / 2
                                            color: chip.active ? root.leftInkMain
                                                : hover.hovered ? ColorUtils.applyAlpha(root.leftInkMain, Tacit.wash.hoverSmall)
                                                : "transparent"
                                        }

                                        BarText {
                                            id: number
                                            anchors.centerIn: parent
                                            text: String(chip.modelData.id)
                                            color: chip.active ? BarContrast.onInkMain("left") : root.leftInkSec
                                            font.family: Tacit.font.main
                                            font.pixelSize: 12
                                            font.weight: chip.active ? Tacit.weight.medium : Tacit.weight.regular
                                        }

                                        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                                        TapHandler { onTapped: WM.switchWorkspace(chip.modelData.id) }
                                    }
                                }
                            }

                            // The focused window's name: one line, elided, capped so a long
                            // title never crowds the clock. Back to the app or Desktop when
                            // nothing is focused.
                            Item {
                                id: activeWindowItem
                                readonly property var toplevel: ToplevelManager.activeToplevel
                                readonly property string name: toplevel?.title || toplevel?.appId || Translation.tr("Desktop")
                                implicitWidth: Math.min(title.implicitWidth, 240)
                                implicitHeight: title.implicitHeight

                                BarText {
                                    id: title
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.min(implicitWidth, 240)
                                    text: activeWindowItem.name
                                    elide: Text.ElideRight
                                    color: root.leftInkMain
                                    font.family: Tacit.font.main
                                    font.pixelSize: Tacit.size.meta
                                    // the frontmost app's name reads bold, as
                                    // macOS's app menu does (the-menu-bar.md)
                                    font.weight: Tacit.weight.medium
                                }
                            }
                        }
                    }

                    // --- Centre: the taskbar — app names as text at bar height,
                    // centred on the screen by the three equal zones. Pinned and
                    // running apps (minimized included, as a taskbar keeps them);
                    // BarTaskButton carries the click states: focus/restore,
                    // minimize the focused window, the Dock menu.
                    // Only with the bar at the bottom: at the top the notch
                    // takes the centre (single with the bar) and the taskbar
                    // keeps the bottom edge (BottomTaskbar.qml).
                    Item {
                        id: centreZone
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: Config.options.bar.showTaskbarIcons

                        RowLayout {
                            id: centreRow
                            anchors.centerIn: parent
                            spacing: Tacit.space.xs
                            visible: Config.options.bar.bottom

                            readonly property var pinnedApps: (TaskbarApps.apps ?? []).filter(a => a.pinned)
                            readonly property var runningApps: (TaskbarApps.apps ?? []).filter(a => !a.pinned && a.toplevels.length > 0)

                            // Pinned apps, then a hairline, then the running
                            // ones (the Dock's own split): pinned-but-closed
                            // apps keep their place, running-only apps follow.
                            Repeater {
                                model: ScriptModel {
                                    values: centreRow.pinnedApps
                                    objectProp: "appId"
                                }

                                BarTaskButton {
                                    required property var modelData
                                    appToplevel: modelData
                                    reportDock: Config.options.bar.bottom
                                    barBottom: Config.options.bar.bottom
                                    screen: root.screen
                                    windowHeight: root.implicitHeight
                                    inkMain: root.centreInkMain
                                    inkSec: root.centreInkSec
                                    inkFaint: root.centreInkFaint
                                    Layout.alignment: Qt.AlignVCenter
                                }
                            }

                            Rectangle {
                                Layout.alignment: Qt.AlignVCenter
                                implicitWidth: 1
                                implicitHeight: 20
                                visible: centreRow.pinnedApps.length > 0
                                    && centreRow.runningApps.length > 0
                                color: ColorUtils.transparentize(Appearance.colors.colLayer0Border, 0.5)
                            }

                            Repeater {
                                model: ScriptModel {
                                    values: centreRow.runningApps
                                    objectProp: "appId"
                                }

                                BarTaskButton {
                                    required property var modelData
                                    appToplevel: modelData
                                    reportDock: Config.options.bar.bottom
                                    barBottom: Config.options.bar.bottom
                                    screen: root.screen
                                    windowHeight: root.implicitHeight
                                    inkMain: root.centreInkMain
                                    inkSec: root.centreInkSec
                                    inkFaint: root.centreInkFaint
                                    Layout.alignment: Qt.AlignVCenter
                                }
                            }
                        }
                    }

                    // --- Right: indicators, actions, then the control button ---
                    Item {
                        id: rightZone
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        // Pilled style: the group's own ground (see the left pill).
                        Rectangle {
                            visible: root.pilled
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: rightRow.implicitWidth > 0 ? rightRow.implicitWidth + Tacit.space.m * 2 : 0
                            height: root.pillHeight
                            radius: Config.options.bar.pillRadius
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
                        }

                        RowLayout {
                            id: rightRow
                            anchors {
                                right: parent.right
                                rightMargin: root.pilled ? Tacit.space.m : 0
                                verticalCenter: parent.verticalCenter
                            }
                            spacing: Tacit.space.xs

                            // --- Indicators ---
                            BarActionButton {
                                id: trayButton
                                buttonHeight: root.pilled ? root.pillHeight : Appearance.sizes.baseBarHeight
                                show: Config.options.bar.showTrayButton
                                ink: root.rightInkMain
                                barBottom: Config.options.bar.bottom
                                symbol: "expand_more"
                                label: Translation.tr("System tray")
                                active: GlobalStates.trayOpen
                                onActivated: GlobalStates.trayOpen = !GlobalStates.trayOpen
                            }
                            Item {
                                id: batteryButton
                                visible: Config.options.bar.showBatteryButton && Battery.available
                                Layout.alignment: Qt.AlignVCenter
                                implicitWidth: Math.max(Appearance.sizes.baseBarHeight, batteryRow.implicitWidth + Tacit.space.m)
                                implicitHeight: root.pilled ? root.pillHeight : Appearance.sizes.baseBarHeight
                                readonly property bool showBatteryPercent: Config.options.bar.showBatteryPercentage && Battery.available
                                activeFocusOnTab: true
                                Accessible.role: Accessible.Button
                                Accessible.name: Battery.available ? Translation.tr("Battery %1%").arg(Math.round(Battery.percentage * 100)) : Translation.tr("Battery")
                                Keys.onReturnPressed: GlobalStates.batteryOpen = !GlobalStates.batteryOpen
                                Keys.onSpacePressed: GlobalStates.batteryOpen = !GlobalStates.batteryOpen

                                HoverHandler { id: batteryHover }

                                Rectangle {
                                    anchors.fill: parent
                                    radius: height / 2
                                    color: GlobalStates.batteryOpen
                                        ? ColorUtils.applyAlpha(root.rightInkMain, Tacit.wash.action)
                                        : (batteryHover.hovered || batteryButton.activeFocus) ? ColorUtils.applyAlpha(root.rightInkMain, Tacit.wash.hoverSmall)
                                        : "transparent"
                                }

                                Row {
                                    id: batteryRow
                                    spacing: 4
                                    anchors.centerIn: parent

                                    K.Symbol {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: Battery.iconName()
                                        size: 18
                                        color: root.rightInkMain
                                        filled: !Config.options.bar.showBackground
                                        layer.enabled: !Config.options.bar.showBackground && Config.options.bar.showShadow
                                        layer.effect: MultiEffect {
                                            shadowEnabled: true
                                            shadowColor: root.rightInkMain.hslLightness > 0.5 ? Qt.rgba(0, 0, 0, 0.85) : Qt.rgba(1, 1, 1, 0.85)
                                            shadowBlur: 0.75
                                            shadowHorizontalOffset: 0
                                            shadowVerticalOffset: 2
                                        }
                                    }

                                    BarText {
                                        visible: batteryButton.showBatteryPercent
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: `${Math.round(Battery.percentage * 100)}%`
                                        color: root.rightInkSec
                                        font.family: Tacit.font.main
                                        font.pixelSize: Tacit.size.meta
                                        font.weight: Tacit.weight.regular
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: GlobalStates.batteryOpen = !GlobalStates.batteryOpen
                                }
                                PopupToolTip {
                                    anchorEdges: root.bottom ? Edges.Top : Edges.Bottom
                                    extraVisibleCondition: batteryHover.hovered || batteryButton.activeFocus
                                    text: Battery.available ? Translation.tr("Battery %1%").arg(Math.round(Battery.percentage * 100)) : Translation.tr("Battery")
                                }
                            }
                            BarActionButton {
                                id: networkButton
                                buttonHeight: root.pilled ? root.pillHeight : Appearance.sizes.baseBarHeight
                                show: Config.options.bar.showNetworkButton
                                ink: root.rightInkMain
                                barBottom: Config.options.bar.bottom
                                symbol: "wifi"
                                label: Translation.tr("Network")
                                active: GlobalStates.networkOpen
                                onActivated: GlobalStates.networkOpen = !GlobalStates.networkOpen
                            }
                            BarActionButton {
                                id: volumeButton
                                buttonHeight: root.pilled ? root.pillHeight : Appearance.sizes.baseBarHeight
                                show: Config.options.bar.showVolumeButton
                                ink: root.rightInkMain
                                barBottom: Config.options.bar.bottom
                                symbol: "volume"
                                label: Translation.tr("Volume")
                                active: GlobalStates.volumeOpen
                                onActivated: GlobalStates.volumeOpen = !GlobalStates.volumeOpen
                            }
                            BarActionButton {
                                id: brightnessButton
                                buttonHeight: root.pilled ? root.pillHeight : Appearance.sizes.baseBarHeight
                                show: Config.options.bar.showBrightnessButton
                                ink: root.rightInkMain
                                barBottom: Config.options.bar.bottom
                                symbol: "brightness"
                                label: Translation.tr("Brightness")
                                active: GlobalStates.brightnessOpen
                                onActivated: GlobalStates.brightnessOpen = !GlobalStates.brightnessOpen
                            }

                            // The Control panel: the same surface SUPER + N reaches
                            // (quickshell:sidebarRightToggle -> GlobalStates.sidebarRightOpen).
                            BarActionButton {
                                id: controlButton
                                buttonHeight: root.pilled ? root.pillHeight : Appearance.sizes.baseBarHeight
                                show: Config.options.bar.showControlButton
                                ink: root.rightInkMain
                                barBottom: Config.options.bar.bottom
                                symbol: "tune"
                                label: Translation.tr("Control panel")
                                active: GlobalStates.sidebarRightOpen
                                onActivated: GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen
                            }

                            // Notifications last: its arrivals hang off this end of the bar,
                            // and its badge counts what has not been read yet.
                            BarActionButton {
                                id: notifButton
                                buttonHeight: root.pilled ? root.pillHeight : Appearance.sizes.baseBarHeight
                                show: Config.options.bar.showNotificationsButton
                                ink: root.rightInkMain
                                barBottom: Config.options.bar.bottom
                                symbol: Notifications.unread > 0 ? "bell-ring" : "bell"
                                badge: Notifications.unread
                                label: Notifications.unread > 0 ? Translation.tr("Notifications (%1 unread)").arg(Notifications.unread) : Translation.tr("Notifications")
                                active: GlobalStates.notificationCenterOpen
                                onActivated: GlobalStates.notificationCenterOpen = !GlobalStates.notificationCenterOpen
                            }

                        }
                    }
                }
                }

                // The control panel hangs off the button: publish where the button is, on the
                // screen the panel will open on. SidebarRight centres its window on this, so the
                // button is the panel's centre wherever the bar lays out its right-hand zone.
                function publishAnchor(key, button) {
                    if (root.screen?.name !== WM.focusedMonitor?.name)
                        return;
                    // Before the first layout a button has no size, and mapToGlobal returns a
                    // corner that left the notification popup under the bar's left group.
                    if (button.width <= 0 || button.height <= 0)
                        return;
                    const c = button.mapToGlobal(button.width / 2, button.height / 2);
                    GlobalStates[key] = { x: c.x, screen: root.screen?.name ?? "" };
                }

                Connections {
                    target: GlobalStates
                    function onSidebarRightOpenChanged() {
                        if (GlobalStates.sidebarRightOpen)
                            root.publishAnchor("controlPanelAnchor", controlButton);
                    }
                    function onVolumeOpenChanged() {
                        if (GlobalStates.volumeOpen)
                            root.publishAnchor("volumeAnchor", volumeButton);
                    }
                    function onNetworkOpenChanged() {
                        if (GlobalStates.networkOpen)
                            root.publishAnchor("networkAnchor", networkButton);
                    }
                    function onBatteryOpenChanged() {
                        if (GlobalStates.batteryOpen)
                            root.publishAnchor("batteryAnchor", batteryButton);
                    }
                    function onBrightnessOpenChanged() {
                        if (GlobalStates.brightnessOpen)
                            root.publishAnchor("brightnessAnchor", brightnessButton);
                    }
                    function onTrayOpenChanged() {
                        if (GlobalStates.trayOpen)
                            root.publishAnchor("trayAnchor", trayButton);
                    }
                    function onNotificationCenterOpenChanged() {
                        if (GlobalStates.notificationCenterOpen)
                            root.publishAnchor("notificationAnchor", notifButton);
                    }
                }
                Connections {
                    target: controlButton
                    function onXChanged() { root.publishAnchor("controlPanelAnchor", controlButton) }
                    function onWidthChanged() { root.publishAnchor("controlPanelAnchor", controlButton) }
                }
                Connections {
                    target: volumeButton
                    function onXChanged() { root.publishAnchor("volumeAnchor", volumeButton) }
                    function onWidthChanged() { root.publishAnchor("volumeAnchor", volumeButton) }
                }
                Connections {
                    target: networkButton
                    function onXChanged() { root.publishAnchor("networkAnchor", networkButton) }
                    function onWidthChanged() { root.publishAnchor("networkAnchor", networkButton) }
                }
                Connections {
                    target: batteryButton
                    function onXChanged() { root.publishAnchor("batteryAnchor", batteryButton) }
                    function onWidthChanged() { root.publishAnchor("batteryAnchor", batteryButton) }
                }
                Connections {
                    target: brightnessButton
                    function onXChanged() { root.publishAnchor("brightnessAnchor", brightnessButton) }
                    function onWidthChanged() { root.publishAnchor("brightnessAnchor", brightnessButton) }
                }
                Connections {
                    target: trayButton
                    function onXChanged() { root.publishAnchor("trayAnchor", trayButton) }
                    function onWidthChanged() { root.publishAnchor("trayAnchor", trayButton) }
                }
                Connections {
                    target: notifButton
                    function onXChanged() { root.publishAnchor("notificationAnchor", notifButton) }
                    function onWidthChanged() { root.publishAnchor("notificationAnchor", notifButton) }
                }
                // A transient popup arrives without opening the centre, so refresh the anchor on
                // arrival too; otherwise the popup lands wherever the last geometry change left it.
                Connections {
                    target: Notifications
                    function onPopupListChanged() {
                        if (Notifications.popupList.length > 0)
                            root.publishAnchor("notificationAnchor", notifButton);
                    }
                }
}
