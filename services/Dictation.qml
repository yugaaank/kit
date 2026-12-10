pragma Singleton
import QtQuick
import Quickshell

// Standalone stub: no dictation engine in this shell. The island's mic
// sheets (SandLayer, IslandHeader, IslandContent) read these; they never
// become active, so the sheets stay dormant.
Singleton {
    property bool active: false
    property string state: ""
    property real level: 0
    property var bands: []
    function cancel() {}
}
