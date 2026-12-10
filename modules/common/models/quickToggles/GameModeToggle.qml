import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.services

// Game mode, runtime only: applies `hyprctl keyword`s, and turning it off
// reloads the user's own Hyprland config. Nothing is written to any file
// (Tacit's version rewrote shellOverrides/main.lua through a Python helper).
QuickToggleModel {
    id: root
    name: Translation.tr("Game mode")
    toggled: animEnabled === 0 || animEnabled === false
    icon: "gamepad"
    tooltipText: Translation.tr("Game mode")

    property var animEnabled: null

    function applyKeywords(map) {
        for (const k in map)
            Quickshell.execDetached(["hyprctl", "keyword", k, String(map[k])]);
        fetchAnim();
    }

    mainAction: () => {
        if (!root.toggled) {
            applyKeywords({
                "animations:enabled": 0,
                "decoration:shadow:enabled": 0,
                "decoration:blur:enabled": 0,
                "general:gaps_in": 0,
                "general:gaps_out": 0,
                "general:border_size": 1,
                "decoration:rounding": 0,
                "general:allow_tearing": 1
            });
        } else {
            Quickshell.execDetached(["hyprctl", "reload"]);
            fetchTimer.start();
        }
    }

    function fetchAnim() {
        fetchProc.running = true;
    }

    Timer {
        id: fetchTimer
        interval: 400
        onTriggered: root.fetchAnim()
    }

    Process {
        id: fetchProc
        command: ["hyprctl", "getoption", "-j", "animations:enabled"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const obj = JSON.parse(text);
                    root.animEnabled = obj.int !== undefined ? obj.int : obj.bool;
                } catch (e) { /* hyprctl unavailable; toggle stays unlit */ }
            }
        }
    }

    Component.onCompleted: fetchAnim()
}
