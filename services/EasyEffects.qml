pragma Singleton
import QtQuick
import Quickshell

// Standalone stub: no EasyEffects chain in this shell. The control-panel
// toggle reads these; unavailable hides it.
Singleton {
    property bool available: false
    property bool active: false
    function fetchActiveState() {}
    function toggle() {}
}
