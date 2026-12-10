pragma Singleton
import QtQuick
import Quickshell

// Standalone stub: no ydotool daemon in this shell, so the on-screen
// keyboard's keys animate but type nothing into apps. Shift bookkeeping
// stays functional against inert state (OskKey flips shiftMode itself).
Singleton {
    property var shiftKeys: []
    property int shiftMode: 0
    function press(keycode) {}
    function release(keycode) {}
    function releaseShiftKeys() {}
}
