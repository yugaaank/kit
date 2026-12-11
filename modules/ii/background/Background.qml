pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.widgetCanvas
import qs.modules.common.functions as CF
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.clock
import qs.modules.ii.background.widgets.weather
import qs.modules.ii.background.widgets.media
import qs.modules.ii.background.widgets.images
import qs.modules.ii.background.widgets.resources
import qs.modules.ii.background.widgets.visualizer
import qs.modules.ii.background.widgets.calendar
import qs.modules.ii.background.widgets.worldclock
import qs.modules.ii.background.widgets.usercard
import qs.modules.ii.background.widgets.notes
import qs.modules.ii.background.widgets.todo
import qs.modules.ii.background.widgets.timers

Variants {
    id: root
    model: Quickshell.screens

    PanelWindow {
        id: bgRoot

        required property var modelData

        property list<HyprlandWorkspace> workspacesForMonitor: Hyprland.workspaces.values.filter(workspace => workspace.monitor && workspace.monitor.name == monitor.name)
        property var activeWorkspaceWithFullscreen: workspacesForMonitor.filter(workspace => ((workspace.toplevels.values.filter(window => window.wayland?.fullscreen)[0] != undefined) && workspace.active))[0]
        // The wallpaper is this window, and while the session is locked the compositor paints the lock
        // surface over black instead of the layers under it (misc:session_lock_xray is off), so this window
        // gets no frame callback for as long as the lock is up. Qt hides a Wayland window whose frame
        // callback is later than QT_WAYLAND_FRAME_CALLBACK_TIMEOUT (qs-supervise sets 2 s) and shows it
        // again only when that callback arrives; a callback the compositor drops instead (on 0.56+ a
        // pending one is lost across a resume - hyprwm/Hyprland#16105) leaves the window unmapped for the
        // rest of the session. The boot still swaybg holds under this one is what shows then, and no
        // wallpaper change can appear on it until Tacit is restarted. Shown again on unlock, without
        // waiting for any callback to come back.
        property bool windowShown: true
        visible: bgRoot.windowShown

        readonly property bool hiddenForFullscreen: !GlobalStates.screenLocked
            && (activeWorkspaceWithFullscreen != undefined)
            && Config?.options.background.hideWhenFullscreen

        property HyprlandMonitor monitor: Hyprland.monitorFor(modelData)

        // The panel's own pixels: its logical size at the scale the compositor gives it. Qt's
        // devicePixelRatio is not that number - at 125% it says 2 - and the picture, decoded at that
        // size, came out at 62.5% of the panel in its top-left corner over the boot still (2026-11-01,
        // at 125, 150 and 175%; 100 and 200% were right).
        readonly property size panelPixels: {
            const scale = WM.monitorGeometry(bgRoot.screen).scale;
            return Qt.size(Math.round(bgRoot.screen.width * scale), Math.round(bgRoot.screen.height * scale));
        }

        // The wallpaper itself is drawn by skwd-wall on its own surface now; this
        // frozen config path only feeds the invisible sampler widget frost blurs.
        property string wallpaperPath: Config.options.background.wallpaperPath
        readonly property Item widgetWallpaper: sampler

        screen: modelData
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: GlobalStates.screenLocked ? WlrLayer.Overlay : WlrLayer.Background
        WlrLayershell.namespace: "quickshell:background"
        WlrLayershell.keyboardFocus: GlobalStates.desktopWidgetKeyboardFocus
            ? WlrKeyboardFocus.OnDemand
            : WlrKeyboardFocus.None
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: {
            // The wallpaper is skwd-wall's surface above this one's ground.
            return Appearance.m3colors.m3background;
        }
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        Connections {
            target: mediaLoader
            // The media widget asks for a reset by switching its loader off; it comes back once
            // the fade has actually unloaded it. Off and on inside one tick loads nothing new.
            function onActiveChanged() {
                if (!mediaLoader.active && !mediaLoader.enableLoading)
                    mediaLoader.enableLoading = true
            }
        }

        Connections {
            target: GlobalStates
            function onScreenLockedChanged() {
                if (!GlobalStates.screenLocked) {
                    // Off and on again a turn apart: off and on inside one turn is not a show. A window that
                    // was never hidden only blinks for that one frame.
                    bgRoot.windowShown = false
                    showWindowTimer.start()
                }
            }
        }
        // A full-screen window keeps the compositor from answering this window's frame callbacks, so a frame drawn
        // under it (the first crossfade and palette, under Setup on Tacit's live system) is the late callback that
        // hides the window above, and nothing showed it again: Try Tacit's desktop stayed Hyprland's background
        // colour, no picture and no wallpaper change ever on it (2026-11-12). Shown again when it goes, as on unlock
        // (only then: this var changes with every window that opens or closes).
        property bool underFullscreen: false
        onActiveWorkspaceWithFullscreenChanged: {
            const covered = !!bgRoot.activeWorkspaceWithFullscreen
            if (bgRoot.underFullscreen && !covered) {
                bgRoot.windowShown = false
                showWindowTimer.start()
            }
            bgRoot.underFullscreen = covered
        }
        Timer {
            id: showWindowTimer
            interval: 0
            onTriggered: bgRoot.windowShown = true
        }

        Item {
            id: backgroundContent
            anchors.fill: parent
            // No fade either way: leaving a full-screen desktop, a fade-in from nothing shows what is
            // under the picture (the window's ground, or the boot still on a video) for its length,
            // and going in, the full-screen window covers the picture already.
            opacity: bgRoot.hiddenForFullscreen ? 0 : 1
            enabled: !bgRoot.hiddenForFullscreen

            // Invisible sampler for widget frost: loads the frozen config picture
            // (skwd-wall draws the wallpaper itself, on its own surface above this).
            WallpaperImage {
                id: sampler
                anchors.fill: parent
                visible: false
                target: bgRoot.wallpaperPath
                view: bgRoot.panelPixels
            }

            DropArea {
                anchors.fill: parent
                keys: ["text/uri-list"]

                onEntered: (drag) => {
                    drag.accepted = drag.hasUrls
                    DesktopIcons.dropCount = drag.hasUrls ? drag.urls.length : 0
                }

                onExited: DesktopIcons.dropCount = 0

                onDropped: (drop) => {
                    if (!drop.hasUrls) {
                        drop.accepted = false
                        DesktopIcons.dropCount = 0
                        return
                    }
                    if (!DesktopIcons.hidden) {
                        // files dropped on the desktop are put in the Desktop folder, where the icons show them
                        DesktopIcons.put(drop.urls, drop.keyboardModifiers, drop.source !== null)
                    } else {
                        for (const u of drop.urls)
                            Quickshell.execDetached(["xdg-open", u])
                    }
                    drop.accept()
                    DesktopIcons.dropCount = 0
                }

                // The desktop as a drop target while its icons are hidden: a dashed frame
                // and one chip, never a wash over the whole screen.
                Item {
                    id: dropOverlay
                    anchors.fill: parent
                    visible: parent.containsDrag && DesktopIcons.hidden
                    opacity: visible ? 1 : 0
                    Behavior on opacity {
                        NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                    }

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 10
                        radius: 22
                        color: "transparent"
                        border.width: 2
                        border.color: CF.ColorUtils.transparentize(Appearance.colors.colPrimary, 0.35)
                    }

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 64
                        implicitWidth: chip.implicitWidth + 34
                        implicitHeight: 46
                        radius: Appearance.rounding.full
                        color: CF.ColorUtils.transparentize(Appearance.m3colors.m3surfaceContainer, 0.08)
                        border.width: 1
                        border.color: CF.ColorUtils.transparentize(Appearance.colors.colPrimary, 0.6)

                        RowLayout {
                            id: chip
                            anchors.centerIn: parent
                            spacing: 9
                            MaterialSymbol {
                                text: "file_open"
                                iconSize: 20
                                color: Appearance.colors.colPrimary
                            }
                            StyledText {
                                text: Translation.tr("Drop to open")
                                font.pixelSize: Appearance.font.pixelSize.normal
                                color: Appearance.colors.colOnLayer1
                            }
                        }
                    }
                }
            }

            WidgetCanvas {
                id: widgetCanvas
                parent: backgroundContent
                anchors.fill: parent
                // the canvas takes every left press on the empty desktop (the rubber band), above desktopRightClickArea,
                // so a click there lets go of the desktop's files here
                onClicked: DesktopIcons.clear()

                // the widgets switched on while the desktop runs, not loaded on with it: each looks for a free spot as it
                // comes (AbstractBackgroundWidget.takeFreeSpot)
                property var switchedOn: ({})
                Instantiator {
                    model: ["visualizer", "customImage", "calendar", "weather", "clock", "notes", "media", "images",
                        "resources", "worldClock", "userCard", "todo", "timers"]
                    delegate: Connections {
                        required property string modelData
                        target: Config.options.background.widgets[modelData]
                        function onEnableChanged() { widgetCanvas.switchedOn[modelData] = Config.ready && target.enable }
                    }
                }

                transitions: Transition {
                    PropertyAnimation {
                        properties: "width,height"
                        duration: Appearance.animation.elementMove.duration
                        easing.type: Appearance.animation.elementMove.type
                        easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
                    }
                    AnchorAnimation {
                        duration: Appearance.animation.elementMove.duration
                        easing.type: Appearance.animation.elementMove.type
                        easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
                    }
                }
                FadeLoader {
                    shown: Config.options.background.widgets.visualizer.enable
                        && (Config.options.background.screenList.length === 0
                            || Config.options.background.screenList.includes(bgRoot.screen.name))
                    sourceComponent: VisualizerWidget {
                        screenWidth: bgRoot.screen.width
                        screenHeight: bgRoot.screen.height
                        scaledScreenWidth: bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale: 1
                    }
                }
                FadeLoader {
                    shown: Config.options.background.widgets.customImage.enable
                        && (Config.options.background.screenList.length === 0
                            || Config.options.background.screenList.includes(bgRoot.screen.name))
                    sourceComponent: CustomImage {
                        screenWidth:        bgRoot.screen.width
                        screenHeight:       bgRoot.screen.height
                        scaledScreenWidth:  bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale:     1
                        wallpaperItem: bgRoot.widgetWallpaper
                    }
                }
                FadeLoader {
                    shown: Config.options.background.widgets.calendar.enable
                        && (Config.options.background.screenList.length === 0
                            || Config.options.background.screenList.includes(bgRoot.screen.name))
                    sourceComponent: CalendarWidget {
                        screenWidth: bgRoot.screen.width
                        screenHeight: bgRoot.screen.height
                        scaledScreenWidth: bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale: 1
                        wallpaperItem: bgRoot.widgetWallpaper
                    }
                }
                FadeLoader {
                    shown: Config.options.background.widgets.weather.enable
                        && (Config.options.background.screenList.length === 0
                            || Config.options.background.screenList.includes(bgRoot.screen.name))
                    sourceComponent: WeatherWidget {
                        screenWidth: bgRoot.screen.width
                        screenHeight: bgRoot.screen.height
                        scaledScreenWidth: bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale: 1
                        wallpaperItem: bgRoot.widgetWallpaper
                    }
                }
                FadeLoader {
                    shown: Config.options.background.widgets.clock.enable
                        && (GlobalStates.screenLocked
                            || Config.options.background.screenList.length === 0
                            || Config.options.background.screenList.includes(bgRoot.screen.name))
                    sourceComponent: ClockWidget {
                        screenWidth: bgRoot.screen.width
                        screenHeight: bgRoot.screen.height
                        scaledScreenWidth: bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale: 1
                        wallpaperSafetyTriggered: bgRoot.wallpaperSafetyTriggered
                        wallpaperItem: bgRoot.widgetWallpaper
                    }
                }
                FadeLoader {
                    shown: Config.options.background.widgets.notes.enable
                        && (Config.options.background.screenList.length === 0
                            || Config.options.background.screenList.includes(bgRoot.screen.name))
                    sourceComponent: NotesWidget {
                        screenWidth: bgRoot.screen.width
                        screenHeight: bgRoot.screen.height
                        scaledScreenWidth: bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale: 1
                        wallpaperItem: bgRoot.widgetWallpaper
                    }
                }
                FadeLoader {
                    id: mediaLoader
                    property bool enableLoading: true
                    shown: Config.options.background.widgets.media.enable && enableLoading
                        && (Config.options.background.screenList.length === 0
                            || Config.options.background.screenList.includes(bgRoot.screen.name))
                    sourceComponent: MediaWidget {
                        screenWidth: bgRoot.screen.width
                        screenHeight: bgRoot.screen.height
                        scaledScreenWidth: bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale: 1
                        wallpaperItem: bgRoot.widgetWallpaper
                    }
                    onLoaded: {
                        if (item && item.requestReset) {
                            item.requestReset.connect(() => {
                                mediaLoader.enableLoading = false
                            })
                        }
                    }
                }
                FadeLoader {
                    shown: Config.options.background.widgets.images.enable
                        && (Config.options.background.screenList.length === 0
                            || Config.options.background.screenList.includes(bgRoot.screen.name))
                    sourceComponent: ImageConverterWidget {
                        screenWidth:        bgRoot.screen.width
                        screenHeight:       bgRoot.screen.height
                        scaledScreenWidth:  bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale:     1
                        wallpaperItem: bgRoot.widgetWallpaper
                    }
                }
                FadeLoader {
                    shown: Config.options.background.widgets.resources.enable
                        && (Config.options.background.screenList.length === 0
                            || Config.options.background.screenList.includes(bgRoot.screen.name))
                    sourceComponent: ResourcesWidget {
                        screenWidth:        bgRoot.screen.width
                        screenHeight:       bgRoot.screen.height
                        scaledScreenWidth:  bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale:     1
                        wallpaperItem: bgRoot.widgetWallpaper
                    }
                }
                FadeLoader {
                    shown: Config.options.background.widgets.worldClock.enable
                        && (Config.options.background.screenList.length === 0
                            || Config.options.background.screenList.includes(bgRoot.screen.name))
                    sourceComponent: WorldClockWidget {
                        screenWidth: bgRoot.screen.width
                        screenHeight: bgRoot.screen.height
                        scaledScreenWidth: bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale: 1
                        wallpaperItem: bgRoot.widgetWallpaper
                    }
                }
                FadeLoader {
                    shown: Config.options.background.widgets.userCard.enable
                        && (Config.options.background.screenList.length === 0
                            || Config.options.background.screenList.includes(bgRoot.screen.name))
                    sourceComponent: UserCardWidget {
                        screenWidth: bgRoot.screen.width
                        screenHeight: bgRoot.screen.height
                        scaledScreenWidth: bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale: 1
                        wallpaperItem: bgRoot.widgetWallpaper
                    }
                }
                FadeLoader {
                    shown: Config.options.background.widgets.todo.enable
                        && (Config.options.background.screenList.length === 0
                            || Config.options.background.screenList.includes(bgRoot.screen.name))
                    sourceComponent: TodoWidget {
                        screenWidth: bgRoot.screen.width
                        screenHeight: bgRoot.screen.height
                        scaledScreenWidth: bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale: 1
                        wallpaperItem: bgRoot.widgetWallpaper
                    }
                }
                FadeLoader {
                    shown: Config.options.background.widgets.timers.enable
                        && (Config.options.background.screenList.length === 0
                            || Config.options.background.screenList.includes(bgRoot.screen.name))
                    sourceComponent: TimerWidget {
                        screenWidth:        bgRoot.screen.width
                        screenHeight:       bgRoot.screen.height
                        scaledScreenWidth:  bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale:     1
                        wallpaperItem: bgRoot.widgetWallpaper
                    }
                }
            }

            MouseArea {
                id: desktopRightClickArea
                anchors.fill: parent
                z: -2
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                // On the press as well as the click: a touchpad's two-finger tap sends its press and release in the same
                // instant, and the menu did not open for it where a mouse's click did (Discord, ://VIProto). Both do the
                // same, so a press that opened it and a click after it leave it open.
                function openMenu(mouse) {
                    GlobalStates.desktopMenuScreen = bgRoot.screen
                    GlobalStates.desktopMenuX = mouse.x
                    GlobalStates.desktopMenuY = mouse.y
                    GlobalStates.desktopMenuOpen = true
                }
                onPressed: (mouse) => {
                    if (mouse.button === Qt.RightButton)
                        desktopRightClickArea.openMenu(mouse)
                }
                onClicked: (mouse) => {
                    if (mouse.button === Qt.LeftButton) {
                        DesktopIcons.clear()
                        return
                    }
                    desktopRightClickArea.openMenu(mouse)
                }
            }
        }
    }
}
