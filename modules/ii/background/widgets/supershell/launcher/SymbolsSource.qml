import QtQuick
import Quickshell
import qs.services

// Material Symbols rows for the launcher's symbols mode, from this shell's
// own index (services/MaterialSymbolsSearch.qml: name + tags, ranked by its
// fuzzyQuery). Activating a row copies the symbol's name — the ligature a
// stylesheet or a MaterialSymbol names it by — as the old palette did.
QtObject {
    id: src

    property string query: ""
    readonly property int limit: 40

    readonly property var rows: MaterialSymbolsSearch.fuzzyQuery(src.query).slice(0, src.limit).map(entry => {
                const tab = entry.indexOf("\t");
                const name = tab >= 0 ? entry.slice(0, tab) : entry;
                return {
                    "key": name,
                    "lead": "icon",
                    "icon": "shapes",
                    "thumb": "",
                    "title": name,
                    "sub": tab >= 0 ? entry.slice(tab + 1) : "",
                    "meta": "",
                    "entry": name
                };
            })

    function activate(row) {
        if (!row || !row.entry)
            return false;
        Quickshell.clipboardText = row.entry;
        return true;
    }
}
