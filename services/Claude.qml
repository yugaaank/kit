pragma Singleton
import QtQuick
import Quickshell

// Standalone stub: no Claude/Praxis host in this shell. The island's
// ask/answer paths read these; they never fire.
Singleton {
    property bool waiting: false
    property bool busy: false
    property bool connected: false
    property bool sheetOpen: false
    property bool continuing: false
    property var current: null
    property var items: []
    property var chips: []
    property var queue: []
    property var pending: []
    property var pendingQ: null
    property string liveText: ""
    property bool liveDone: false
    property string draftText: ""
    property string cwd: ""
    property string folderName: ""
    property string sid: ""
    property string note: ""
    property string error: ""
    property string ago: ""
    function answer(id, request, allow) {}
    function openSession(id) {}
    function send(text) {}
    function newChat() {}
    function continueChat() {}
    function invoke() {}
    function request() {}
    function stop() {}
    function startHost() {}
    function hand() {}
    function strip() {}
    function earlier() {}
    function shown() {}
    function isImage() {}
    function fileChip() {}
    function removeChip(i) {}
    function openInApp() {}
}
