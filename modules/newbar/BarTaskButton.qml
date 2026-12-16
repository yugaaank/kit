pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import Tacit.Kit as K

// One bar taskbar entry: the app's name as text, no icon. The bar under
// the name carries the state — full accent width under the focused app, a
// short ink dash while it runs unfocused or sits minimized, nothing while
// a pinned app is closed; pointed at or focused, the dash grows to the
// name's width (no hover pill). Left click launches a closed app, focuses +
// restores an unfocused one (cycling its windows), and minimizes the
// focused window when the app is already active; middle click launches
// another instance, right click opens the Dock menu. The trailing glyph
// (hover, or while maximized/fullscreen) toggles maximize on the active
// window, or the first one when none is active.
Item {
    id: root

    required property var appToplevel
    property bool barBottom: false
    // Only the live taskbar reports dock rects (see reportDockRect): the
    // other container's buttons may still exist hidden (the strip's centre
    // while the bar is at the top) and must not claim the minimize target.
    property bool reportDock: true
    // the bar's screen and window height, passed by BarStrip: layer
    // windows expose neither reliably through Item.window
    property var screen: null
    property int windowHeight: 0
    property color inkMain: Tacit.inkMain
    property color inkSec: Tacit.inkSec
    property color inkFaint: Tacit.inkFaint

    readonly property var toplevels: appToplevel?.toplevels ?? []
    readonly property bool running: toplevels.length > 0
    property int lastFocused: -1

    // WM's normalised rows for these toplevels (focused/minimized/mode),
    // matched by id as TaskbarMenu passes it to WM.focusWindow; the toplevel
    // itself stands in where no row matches yet.
    function winFor(t) {
        if (t.id === undefined)
            return t;
        return WM.windowList.find(w => String(w.id) === String(t.id)) ?? t;
    }

    readonly property var wins: toplevels.map(t => root.winFor(t))
    readonly property var activeWin: wins.find(w => w.focused === true || w.activated === true) ?? null
    readonly property var activeTop: toplevels.find(t => t.activated === true) ?? null
    readonly property bool appIsActive: activeWin !== null
    readonly property bool allMinimized: running && wins.every(w => w.minimized === true
        || (w.minimized === undefined && w.mapped === false))
    readonly property bool activeFullscreen: activeWin !== null
        && (activeWin.mode === "fullscreen" || activeWin.fullscreen === true)
    readonly property bool activeMaximized: activeWin !== null && !activeFullscreen
        && (activeWin.mode === "maximized" || activeWin.maximized === true)
    readonly property bool stateShown: activeFullscreen || activeMaximized

    // the app's display name, resolved as the dock button resolves it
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

    readonly property string label: root.entry?.name ?? root.appToplevel?.appId ?? ""
    readonly property string stateText: !running ? ""
        : activeFullscreen ? Translation.tr("fullscreen")
        : activeMaximized ? Translation.tr("maximized")
        : allMinimized ? Translation.tr("minimized") : ""
    readonly property string toolTip: label
        + (toplevels.length > 1 ? ` · ${toplevels.length}` : "")
        + (stateText !== "" ? ` — ${stateText}` : "")
    readonly property color nameColor: appIsActive ? inkMain
        : (!running || allMinimized) ? inkFaint : inkSec
    // pointed at or keyboard-focused: the bar grows to the name's width
    readonly property bool lit: hover.hovered || glyphHover.hovered || root.activeFocus
    readonly property color barColor: appIsActive ? Tacit.accent
        : lit ? inkMain
        : allMinimized ? inkFaint : ColorUtils.applyAlpha(inkMain, 0.45)

    implicitWidth: labelRow.implicitWidth + Tacit.space.m * 2
    implicitHeight: Appearance.sizes.baseBarHeight
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: toolTip
    Keys.onReturnPressed: root.activate()
    Keys.onSpacePressed: root.activate()

    function launchNew() {
        const appId = root.appToplevel?.appId ?? "";
        if (appId === "settings") {
            SettingsApp.open("");
            return;
        }
        if (!root.entry)
            return;
        AppScope.launch(root.entry);
    }

    // toplevel-management state is writable on the toplevel (or its
    // wayland attachment); where neither carries it there is nothing to set.
    function stateTarget(t) {
        if (!t)
            return null;
        if (t.minimized !== undefined || t.maximized !== undefined)
            return t;
        const w = t.wayland;
        return (w && (w.minimized !== undefined || w.maximized !== undefined)) ? w : null;
    }

    function setMinimized(t, value) {
        // on eswm the backend owns minimize (and its slide to this entry):
        // go through the control socket instead of toplevel-management state
        if (WM.compositor === "eswm") {
            WM.minimizeWindow(t.id, value);
            return;
        }
        const target = root.stateTarget(t);
        if (target)
            target.minimized = value;
    }

    // Report this entry's on-screen rect to the eswm dock backend, keyed by
    // every window of the app, so minimize/restore slides travel here.
    // Only the live taskbar reports (reportDock): animations always follow
    // the taskbar, never a hidden duplicate. No-ops off eswm.
    property var dockRectIds: []
    property var lastDockRect: null
    onReportDockChanged: reportDockRect()
    // Withdraw only rects this entry itself last reported (see
    // EsBackend.clearDockFrontendRectIf): the other container may already
    // own the same window ids after a bar-position flip.
    function clearOwnDockRects() {
        const backend = WM.backend;
        if (backend?.clearDockFrontendRectIf && root.lastDockRect)
            root.dockRectIds.forEach(id => backend.clearDockFrontendRectIf(id, root.lastDockRect));
        else if (backend?.clearDockFrontendRect)
            root.dockRectIds.forEach(id => backend.clearDockFrontendRect(id));
        root.dockRectIds = [];
        root.lastDockRect = null;
    }
    function reportDockRect() {
        if (!root.reportDock) {
            root.clearOwnDockRects();
            return;
        }
        if (WM.compositor !== "eswm" || !root.width)
            return;
        const backend = WM.backend; // EsBackend instance (a plain type, not a singleton)
        if (!backend?.setDockFrontendRect)
            return;
        // Layer windows report no global position: mapToGlobal is
        // window-local. Rebuild the global rect from the output geometry
        // and the anchored edge (full-width bar window at the top/bottom).
        const p = root.mapToGlobal(0, 0);
        const g = WM.monitorGeometry(root.screen?.name ?? "");
        if (!g?.height)
            return;
        const winH = root.windowHeight || root.height;
        const winTop = root.barBottom ? g.y + g.height - winH : g.y;
        const rect = ({ "x": g.x + p.x, "y": winTop + p.y, "width": root.width, "height": root.height });
        const ids = root.toplevels.map(t => t.id);
        for (const oldId of root.dockRectIds)
            if (!ids.includes(oldId)) {
                if (backend.clearDockFrontendRectIf && root.lastDockRect)
                    backend.clearDockFrontendRectIf(oldId, root.lastDockRect);
                else
                    backend.clearDockFrontendRect(oldId);
            }
        root.dockRectIds = ids;
        root.lastDockRect = rect;
        for (const id of ids)
            backend.setDockFrontendRect(id, rect);
    }

    onXChanged: reportDockRect()
    onYChanged: reportDockRect()
    onWidthChanged: reportDockRect()
    onHeightChanged: reportDockRect()
    onToplevelsChanged: reportDockRect()
    Component.onDestruction: root.clearOwnDockRects()

    function activate() {
        if (!root.running) {
            root.launchNew();
            return;
        }
        if (root.appIsActive) {
            root.toplevels.forEach(t => { if (t.activated === true) root.setMinimized(t, true); });
            return;
        }
        root.lastFocused = (root.lastFocused + 1) % root.toplevels.length;
        const t = root.toplevels[root.lastFocused];
        root.setMinimized(t, false);
        t.activate();
    }

    function toggleMaximize() {
        const t = root.activeTop ?? root.toplevels[0] ?? null;
        const target = root.stateTarget(t);
        if (target)
            target.maximized = !(target.maximized === true);
    }

    HoverHandler { id: hover }
    HoverHandler { id: glyphHover }

    // press feedback only: no hover wash and none for the focused app —
    // the bar under the name (growing on hover, see lit) is the only mark
    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: mouse.pressed ? ColorUtils.applyAlpha(root.inkMain, Tacit.wash.pressed)
             : "transparent"

        Behavior on color {
            ColorAnimation {
                duration: Appearance.animationCurves.expressiveFastSpatialDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
            }
        }
    }

    Row {
        id: labelRow
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -2
        spacing: Tacit.space.xs

        BarText {
            id: nameText
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            elide: Text.ElideRight
            width: Math.min(implicitWidth, 128)
            color: root.nameColor
            font.family: Tacit.font.main
            font.pixelSize: Tacit.size.meta
            font.weight: root.appIsActive ? Tacit.weight.medium : Tacit.weight.regular

            // the state bar under the name, centred on the text itself:
            // the focused app's spans the name's width on the accent; a
            // running app's is a short dash, faint when minimized, grown
            // to the name's width while pointed at or focused (lit)
            Rectangle {
                anchors.top: parent.bottom
                anchors.topMargin: 3
                anchors.horizontalCenter: parent.horizontalCenter
                height: 3
                radius: height / 2
                width: (root.appIsActive || root.lit) ? parent.width : (root.running ? 14 : 0)
                visible: root.running || root.lit
                color: root.barColor

                Behavior on width {
                    NumberAnimation {
                        duration: Appearance.animationCurves.expressiveFastSpatialDuration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
                    }
                }
                Behavior on color {
                    ColorAnimation {
                        duration: Appearance.animationCurves.expressiveFastSpatialDuration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
                    }
                }
            }
        }

        BarText {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.toplevels.length > 1
            text: String(root.toplevels.length)
            color: root.inkFaint
            font.family: Tacit.font.main
            font.pixelSize: Tacit.size.meta
            font.weight: Tacit.weight.regular
        }

        // maximize/restore: shown while pointed at, kept while the active
        // window is maximized or fullscreen so the state stays readable
        K.Symbol {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.running
            text: (root.activeMaximized || root.activeFullscreen) ? "fullscreen_exit" : "fullscreen"
            size: 13
            color: root.inkSec
            opacity: (root.stateShown || hover.hovered || glyphHover.hovered) ? 1 : 0

            Behavior on opacity {
                NumberAnimation {
                    duration: Tacit.motion.fadeFast.ms
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Tacit.motion.fadeFast.curve
                }
            }
        }
    }

    PopupToolTip {
        anchorEdges: root.barBottom ? Edges.Top : Edges.Bottom
        extraVisibleCondition: hover.hovered || root.activeFocus
        text: root.toolTip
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

    // the trailing glyph's own target, over the main one
    MouseArea {
        anchors.right: parent.right
        anchors.rightMargin: Tacit.space.xs
        anchors.verticalCenter: parent.verticalCenter
        width: Tacit.space.xl
        height: parent.height
        visible: root.running
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggleMaximize()
    }

    // the taskbar menu: above the name for a bottom bar, below for a top one
    Loader {
        id: menuLoader
        active: false

        sourceComponent: TaskbarMenu {
            appToplevel: root.appToplevel
            toplevels: root.toplevels
            label: root.label
            pinned: root.appToplevel?.pinned ?? false

            anchor {
                window: root.QsWindow.window
                item: root
                gravity: root.barBottom ? Edges.Top : Edges.Bottom
                edges: root.barBottom ? Edges.Top : Edges.Bottom
            }

            onLaunchNew: root.launchNew()
            onTogglePin: TaskbarApps.togglePin(root.appToplevel?.appId ?? "")
            onFocusWindow: id => WM.focusWindow(id)
            onCloseWindow: id => WM.closeWindow(id)
            onMenuClosed: menuLoader.active = false
        }
    }
}
