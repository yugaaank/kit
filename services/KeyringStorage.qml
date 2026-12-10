pragma Singleton
import QtQuick
import Quickshell

// Standalone stub: no keyring storage in this shell. The lockscreen
// fetches through here on show/unlock (a missing singleton there threw
// on the lock path), the wallpaper selector's online tab reads cached
// API keys (none), and the palette's key-saving actions report failure.
Singleton {
    property var keyringData: null
    function fetchKeyringData() {}
    function setNestedField(path, value, callback) {
        if (callback)
            callback(false);
    }
}
