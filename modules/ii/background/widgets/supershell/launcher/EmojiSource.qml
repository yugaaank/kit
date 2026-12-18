import QtQuick
import qs.services

// Emoji rows for the launcher's emoji mode (Super+Period), from this shell's
// own emoji list (services/Emojis.qml, scripts/fuzzel-emoji.sh's data:
// "<glyph> <name> <keywords…>"). Every typed word must appear in the
// name/keywords, as in ClipSource; an empty query lists the opening faces.
// Activating a row inserts the glyph (copy, then type it into the window the
// launcher was opened from) via Emojis.insert, as the old palette did; the
// row carries the glyph in `entry`, the whole line as its title.
QtObject {
    id: src

    property string query: ""
    readonly property int limit: 40

    readonly property var rows: {
        const words = src.query.trim().toLowerCase().split(/\s+/).filter(w => w.length > 0);
        const out = [];
        for (const line of Emojis.list) {
            const glyph = (line.match(/^\s*(\S+)/) ?? [])[1] ?? "";
            if (glyph.length === 0)
                continue;
            const rest = line.replace(/^\s*\S+\s+/, "");
            if (!words.every(w => rest.toLowerCase().indexOf(w) >= 0))
                continue;
            out.push({
                "key": glyph,
                "lead": "icon",
                "icon": "smile",
                "thumb": "",
                "title": line.trim(),
                "sub": "Emoji",
                "meta": "",
                "entry": glyph
            });
            if (out.length >= src.limit)
                break;
        }
        return out;
    }

    function activate(row) {
        if (!row || !row.entry)
            return false;
        Emojis.insert(row.entry);
        return true;
    }
}
