pragma Singleton
import QtQuick
import Quickshell

// Standalone stub: no xkb layout tracking in this shell. Readers fall
// back to config/defaults: the OSK labels from its own layout table
// (an empty currentLayoutName means "not unlabelled"), the island and
// Settings fall back to the configured layout or "us".
Singleton {
    property string currentLayoutName: ""
    property var layoutCodes: []
    property var variantCodes: []
}
