import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell.Io
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Tacit.Kit

Scope {
    id: root
    // The window hugs the content's measure: seven action-height cells (the secondary row)
    // with their gaps, plus the body's two paddings. Update together with the content's
    // own paddings (SidebarRightContent's sidebarPadding) and togglesWidth.
    property int sidebarWidth: Kit.tokens.height.action * 7 + Kit.tokens.space.s * 6 + Kit.tokens.space.l * 2
    readonly property bool centerOnly: Config.options.bar.layouts.leftLayout.length === 0 && Config.options.bar.layouts.rightLayout.length === 0 && !Config.options.bar.vertical

    PanelWindow {
        id: panelWindow

        readonly property bool animatedEntrance: WM.compositor !== "hyprland"
        property bool reallyVisible: false
        // Keeping the panel built waits until the shell has settled, so building it does not
        // block the first bar frames.
        property bool settled: false
        Timer {
            interval: 5000
            running: true
            onTriggered: panelWindow.settled = true
        }
        visible: reallyVisible
        // The monitor in use when the panel was opened; fixed until the next open so a
        // focus change does not carry the open panel to another screen.
        property var openScreen: null
        screen: openScreen

        Component.onCompleted: reallyVisible = GlobalStates.sidebarRightOpen

        Connections {
            target: GlobalStates
            function onSidebarRightOpenChanged() {
                if (GlobalStates.sidebarRightOpen) {
                    // only while it is down: opened again during the exit slide it stays where it is, since
                    // moving a mapped layer surface would carry it out from under the pointer
                    if (!panelWindow.reallyVisible)
                        panelWindow.openScreen = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? null;
                    closeAnimTimer.stop();
                    panelWindow.reallyVisible = true;
                    // Opened again during the exit slide, `visible` never changes, and a click-away has emptied the grab
                    GlobalFocusGrab.addDismissable(panelWindow);
                } else {
                    // The shell owns the exit slide on every compositor now (Hyprland's
                    // layer animation is off for this namespace), so always let it finish.
                    closeAnimTimer.restart();
                }
            }
        }

        Timer {
            id: closeAnimTimer
            // Matches the entrance's close duration (450, below); a little extra
            // would only keep the window a moment later, never empty the mask.
            interval: 450
            onTriggered: panelWindow.reallyVisible = false
        }

        function hide() {
            GlobalStates.sidebarRightOpen = false;
        }

        onVisibleChanged: {
            if (visible) {
                GlobalFocusGrab.addDismissable(panelWindow);
            } else {
                GlobalFocusGrab.removeDismissable(panelWindow);
            }
        }

        Connections {
            target: GlobalFocusGrab
            function onDismissed() {
                panelWindow.hide();
            }
        }

        exclusiveZone: 0
        // Bar shown at the top: hangs from the strip's underside, centred on the control
        // button, and drops down out of it. Bar at the bottom: rises above the strip.
        // Bar off: returns to the pre-bar bottom-right corner and rises up.
        readonly property bool barShown: Config.options.bar.show
        readonly property bool floating: barShown && (!Config.options.bar.showBackground || Config.options.bar.style === "pilled" || Config.options.bar.drawerStyle !== "attached")
        readonly property int cove: floating ? 0 : 12
        // the one float gap (Tacit.space.m, as the dock's bottomMargin):
        // every floating surface hangs the same distance off its edge
        readonly property int topGap: floating ? Tacit.space.m : 0
        // Bar at the bottom: the panel rises above the strip instead of
        // hanging from its underside (+3px on eswm, as the reserve does);
        // the window grows by that band so the slide mirrors the top's.
        readonly property bool atBottom: barShown && Config.options.bar.bottom
        readonly property int barOffset: atBottom ? Appearance.sizes.baseBarHeight + (WM.compositor === "eswm" ? 3 : 0) : 0
        implicitWidth: sidebarWidth + cove
        // The button's centre, published by the bar. Fall back to the right edge when opened by
        // a keybind before any bar has published it.
        readonly property real anchorX: {
            const a = GlobalStates.controlPanelAnchor;
            return a && a.screen === screen?.name ? a.x
                : (screen?.x ?? 0) + (screen?.width ?? 1920) - implicitWidth / 2 - 16;
        }
        // What the panel may never exceed. Bar on: screen minus the bar band. Bar off: screen
        // minus the notch's reserve, so the panel and notch never fight for the same space.
        readonly property real panelMaxHeight: barShown
            ? (screen?.height ?? 1080) - Appearance.sizes.baseBarHeight - cove - topGap
            : (screen?.height ?? 1080) - (Config.options.island.reservedHeight + Config.options.island.topMargin) - cove
        // Constant, like the notch's window: a layer surface cannot animate a resize, so the
        // window is as tall as the panel can ever get and the panel animates inside it. The
        // mask keeps the empty part click-through.
        implicitHeight: panelMaxHeight + cove + topGap + barOffset
        // The click area is the part of the panel still inside the window. It is its own item
        // because a slide is a transform on entranceWrapper, and the mask must never leave the
        // surface.
        mask: Region {
            item: maskBox
        }

        // Click-away on compositors without a focus grab (eswm): a clear
        // full-screen catcher with holes over the panel and the bar strip
        // (the notch's awayCatcher, Island.qml), so a press outside puts
        // the panel away and a press on a bar button still reaches it
        // (GlobalStates' exclusivity then closes this one). On Hyprland
        // the grab owns dismissal and this stays unmapped.
        PanelWindow {
            id: awayCatcher
            screen: panelWindow.screen
            visible: panelWindow.animatedEntrance && GlobalStates.sidebarRightOpen
            WlrLayershell.namespace: "quickshell:sidebarRightAway"
            WlrLayershell.layer: panelWindow.WlrLayershell.layer
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            color: "transparent"
            mask: Region {
                width: awayCatcher.width
                height: awayCatcher.height
                Region {
                    x: panelWindow.barShown ? panelWindow.margins.left : awayCatcher.width - maskBox.width
                    y: panelWindow.atBottom ? awayCatcher.height - maskBox.height
                        : (panelWindow.barShown ? panelWindow.margins.top : awayCatcher.height - maskBox.height)
                    width: maskBox.width
                    height: maskBox.height
                    intersection: Intersection.Subtract
                }
                Region {
                    x: 0
                    y: panelWindow.atBottom ? awayCatcher.height - Appearance.sizes.baseBarHeight : 0
                    width: awayCatcher.width
                    height: Appearance.sizes.baseBarHeight
                    intersection: Intersection.Subtract
                }
            }
            MouseArea {
                anchors.fill: parent
                onPressed: panelWindow.hide()
            }
        }
        WlrLayershell.namespace: "quickshell:sidebarRight"
        // under a fullscreen window the Top layer is buried: the panel took the keyboard unseen. Overlay while open there
        readonly property bool overFullscreen: WM.fullscreenOnMonitor(Hyprland.monitorFor(panelWindow.screen)?.name)
        WlrLayershell.layer: GlobalStates.sidebarRightOpen && panelWindow.overFullscreen ? WlrLayer.Overlay : WlrLayer.Top
        // Exclusive while open, not OnDemand: the panel opens by key or click and must take the
        // keys at once. OnDemand only focuses after a click on the surface itself, so on a
        // spec-literal compositor (eswm) typing landed in the window behind; Hyprland's focus
        // grab masked that. Esc and click-away above are the way out, as taking keys requires.
        WlrLayershell.keyboardFocus: GlobalStates.sidebarRightOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        color: "transparent"

        anchors {
            left: barShown
            top: barShown && !atBottom
            right: !barShown
            bottom: !barShown || atBottom
        }
        // Bar shown: centre on the button, held inside the screen edges. Bar off: flush in the
        // bottom-right corner.
        margins.left: barShown ? Math.max((screen?.x ?? 0) + 16,
            Math.min(panelWindow.anchorX - implicitWidth / 2,
                     (screen?.x ?? 0) + (screen?.width ?? 1920) - implicitWidth - 16))
            - (screen?.x ?? 0) : 0

        Item {
            anchors.fill: parent

            Item {
                id: maskBox
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: (panelWindow.barShown && !panelWindow.atBottom) ? parent.top : undefined
                anchors.bottom: (panelWindow.barShown && !panelWindow.atBottom) ? undefined : parent.bottom
                height: Math.max(0, Math.min(entranceWrapper.contentHeight * (1 - entranceWrapper.offsetScale), parent.height))
            }

            Item {
                id: entranceWrapper
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: (panelWindow.barShown && !panelWindow.atBottom) ? parent.top : undefined
                anchors.bottom: (panelWindow.barShown && !panelWindow.atBottom) ? undefined : parent.bottom
                clip: true

                readonly property bool open: GlobalStates.sidebarRightOpen
                readonly property real contentHeight: (sidebarContentLoader.item?.implicitHeight ?? 0) + panelWindow.cove + (panelWindow.barShown ? panelWindow.topGap : 0) + panelWindow.barOffset
                // Bar at the top: the panel drops out of the bar. Bar at the
                // bottom: it rises out of the strip. Bar off: it rises from
                // the bottom edge.
                // The notch's asymmetric motion (IslandContent's geometry): a
                // spatial spring opening from the edge it hangs from, a
                // decelerated close, and the same slight swell - still no
                // fade (blur would pop mid-way).
                property real offsetScale: open ? 0 : 1
                height: contentHeight
                anchors.topMargin: (panelWindow.barShown && !panelWindow.atBottom) ? -entranceWrapper.contentHeight * entranceWrapper.offsetScale : 0
                anchors.bottomMargin: panelWindow.atBottom ? panelWindow.barOffset - entranceWrapper.contentHeight * entranceWrapper.offsetScale
                    : (panelWindow.barShown ? 0 : entranceWrapper.contentHeight * entranceWrapper.offsetScale)
                transformOrigin: (panelWindow.barShown && !panelWindow.atBottom) ? Item.Top : Item.Bottom
                scale: 1 - offsetScale * 0.04

                Behavior on offsetScale {
                    NumberAnimation {
                        duration: entranceWrapper.open ? Appearance.animationCurves.expressiveFastSpatialDuration : 450
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: entranceWrapper.open ? Appearance.animationCurves.expressiveFastSpatial : Appearance.animationCurves.emphasizedDecel
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: (mouse) => { mouse.accepted = true }
                    z: -1
                }

                Loader {
                    id: sidebarContentLoader
                    // The body sits flush in the corner; the coves are drawn by the DockedRect
                    // inside SidebarRightContent.qml.
                    active: panelWindow.reallyVisible || (panelWindow.settled && Config?.options.sidebar.keepRightSidebarLoaded)
                    anchors {
                        left: parent.left
                        right: parent.right
                        leftMargin: panelWindow.cove
                    }
                    // Position explicitly (never anchor to bottom/top): anchoring to the
                    // screen-sized wrapper stretched the loaded item to window height on a
                    // bar toggle, and the stretch persisted. y keeps it at the bar underside
                    // when the bar is on, or at the bottom edge when off.
                    y: panelWindow.atBottom ? Math.max(0, parent.height - panelWindow.topGap - (item?.implicitHeight ?? 0))
                        : (panelWindow.barShown ? panelWindow.topGap : Math.max(0, panelWindow.height - (item?.implicitHeight ?? 0)))
                    // No Behavior here: the content animates its own height and the panel follows
                    // frame by frame.
                    height: item?.implicitHeight ?? 0

                    focus: GlobalStates.sidebarRightOpen
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Escape) {
                            panelWindow.hide();
                        }
                    }

                    sourceComponent: SidebarRightContent {
                        // barShown follows Config directly inside the component.
                    }
                }
            }
        }

        IpcHandler {
            target: "sidebarRight"

            function toggle(): void {
                GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
            }

            function close(): void {
                GlobalStates.sidebarRightOpen = false;
            }

            function open(): void {
                GlobalStates.sidebarRightOpen = true;
            }

            // the panel on its sound section
            function openSound(): void {
                GlobalStates.sidebarRightSection = "showAudioOutputDialog";
                GlobalStates.sidebarRightOpen = true;
            }
        }

        CompositorGlobalShortcut {
            name: "sidebarRightToggle"
            description: "Toggles right sidebar on press"

            onPressed: {
                GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
            }
        }
        CompositorGlobalShortcut {
            name: "sidebarRightOpen"
            description: "Opens right sidebar on press"

            onPressed: {
                GlobalStates.sidebarRightOpen = true;
            }
        }
        CompositorGlobalShortcut {
            name: "sidebarRightClose"
            description: "Closes right sidebar on press"

            onPressed: {
                GlobalStates.sidebarRightOpen = false;
            }
        }
    }
}