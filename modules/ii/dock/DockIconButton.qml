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
// pins/unpins. While an app is starting its icon bounces until a window
// lands (the macOS cue every unixporn dock ships).
Item {
    id: root

    required property var appToplevel
    property int lastFocused: -1
    property bool launching: false
    // pointer x in the row's resting coordinates (DockContent tracks it);
    // the magnification bell below reads it, -1 when away
    property real pointerX: -1

    // macOS-style magnification: a cosine bell peaking at 1.5x under the
    // pointer, falling to 1 at 2.2 icon widths away
    readonly property real magnify: {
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
    readonly property int iconSize: Config.options.dock.iconSize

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

    Component.onCompleted: refreshEntry()
    onAppToplevelChanged: refreshEntry()

    readonly property string iconPath: root.symbol.length === 0
        ? Quickshell.iconPath(root.entry?.icon ?? AppSearch.guessIcon(root.appToplevel?.appId ?? ""), true) : ""
    readonly property string label: root.entry?.name ?? root.appToplevel?.appId ?? ""

    implicitWidth: iconSize + 8
    // plus room under the icon for the running dashes, inside the pill
    implicitHeight: iconSize + 16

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
        anchors.top: parent.top
        anchors.topMargin: 4
        anchors.horizontalCenter: parent.horizontalCenter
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
            NumberAnimation { to: -12; duration: 280; easing.type: Easing.OutQuad }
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
        anchors.bottomMargin: 4
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 3
        visible: root.appIsRunning

        Repeater {
            model: Math.min(root.toplevels.length, 3)
            delegate: Rectangle {
                required property int index
                width: 4
                height: 4
                radius: 2
                color: root.appIsActive ? Tacit.accent : ColorUtils.applyAlpha(Tacit.inkMain, 0.4)
            }
        }
    }

    // the program's name above it while pointed at: the shared tooltip the
    // bar buttons use (PopupToolTip), not a dock-local pill
    PopupToolTip {
        anchorEdges: Edges.Top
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
                TaskbarApps.togglePin(root.appToplevel?.appId ?? "");
        }
    }
}
