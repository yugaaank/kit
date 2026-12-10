pragma Singleton
import QtQuick
import Quickshell

// Standalone stub: this shell is Hyprland-only (services/WM.qml). The
// niri branches in the polkit window, session screen and Bluetooth
// pairing read focusedMonitor behind a compositor check that never
// passes here; null keeps those expressions safe regardless.
Singleton {
    property var focusedMonitor: null
}
