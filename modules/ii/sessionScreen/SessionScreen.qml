import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

/**
 * The session menu as one centred card over a light scrim: a wallpaper header with the
 * greeting, four big actions, four small ones as text, the last-login/uptime line.
 * Warnings only when true. Arrows and Enter, Esc or a click outside cancels.
 */
Scope {
    id: root

    property string focusedScreenName: WM.compositor === "niri"
        ? (NiriBackend.focusedMonitor?.name ?? "")
        : (Hyprland.focusedMonitor?.name ?? "")

    property var focusedScreen: Quickshell.screens.find(s => s.name === root.focusedScreenName)
        ?? Quickshell.screens[0]
    // The screen the sheet opened on, kept while it is open: with focus following the pointer, the window and its
    // keyboard went to whichever screen the pointer crossed to, an armed Shut down with them
    property var sessionScreen: null
    Binding {
        target: root
        property: "sessionScreen"
        value: root.focusedScreen
        when: !GlobalStates.sessionOpen
        restoreMode: Binding.RestoreNone
    }

    Loader {
        id: sessionLoader
        active: GlobalStates.sessionOpen
        onActiveChanged: {
            if (sessionLoader.active) {
                Session.refreshCapabilities();
                // Opened from the control panel's footer: the panel hands over its corner.
                GlobalStates.sidebarRightOpen = false;
            }
        }

        Connections {
            target: GlobalStates
            function onScreenLockedChanged() {
                if (GlobalStates.screenLocked) {
                    GlobalStates.sessionOpen = false;
                }
            }
        }

        sourceComponent: PanelWindow {
            id: sessionRoot
            screen: root.sessionScreen
            visible: sessionLoader.active

            function hide() {
                GlobalStates.sessionOpen = false;
            }

            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell:session"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            // A light scrim, blurred by the layer rule: the desktop stays readable behind
            // a question about it. Not the 95% black of before.
            color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.7)

            anchors {
                top: true
                left: true
                right: true
            }

            implicitWidth: root.sessionScreen?.width ?? 0
            implicitHeight: root.sessionScreen?.height ?? 0

            // The eight actions, in reading order. The first four are the big row. `busy` is the
            // word the screen waits under, and only the twoPress five carry one: they are the
            // ones that stay on screen after the press.
            readonly property var actions: [
                { "icon": "power_settings_new", "label": Translation.tr("Shut down"), "busy": Translation.tr("Shutting down"), "run": () => Session.poweroff() },
                { "icon": "restart_alt", "label": Translation.tr("Restart"), "busy": Translation.tr("Restarting"), "run": () => Session.reboot() },
                { "icon": "dark_mode", "label": Translation.tr("Sleep"), "run": () => Session.suspend() },
                { "icon": "lock", "label": Translation.tr("Lock"), "run": () => Session.lock() },
                { "icon": "logout", "label": Translation.tr("Log out"), "busy": Translation.tr("Logging out"), "run": () => Session.logout() },
                { "icon": "downloading", "label": Translation.tr("Hibernate"), "busy": Translation.tr("Hibernating"), "run": () => Session.hibernate() },
                { "icon": "settings_applications", "label": Translation.tr("Firmware"), "busy": Translation.tr("Restarting"), "run": () => Session.rebootToFirmware() },
                { "icon": "browse_activity", "label": Translation.tr("Tasks"), "run": () => Session.launchTaskManager() }
            ]
            property int focusIndex: 3 // Lock: the one that cannot hurt
            // Shut down, Restart, Log out, Hibernate and Firmware (a restart into the firmware's setup) take every open
            // window with them and there is no undo: they ask a second time. The other three run on the first press.
            readonly property var twoPress: [0, 4, 5, 6]
            property int armedIndex: -1
            // when it was armed: a second press as quick as a double click's is that click, not a "Press again"
            property double armedAt: 0
            function shown(i) {
                return (i !== 5 || Session.canHibernate) && (i !== 6 || Session.canRebootToFirmware);
            }
            // systemctl queues the job and returns at once, so there is no exit code to wait for:
            // the session going away is the only success a power action has. The screen therefore
            // stays up under the word for it and gets out of the way only when the session dies or
            // the command comes back refused - it never delays the action itself.
            property string waitingFor: ""
            property string failedText: ""

            // Visual order differs from the actions[] reading order: the big
            // row follows the reference mock (Lock, Log out, Restart, Shut
            // down), the small row below holds the rest.
            readonly property var visualOrder: [3, 4, 1, 0]
            readonly property string wallpaperPath: Wallpapers.previewPath || Wallpapers.confirmedPath || Config.options.background.wallpaperPath || ""
            readonly property string greeting: {
                const h = new Date().getHours();
                const who = Quickshell.env("USER") ?? "";
                const hi = h < 12 ? Translation.tr("Good morning") : h < 18 ? Translation.tr("Good afternoon") : Translation.tr("Good evening");
                return who.length > 0 ? hi + ", " + who : hi;
            }
            function activate(i) {
                const action = sessionRoot.actions[i];
                if (!action || sessionRoot.waitingFor.length > 0)
                    return;
                if (sessionRoot.twoPress.includes(i) && sessionRoot.armedIndex !== i) {
                    sessionRoot.armedIndex = i;
                    sessionRoot.armedAt = Date.now();
                    sessionRoot.focusIndex = i;
                    disarmTimer.restart();
                    return;
                }
                if (sessionRoot.armedIndex === i && Date.now() - sessionRoot.armedAt < Qt.styleHints.mouseDoubleClickInterval)
                    return;
                sessionRoot.armedIndex = -1;
                sessionRoot.failedText = "";
                if (sessionRoot.twoPress.includes(i)) {
                    sessionRoot.waitingFor = action.busy;
                    action.run();
                    return;
                }
                sessionRoot.hide();
                action.run();
            }

            Connections {
                target: Session
                function onActionFailed(label, code) {
                    sessionRoot.waitingFor = "";
                    sessionRoot.failedText = Translation.tr("%1 was refused. Nothing happened.").arg(label);
                }
            }

            // An armed action left alone goes back to asking.
            Timer {
                id: disarmTimer
                interval: 5000
                onTriggered: sessionRoot.armedIndex = -1
            }
            // Opened from the palette's Restart or Shut down: already armed on it, so the palette's Enter asks the same
            // second question the screen asks, and a second Enter (or a click on "Press again") runs it.
            Component.onCompleted: {
                const i = GlobalStates.sessionArm;
                GlobalStates.sessionArm = -1;
                if (i >= 0 && sessionRoot.twoPress.includes(i)) {
                    sessionRoot.focusIndex = i;
                    sessionRoot.armedIndex = i;
                    sessionRoot.armedAt = Date.now();
                    disarmTimer.restart();
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: sessionRoot.hide()
            }

            Item {
                id: keys
                focus: true
                Keys.onPressed: event => {
                    const order = sessionRoot.visualOrder;
                    let pos = order.indexOf(sessionRoot.focusIndex);
                    if (pos < 0)
                        pos = 0;
                    const back = event.key === Qt.Key_Left || event.key === Qt.Key_Backtab;
                    if (event.key === Qt.Key_Escape) {
                        // hide() tears this window down: nothing below may touch it again
                        sessionRoot.hide();
                        event.accepted = true;
                        return;
                    } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) {
                        pos = (pos + 1) % order.length;
                    } else if (back) {
                        pos = (pos + order.length - 1) % order.length;
                    } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
                        // Two rows: up and down jump between them.
                        pos = (pos + 4) % order.length;
                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                        sessionRoot.activate(sessionRoot.focusIndex);
                        event.accepted = true;
                        return;
                    } else {
                        return;
                    }
                    sessionRoot.focusIndex = order[pos];
                    // Hibernate and Firmware are left out where they cannot work: the focus steps over them
                    while (!sessionRoot.shown(sessionRoot.focusIndex)) {
                        pos = (pos + (back ? order.length - 1 : 1)) % order.length;
                        sessionRoot.focusIndex = order[pos];
                    }
                    event.accepted = true;
                }
            }

            // The panel: one centred card — wallpaper header with the
            // greeting, the four big actions, the small row, the status line.
            Item {
                id: panelWrap
                anchors.centerIn: parent
                width: Math.min(880, parent.width - 32)
                height: panelCol.implicitHeight + 16
                property real shown: 0
                opacity: shown
                scale: 0.97 + 0.03 * shown
                transformOrigin: Item.Center
                Behavior on shown { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Component.onCompleted: shown = 1

                // Clicks on the panel itself must not reach the scrim's MouseArea.
                MouseArea {
                    anchors.fill: parent
                }

                Rectangle {
                    anchors.fill: parent
                    radius: 5
                    color: Appearance.m3colors.m3background
                    border.width: 1
                    border.color: Appearance.colors.colOutlineVariant
                }

                ColumnLayout {
                    id: panelCol
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 10

                    // Wallpaper header, inset like the reference.
                    Item {
                        id: headerItem
                        Layout.fillWidth: true
                        implicitHeight: 260

                        Image {
                            anchors.fill: parent
                            source: sessionRoot.wallpaperPath.length > 0 ? "file://" + sessionRoot.wallpaperPath : ""
                            asynchronous: true
                            fillMode: Image.PreserveAspectCrop
                            visible: status === Image.Ready

                            layer.enabled: visible
                            layer.effect: OpacityMask {
                                maskSource: Rectangle {
                                    width: headerItem.width
                                    height: headerItem.height
                                    radius: 8
                                }
                            }
                        }

                        Rectangle {
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: 12
                            implicitWidth: greetText.implicitWidth + 24
                            implicitHeight: 36
                            radius: 5
                            color: ColorUtils.transparentize(Appearance.m3colors.m3background, 0.35)

                            StyledText {
                                id: greetText
                                anchors.centerIn: parent
                                text: sessionRoot.waitingFor.length > 0
                                    ? sessionRoot.waitingFor + "…"
                                    : sessionRoot.greeting
                                font.family: Tacit.font.main
                                font.pixelSize: Appearance.font.pixelSize.normal
                                color: Appearance.colors.colOnSurface
                            }
                        }
                    }

                    // The four big actions (mock order), label under the icon.
                    // Explicit equal quarters: fillWidth alone lets the widest
                    // label skew the row.
                    Row {
                        Layout.fillWidth: true
                        spacing: 8
                        Repeater {
                            model: [3, 4, 1, 0]
                            delegate: BigAction {
                                required property int modelData
                                width: (parent.width - 3 * 8) / 4
                                height: 92
                                actionIndex: modelData
                            }
                        }
                    }

                    // Warnings, text only, only when true.
                    RowLayout {
                        Layout.fillWidth: true
                        visible: sessionRoot.failedText.length > 0
                        Warning {
                            visible: sessionRoot.failedText.length > 0
                            text: sessionRoot.failedText
                        }
                    }

                }
            }

            component BigAction: RippleButton {
                id: big
                property int actionIndex: 0
                readonly property bool current: sessionRoot.focusIndex === actionIndex
                implicitHeight: 92
                padding: 0
                // a click took the keyboard from `keys`, and Esc, the arrows and Enter went nowhere
                focusPolicy: Qt.NoFocus
                // One action at a time: while the session is on its way out the rest go quiet.
                enabled: sessionRoot.waitingFor.length === 0
                buttonRadius: 5
                colBackground: current ? Appearance.colors.colPrimary : Appearance.colors.colLayer2
                colBackgroundHover: Appearance.colors.colPrimary
                colRipple: Appearance.colors.colPrimaryActive
                releaseAction: () => sessionRoot.activate(actionIndex)
                contentItem: Item {
                    ColumnLayout {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -5
                        spacing: 6
                        MaterialSymbol {
                            Layout.alignment: Qt.AlignHCenter
                            text: sessionRoot.actions[big.actionIndex].icon
                            iconSize: 30
                            color: (big.current || big.hovered) ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSurface
                        }
                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            text: sessionRoot.armedIndex === big.actionIndex
                                ? Translation.tr("Press again")
                                : sessionRoot.actions[big.actionIndex].label
                            font.family: Tacit.font.main
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: (big.current || big.hovered) ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSurface
                        }
                    }
                }
            }

            component SmallAction: RippleButton {
                id: small
                property int actionIndex: 0
                readonly property bool current: sessionRoot.focusIndex === actionIndex
                implicitHeight: 32
                padding: 0
                focusPolicy: Qt.NoFocus
                enabled: sessionRoot.waitingFor.length === 0
                buttonRadius: 5
                colBackground: current ? Appearance.colors.colLayer2 : ColorUtils.transparentize(Appearance.colors.colLayer2, 1)
                colBackgroundHover: Appearance.colors.colLayer2
                colRipple: Appearance.colors.colLayer1Active
                releaseAction: () => sessionRoot.activate(actionIndex)
                contentItem: StyledText {
                    text: sessionRoot.armedIndex === small.actionIndex
                        ? Translation.tr("Press again")
                        : sessionRoot.actions[small.actionIndex].label
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    color: (small.current || small.hovered) ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                }
            }

            component Warning: RowLayout {
                property alias text: warningText.text
                spacing: 6
                MaterialSymbol {
                    text: "warning"
                    iconSize: 16
                    color: Appearance.colors.colError
                }
                StyledText {
                    id: warningText
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colError
                }
            }
        }
    }

    IpcHandler {
        target: "session"

        function toggle(): void {
            GlobalStates.sessionOpen = !GlobalStates.sessionOpen;
        }

        function close(): void {
            GlobalStates.sessionOpen = false;
        }

        function open(): void {
            GlobalStates.sessionOpen = true;
        }
    }

    CompositorGlobalShortcut {
        name: "sessionToggle"
        description: "Toggles session screen on press"

        onPressed: {
            GlobalStates.sessionOpen = !GlobalStates.sessionOpen;
        }
    }

    CompositorGlobalShortcut {
        name: "sessionOpen"
        description: "Opens session screen on press"

        onPressed: {
            GlobalStates.sessionOpen = true;
        }
    }

    CompositorGlobalShortcut {
        name: "sessionClose"
        description: "Closes session screen on press"

        onPressed: {
            GlobalStates.sessionOpen = false;
        }
    }
}
