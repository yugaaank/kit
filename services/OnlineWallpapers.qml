pragma Singleton
import QtQuick
import Quickshell

// Standalone stub: no online wallpaper providers in this shell. The
// wallpaper selector's online tab writes its choices here and reads
// results back; empty results leave the tab empty.
Singleton {
    property string provider: ""
    property string resolution: ""
    property string colorGroup: ""
    property bool appending: false
    property bool loading: false
    property var results: []
    function fetch() {}
    function nextPage() {}
}
