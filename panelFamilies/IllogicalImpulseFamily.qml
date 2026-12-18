import QtQuick
import Quickshell

import qs.modules.common
import qs.modules.newbar
import qs.modules.ii.background
import qs.modules.ii.bluetooth
import qs.modules.ii.island
import qs.modules.ii.lock
import qs.modules.ii.mediaControls
import qs.modules.ii.notificationPopup
import qs.modules.ii.onScreenDisplay
import qs.modules.ii.onScreenKeyboard
import qs.modules.ii.overview
import qs.modules.ii.superLauncher
import qs.modules.ii.polkit
import qs.modules.ii.settings
import qs.modules.ii.sessionScreen
import qs.modules.ii.sidebarRight
import qs.modules.ii.overlay
import qs.modules.ii.volumePopup
import qs.modules.ii.systemDrawer
import qs.modules.ii.wallpaperSelector
import qs.modules.ii.desktopMenu
import qs.modules.ii.desktopIcons
import qs.modules.ii.windowMenu
import qs.modules.ii.frame

Scope {
    id: family

    // Tacit's experience is fixed (owner, 2026-09-30: no end-4 options). These values are held at
    // the source, so every reader stays as it is; Settings has no switch for them, and the old
    // panel, a preset or a hand edit that changes one is turned back:
    //   the notch on, showing volume and brightness (off, end-4's on-screen meter loaded);
    //   the grid on SUPER+Tab, not end-4's stacked layout; Tacit's lock, not hyprlock
    //   (hyprlock stays the fallback for a crashed shell, keybinds.lua).
    function holdTacit() {
        if (!Config.ready)
            return;
        const o = Config.options;
        if (!o.island.enable)
            o.island.enable = true;
        if (!o.island.states.volume)
            o.island.states.volume = true;
        if (!o.island.states.brightness)
            o.island.states.brightness = true;
        if (o.overview.style !== "default")
            o.overview.style = "default";
        if (o.lock.useHyprlock)
            o.lock.useHyprlock = false;
        if (o.bar.showBackground) {
            if (o.island.bodyStyle !== "bar")
                o.island.bodyStyle = "bar";
        } else {
            if (o.island.bodyStyle !== "solid")
                o.island.bodyStyle = "solid";
            if (o.bar.drawerStyle === "attached")
                o.bar.drawerStyle = "floating";
        }
    }
    Component.onCompleted: family.holdTacit()
    property bool barBackgroundWatched: Config.options.bar.showBackground
    onBarBackgroundWatchedChanged: family.holdTacit()
    Connections {
        target: Config
        function onReadyChanged() { family.holdTacit(); }
    }
    Connections {
        target: Config.options.island
        function onEnableChanged() { family.holdTacit(); }
    }
    Connections {
        target: Config.options.island.states
        function onVolumeChanged() { family.holdTacit(); }
        function onBrightnessChanged() { family.holdTacit(); }
    }
    Connections {
        target: Config.options.overview
        function onStyleChanged() { family.holdTacit(); }
    }
    Connections {
        target: Config.options.lock
        function onUseHyprlockChanged() { family.holdTacit(); }
    }

    // The bar and the vertical bar have their own switch, bar.enable, off and in no Settings row: the
    // notch replaced them, and turning the notch off used to bring the end-4 bar back.
    // The top strip (Settings > Bar). Off: the shell falls back to the pre-bar layout (no
    // strip, notch standalone, control panel bottom-right, notifications at the top corner).
    // Stacking between the notch and the strip is settled by layer, not load order (Island.qml).
    PanelLoader { extraCondition: Config.options.island.enable; component: Island {} }
    PanelLoader { extraCondition: Config.options.bar.show; component: NewBar {} }
    // The taskbar on its own bottom strip, only while the menu bar is at
    // the top (the notch then sits in the bar's centre). With the bar at
    // the bottom the taskbar stays inside it.
    PanelLoader { extraCondition: Config.options.bar.show && !Config.options.bar.bottom && Config.options.bar.showTaskbarIcons; component: BottomTaskbar {} }
    Connections {
        target: Config.options.bar
        function onShowChanged() {
            if (Config.options.bar.show) return;
            GlobalStates.sidebarRightOpen = false;
            GlobalStates.volumeOpen = false;
            GlobalStates.networkOpen = false;
            GlobalStates.batteryOpen = false;
            GlobalStates.brightnessOpen = false;
            GlobalStates.trayOpen = false;
        }
        function onShowBackgroundChanged() { family.holdTacit(); }
    }
    PanelLoader { component: Background {} }
    PanelLoader { component: Lock {} }
    PanelLoader { component: Dusk {} }
    // Loaded, but no longer the surface SUPER+M reaches: MediaControls.qml hands the toggle and
    // the `mediaControls` IPC to the notch whenever the island owns media, and opens its own
    // popup only when it does not - or when a kept bar's media widget asks for it. Loading it is
    // what keeps those shortcuts registered at all.
    PanelLoader { component: MediaControls {} }
    // Always loaded: this panel owns the notification centre and the `notifications` IPC as well as
    // the popup, and the shipped defaults (island on, its notification state on) meant a fresh
    // install had no centre at all. The popup itself stands down for the island inside the file.
    PanelLoader { component: NotificationPopup {} }
    // Always loaded: the bar owns the volume popup the bar's volume button opens (GlobalStates.volumeOpen).
    PanelLoader { component: VolumePopup {} }
    // The bar's other drawers share the same shell and the bar's material: each is always
    // loaded so its button works on the first press, and each stays closed until opened.
    PanelLoader { component: NetworkDrawer {} }
    PanelLoader { component: BatteryDrawer {} }
    PanelLoader { component: BrightnessDrawer {} }
    PanelLoader { component: TrayDrawer {} }
    // Always loaded: the notch is suppressed on the lock and session screens, and the volume and
    // brightness keys would give no feedback there. The file mutes its own triggers (meters, gamma,
    // the sink-protection warning) while the notch can answer, so exactly one of them says each.
    PanelLoader { component: OnScreenDisplay {} }
    PanelLoader { component: OnScreenKeyboard {} }
    PanelLoader { component: Overlay {} }
    PanelLoader { component: Overview {} }
    // Always loaded: the supershell launcher window (apps + clipboard), opened by
    // GlobalStates.searchOpen from Overview's shortcuts/IPC, the bar button and
    // the desktop widget; it stands down on its own while it is not open.
    PanelLoader { component: SuperLauncher {} }
    PanelLoader { component: Polkit {} }
    // Pairing questions from BlueZ, in the polkit window's shape. Needs quiet-btagent running;
    // with no agent, the sheet simply never appears and BlueZ refuses the pairing itself.
    PanelLoader { component: BluetoothPairing {} }
    // Keyring unlock / new password / confirm from tacit-keyring-prompter (gcr prompter replacement) through DialogBridge.
    // Screen-share picker for xdph's custom_picker_binary (tacit-share-picker); also keeps DialogBridge connected.
    // "Open with" menu for tacit-portal's AppChooser (DialogBridge kind open.choose).
    PanelLoader { component: SessionScreen {} }
    PanelLoader { component: SidebarRight {} }
    PanelLoader { component: WallpaperSelector {} }
    PanelLoader { component: Settings {} }
    PanelLoader { component: DesktopMenu {} }
    // the Desktop folder's files as tags on the wallpaper
    PanelLoader { component: DesktopTags {} }
    // the window band's menu (a right click on a window's top edge); loading it also starts WindowBand, which
    // listens for the band's events from the moment the shell starts
    PanelLoader { component: WindowMenu {} }
    PanelLoader { component: NiriBackdrop {} }
    PanelLoader { component: ScreenFrame {} }
}
