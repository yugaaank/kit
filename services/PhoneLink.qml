pragma Singleton
import QtQuick
import Quickshell

// Standalone stub: no phone link in this shell. Things reads the phone's
// name/reachability for its actions; unreachable keeps them out.
Singleton {
    property string phoneId: ""
    property string phoneName: ""
    property bool phoneReachable: false
    property string menuWords: ""
    function send(paths) {}
}
