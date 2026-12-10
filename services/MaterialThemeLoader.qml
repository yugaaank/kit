pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import QtQuick
import Quickshell

/**
 * Palette source is now Appearance.qml's built-in default m3colors.
 * Generated colors.json/colors-lock.json are intentionally ignored after the
 * wallpaper handover to skwd-wall; these entry points remain for existing
 * startup/lock callers and only refresh the derived dark-mode flag.
 */
Singleton {
    id: root

    function reapplyTheme() {
        Appearance.m3colors.darkmode = Appearance.m3colors.m3background.hslLightness < 0.5
    }

    function useLockTheme() {
        root.reapplyTheme()
    }

    function useLiveTheme() {
        root.reapplyTheme()
    }
}
