pragma ComponentBehavior: Bound

import qs
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions

Item {
    id: root
    required property var screen
    property bool bodyHidden: false
    visible: !bodyHidden
    property real progress: 0
    signal closed()
    function close() {
        dragging = false;
        grabbed = null;
        if (nativeStream) nativeStream.stop();
        pending = [];
        progress = 0;
    }
    function reopen() {
        requested = ({});
        idle = ({});
        progress = 1;
        Qt.callLater(reveal);
    }
    Behavior on progress {
        NumberAnimation {
            duration: GlobalStates.overviewOpen ? 220 : 180
            easing.type: Easing.BezierSpline
            easing.bezierCurve: [0.25, 0.08, 0.25, 1, 1, 1]
            onRunningChanged: {
                if (!running && root.progress === 0 && !GlobalStates.overviewOpen)
                    root.closed();
            }
        }
    }
    implicitWidth: screen.width
    implicitHeight: screen.height
    readonly property var current: output?.active_workspace ?? WM.activeWorkspaceForMonitor(screen.name)?.id ?? WM.activeWorkspace?.id
    readonly property var output: WM.monitors.find(o => o.name === screen.name) ?? WM.monitors.find(o => o.focused)
    readonly property var spaces: {
        const local = WM.workspaces.filter(s => s.output === output?.id).sort((a,b) => a.id - b.id);
        if (!output) return [];
        const occupied = new Set(WM.windowList.map(w => w.workspaceId));
        return local.filter(s => occupied.has(s.id));
    }
    readonly property var selected: WM.workspaces.find(s => s.id === current)
    // The desktop's current picture, resolved exactly as Background resolves it.
    readonly property string effectiveWallpaper: {
        const p = Wallpapers.previewPath || Wallpapers.confirmedPath || Config.options.background.wallpaperPath || "";
        return Wallpapers.hiddenByWorkSafety(p) ? "" : p;
    }
    readonly property bool wallpaperIsVideo: /\.(mp4|webm|mkv|mov)$/i.test(effectiveWallpaper)
    readonly property string defaultWallpaper: Quickshell.shellPath("assets/wallpapers/dusk.jpg")
    // A video wallpaper is painted by an external layer client (skwd-paper-v2), so the
    // overview shows an ffmpeg-extracted still frame instead. The script mangles the
    // absolute path the same way here ('/' -> '_') so both sides agree on the name.
    readonly property string stillDir: `${Directories.cache}/overview-wallpaper`
    readonly property string stillPath: wallpaperIsVideo
        ? `${stillDir}/${effectiveWallpaper.replace(/\//g, "_")}.jpg` : ""
    property bool stillReady: false
    property int stillAttempt: 0
    function urlOf(p) {
        if (!p) return "";
        return p.startsWith("/") ? "file://" + p : p;
    }
    readonly property string wallpaper: wallpaperIsVideo
        ? (stillReady ? urlOf(stillPath) : urlOf(defaultWallpaper))
        : urlOf(effectiveWallpaper || defaultWallpaper)
    // The main backdrop shows the still directly (the default picture underlays it
    // while it loads). The attempt suffix only changes after a load error, when
    // extraction may not have produced the file yet — reloading on a timer instead
    // would cancel the in-flight decode every cycle and never reach Ready.
    readonly property string backdrop: wallpaperIsVideo
        ? (stillAttempt >= 8 && !stillReady ? urlOf(defaultWallpaper)
                                            : urlOf(stillPath) + (stillAttempt ? "?" + stillAttempt : ""))
        : wallpaper
    property string stillPreparedFor: ""
    function prepareStill() {
        if (!wallpaperIsVideo || stillPath === stillPreparedFor)
            return;
        stillPreparedFor = stillPath;
        stillReady = false;
        stillAttempt = 0;
        Quickshell.execDetached(["bash", Quickshell.shellPath("scripts/overview/extract-wallpaper-still.sh"), effectiveWallpaper, stillPath]);
    }
    onEffectiveWallpaperChanged: prepareStill()
    Timer {
        id: stillRetry
        interval: 700
        onTriggered: if (!root.stillReady && root.stillAttempt < 8) root.stillAttempt++
    }
    readonly property real gap: Math.min(24, width * 0.018)
    readonly property real topInset: gap + (spaces.length ? thumbHeight + 20 : 0)
    readonly property real areaHeight: height - topInset - gap
    readonly property real areaWidth: width - 4 * gap

    function dropWindow(win, target) {
        WM.moveWindowToWorkspace(win.id, target.id);
    }

    // Keep a single capture in flight to bound readback and texture uploads.
    property var frames: ({})
    property var requested: ({})
    property var pending: []
    property bool captureReady: false
    property var idle: ({})
    // Compare IDs only. Backend polling also replaces unchanged workspace arrays.
    readonly property string spaceIds: spaces.map(s => s.id).join(",")
    readonly property var visibleWindows: WM.windowList.filter(w => {
        if (!w.captureId) return false;
        if (w.workspaceId === current) return true;
        const i = spaces.findIndex(s => s.id === w.workspaceId);
        return i >= 0 && i * stride + thumbWidth > rail.contentX && i * stride < rail.contentX + rail.width;
    })
    function nextFrame() {
        if (!GlobalStates.overviewOpen || pending.length || (!nativeStream && !captureReady)) return;
        const now = Date.now();
        let best = null, age = 0;
        for (const w of visibleWindows) {
            if (w.targetRect && (w.targetRect.width <= 1 || w.targetRect.height <= 1)) continue;
            const active = w.workspaceId === current;
            const missing = !frames[w.captureId];
            // While moving, spend the frame budget only on missing desktop tiles.
            if (progress < 1 && (!active || !missing)) continue;
            if ((dragging || rail.moving || scrollPause.running) && !missing) continue;
            const first = requested[w.captureId] === undefined;
            const period = active ? (w.focused ? 33 : 105) : 1800;
            const delay = Math.min(active ? 480 : 3600, period * (idle[w.captureId] || 1));
            const elapsed = now - (requested[w.captureId] ?? 0);
            const score = first ? (active ? (missing ? 20000 : 10000) + (w.focused ? 2 : 1) : 9999) : elapsed / delay;
            if (score >= 1 && score > age) {
                best = w;
                age = score;
            }
        }
        if (!best || /\s/.test(best.captureId)) return;
        const id = best.captureId;
        pending = [id];
        requested[id] = now;
        const f = best.targetRect ?? best.rect;
        const extent = best.workspaceId === current
            ? Math.min(4096, Math.ceil(Math.max(f?.width || width, f?.height || height)))
            : Math.ceil(thumbWidth * 1.5);
        if (nativeStream) nativeStream.request(id, extent);
        else capture.write(id + " " + (frames[id] ? extent : -extent) + "\n");
    }
    function receiveFrame(id, url) {
        if (pending[0] !== id) return;
        pending = [];
        idle[id] = url ? 1 : Math.min(16, (idle[id] || 1) * 2);
        if (url && GlobalStates.overviewOpen && visibleWindows.some(w => w.captureId === id)) {
            const updated = {};
            for (const w of WM.windowList)
                if (frames[w.captureId]) updated[w.captureId] = frames[w.captureId];
            updated[id] = url;
            frames = updated;
        }
        Qt.callLater(nextFrame);
    }
    onCurrentChanged: {
        requested = ({});
        idle = ({});
        Qt.callLater(reveal);
    }
    property var streamComponent: null
    property var nativeStream: null
    property bool fallback: false
    readonly property string liveIds: WM.windowList.map(w => w.captureId).join("\n")
    onLiveIdsChanged: if (nativeStream) nativeStream.prune(liveIds.split("\n"))
    function startCapture() {
        const component = streamComponent;
        if (component?.status === Component.Ready)
            nativeStream = component.createObject(root);
        if (nativeStream) {
            nativeStream.ready.connect(root.receiveFrame);
            Qt.callLater(nextFrame);
        } else {
            console.warn("Overview using standalone preview helper", component?.errorString() ?? "extension unavailable");
            fallback = true;
        }
    }
    Process {
        id: capture
        command: [Quickshell.shellPath("scripts/overview/es-preview")]
        stdinEnabled: true
        onExited: root.captureReady = false
        onStarted: {
            root.captureReady = true;
            root.pending = [];
            root.nextFrame();
        }
        running: root.fallback && GlobalStates.overviewOpen
        stdout: SplitParser {
            onRead: line => {
                if (root.pending.length)
                    root.receiveFrame(root.pending[0], line.length > 1 ? "data:image/jpeg;base64," + line : "");
            }
        }
    }
    Timer {
        interval: 16
        running: GlobalStates.overviewOpen && (root.nativeStream !== null || root.captureReady)
        repeat: true
        onTriggered: root.nextFrame()
    }

    Rectangle {
        anchors.fill: parent
        // Opaque even before any picture loads: a transparent surface here lets the
        // real windows and bar behind the overview show through (live video, whose
        // still frame may still be extracting or decoding on open).
        color: Appearance.colors.colLayer0Base
        // The current wallpaper (a still frame for live video) behind everything,
        // dimmed just enough that the previews stay readable over any picture.
        // The default picture underlays the still so there is never a gap.
        Image {
            anchors.fill: parent
            visible: root.wallpaperIsVideo
            source: root.urlOf(root.defaultWallpaper)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            smooth: true
            mipmap: true
            sourceSize.width: root.screen?.width ?? 1920
        }
        Image {
            anchors.fill: parent
            source: root.backdrop
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            smooth: true
            mipmap: true
            sourceSize.width: root.screen?.width ?? 1920
            onStatusChanged: {
                if (!root.wallpaperIsVideo)
                    return;
                if (status === Image.Ready) {
                    root.stillReady = true;
                    stillRetry.stop();
                } else if (status === Image.Error && root.stillAttempt < 8) {
                    stillRetry.restart();
                }
            }
        }
        Rectangle {
            anchors.fill: parent
            color: Appearance.colors.colLayer0Base
            opacity: 0.42
        }
        MouseArea {
            anchors.fill: parent
            onClicked: GlobalStates.overviewOpen = false
        }
    }
    EsWorkspace {
        host: root
        workspace: root.selected
        anchors.fill: parent
    }

    property var grabbed: null
    property point startPoint
    property point pointer
    property bool dragging: false
    readonly property real railLeft: strip.x + rail.x
    readonly property real railTop: strip.y + rail.y
    readonly property int destination: {
        if (!dragging || pointer.y < railTop || pointer.y > railTop + rail.height
                || pointer.x < railLeft || pointer.x > railLeft + rail.width) return -1;
        const offset = pointer.x - railLeft + rail.contentX - 4;
        const index = Math.floor(offset / stride);
        return offset >= 0 && offset % stride < thumbWidth && index < spaces.length ? index : -1;
    }
    readonly property real thumbHeight: Math.min(78, height * 0.1, 140 * screen.height / screen.width)
    readonly property real thumbWidth: Math.min(width * 0.36, thumbHeight * screen.width / screen.height)
    readonly property real stride: thumbWidth + 8

    function pan(delta) {
        rail.contentX = Math.max(0, Math.min(rail.contentWidth - rail.width, rail.contentX + delta));
    }
    function reveal() {
        const i = spaces.findIndex(s => s.id === current);
        if (i >= 0 && !dragging) pan(i * stride + thumbWidth / 2 - rail.width / 2 - rail.contentX);
    }
    onSpaceIdsChanged: Qt.callLater(reveal)
    Timer { id: scrollPause; interval: 100 }
    Component.onCompleted: {
        startCapture();
        prepareStill();
        Qt.callLater(reveal);
        progress = 1;
    }

    Timer {
        interval: 16
        repeat: true
        running: root.dragging && root.pointer.y < root.topInset
        onTriggered: {
            if (root.pointer.x < root.railLeft + 36) root.pan(-10);
            else if (root.pointer.x > root.railLeft + rail.width - 36) root.pan(10);
        }
    }

    Rectangle {
        id: strip
        anchors.horizontalCenter: parent.horizontalCenter
        visible: root.spaces.length > 0
        width: rail.width + 12
        radius: Appearance.rounding.small
        height: root.topInset - root.gap
        color: Appearance.colors.colPanelFrost
        y: -height * (1 - root.progress)

        Flickable {
            id: rail
            anchors.horizontalCenter: parent.horizontalCenter
            y: 6
            width: Math.min(root.width * 0.48, contentWidth)
            height: root.thumbHeight + 8
            contentWidth: Math.max(0, root.spaces.length * root.stride)
            contentHeight: height
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.HorizontalFlick
            clip: true
            interactive: !root.dragging

            Repeater {
                model: root.spaces.length
                delegate: Item {
                    id: desk
                    required property int index
                    readonly property var space: root.spaces[index]
                    readonly property bool active: space?.id === root.current
                    x: 4 + index * root.stride
                    y: 4
                    width: root.thumbWidth
                    height: root.thumbHeight
                    Rectangle {
                        anchors.fill: parent
                        radius: Appearance.rounding.verysmall
                        color: desk.active ? Appearance.colors.colLayer2 : Appearance.colors.colLayer1
                    }
                    MouseArea {
                        id: choose
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            WM.switchWorkspace(desk.space.id);
                        }
                    }
                    EsWorkspace {
                        host: root
                        workspace: desk.space
                        miniature: true
                        anchors.fill: parent
                        anchors.margins: 3
                    }
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -2
                        radius: Appearance.rounding.chip
                        color: "transparent"
                        border.width: desk.active || root.destination === desk.index ? 3 : 1
                        border.color: root.destination === desk.index
                            ? Appearance.colors.colPrimary
                            : desk.active
                                ? Appearance.colors.colSecondary
                                : choose.containsMouse
                                    ? Tacit.inkMain
                                    : ColorUtils.transparentize(Appearance.colors.colOnLayer1, 0.667)
                    }
                }
            }
        }
        WheelHandler {
            orientation: Qt.Horizontal
            target: null
            onWheel: event => {
                scrollPause.restart();
                root.pan(-(event.pixelDelta.x || event.angleDelta.x * 0.8));
                event.accepted = true;
            }
        }
        WheelHandler {
            target: null
            onWheel: event => {
                scrollPause.restart();
                const d = event.pixelDelta.x || event.pixelDelta.y || (event.angleDelta.x || event.angleDelta.y) * 0.8;
                root.pan(-d);
                event.accepted = true;
            }
        }
    }

    Rectangle {
        z: 20
        visible: root.dragging
        width: Math.min(root.width * 0.22, 210)
        height: width * 0.62
        x: root.pointer.x - width / 2
        y: root.pointer.y - height / 2
        radius: Appearance.rounding.verysmall
        color: Appearance.colors.colLayer1
        border.width: 1
        border.color: Appearance.colors.colPrimary
        opacity: 0.86
        Image {
            anchors.fill: parent
            anchors.margins: 3
            cache: false
            source: root.frames[root.grabbed?.captureId] ?? ""
            fillMode: Image.PreserveAspectFit
        }
        Text {
            anchors.centerIn: parent
            width: parent.width - 12
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: root.grabbed?.title || root.grabbed?.appId || ""
            color: Tacit.inkMain
            style: Text.Outline
            styleColor: Tacit.ground
        }
    }

}
