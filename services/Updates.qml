pragma Singleton
import QtQuick
import Quickshell

// Standalone stub: no system-update checker in this shell (Tacit's was
// Arch/tacit-update specific). Every reader gates on available/ready/count,
// so the About row reads "Unsupported", the island pill never appears, and
// the session restart flow adds no update step.
Singleton {
    readonly property bool ready: false
    readonly property bool available: false
    readonly property bool checking: false
    readonly property bool lastCheckFailed: false
    readonly property int count: 0
    readonly property bool restartDue: false
    readonly property bool thyrisStale: false
    function load() {}
    function refresh() {}
    function tonight() {}
    function restartNow() {}
    function openNotes() {}
}
