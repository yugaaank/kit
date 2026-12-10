pragma Singleton
import QtQuick
import Quickshell

// Standalone stub: no Google Cloud credentials or client in this shell.
// The vision/translate models read these; never ready, so their surfaces
// stay in their not-set-up state.
Singleton {
    property bool tokenReady: false
    property bool tokenError: false
    property bool keyError: false
    property string projectId: ""
    property string token: ""
    function load() {}
}
