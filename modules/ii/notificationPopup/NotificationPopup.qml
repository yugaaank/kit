import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Hyprland

/**
 * What happened. Bar shown: a panel hanging from the strip at the right-hand end, in the
 * bar's material (under a top bar, over a bottom one). Bar off: a panel flush in its
 * configured corner (pre-bar), in the panel frost.
 *
 *   arrivals   rows drop out of the corner as notifications come, and leave on their own
 *   centre     hover the panel 300ms, or click a row's edge or the bar's bell: the panel
 *              grows into the notification centre - every notification, silent, clear -
 *              sized to its rows, capped at 55% of the screen, then it scrolls. The pointer
 *              leaving closes it 100ms later; so does Esc.
 *
 * Same edge, same topic: the corner where notifications arrive is the door to their archive,
 * and the bar's bell button is the other door.
 */
Scope {
    id: notificationPopup

    // The window exists only while something shows here, and while it folds away: an empty window kept a renderer of
    // its own (39-77 MB on a 1080p test computer, 2026-11-04).
    readonly property bool showing: GlobalStates.notificationCenterOpen || Notifications.popupList.length > 0
    property bool folding: false

    LazyLoader {
        active: !GlobalStates.screenLocked && (notificationPopup.showing || notificationPopup.folding)

        PanelWindow {
            id: root
            visible: true
            screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? null

            // Bar shown: hangs from the strip at the right end (below a top bar, above a
            // bottom one). Bar off: sits in the configured corner as before.
            readonly property bool barShown: Config.options.bar.show
            // The drawers' floating case (SystemDrawer): no bar ground, the pilled style,
            // or a floating drawer style - the panel then stands off the strip on its own
            // rounded rectangle, with the one float gap.
            readonly property bool barFloating: !Config.options.bar.showBackground
                || Config.options.bar.style === "pilled" || Config.options.bar.drawerStyle !== "attached"
            property string position: {
                if (barShown) return Config.options.bar.bottom ? "bottom_right" : "top_right";
                const raw = Config.options.notifications.position ?? "top_right"
                if (raw === "top") return "top_right"
                if (raw === "bottom") return "bottom_right"
                return raw
            }
            property bool isTop: position.startsWith("top")
            property bool isBottom: position.startsWith("bottom")
            property bool isCenter: position.endsWith("center")
            property bool isLeft: position.endsWith("left")
            property bool isRight: position.endsWith("right")

            readonly property bool centerOpen: GlobalStates.notificationCenterOpen
            // Notifications are this panel's alone: the notch never shows them (the owner, 2026-11-13), so a saved
            // island.states.notification from before 1.2.15 no longer stands the pop-ups down
            readonly property bool hasPopups: Notifications.popupList.length > 0
            readonly property bool showing: root.hasPopups || root.centerOpen

            WlrLayershell.namespace: "quickshell:notificationPopup"
            WlrLayershell.layer: WlrLayer.Overlay
            // Typing a reply needs the keyboard: on demand (a click in the field) while the centre
            // is open or a popup carries a reply field; never taken otherwise. Once a field has
            // focus the layer holds the keyboard (exclusive): with focus following the mouse, an
            // on-demand layer lost it the moment the pointer crossed a window. Enter or Escape
            // ends it.
            readonly property bool replying: Notifications.list.some(n => n.replyActive)
            WlrLayershell.keyboardFocus: root.replying ? WlrKeyboardFocus.Exclusive
                : (root.centerOpen || Notifications.popupList.some(n => n.hasInlineReply)) ? WlrKeyboardFocus.OnDemand
                : WlrKeyboardFocus.None
            // This layer ignores other reserved zones. Bar shown: a margin places it clear of
            // the strip. Bar off: it sits at the screen edge like before.
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0

            // The panel's own box, at a fixed size, not the whole screen. Fixed so it never
            // resizes (a resizing layer reads as jank).
            anchors {
                top: root.isTop
                bottom: root.isBottom
                left: root.isLeft
                right: root.isRight
            }
            margins.top: barShown && root.isTop ? Appearance.sizes.baseBarHeight : 0
            margins.bottom: barShown && root.isBottom ? Appearance.sizes.baseBarHeight : 0
            margins.right: barShown && root.isRight ? Tacit.space.m : 0
            implicitWidth: Appearance.sizes.notificationPopupWidth + 40
            implicitHeight: Math.round(dock.cap) + 34 + dock.pad * 2 + 40

            // Input only where the panel is
            mask: Region {
                item: dock
            }

            color: "transparent"

            function openCenter() {
                GlobalStates.notificationCenterOpen = true;
            }
            function closeCenter() {
                GlobalStates.notificationCenterOpen = false;
            }

            // Esc folds everything, through the same compositor shortcut the notch uses.
            Connections {
                target: IslandController
                function onCollapseExpansion() {
                    root.closeCenter();
                }
            }

            Timer {
                id: hoverTimer
                interval: 300
                repeat: false
                // not under a hand that is dragging a row away
                onTriggered: root.openCenter()
            }
            Timer {
                id: leaveTimer
                interval: 100
                repeat: false
                onTriggered: root.closeCenter()
            }

            // Click away: the panel is a small masked window, so it cannot use the focus grab (Hyprland drops
            // it when the pointer rests outside, and it takes the keyboard). While the centre is open a
            // transparent window covers the rest of the screen, with a hole where the panel is; a press or
            // a wheel there closes it. A touch screen and a drag never send the pointer leaving. The bar
            // strip is a second hole (SystemDrawer): a press on the bell or another bar button still
            // reaches the bar, which toggles or takes over - exclusivity then puts the centre away.
            PanelWindow {
                id: awayCatcher
                screen: root.screen
                visible: root.centerOpen
                WlrLayershell.namespace: "quickshell:notificationAway"
                WlrLayershell.layer: root.WlrLayershell.layer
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
                        // the panel's window sits in its place within this full-screen catcher
                        x: (root.isLeft ? root.margins.left
                            : root.isRight ? awayCatcher.width - root.width - root.margins.right
                            : (awayCatcher.width - root.width) / 2) + dock.x
                        y: (root.isTop ? root.margins.top
                            : awayCatcher.height - root.height - root.margins.bottom) + dock.y
                        width: dock.width
                        height: dock.height
                        intersection: Intersection.Subtract
                    }
                    Region {
                        // the bar's strip: its buttons (the bell above all) stay reachable
                        x: 0
                        y: root.barShown && Config.options.bar.bottom ? awayCatcher.height - Appearance.sizes.baseBarHeight : 0
                        width: awayCatcher.width
                        height: root.barShown ? Appearance.sizes.baseBarHeight : 0
                        intersection: Intersection.Subtract
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.AllButtons
                    onPressed: root.closeCenter()
                    onWheel: root.closeCenter()
                }
            }

            DrawerDrop {
                id: drop
                panel: dock
                opened: root.centerOpen && dock.made
                useDrop: root.barShown
                buttonX: dock.width
                fromBottom: root.isBottom
            }

            Item {
                id: dock
                readonly property bool centerShown: root.centerOpen || drop.elapsed > 0
                opacity: centerShown ? drop.panelOpacity : 1
                readonly property int pad: 8
                readonly property int sideMargin: 0
                readonly property string dockEdge: root.barShown
                    ? (root.isBottom ? "bottom" : "top")
                    : root.isCenter
                        ? (root.isBottom ? "bottom" : "top")
                        : `${root.isBottom ? "bottom" : "top"}-${root.isLeft ? "left" : "right"}`
                readonly property real cap: root.screen ? root.screen.height * 0.55 : 600
                // Popups too: a burst does not take the screen; the newest rows show, the rest
                // wait in the centre (the dock clips).

                width: Appearance.sizes.notificationPopupWidth
                // starts folded and unfolds once made, as it did in the window that was always there; the window goes when
                // the panel has folded back to nothing
                property bool made: false
                Component.onCompleted: Qt.callLater(() => dock.made = true)
                readonly property bool unfolding: height > 0 || drop.elapsed > 0
                onUnfoldingChanged: notificationPopup.folding = unfolding
                Component.onDestruction: notificationPopup.folding = false
                readonly property real centerHeight: Math.min(cap, centerList.contentHeight + 34 + pad * 2)
                property real popupHeight: made && root.hasPopups ? popupList.rowsHeight + pad * 2 : 0
                Behavior on popupHeight {
                    enabled: !Notifications.expanding
                    Anim {}
                }
                height: centerShown ? centerHeight * drop.progress : popupHeight
                visible: height > 0
                clip: true
                transformOrigin: root.isBottom ? Item.BottomRight : Item.TopRight
                scale: centerShown ? drop.zoom : 1

                anchors.top: root.isTop ? parent.top : undefined
                anchors.bottom: root.isBottom ? parent.bottom : undefined
                anchors.right: root.isRight ? parent.right : undefined
                anchors.left: root.isLeft ? parent.left : undefined
                anchors.horizontalCenter: root.isCenter ? parent.horizontalCenter : undefined
                anchors.topMargin: root.barShown && root.isTop && root.barFloating ? 8 : 0
                anchors.bottomMargin: root.barShown && root.isBottom && root.barFloating ? 8 : 0
                anchors.rightMargin: sideMargin
                anchors.leftMargin: sideMargin

                BarDrawerBackground {
                    edge: dock.dockEdge
                    fillet: root.barShown ? 0 : 12
                    floatingOverride: root.barShown ? (root.barFloating ? 1 : 0) : 1
                }

                // Hover on the panel grows it into the centre; leaving folds it. Not while popups
                // show: a popup under the hand is being read, dragged, clicked or typed into, and
                // the centre replacing it 300ms in broke every one of those. With popups showing,
                // the centre opens by a click on the panel's edge, or on a popup with nothing else
                // to do.
                HoverHandler {
                    id: dockHover
                    onHoveredChanged: {
                        if (hovered) {
                            leaveTimer.stop();
                            if (!root.centerOpen && !root.hasPopups)
                                hoverTimer.restart();
                        } else {
                            hoverTimer.stop();
                            if (root.centerOpen)
                                leaveTimer.restart();
                        }
                    }
                }

                // The panel itself is a handle: a click on its edge or padding opens the centre.
                // Rows sit above this and keep their own clicks.
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.openCenter()
                }

                // Centre header: count, silent, clear.
                Item {
                    id: centerHeader
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: dock.pad
                    anchors.leftMargin: dock.pad + 10
                    anchors.rightMargin: dock.pad + 4
                    height: dock.centerShown ? 34 : 0
                    opacity: dock.centerShown ? 1 : 0
                    visible: opacity > 0
                    clip: true
                    Behavior on opacity {
                        Anim {
                            type: Anim.DefaultEffects
                        }
                    }

                    StyledText {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: Notifications.list.length > 0
                            ? Translation.tr("Notifications · %1").arg(Notifications.list.length)
                            : Translation.tr("Nothing")
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colSubtext
                    }
                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        HeaderAction {
                            glyph: Notifications.silent ? "notifications_paused" : "notifications"
                            active: Notifications.silent
                            tip: Translation.tr("Silent")
                            onClicked: Notifications.silent = !Notifications.silent
                        }
                        HeaderAction {
                            glyph: "delete_sweep"
                            tip: Translation.tr("Clear all")
                            visible: Notifications.list.length > 0
                            onClicked: Notifications.discardAllNotifications()
                        }
                    }
                }

                // Arrivals: the popup rows.
                NotificationPopupList {
                    id: popupList
                    anchors.top: root.isBottom ? undefined : parent.top
                    anchors.bottom: root.isBottom ? parent.bottom : undefined
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: dock.pad
                    visible: !dock.centerShown
                    reverse: root.isBottom
                    maxHeight: dock.cap - dock.pad * 2
                }

                // The centre: everything.
                NotificationListView {
                    id: centerList
                    anchors.top: centerHeader.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: dock.pad
                    anchors.topMargin: 0
                    visible: dock.centerShown
                    opacity: dock.centerShown ? 1 : 0
                    Behavior on opacity {
                        Anim {
                            type: Anim.DefaultEffects
                        }
                    }
                    popup: false
                    flat: true
                    clip: true
                }
            }

            component HeaderAction: RippleButton {
                id: action
                property string glyph: ""
                property string tip: ""
                property bool active: false
                implicitWidth: 30
                implicitHeight: 30
                buttonRadius: 15
                colBackground: "transparent"
                colBackgroundHover: Appearance.colors.colLayer1Hover
                contentItem: MaterialSymbol {
                    anchors.centerIn: parent
                    text: action.glyph
                    iconSize: 18
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    color: action.active ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                }
                StyledToolTip {
                    text: action.tip
                }
            }

        }
    }

    IpcHandler {
        target: "notifications"

        function expand(appName: string): void {
            Notifications.expandRequested(appName);
        }
        function open(): void { GlobalStates.notificationCenterOpen = true; }
        function close(): void { GlobalStates.notificationCenterOpen = false; }
        function toggle(): void { GlobalStates.notificationCenterOpen = !GlobalStates.notificationCenterOpen; }
        // The lock screen asks how much waited: qs -c tacit ipc call notifications count
        function count(): int { return Notifications.unread; }
        // Do not disturb, for the Settings app: it runs in its own process and cannot hold a
        // second notification server to flip this on.
        function silent(): bool { return Notifications.silent; }
        function setSilent(on: bool): void { Notifications.silent = on; }
    }
}
