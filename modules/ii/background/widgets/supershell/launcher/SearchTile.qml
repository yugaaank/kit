import QtQuick
import Qt5Compat.GraphicalEffects
import QtQuick.Effects
import qs
import qs.modules.common
import qs.services
import qs.modules.ii.background.widgets.supershell

// Two panes: the wallpaper preview on the left (the search field overlaid
// at its top, APPS / SESSION buttons at its bottom), the results list on
// the right. Latched modes are launcher / clipboard / emoji / symbols
// (supershell, MIT for the sources/morph; the emoji and symbols modes are
// kit's own sources in this folder). Keys are vim-style: launcher, emoji
// and symbols open in search, the clipboard in results; Esc steps
// search → results → close.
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
    signal modeRequested(string kind)
    signal sessionRequested

    // The confirmed wallpaper (Config's path, bridged by Wallpapers while a
    // switch is in flight), shown in the left preview pane.
    readonly property string wallpaperPath: Wallpapers.previewPath || Wallpapers.confirmedPath || Config.options.background.wallpaperPath || ""
    readonly property string placeholder: shown === "clipboard" ? "Search clipboard…"
        : shown === "emoji" ? "Search emoji…"
        : shown === "symbols" ? "Search symbols…"
        : "Search apps…"
    readonly property int previewWidth: 540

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
    // The two panes grow/fade in together (listOpen 0 → 1); the tile's
    // height follows the results panel, so both panes share one height.

    property real listOpen: 0
    property real swap: 1   // content cross-fade (mode ⇄ mode)

    height: Math.max(560, results.shownH)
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
        PropertyAction { target: tile; property: "listOpen"; value: 0 }
        NumberAnimation { target: tile; property: "listOpen"; to: 1; duration: 180; easing.type: Easing.OutCubic }
    }

    ParallelAnimation {
        id: exitAnim
        NumberAnimation { target: tile; property: "listOpen"; to: 0; duration: 180; easing.type: Easing.OutCubic }
    }

    SequentialAnimation {
        id: swapAnim
        NumberAnimation { target: tile; property: "swap"; to: 0; duration: 120; easing.type: Easing.OutCubic }
        ScriptAction { script: { tile.reset(tile.kind); results.replay(); } }
        NumberAnimation { target: tile; property: "swap"; to: 1; duration: 220; easing.type: Easing.OutCubic }
    }

    // ─── bar ─────────────────────────────────────────────────────────

    // ─── single panel: wallpaper preview (left) + results (right) ────

    GlassTile {
        id: panel
        width: tile.width
        height: tile.height
        radius: 5
        fill: SuperTheme.ground
        borderColor: Appearance.colors.colOutlineVariant
        innerHighlight: false
        opacity: tile.listOpen
        scale: 0.97 + 0.03 * tile.listOpen
        transformOrigin: Item.Center
        visible: opacity > 0.01

        Row {
            anchors.fill: parent
            anchors.margins: 8
            spacing: 0

            // Wallpaper preview, flush with the panel's left edge: the mask
            // rect runs off the right side, so only the left corners round.
            Item {
                id: previewPane
                width: tile.previewWidth
                height: parent.height

                Rectangle {
                    anchors.fill: parent
                    color: SuperTheme.ground
                }

                Image {
                    anchors.fill: parent
                    source: tile.wallpaperPath.length > 0 ? "file://" + tile.wallpaperPath : ""
                    asynchronous: true
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: width * 2
                    sourceSize.height: height * 2

                    layer.enabled: status === Image.Ready
                    layer.effect: OpacityMask {
                        maskSource: Rectangle {
                            x: -8
                            width: previewPane.width + 16
                            height: previewPane.height
                            radius: 8
                        }
                    }
                }

                // The search field, overlaid at the top of the wallpaper.
                Rectangle {
                    id: searchPill
                    x: 12
                    y: 12
                    width: parent.width - 24
                    height: 44
                    radius: 5
                    color: SuperTheme.field
                    border.width: 1
                    border.color: SuperTheme.lineStrong

                    Icon {
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        size: 20
                        name: tile.shown === "clipboard" ? "clipboard"
                            : tile.shown === "emoji" ? "smile"
                            : tile.shown === "symbols" ? "shapes" : "search"
                        color: SuperTheme.withAlpha(SuperTheme.ink, 0.7)
                        opacity: tile.swap
                    }

                    Item {
                        id: field
                        x: 42
                        width: Math.max(0, parent.width - 54)
                        height: parent.height
                        clip: true
                        opacity: tile.swap

                        Text {
                            id: queryText
                            x: Math.min(0, field.width - implicitWidth - 6)
                            anchors.verticalCenter: parent.verticalCenter
                            text: tile.query
                            font.family: SuperTheme.sans
                            font.pixelSize: SuperTheme.textLg
                            color: SuperTheme.ink
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: tile.placeholder
                            font.family: SuperTheme.sans
                            font.pixelSize: SuperTheme.textLg
                            color: SuperTheme.inkFaint
                            visible: tile.query.length === 0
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
                        anchors.fill: parent
                        cursorShape: Qt.IBeamCursor
                        onClicked: tile.searching = true
                    }
                }

                // APPS / SESSION at the bottom of the preview.
                Row {
                    x: 12
                    y: parent.height - 56
                    width: parent.width - 24
                    height: 44
                    spacing: 10

                    Rectangle {
                        id: appsButton
                        width: (parent.width - parent.spacing) / 2
                        height: parent.height
                        radius: 5
                        readonly property bool active: tile.shown === "launcher"
                        color: active ? SuperTheme.activeFill : SuperTheme.field
                        border.width: 1
                        border.color: active ? "transparent" : SuperTheme.lineStrong
                        Behavior on color { ColorAnimation { duration: SuperTheme.motionFast; easing.type: Easing.OutCubic } }

                        Text {
                            anchors.centerIn: parent
                            text: "APPS"
                            font.family: SuperTheme.sans
                            font.pixelSize: SuperTheme.textSm
                            font.weight: Font.DemiBold
                            color: parent.active ? SuperTheme.onActive : SuperTheme.ink
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                tile.searching = true;
                                if (!appsButton.active)
                                    tile.modeRequested("launcher");
                            }
                        }
                    }

                    Rectangle {
                        id: sessionButton
                        width: (parent.width - parent.spacing) / 2
                        height: parent.height
                        radius: 5
                        color: sessionArea.containsMouse ? SuperTheme.activeFill : SuperTheme.field
                        border.width: 1
                        border.color: sessionArea.containsMouse ? "transparent" : SuperTheme.lineStrong
                        Behavior on color { ColorAnimation { duration: SuperTheme.motionFast; easing.type: Easing.OutCubic } }
                        Behavior on border.color { ColorAnimation { duration: SuperTheme.motionFast; easing.type: Easing.OutCubic } }

                        Text {
                            anchors.centerIn: parent
                            text: "SESSION"
                            font.family: SuperTheme.sans
                            font.pixelSize: SuperTheme.textSm
                            font.weight: Font.DemiBold
                            color: sessionArea.containsMouse ? SuperTheme.onActive : SuperTheme.ink
                            Behavior on color { ColorAnimation { duration: SuperTheme.motionFast; easing.type: Easing.OutCubic } }
                        }

                        MouseArea {
                            id: sessionArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: tile.sessionRequested()
                        }
                    }
                }
            }

            Results {
                id: results
                framed: false
                width: tile.width - tile.previewWidth
                open: 1
                fade: tile.swap
                rows: tile.rows
                thumbs: clips.thumbs
                currentIndex: tile.current
                emphasis: !tile.searching
                onActivated: index => {
                    tile.current = index;
                    tile.activate(index);
                }
            }
        }
    }
}
