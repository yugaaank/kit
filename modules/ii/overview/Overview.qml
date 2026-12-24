import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: overviewScope
    EsIconSwitcher {}
    // Load the Qt extension before the first swipe without opening a
    // capture connection. Only the visible overview requests frames.
    readonly property var previewComponent: WM.isEs
        ? Qt.createComponent("file://" + Quickshell.shellPath("scripts/overview/Native.qml"))
        : null
    onPreviewComponentChanged: {
        if (previewComponent?.status === Component.Error)
            console.warn("Native overview unavailable", previewComponent.errorString());
        else if (previewComponent?.status === Component.Ready)
            console.info("Native overview ready (opaque previews)");
    }
    // The workspace sheet lives from its opening until it has shrunk back into the notch, so the
    // Loader keeps it (it used to follow overviewOpen and destroyed the sheet before the close ran).
    property bool gridAlive: false
    // Stacked or grid is chosen once, when the grid comes alive: the Alt+Tab release or a switch
    // started over an open overview must not swap the live view for another one.
    property bool switchGrid: false
    // Retain the decoded eswm tiles for a quick return. The panel stays
    // unmapped and the capture process stops as soon as the overview closes.
    property bool retainPreviews: false
    Timer {
        id: previewExpiry
        interval: 15000
        onTriggered: overviewScope.retainPreviews = false
    }
    onGridAliveChanged: {
        if (gridAlive) {
            switchGrid = switching;
            retainPreviews = WM.isEs && !switchGrid && !GlobalStates.screenLocked;
            previewExpiry.stop();
        } else if (WM.isEs && !switchGrid && !GlobalStates.screenLocked) {
            previewExpiry.restart();
        }
    }
    Connections {
        target: GlobalStates
        function onScreenLockedChanged() {
            if (GlobalStates.screenLocked) {
                overviewScope.retainPreviews = false;
                previewExpiry.stop();
            }
        }
    }
    // shrinking back: the window stays up, without input, until OverviewWidget says it is closed
    readonly property bool gridClosing: gridAlive && !GlobalStates.overviewOpen
    // Back in the notch: the notch is shown again first, the sheet goes two frames later and its
    // window after that. Unmapped at once, the screen showed one empty frame before the notch.
    property bool sheetHome: false
    // Super raises the supershell launcher (modules/ii/superLauncher): its own
    // open state (GlobalStates.searchOpen) opens and closes it. This window is
    // the workspace grid (and the Alt+Tab switcher) only; the palette/search
    // that shared it is gone. The launcher's shortcuts and `search` IPC below
    // set those flags.
    Binding {
        target: GlobalStates
        property: "gridOver"
        value: overviewScope.gridAlive && !overviewScope.sheetHome
    }
    function handBack() {
        if (GlobalStates.overviewOpen || overviewScope.sheetHome)
            return;
        overviewScope.sheetHome = true;
        sheetHide.restart();
    }
    Timer {
        id: sheetHide
        interval: 34
        onTriggered: {
            if (overviewLoader.item)
                overviewLoader.item.bodyHidden = true;
            sheetGone.restart();
        }
    }
    Timer {
        id: sheetGone
        interval: 50
        onTriggered: {
            if (!GlobalStates.overviewOpen)
                overviewScope.gridAlive = false;
            overviewScope.sheetHome = false;
        }
    }

    // The window is a single instance, so it stays wherever it was last shown. Same lookup
    // as DesktopMenu.openCentered, and only while the window is down (not open, and not still
    // sliding out): reassigning the screen of a mapped layer surface would move the palette or
    // the dock out from under the pointer.
    function moveToFocusedScreen() {
        const focusedName = Hyprland.focusedMonitor?.name ?? WM.focusedMonitor?.name;
        overviewScope.moveToScreen(Quickshell.screens.find(s => s.name === focusedName));
    }

    function moveToScreen(target) {
        if (panelWindow.visible)
            return;
        if (target && panelWindow.screen !== target)
            panelWindow.screen = target;
    }

    function openWorkspaces() {
        if (GlobalStates.overviewOpen) {
            GlobalStates.overviewOpen = false;
            return;
        }
        // switched off in Settings: nothing to show, and the scrim and the keyboard grab would stay
        if (!(Config?.options.overview.enable ?? true))
            return;
        overviewScope.moveToFocusedScreen();
        GlobalStates.overviewOpen = true;
    }

    // Alt+Tab: the workspace sheet as a window switcher. The windows in the order they were last in use
    // (Hyprland's focusHistoryID, 0 = the one you are in), the first Tab on the one before. Releasing Alt
    // focuses the choice, which switches workspace when it is on another; Escape puts everything back.
    property bool switching: false
    property var switchOrder: []
    property int switchIndex: 0
    property bool switchShown: false
    readonly property string switchChoice: overviewScope.switchOrder[overviewScope.switchIndex] ?? ""

    function recentWindows() {
        return HyprlandData.windowList
            .filter(w => w.mapped !== false && !w.hidden && (w.workspace?.id ?? -1) >= 1 && (w.workspace?.id ?? 101) <= 100)
            .sort((a, b) => a.focusHistoryID - b.focusHistoryID)
            .map(w => w.address);
    }

    function switcherStep(dir) {
        if (GlobalStates.screenLocked)
            return;
        if (!overviewScope.switching) {
            const order = overviewScope.recentWindows();
            if (order.length < 2)
                return;
            overviewScope.switchOrder = order;
            overviewScope.switchIndex = 1;
            overviewScope.switching = true;
            overviewScope.switchShown = false;
            // a tap is a quick switch and draws nothing; the sheet comes up once Alt is held
            if (GlobalStates.overviewOpen)
                overviewScope.showSwitcher();
            else
                switchHold.restart();
            return;
        }
        const n = overviewScope.switchOrder.length;
        overviewScope.switchIndex = (overviewScope.switchIndex + dir + n) % n;
        if (!overviewScope.switchShown)
            overviewScope.showSwitcher();
    }

    function showSwitcher() {
        switchHold.stop();
        // with the overview switched off in Settings there is no sheet: Alt+Tab still switches, without drawing
        if (!(Config?.options.overview.enable ?? true))
            return;
        overviewScope.switchShown = true;
        overviewScope.moveToFocusedScreen();
        if (GlobalStates.overviewOpen)
            overviewScope.gridAlive = true;
        GlobalStates.overviewOpen = true;
    }

    // Alt let go (or Enter): focus the choice
    function switcherCommit() {
        if (!overviewScope.switching)
            return;
        const address = overviewScope.switchChoice;
        overviewScope.switcherEnd();
        if (address.length > 0) {
            if (WM.isEs)
                WM.focusWindow(Number(address));
            else
                Hyprland.dispatch(`hl.dsp.focus({ window = "address:${address}" })`);
        }
    }

    function switcherEnd() {
        switchHold.stop();
        overviewScope.switching = false;
        overviewScope.switchShown = false;
        if (GlobalStates.overviewOpen)
            GlobalStates.overviewOpen = false;
    }

    Timer {
        id: switchHold
        interval: 150
        onTriggered: overviewScope.showSwitcher()
    }

    Connections {
        target: GlobalStates
        function onOverviewOpenChanged() {
            // Opened directly (corner, launcher button): bring the grid up.
            if (GlobalStates.overviewOpen)
                overviewScope.gridAlive = true;
            // closed by a click, the focus grab or Super+Tab while switching: nothing is chosen any more
            if (!GlobalStates.overviewOpen && overviewScope.switching)
                overviewScope.switcherEnd();
        }
    }

    PanelWindow {
        id: panelWindow
        readonly property HyprlandMonitor monitor: Hyprland.monitorFor(panelWindow.screen)
        property bool monitorIsFocused: (Hyprland.focusedMonitor?.id == monitor?.id)
        // gridAlive, not gridClosing: gridClosing is derived from overviewOpen, and read while
        // overviewOpen changes it can still be stale, which unmapped the window for a frame
        visible: GlobalStates.overviewOpen || overviewScope.gridAlive

        // The full-screen eswm overview paints its own desktop. Keep it
        // outside the compositor glass preset used by translucent panels.
        WlrLayershell.namespace: WM.isEs ? "quickshell:workspaceView" : "quickshell:overview"
        // Hyprland buries the Top layer under a fullscreen window: opened there (Super, Super+Tab), the palette, the dock
        // and the grid took the keyboard unseen. While open over a fullscreen window they come up on Overlay, as the
        // notch does for its media
        readonly property bool overFullscreen: WM.fullscreenOnMonitor(panelWindow.monitor?.name)
        WlrLayershell.layer: GlobalStates.overviewOpen && panelWindow.overFullscreen ? WlrLayer.Overlay : WlrLayer.Top
        // Exclusive while open, not OnDemand: the palette/grid open by key and must take the
        // keys at once (the dock revealed by hover keeps None, below). OnDemand only focuses
        // after a click on the surface, so on a spec-literal compositor (eswm) typing landed
        // in the window behind; Hyprland's focus grab masked that.
        WlrLayershell.keyboardFocus: GlobalStates.overviewOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        // The workspace sheet docks into the top edge over the notch, so the window must not start
        // below the notch's reserved band.
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"

        mask: Region {
            item: GlobalStates.overviewOpen ? columnLayout : null
        }

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        Connections {
            target: GlobalStates
            function onOverviewOpenChanged() {
                if (!GlobalStates.overviewOpen) {
                    const sheet = overviewLoader.item;
                    if (overviewScope.gridAlive && sheet && typeof sheet.close === "function") {
                        sheet.close();
                        closeLimit.restart();
                    } else {
                        overviewScope.gridAlive = false;
                    }
                    GlobalFocusGrab.removeDismissable(panelWindow);
                } else {
                    closeLimit.stop();
                    sheetHide.stop();
                    sheetGone.stop();
                    overviewScope.sheetHome = false;
                    if (overviewLoader.item)
                        overviewLoader.item.bodyHidden = false;
                    if (overviewLoader.item && typeof overviewLoader.item.reopen === "function") {
                        // opened again while it was going back into the notch: it grows out again
                        overviewLoader.item.reopen();
                    } else {
                        overviewScope.gridAlive = true;
                    }
                    GlobalFocusGrab.addDismissable(panelWindow);
                }
            }
        }

        Connections {
            target: GlobalFocusGrab
            function onDismissed() {
                GlobalStates.overviewOpen = false;
            }
        }
        // the close never stays up longer than its animation, whatever happens to the sheet
        Timer {
            id: closeLimit
            interval: 700
            onTriggered: overviewScope.handBack()
        }
        Connections {
            target: overviewLoader.item
            ignoreUnknownSignals: true
            function onClosed() {
                closeLimit.stop();
                overviewScope.handBack();
            }
        }
        implicitWidth: columnLayout.implicitWidth
        implicitHeight: columnLayout.implicitHeight

        Rectangle {
            visible: !WM.isEs || overviewScope.switchGrid
            // Subtle scrim behind the workspace grid. Deliberately outside the input mask, so
            // clicks still fall through to whatever is underneath and the focus grab dismisses
            // as before. The palette has none: it is part of the edge, not a dialog.
            anchors.fill: parent
            color: ColorUtils.transparentize(Appearance.m3colors.m3scrim, 0.75)
            opacity: GlobalStates.overviewOpen ? 1 : 0
            Behavior on opacity {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }
        }

        Column {
            id: columnLayout
            visible: GlobalStates.overviewOpen || overviewScope.gridAlive
            anchors.horizontalCenter: parent.horizontalCenter
            // The workspace sheet docks into the top edge over the notch. Placed by y, not by
            // switching top/bottom anchors: when the two anchor bindings changed in the wrong
            // order the column was briefly anchored to both edges (2026-10-02).
            y: 0
            spacing: -8

            // The handler below only runs while something in this window holds active focus.
            focus: GlobalStates.overviewOpen

            Keys.onPressed: event => {
                // Left and Right already move to the workspace; Enter stays on the one shown
                if (overviewScope.switching) {
                    if (event.key === Qt.Key_Escape)
                        overviewScope.switcherEnd();
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                        overviewScope.switcherCommit();
                    else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Right)
                        overviewScope.switcherStep(1);
                    else if (event.key === Qt.Key_Backtab || event.key === Qt.Key_Left)
                        overviewScope.switcherStep(-1);
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_Escape || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    GlobalStates.overviewOpen = false;
                } else if (event.key === Qt.Key_Left) {
                    if (WM.isEs) WM.switchWorkspaceRelative("prev");
                    else Hyprland.dispatch('hl.dsp.focus({workspace = "r-1"})');
                } else if (event.key === Qt.Key_Right) {
                    if (WM.isEs) WM.switchWorkspaceRelative("next");
                    else Hyprland.dispatch('hl.dsp.focus({workspace = "r+1"})');
                }
            }

            Loader {
                id: overviewLoader
                active: (overviewScope.gridAlive || overviewScope.retainPreviews)
                    && (!WM.isEs || !GlobalStates.screenLocked)
                    && (Config?.options.overview.enable ?? true)
                // A Loader keeps its last item's height after it unloads; left visible, the column
                // counted that height and the dock sat 205 px above the edge after any workspace
                // grid (2026-10-02). Hidden, the Column skips it.
                visible: overviewLoader.active && overviewScope.gridAlive
                // The Stacked style has no highlight for the Alt+Tab choice, so switching uses the grid
                sourceComponent: WM.isEs && !overviewScope.switchGrid ? esOverviewComponent
                    : (Config?.options.overview.style ?? "default") === "niri" && !overviewScope.switchGrid ? niriComponent : defaultComponent

                Component {
                    id: esOverviewComponent
                    EsOverviewWidget { screen: panelWindow.screen; streamComponent: overviewScope.previewComponent }
                }

                Component {
                    id: defaultComponent
                    OverviewWidget {
                        screen: panelWindow.screen
                        switching: overviewScope.switching
                        choiceAddress: overviewScope.switchChoice
                    }
                }

                Component {
                    id: niriComponent
                    NiriOverview {
                        screen: panelWindow.screen
                        panelWindow: panelWindow
                    }
                }
            }
        }
    }


    // The supershell launcher's modes (Super+V clipboard, Super+Period emoji,
    // symbols behind the same bar): each shortcut below opens it on its mode.
    // The launcher itself is GlobalStates.searchOpen, watched by
    // modules/ii/superLauncher/SuperLauncher.qml.
    function toggleSearch() {
        if (GlobalStates.searchOpen) {
            GlobalStates.searchOpen = false;
        } else {
            GlobalStates.searchKind = "launcher";
            GlobalStates.searchQuery = "";
            GlobalStates.searchOpen = true;
        }
    }

    function openSearch(query) {
        GlobalStates.searchKind = "launcher";
        GlobalStates.searchQuery = query ?? "";
        GlobalStates.searchOpen = true;
    }

    function toggleClipboard() {
        GlobalStates.searchKind = "clipboard";
        GlobalStates.searchQuery = "";
        GlobalStates.searchOpen = true;
    }

    function toggleEmojis() {
        GlobalStates.searchKind = "emoji";
        GlobalStates.searchQuery = "";
        GlobalStates.searchOpen = true;
    }

    function toggleSymbols() {
        GlobalStates.searchKind = "symbols";
        GlobalStates.searchQuery = "";
        GlobalStates.searchOpen = true;
    }

    IpcHandler {
        target: "search"

        function toggle() {
            overviewScope.toggleSearch();
        }
        function workspacesToggle() {
            overviewScope.openWorkspaces();
        }
        function close() {
            GlobalStates.overviewOpen = false;
            GlobalStates.searchOpen = false;
        }
        function open() {
            overviewScope.openSearch("");
        }
        function toggleReleaseInterrupt() {
            GlobalStates.superReleaseMightTrigger = false;
        }
        function clipboardToggle() {
            overviewScope.toggleClipboard();
        }
        function emojiToggle() {
            overviewScope.toggleEmojis();
        }
        function symbolsToggle() {
            overviewScope.toggleSymbols();
        }

        // Opens the launcher with a query in it, as if typed (scripts, and checking the
        // launcher without sending keys)
        // The launcher window, as the dock's own search button opens it
        function dock(): void {
            overviewScope.openSearch("");
        }
        function query(text: string): void {
            overviewScope.openSearch(text);
        }
    }

    CompositorGlobalShortcut {
        name: "searchToggle"
        description: "Toggles the supershell launcher on press"

        onPressed: {
            overviewScope.toggleSearch();
        }
    }
    CompositorGlobalShortcut {
        name: "altTabNext"
        description: "Alt+Tab: the window you were in before, then further back"

        onPressed: {
            overviewScope.switcherStep(1);
        }
    }
    CompositorGlobalShortcut {
        name: "altTabPrev"
        description: "Alt+Shift+Tab: one window forward again"

        onPressed: {
            overviewScope.switcherStep(-1);
        }
    }
    CompositorGlobalShortcut {
        name: "altTabCancel"
        description: "Alt+Escape: leave the window switcher, nothing chosen"

        onPressed: {
            if (overviewScope.switching)
                overviewScope.switcherEnd();
        }
    }
    CompositorGlobalShortcut {
        // sent by the session's keyboard watch (session/hypr/tacit/keybinds.lua), which arrives as a press
        name: "altTabEnd"
        description: "Alt let go: focus the chosen window"

        onPressed: {
            overviewScope.switcherCommit();
        }
    }
    CompositorGlobalShortcut {
        name: "overviewWorkspacesClose"
        description: "Closes overview on press"

        onPressed: {
            GlobalStates.overviewOpen = false;
        }
    }
    CompositorGlobalShortcut {
        name: "overviewWorkspacesToggle"
        description: "Toggles overview on press"

        onPressed: {
            overviewScope.openWorkspaces();
        }
    }
    CompositorGlobalShortcut {
        name: "searchToggleRelease"
        description: "Toggles search on release"

        onPressed: {
            GlobalStates.superReleaseMightTrigger = true;
        }

        onReleased: {
            if (!GlobalStates.superReleaseMightTrigger) {
                GlobalStates.superReleaseMightTrigger = true;
                return;
            }
            // A bare Super tap toggles the launcher; the interrupt (set by every
            // Super combo, in the session's keybinds) keeps a combo from landing here.
            overviewScope.toggleSearch();
        }
    }
    CompositorGlobalShortcut {
        name: "searchToggleReleaseInterrupt"
        description: "Interrupts possibility of search being toggled on release. " + "This is necessary because GlobalShortcut.onReleased in quickshell triggers whether or not you press something else while holding the key. " + "To make sure this works consistently, use binditn = MODKEYS, catchall in an automatically triggered submap that includes everything."

        onPressed: {
            GlobalStates.superReleaseMightTrigger = false;
        }
    }
    CompositorGlobalShortcut {
        name: "overviewClipboardToggle"
        description: "Toggle clipboard query on overview widget"

        onPressed: {
            overviewScope.toggleClipboard();
        }
    }

    CompositorGlobalShortcut {
        name: "overviewEmojiToggle"
        description: "Toggle emoji query on overview widget"

        onPressed: {
            overviewScope.toggleEmojis();
        }
    }

    CompositorGlobalShortcut {
        name: "overviewSymbolsToggle"
        description: "Toggle material symbols search on overview widget"

        onPressed: {
            overviewScope.toggleSymbols();
        }
    }

}
