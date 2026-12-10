pragma Singleton
import QtQuick
import Quickshell

// Standalone stub: no event journal in this shell. IslandController logs
// through here and reads the day record for its away brief; with nothing
// recorded, the brief simply has nothing to say.
Singleton {
    property var events: []
    function log(kind, data) {}
    function since(when, callback) {
        if (callback)
            callback([]);
    }
}
