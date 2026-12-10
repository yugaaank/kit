pragma Singleton
import QtQuick
import Quickshell

// Standalone stub: no keybind harvester in this shell. The palette's
// keybinds section concats these before the apps' own binds (AppKeys);
// empty leaves just the apps' binds showing.
Singleton {
    property var keybinds: []
}
