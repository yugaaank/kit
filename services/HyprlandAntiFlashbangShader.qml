pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// Anti-flashbang screen shader, runtime only (`hyprctl keyword`); disabling
// clears the shader keyword. Nothing is written to Hyprland config files
// (Tacit's version rewrote shellOverrides/main.lua through a Python helper).
Singleton {
    id: root

    readonly property string shaderPath: Quickshell.shellPath("services/hyprlandAntiFlashbangShader/anti-flashbang.glsl")
    readonly property string weakShaderPath: Quickshell.shellPath("services/hyprlandAntiFlashbangShader/anti-flashbang-weak.glsl")
    property string shaderValue: ""
    readonly property bool weak: shaderValue === weakShaderPath
    readonly property bool enabled: shaderValue === shaderPath || weak

    function keyword(key, value) {
        Quickshell.execDetached(["hyprctl", "keyword", key, value]);
    }

    function enable() {
        keyword("decoration:screen_shader", shaderPath);
        keyword("debug:damage_tracking", "1");
        shaderValue = shaderPath;
    }

    function enableWeak() {
        keyword("decoration:screen_shader", weakShaderPath);
        keyword("debug:damage_tracking", "1");
        shaderValue = weakShaderPath;
    }

    function disable() {
        keyword("decoration:screen_shader", "");
        keyword("debug:damage_tracking", "0");
        shaderValue = "";
    }

    function toggle() {
        if (root.enabled) disable(); else enable();
    }

    function cycle() {
        if (!enabled) enableWeak();
        else if (weak) enable();
        else disable();
    }

    Process {
        id: fetchProc
        command: ["hyprctl", "getoption", "-j", "decoration:screen_shader"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.shaderValue = JSON.parse(text).str ?? ""; } catch (e) {}
            }
        }
    }
}
