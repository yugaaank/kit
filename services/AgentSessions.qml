pragma Singleton
import QtQuick
import Quickshell

// Standalone stub: this shell has no agent-session host (Praxis is not
// included), so there are never sessions to show in the notch. The island
// reads these shapes; every one is inert.
Singleton {
    property var active: null
    property var sessions: []
    property var rows: []
    property var all: []
    property bool waiting: false
    property bool justDone: false
    property int workingCount: 0
    property string activeLabel: ""
    property string activeLine: ""
    property string label: ""
    property int quietMinutes: 0
    function focus(id) {}
}
