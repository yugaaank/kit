import qs
import qs.services
import qs.modules.common
import qs.modules.ii.background.widgets.supershell
import qs.modules.ii.background.widgets.supershell.launcher
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

/**
 * The supershell app launcher (MIT, github.com/d1rshan/supershell), adapted
 * to stand alone here: supershell's SearchTile (the search circle that
 * stretches into the 600px bar with its results panel, plus the clipboard
 * mode behind the same bar; kit adds emoji and symbols modes from its own
 * Emojis/MaterialSymbolsSearch indexes) on its own full-screen layer window,
 * instead of inside supershell's super overlay grid. There is no external
 * launcher program any more: this surface is the launcher.
 *
 * Open state is GlobalStates.searchOpen (with searchKind "launcher" |
 * "clipboard" | "emoji" | "symbols" and searchQuery for a pre-typed query);
 * every door — Super tap, Super+Space, Super+V, Super+Period, the bar
 * button, the desktop widget, a corner, the `search` IPC — sets those
 * flags, and this surface watches them.
 *
 * Dismissal, as every surface here: enrolled in GlobalFocusGrab while open
 * (click away closes, onDismissed closes), Esc steps search → results →
 * closed then closes (IslandController.collapseExpansion, the compositor's
 * Esc, closes too), and a click on the dim ground closes where there is no
 * grab (eswm). The window is full-screen and keeps one size; only the tile
 * inside morphs. The keyboard is held exclusively only while open.
 */
Scope {
    id: root

    // Mapped while open and through the tile's 200ms exit morph, set by hand:
    // a binding on searchOpen would unmap the window before the morph ran.
    property bool windowAlive: false

    // The screen the launcher opened on, fixed until the next open while it
    // is down (a mapped layer surface must not change screens).
    property var openScreen: null

    function focusedScreen() {
        const focusedName = Hyprland.focusedMonitor?.name ?? WM.focusedMonitor?.name;
        return Quickshell.screens.find(s => s.name === focusedName) ?? Quickshell.screens[0] ?? null;
    }

    function close() {
        GlobalStates.searchOpen = false;
    }

    Connections {
        target: GlobalStates
        function onSearchOpenChanged() {
            if (GlobalStates.searchOpen) {
                if (!root.windowAlive)
                    root.openScreen = root.focusedScreen();
                exitTimer.stop();
                root.windowAlive = true;
                GlobalFocusGrab.addDismissable(panelWindow);
                // A query typed elsewhere (`search query …`, held in
                // GlobalStates.searchQuery) is consumed by the tile's reset
                // as it latches, so this open lands on it.
            } else {
                GlobalFocusGrab.removeDismissable(panelWindow);
                // The tile's exit morph (SuperTheme.latchOut) plays out before
                // the window unmaps.
                exitTimer.restart();
            }
        }
    }

    Timer {
        id: exitTimer
        interval: SuperTheme.latchOut + 40
        onTriggered: root.windowAlive = false
    }

    Connections {
        target: GlobalFocusGrab
        function onDismissed() {
            root.close();
        }
    }

    // The compositor's Esc (the lock and session screens take it first when
    // they are up; the launcher is down then anyway).
    Connections {
        target: IslandController
        function onCollapseExpansion() {
            if (GlobalStates.searchOpen)
                root.close();
        }
    }

    PanelWindow {
        id: panelWindow

        screen: root.openScreen
        visible: root.windowAlive

        WlrLayershell.namespace: "quickshell:superlauncher"
        // Hyprland buries the Top layer under a fullscreen window: opened
        // there it would take the keyboard unseen, so it comes up on Overlay
        // instead (as the overview and the drawers do).
        readonly property bool overFullscreen: WM.fullscreenOnMonitor(Hyprland.monitorFor(panelWindow.screen)?.name)
        WlrLayershell.layer: GlobalStates.searchOpen && panelWindow.overFullscreen ? WlrLayer.Overlay : WlrLayer.Top
        WlrLayershell.keyboardFocus: GlobalStates.searchOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        // The whole screen takes the pointer while open (supershell's
        // overlay does the same): nothing leaks to the windows behind, and a
        // click on the dim ground closes — the click-away for compositors
        // without a focus grab, where GlobalFocusGrab above is inert.
        mask: Region {
            item: GlobalStates.searchOpen ? fullArea : null
        }

        // Dim ground (supershell's backdrop, without the vignette shape).
        Rectangle {
            anchors.fill: parent
            color: SuperTheme.withAlpha(SuperTheme.ground, 0.26)
            opacity: GlobalStates.searchOpen ? 1 : 0
            Behavior on opacity {
                NumberAnimation { duration: SuperTheme.motionFast; easing.type: Easing.OutCubic }
            }
        }

        Item {
            id: fullArea
            anchors.fill: parent

            MouseArea {
                anchors.fill: parent
                enabled: GlobalStates.searchOpen
                onClicked: root.close()
            }
        }

        FocusScope {
            id: keys
            anchors.fill: parent
            focus: GlobalStates.searchOpen

            Keys.onPressed: event => {
                if (!GlobalStates.searchOpen)
                    return;
                if (tile.handleKey(event)) {
                    event.accepted = true;
                    return;
                }
                // Browse-mode Esc (handleKey declines it): the launcher closes.
                if (event.key === Qt.Key_Escape) {
                    root.close();
                    event.accepted = true;
                }
            }

            // The column: centred, at supershell's overlayTop, held at least
            // 16px inside the screen's edges (rounded corners hide what sits
            // flush against them).
            SearchTile {
                id: tile
                x: Math.max(16, Math.min(Math.round((panelWindow.width - SuperTheme.overlayWidth) / 2), panelWindow.width - SuperTheme.overlayWidth - 16))
                y: Math.round(panelWindow.height * SuperTheme.overlayTop)
                latched: GlobalStates.searchOpen
                kind: GlobalStates.searchKind
                onOpenRequested: {
                    GlobalStates.searchKind = "launcher";
                    GlobalStates.searchOpen = true;
                }
                onCloseRequested: root.close()
            }
        }
    }
}
