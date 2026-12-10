pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.panels.lock
import QtQuick
import Quickshell
import Quickshell.Hyprland

LockScreen {
    id: root

    lockSurface: LockSurface {
        context: root.context
    }

    // The palettes are frozen (wallpaper management removed): locking swaps to
    // the generated lock palette and back, nothing regenerates.
    Connections {
        target: GlobalStates
        function onScreenLockedChanged() {
            if (GlobalStates.screenLocked)
                MaterialThemeLoader.useLockTheme()
            else
                MaterialThemeLoader.useLiveTheme()
        }
    }
}
