//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
import QtQuick
import Quickshell
import Quickshell.Wayland

// Freeze-frame overlay for scripts/screenshot-frozen.sh: shows the captured
// frame fullscreen on every screen so the region selection happens over a
// still image. Empty input mask: pointer passes through (hover effects land
// on the hidden live windows, invisibly). Killed by the script's trap.
ShellRoot {
    Variants {
        model: Quickshell.screens

        PanelWindow {
            required property ShellScreen modelData
            screen: modelData
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            // -1: ignore other surfaces' exclusive zones (the bar's reserved
            // strip would otherwise push this fullscreen frame down by its
            // height, showing the live bar above the frozen one)
            exclusiveZone: -1
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "kit:freeze"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            color: "transparent"
            mask: Region {}

            Image {
                anchors.fill: parent
                source: "file://" + (Quickshell.env("FROZEN_PNG") ?? "")
                smooth: false
                fillMode: Image.Stretch
            }
        }
    }
}
