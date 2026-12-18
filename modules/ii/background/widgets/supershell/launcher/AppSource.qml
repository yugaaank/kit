import QtQuick
import qs.services

// Launcher rows (supershell, MIT): applications only (no maths /
// conversions). Ranking and launching come from the SuperApps singleton
// (supershell's Apps, adapted to this shell's services); empty query = most
// used, then A–Z.
QtObject {
    id: src

    property string query: ""
    readonly property int limit: 40

    readonly property var rows: SuperApps.search(src.query, src.limit).map(entry => ({
                "key": entry.id,
                "lead": "icon",
                "icon": src.iconFor(entry),
                "thumb": "",
                "title": entry.name,
                "sub": src.describe(entry),
                "meta": "",
                "entry": entry
            }))

    function activate(row) {
        if (!row || !row.entry)
            return false;
        SuperApps.launch(row.entry);
        return true;
    }

    function describe(entry) {
        if (entry.genericName && entry.genericName.length > 0)
            return entry.genericName;
        if (entry.comment && entry.comment.length > 0)
            return entry.comment;
        return "Application";
    }

    // Monochrome icon chip by desktop category.
    function iconFor(entry) {
        const cats = entry.categories ? entry.categories : [];
        const has = c => cats.indexOf(c) >= 0;
        if (has("WebBrowser")) return "globe";
        if (has("TerminalEmulator")) return "terminal";
        if (has("FileManager") || has("FileTools")) return "folder";
        if (has("Settings") || has("System")) return "settings";
        if (has("Development") || has("IDE") || has("TextEditor")) return "code-xml";
        if (has("Chat") || has("InstantMessaging")) return "message-circle";
        if (has("Email")) return "mail";
        if (has("Game")) return "gamepad-2";
        if (has("Graphics")) return "pen-tool";
        if (has("Photography") || has("Viewer")) return "image";
        if (has("Audio") || has("Music")) return "music";
        if (has("Video") || has("AudioVideo")) return "play";
        if (has("Office")) return "file-text";
        if (has("Network")) return "globe";
        return "app-window";
    }
}
