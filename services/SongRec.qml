pragma Singleton
import QtQuick
import Quickshell

// Standalone stub: no music recognition in this shell. The control-panel
// toggle reads these; unavailable hides it. The enum and flipping source
// keep the toggle's own logic working against inert state.
Singleton {
    enum MonitorSource { Monitor, Input }

    property var monitorSource: SongRec.MonitorSource.Monitor
    readonly property bool running: false
    property bool available: false

    function toggleRunning() {}
    function toggleMonitorSource(source) {
        if (source !== undefined)
            monitorSource = source;
        else
            monitorSource = (monitorSource === SongRec.MonitorSource.Monitor) ? SongRec.MonitorSource.Input : SongRec.MonitorSource.Monitor;
    }
}
