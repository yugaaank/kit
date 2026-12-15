pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services

// One dock entry: an app icon with running dots, adapted from Ambxst's
// DockAppButton onto Kit's tokens. Named DockIconButton because
// common/widgets has its own (orphaned, broken) DockAppButton that
// unqualified resolution picks over this directory's type (Tacit washes, ink colours) and data
// (TaskbarApps entries, AppScope launch). Left click launches or cycles
// the app's windows, middle click starts another instance, right click
// opens the Dock menu (windows, new window, pin, close all). While an app
// is starting its icon bounces until a window
// lands (the macOS cue every unixporn dock ships).
Item {
    id: root

    required property var appToplevel
    property int lastFocused: -1
    property bool launching: false
    // pointer x in the row's resting coordinates (DockContent tracks it);
    // the magnification bell below reads it, -1 when away
    property real pointerX: -1
    // Bar taskbar mode: the button fills the bar's height, the icon sits
    // centred at barIconSize with the running dots under it, and there is
    // no magnification (the bar's surface would clip it). The dock's own
    // rows keep the tall pill shape.
    property bool barMode: false
    // the dock's screen and window height, passed by DockContent: layer
    // windows expose neither reliably through Item.window
    property var screen: null
    property int windowHeight: 0
    property int barIconSize: 24

    // macOS-style magnification: a cosine bell peaking at 1.5x under the
    // pointer, falling to 1 at 2.2 icon widths away
    readonly property real magnify: {
        // bar taskbar: a lite hover swell only (the bell needs the dock's
        // open pill to grow into; the strip would clip it)
        if (root.barMode)
            return hover.hovered ? 1.14 : 1;
        if (root.pointerX < 0)
            return 1;
        const d = Math.abs(root.pointerX - (root.x + root.width / 2));
        const range = root.iconSize * 2.2;
        return d >= range ? 1 : 1 + 0.5 * (0.5 + 0.5 * Math.cos(Math.PI * d / range));
    }

    readonly property var toplevels: appToplevel?.toplevels ?? []
    readonly property bool appIsRunning: toplevels.length > 0
    readonly property bool appIsActive: toplevels.some(t => t.activated === true)
    readonly property var known: ({ "settings": "tune", "foot": "terminal", "thyris": "public", "browser": "public", "browser-cef": "public" })
    readonly property string symbol: known[appToplevel?.appId ?? ""] ?? ""
    readonly property int iconSize: root.barMode ? root.barIconSize : Config.options.dock.iconSize

    property var entry: null
    property int entriesRead: 0

    Connections {
        target: DesktopEntries
        function onApplicationsChanged() {
            root.entriesRead++;
            root.refreshEntry();
        }
    }

    function refreshEntry() {
        const revision = root.entriesRead;
        const appId = root.appToplevel?.appId ?? "";
        const exact = DesktopEntries.byId(appId);
        if (exact) {
            root.entry = exact;
            return;
        }
        const cls = appId.toLowerCase();
        const shown = Array.from(DesktopEntries.applications.values)
            .filter(e => (e.startupClass ?? "").toLowerCase() === cls);
        root.entry = shown[0] ?? DesktopEntries.heuristicLookup(appId);
    }

    Component.onCompleted: { refreshEntry(); reportDockRect(); }
    onAppToplevelChanged: refreshEntry()

    readonly property string iconPath: root.symbol.length === 0
        ? Quickshell.iconPath(root.entry?.icon ?? AppSearch.guessIcon(root.appToplevel?.appId ?? ""), true) : ""
    readonly property string label: root.entry?.name ?? root.appToplevel?.appId ?? ""

    implicitWidth: iconSize + (root.barMode ? 12 : 8)
    // plus room under the icon for the running dashes, inside the pill;
    // in the bar the button is the strip's own height
    implicitHeight: root.barMode ? Appearance.sizes.baseBarHeight : iconSize + 16

    Timer {
        id: launchTimer
        interval: 60000
        onTriggered: root.launching = false
    }

    onAppIsRunningChanged: if (root.appIsRunning) root.launching = false

    function launchNew() {
        const appId = root.appToplevel?.appId ?? "";
        if (appId === "settings") {
            SettingsApp.open("");
            return;
        }
        if (!root.entry)
            return;
        root.launching = true;
        launchTimer.restart();
        AppScope.launch(root.entry);
    }

    function activate() {
        if (root.toplevels.length === 0) {
            launchNew();
            return;
        }
        root.lastFocused = (root.lastFocused + 1) % root.toplevels.length;
        root.toplevels[root.lastFocused].activate();
    }

    // Report this entry's on-screen rect to the eswm dock backend, keyed by
    // every window of the app, so minimize/restore slides travel here
    // wherever the dock sits. No-ops off eswm.
    property var dockRectIds: []
    function reportDockRect() {
        if (WM.compositor !== "eswm" || !root.width)
            return;
        const backend = WM.backend; // EsBackend instance (a plain type, not a singleton)
        if (!backend?.setDockFrontendRect)
            return;
        // Layer windows report no global position: mapToGlobal is
        // window-local. Rebuild the global rect from the output geometry
        // (the dock window spans the output width at its bottom edge).
        const p = root.mapToGlobal(0, 0);
        const g = WM.monitorGeometry(root.screen?.name ?? "");
        if (!g?.height)
            return;
        const winH = root.windowHeight || root.height;
        const rect = ({ "x": g.x + p.x, "y": g.y + g.height - winH + p.y, "width": root.width, "height": root.height });
        const ids = root.toplevels.map(t => t.id);
        for (const oldId of root.dockRectIds)
            if (!ids.includes(oldId))
                backend.clearDockFrontendRect(oldId);
        root.dockRectIds = ids;
        for (const id of ids)
            backend.setDockFrontendRect(id, rect);
    }

    onXChanged: reportDockRect()
    onYChanged: reportDockRect()
    onWidthChanged: reportDockRect()
    onHeightChanged: reportDockRect()
    onToplevelsChanged: reportDockRect()
    Component.onDestruction: {
        const backend = WM.backend;
        if (backend?.clearDockFrontendRect)
            for (const id of root.dockRectIds)
                backend.clearDockFrontendRect(id);
    }

    HoverHandler {
        id: hover
    }

    Rectangle {
        anchors.fill: parent
        radius: Tacit.radius.panel
        // the bar buttons' washes (BarActionButton): action when the app is
        // the focused one, the small hover wash under the pointer
        color: mouse.pressed ? ColorUtils.applyAlpha(Tacit.inkMain, Tacit.wash.pressed)
             : root.appIsActive ? ColorUtils.applyAlpha(Tacit.inkMain, Tacit.wash.action)
             : hover.hovered ? ColorUtils.applyAlpha(Tacit.inkMain, Tacit.wash.hoverSmall)
             : "transparent"

        Behavior on color {
            ColorAnimation {
                duration: Appearance.animationCurves.expressiveFastSpatialDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
            }
        }
    }

    Item {
        id: iconBox
        anchors.top: root.barMode ? undefined : parent.top
        anchors.bottom: root.barMode ? parent.bottom : undefined
        anchors.bottomMargin: root.barMode ? 6 : 0
        anchors.topMargin: root.barMode ? 0 : 4
        anchors.horizontalCenter: parent.horizontalCenter
        // a taskbar reads minimized apps at a glance: dimmed, planted on
        // their indicator (the dock keeps its own minimized section)
        opacity: (root.barMode && root.appIsRunning && root.toplevels.every(t => !t.mapped)) ? 0.5 : 1
        width: root.iconSize
        height: root.iconSize
        // grows upward out of the pill as the pointer's bell passes over it
        transformOrigin: Item.Bottom
        scale: mouse.pressed ? 0.97 : root.magnify
        transform: Translate { y: root.launching ? iconBox.bounceY : 0 }

        Behavior on scale {
            NumberAnimation {
                duration: 90
                easing.type: Easing.OutCubic
            }
        }
        // launching: the macOS bounce, until a window lands (or 60s passes)
        property real bounceY: 0
        SequentialAnimation on bounceY {
            running: root.launching
            loops: Animation.Infinite
            NumberAnimation { to: root.barMode ? -5 : -12; duration: 280; easing.type: Easing.OutQuad }
            NumberAnimation { to: 0; duration: 380; easing.type: Easing.InQuad }
        }

        MaterialSymbol {
            anchors.centerIn: parent
            visible: root.symbol.length > 0
            text: root.symbol
            iconSize: root.iconSize * 0.85
            color: Tacit.inkMain
        }
        IconImage {
            anchors.centerIn: parent
            visible: root.symbol.length === 0 && root.iconPath.length > 0
            source: visible ? root.iconPath : ""
            implicitSize: root.iconSize
            // Settings > Interface's monochrome dock icons: the picture's own
            // tones in the main ink, like the symbol apps beside them.
            layer.enabled: Config.options.dock.monochromeIcons
            layer.effect: MultiEffect {
                saturation: -1
                colorization: Config.options.dock.tintIcons ? 0.9 : 0
                colorizationColor: Tacit.inkMain
            }
        }
        StyledText {
            anchors.centerIn: parent
            visible: root.symbol.length === 0 && root.iconPath.length === 0
            text: root.label.charAt(0).toUpperCase()
            font.pixelSize: Tacit.size.row
            font.weight: Font.DemiBold
            color: Tacit.inkMain
        }
    }

    // running windows: up to three dots under the icon, inside the pill
    // (the active app's on the accent)
    Row {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.barMode ? 3 : 4
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 3
        visible: root.appIsRunning && !root.barMode

        Repeater {
            model: Math.min(root.toplevels.length, 3)
            delegate: Rectangle {
                required property int index
                width: root.barMode ? 3 : 4
                height: root.barMode ? 3 : 4
                radius: width / 2
                color: root.appIsActive ? Tacit.accent : ColorUtils.applyAlpha(Tacit.inkMain, 0.4)
            }
        }
    }

    // Bar taskbar indicator (Windows 11's pill): a dot while the app runs,
    // widening to an accent pill under the focused app; the width springs
    // as focus moves between icons. The window list lives in the menu.
    Rectangle {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 3
        anchors.horizontalCenter: parent.horizontalCenter
        height: 3
        radius: height / 2
        width: root.appIsActive ? 14 : (root.appIsRunning ? 5 : 0)
        visible: root.barMode && root.appIsRunning
        color: root.appIsActive ? Tacit.accent : ColorUtils.applyAlpha(Tacit.inkMain, 0.45)

        Behavior on width {
            NumberAnimation {
                duration: Appearance.animationCurves.expressiveFastSpatialDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
            }
        }
    }

    // the program's name above it while pointed at: the shared tooltip the
    // bar buttons use (PopupToolTip), not a dock-local pill
    PopupToolTip {
        anchorEdges: (root.barMode && !Config.options.bar.bottom) ? Edges.Bottom : Edges.Top
        extraVisibleCondition: hover.hovered
        text: root.label
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor

        onClicked: click => {
            if (click.button === Qt.LeftButton)
                root.activate();
            else if (click.button === Qt.MiddleButton)
                root.launchNew();
            else if (click.button === Qt.RightButton)
                menuLoader.active = true;
        }
    }

    // the macOS Dock menu: windows, new window, pin state, close all.
    // Loader-created on right click and destroyed on close, as the tray
    // menu is; anchored here, where the icon's window and rect are known:
    // above the icon, or below it for a taskbar in a top bar.
    Loader {
        id: menuLoader
        active: false

        sourceComponent: DockMenu {
            appToplevel: root.appToplevel
            toplevels: root.toplevels
            label: root.label
            pinned: root.appToplevel?.pinned ?? false

            anchor {
                window: root.QsWindow.window
                item: root
                gravity: (root.barMode && !Config.options.bar.bottom) ? Edges.Bottom : Edges.Top
                edges: (root.barMode && !Config.options.bar.bottom) ? Edges.Bottom : Edges.Top
            }

            onLaunchNew: root.launchNew()
            onTogglePin: TaskbarApps.togglePin(root.appToplevel?.appId ?? "")
            onFocusWindow: id => WM.focusWindow(id)
            onCloseWindow: id => WM.closeWindow(id)
            onMenuClosed: menuLoader.active = false
        }
    }
}
