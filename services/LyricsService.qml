pragma Singleton
import QtQuick
import Quickshell

// Standalone stub: no lyrics fetcher in this shell. The lyrics widget
// counts its viewers through here and shows its placeholder while the
// status is not "ok".
Singleton {
    property int viewers: 0
    property string status: ""
    property var slots: []
    property int before: 0
    function restartLyrics() {}
}
