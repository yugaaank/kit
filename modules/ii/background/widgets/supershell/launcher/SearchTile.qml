import QtQuick
import qs
import qs.services
import qs.modules.ii.background.widgets.supershell

// Search circle (peek). Latched (launcher / clipboard / emoji / symbols) it
// stretches right into the 600×48 bar with the results panel below
// (supershell, MIT; the emoji and symbols modes are kit's own sources in
// this folder). Keys are vim-style: launcher, emoji and symbols open in
// search, the clipboard in results; Esc steps search → results → close.
//
// Adapted from supershell to stand alone in kit: supershell's OverlayState
// (its super-overlay state machine) is replaced by two properties the host
// window drives — `latched` (open) and `kind` ("launcher" | "clipboard" |
// "emoji" | "symbols") — and two signals, `openRequested` /
// `closeRequested`, where supershell called OverlayState.jump()/close()
// directly.
Item {
    id: tile

    property bool latched: false
    // Which source the bar shows, set by the host before opening (and while
    // open, to swap between modes). Kept through the exit morph.
    property string kind: "launcher"
    signal openRequested
    signal closeRequested

    // Displayed kind; swaps mid cross-fade when switching while latched.
    property string shown: kind
    property bool searching: true
    property string query: ""
    property int current: 0
    property bool pendingD: false

    readonly property var source: shown === "clipboard" ? clips
        : shown === "emoji" ? emojis
        : shown === "symbols" ? glyphs : apps
    readonly property var rows: source.rows

    AppSource {
        id: apps
        query: tile.shown === "launcher" ? tile.query : ""
    }
    ClipSource {
        id: clips
        query: tile.shown === "clipboard" ? tile.query : ""
    }
    EmojiSource {
        id: emojis
        query: tile.shown === "emoji" ? tile.query : ""
    }
    SymbolsSource {
        id: glyphs
        query: tile.shown === "symbols" ? tile.query : ""
    }

    function reset(k) {
        shown = k;
        query = "";
        current = 0;
        pendingD = false;
        // The clipboard opens in results (browse what you copied); the
        // typed modes open in search.
        searching = k !== "clipboard";
        if (k === "clipboard")
            clips.refresh();
        if (k === "emoji")
            Emojis.load();
        // A query typed elsewhere (`search query …`): consumed here, inside
        // the reset that clears the box, so the open order cannot race it.
        if (k === "launcher" && GlobalStates.searchQuery.length > 0) {
            query = GlobalStates.searchQuery;
            current = 0;
            GlobalStates.searchQuery = "";
        }
    }

    function move(d) {
        if (rows.length === 0)
            return;
        current = Math.max(0, Math.min(rows.length - 1, current + d));
    }

    function activate(i) {
        if (i < 0 || i >= rows.length)
            return;
        if (source.activate(rows[i]))
            tile.closeRequested();
    }

    function setQuery(q) {
        query = q;
        current = 0;
    }

    function handleKey(event) {
        const k = event.key;
        const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
        const alt = (event.modifiers & (Qt.AltModifier | Qt.MetaModifier)) !== 0;
        const enter = k === Qt.Key_Return || k === Qt.Key_Enter;

        if (k !== Qt.Key_D)
            pendingD = false;

        if (searching) {
            if (k === Qt.Key_Escape) {
                searching = false;
                return true;
            }
            if (enter) {
                activate(current);
                return true;
            }
            if (k === Qt.Key_Down || (ctrl && (k === Qt.Key_J || k === Qt.Key_N))) {
                move(1);
                return true;
            }
            if (k === Qt.Key_Up || (ctrl && (k === Qt.Key_K || k === Qt.Key_P))) {
                move(-1);
                return true;
            }
            if (ctrl && k === Qt.Key_U) {
                setQuery("");
                return true;
            }
            if (k === Qt.Key_Backspace) {
                if (ctrl)
                    setQuery(query.replace(/\S*\s*$/, ""));
                else if (query.length > 0)
                    setQuery(query.slice(0, -1));
                return true;
            }
            if (ctrl && k === Qt.Key_W) {
                setQuery(query.replace(/\S*\s*$/, ""));
                return true;
            }
            const t = event.text;
            if (!ctrl && !alt && t.length > 0 && t.charCodeAt(0) >= 32 && t.charCodeAt(0) !== 127) {
                setQuery(query + t);
                return true;
            }
            return true;
        }

        // results (browse) mode
        if (k === Qt.Key_Escape)
            return false;   // → the host closes
        if (enter) {
            activate(current);
            return true;
        }
        if (k === Qt.Key_J || k === Qt.Key_Down) {
            move(1);
            return true;
        }
        if (k === Qt.Key_K || k === Qt.Key_Up) {
            move(-1);
            return true;
        }
        if (k === Qt.Key_G) {
            move((event.modifiers & Qt.ShiftModifier) ? rows.length : -rows.length);
            return true;
        }
        if (k === Qt.Key_I || k === Qt.Key_Slash) {
            searching = true;
            return true;
        }
        if (k === Qt.Key_D && shown === "clipboard" && !ctrl) {
            if (pendingD) {
                pendingD = false;
                const row = rows[current];
                if (row) {
                    clips.remove(row);
                    current = Math.min(current, Math.max(0, rows.length - 1));
                }
            } else {
                pendingD = true;
                ddTimer.restart();
            }
            return true;
        }
        return true;
    }

    Timer {
        id: ddTimer
        interval: 600
        onTriggered: tile.pendingD = false
    }

    // ─── morph ───────────────────────────────────────────────────────
    // bar width 48 → 320 @90 → 600 @180 (spring) · panel 0 → full 90..300

    property real barW: 48
    property real listOpen: 0
    property real swap: 1   // content cross-fade (mode ⇄ mode)

    // 0 (circle) … 1 (bar)
    readonly property real p: Math.max(0, Math.min(1, (barW - 48) / 552))

    // The tile's footprint in its host column: the bar, then the results.
    // (In supershell the results draw outside the tile's 48px rest rect; a
    // standalone column needs the height here instead.)
    height: 48 + 12 + results.height
    width: SuperTheme.overlayWidth

    onLatchedChanged: {
        if (latched) {
            reset(kind);
            exitAnim.stop();
            enterAnim.restart();
            results.replay();
        } else {
            enterAnim.stop();
            swapAnim.stop();
            swap = 1;
            exitAnim.restart();
            pendingD = false;
        }
    }

    onKindChanged: {
        if (latched && kind !== shown) {
            swapAnim.restart();
        }
    }

    ParallelAnimation {
        id: enterAnim
        SequentialAnimation {
            NumberAnimation { target: tile; property: "barW"; to: 320; duration: 120; easing.type: Easing.OutCubic }
            NumberAnimation { target: tile; property: "barW"; to: 600; duration: 320; easing.type: Easing.OutCubic }
        }
        SequentialAnimation {
            PropertyAction { target: tile; property: "listOpen"; value: 0 }
            PauseAnimation { duration: 120 }
            NumberAnimation { target: tile; property: "listOpen"; to: 1; duration: 300; easing.type: Easing.OutCubic }
        }
    }

    ParallelAnimation {
        id: exitAnim
        NumberAnimation { target: tile; property: "barW"; to: 48; duration: SuperTheme.latchOut; easing.type: Easing.OutCubic }
        NumberAnimation { target: tile; property: "listOpen"; to: 0; duration: SuperTheme.latchOut; easing.type: Easing.OutCubic }
    }

    SequentialAnimation {
        id: swapAnim
        NumberAnimation { target: tile; property: "swap"; to: 0; duration: 120; easing.type: Easing.OutCubic }
        ScriptAction { script: { tile.reset(tile.kind); results.replay(); } }
        NumberAnimation { target: tile; property: "swap"; to: 1; duration: 220; easing.type: Easing.OutCubic }
    }

    // ─── bar ─────────────────────────────────────────────────────────

    GlassTile {
        id: bar
        width: tile.barW
        height: 48
        radius: height / 2
        shadow: false
        fill: !tile.latched && hover.containsMouse ? SuperTheme.mix(SuperTheme.tile, SuperTheme.withAlpha(SuperTheme.ink, SuperTheme.tile.a), SuperTheme.glassRaised.a) : SuperTheme.tile
        Behavior on fill { ColorAnimation { duration: SuperTheme.motionFast; easing.type: Easing.OutCubic } }

        // circle: 22 @.90 centred · bar: 20 @.70 at x 16
        Icon {
            readonly property real s: 22 - 2 * tile.p
            x: 13 + 3 * tile.p
            y: (48 - s) / 2
            size: Math.round(s)
            width: s
            height: s
            name: tile.p > 0 && tile.shown === "clipboard" ? "clipboard"
                : tile.p > 0 && tile.shown === "emoji" ? "smile"
                : tile.p > 0 && tile.shown === "symbols" ? "shapes" : "search"
            color: SuperTheme.withAlpha(SuperTheme.ink, 0.9 - 0.2 * tile.p)
            opacity: tile.p > 0 ? tile.swap : 1
        }

        Item {
            id: field
            x: 56
            width: Math.max(0, bar.width - 56 - 20)
            height: 48
            clip: true
            opacity: Math.max(0, (tile.p - 0.5) * 2) * tile.swap
            visible: opacity > 0

            Text {
                id: queryText
                x: Math.min(0, field.width - implicitWidth - 6)
                anchors.verticalCenter: parent.verticalCenter
                text: tile.query
                font.family: SuperTheme.sans
                font.pixelSize: SuperTheme.textLg
                color: SuperTheme.ink
            }

            Rectangle {
                id: caret
                x: queryText.x + queryText.implicitWidth + (tile.query.length > 0 ? 2 : 0)
                anchors.verticalCenter: parent.verticalCenter
                width: 2
                height: 22
                radius: 1
                color: SuperTheme.ink
                visible: tile.searching && tile.latched
                onVisibleChanged: if (visible) { opacity = 1; blink.restart(); }

                SequentialAnimation on opacity {
                    id: blink
                    running: caret.visible
                    loops: Animation.Infinite
                    PauseAnimation { duration: 500 }
                    NumberAnimation { to: 0; duration: 120 }
                    PauseAnimation { duration: 380 }
                    NumberAnimation { to: 1; duration: 120 }
                }
            }
        }

        MouseArea {
            id: hover
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: tile.latched ? Qt.IBeamCursor : Qt.PointingHandCursor
            onClicked: {
                if (tile.latched)
                    tile.searching = true;
                else
                    tile.openRequested();
            }
        }
    }

    // ─── results ─────────────────────────────────────────────────────

    Results {
        id: results
        x: 0
        y: 60
        width: 600
        rows: tile.rows
        thumbs: clips.thumbs
        currentIndex: tile.current
        emphasis: !tile.searching
        open: tile.listOpen
        fade: tile.swap
        onActivated: index => {
            tile.current = index;
            tile.activate(index);
        }
    }
}
