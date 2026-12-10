pragma ComponentBehavior: Bound

import QtQuick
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
// pins/unpins. While an app is starting its icon breathes until a window
// lands (PaletteDock's cue).
Item {
    id: root

    required property var appToplevel
    property int lastFocused: -1
    property bool launching: false

    readonly property bool isSeparator: appToplevel?.appId === "SEPARATOR"
    readonly property var toplevels: appToplevel?.toplevels ?? []
    readonly property bool appIsRunning: toplevels.length > 0
    readonly property bool appIsActive: toplevels.some(t => t.activated === true)
    readonly property var known: ({ "settings": "tune", "foot": "terminal", "thyris": "public", "browser": "public", "browser-cef": "public" })
    readonly property string symbol: known[appToplevel?.appId ?? ""] ?? ""
    readonly property int iconSize: Math.max(24, Config.options.dock.height - 24)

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

    implicitWidth: isSeparator ? 9 : iconSize + 8
    implicitHeight: iconSize + 8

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
        enabled: !root.isSeparator
    }

    Rectangle {
        anchors.fill: parent
        radius: Tacit.radius.panel
        visible: !root.isSeparator
        color: mouse.pressed ? ColorUtils.applyAlpha(Tacit.inkMain, Tacit.wash.pressed)
             : hover.hovered ? ColorUtils.applyAlpha(Tacit.inkMain, Tacit.wash.hover)
             : "transparent"

        Behavior on color {
            ColorAnimation {
                duration: Appearance.animationCurves.expressiveFastSpatialDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
            }
        }
    }

    // separator between pinned and running-only programs
    Rectangle {
        visible: root.isSeparator
        anchors.centerIn: parent
        width: 1
        height: root.iconSize * 0.6
        color: Tacit.hairline
    }

    Item {
        id: iconBox
        visible: !root.isSeparator
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        scale: mouse.pressed ? 0.97 : 1

        Behavior on scale {
            NumberAnimation {
                duration: Appearance.animationCurves.expressiveFastSpatialDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
            }
        }
        opacity: root.launching ? breath : 1
        property real breath: 1
        SequentialAnimation on breath {
            running: root.launching
            loops: Animation.Infinite
            NumberAnimation { to: 0.45; duration: 650; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1; duration: 650; easing.type: Easing.InOutSine }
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
        }
        StyledText {
            anchors.centerIn: parent
            visible: root.symbol.length === 0 && root.iconPath.length === 0
            text: root.label.charAt(0).toUpperCase()
            font.pixelSize: Tacit.size.row
            font.weight: Font.DemiBold
            color: Tacit.inkMain
        }

        // running windows: up to three dashes under the icon (the active one on the accent)
        Row {
            anchors.bottom: parent.bottom
            anchors.bottomMargin: -4
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 3
            visible: root.appIsRunning

            Repeater {
                model: Math.min(root.toplevels.length, 3)
                delegate: Rectangle {
                    required property int index
                    width: root.toplevels.length <= 3 ? 10 : 4
                    height: 4
                    radius: height / 2
                    color: root.appIsActive ? Tacit.accent : ColorUtils.applyAlpha(Tacit.inkMain, 0.4)
                }
            }
        }
    }

    // the program's name above it while pointed at
    Rectangle {
        visible: opacity > 0 && !root.isSeparator
        opacity: hover.hovered ? 1 : 0
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.top
        anchors.bottomMargin: 10
        width: tipText.implicitWidth + 22
        height: 28
        radius: Tacit.radius.panel
        color: Appearance.m3colors.m3surfaceContainerHigh
        border.width: 1
        border.color: Tacit.hairline

        Behavior on opacity {
            NumberAnimation {
                duration: Appearance.animationCurves.expressiveFastSpatialDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
            }
        }

        StyledText {
            id: tipText
            anchors.centerIn: parent
            text: root.label
            font.pixelSize: Appearance.font.pixelSize.smallish
            color: Tacit.inkMain
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: !root.isSeparator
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
