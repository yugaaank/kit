pragma Singleton
import QtQuick
import Quickshell

// Typing for the on-screen keyboard via wtype — no ydotool daemon (and no
// uinput permissions) needed. Normal keys type their effective label
// (shift/caps aware, straight from the layout data OskKey passes in);
// named keys go as keysyms. Shift is logical only: OskKey drives
// shiftMode and this service just chooses the shifted label, so no
// modifier is ever held down — Ctrl/Alt latches therefore tap once
// instead of combining with the next key (OSK shortcuts won't chord).
Singleton {
    id: root

    property var shiftKeys: [42, 54]   // KEY_LEFTSHIFT, KEY_RIGHTSHIFT
    property int shiftMode: 0          // 0 none, 1 shift, 2 caps (driven by OskKey)
    property string problem: ""
    property bool heldShift: false

    readonly property var specialKeysyms: ({
        "Esc": "Escape", "F1": "F1", "F2": "F2", "F3": "F3", "F4": "F4", "F5": "F5",
        "F6": "F6", "F7": "F7", "F8": "F8", "F9": "F9", "F10": "F10", "F11": "F11", "F12": "F12",
        "PrtSc": "Print", "Del": "Delete", "Backspace": "BackSpace", "Enter": "Return",
        "Tab": "Tab", "Caps": "Caps_Lock", "Space": "space",
        "Ctrl": "Control_L", "Alt": "Alt_L", "Win": "Super_L", "Menu": "Menu"
    })

    function check() {
        problem = "";
    }

    function press(keycode, keyData) {
        if (root.shiftKeys.includes(keycode)) {
            root.heldShift = true;
            return;
        }
        const label = keyData?.label ?? "";
        const sym = root.specialKeysyms[label];
        if (sym !== undefined) {
            Quickshell.execDetached(["wtype", "-k", sym]);
            return;
        }
        const eff = root.shiftMode === 2 ? (keyData?.labelCaps || keyData?.labelShift || label)
            : (root.shiftMode === 1 || root.heldShift) ? (keyData?.labelShift || label) : label;
        if (eff.length > 0)
            Quickshell.execDetached(["wtype", "--", eff]);
    }

    function release(keycode) {
        if (root.shiftKeys.includes(keycode))
            root.heldShift = false;
    }

    function releaseShiftKeys() {
        root.heldShift = false;
        root.shiftMode = 0;
    }

    function releaseAllKeys() {
        root.heldShift = false;
        root.shiftMode = 0;
    }
}
