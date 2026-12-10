pragma Singleton
import QtQuick
import Quickshell

// Standalone stub: no ydotool daemon in this shell, so the on-screen
// keyboard's keys animate but type nothing into apps. Shift bookkeeping
// stays functional against inert state (OskKey flips shiftMode itself).
Singleton {
    property var shiftKeys: []
    property int shiftMode: 0
    // Non-empty shows the OSK's warning instead of pretending to type.
    property string problem: "Keyboard input unavailable"
    function check() {}
    function press(keycode) {}
    function release(keycode) {}
    function releaseAllKeys() {}
    function releaseShiftKeys() {}
}
