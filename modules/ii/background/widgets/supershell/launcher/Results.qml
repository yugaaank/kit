import QtQuick
import qs.modules.ii.background.widgets.supershell

// Launcher / clipboard results panel (supershell, MIT; Theme is SuperTheme
// here): glass, radius 32, padding 8, regular ListRows (56), ≤6 visible,
// scrolls. Height = open × rows; the tile drives `open` for the latch morph.
// `replay()` restaggers the rows (20ms).
GlassTile {
    id: panel
    shadow: false

    property var rows: []
    // thumb key (row.thumb) -> image url, so late thumbnails don't reset the model
    property var thumbs: ({})
    property int currentIndex: 0
    // results mode: full highlight; search mode: softer
    property bool emphasis: false
    property real open: 0
    property real fade: 1          // row cross-fade (source swap)
    property bool framed: true     // false: no own tile fill/border (inside the launcher panel)
    property real rowsDelay: 30   // after the panel starts growing
    signal activated(int index)

    readonly property int rowH: 56
    // concentric with the panel (radius 32, padding 8)
    readonly property real rowRadius: framed ? SuperTheme.radiusPanel - 8 : 5
    readonly property int maxRows: framed ? 10 : 6
    readonly property real contentH: rows.length > 0 ? Math.min(rows.length, maxRows) * rowH + 16 : 0
    property real shownH: contentH
    Behavior on shownH {
        enabled: panel.open >= 1
        NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
    }

    property int epoch: 0
    function replay() {
        epoch++;
    }

    function positionAt(i) {
        if (i >= 0 && i < rows.length)
            view.positionViewAtIndex(i, ListView.Contain);
    }

    radius: framed ? SuperTheme.radiusPanel : 0
    fill: framed ? SuperTheme.tile : "transparent"
    borderColor: framed ? SuperTheme.line : "transparent"
    innerHighlight: framed
    height: Math.round(open * (framed || !parent ? shownH : parent.height))
    visible: height > 0.5
    clipContent: true
    opacity: open <= 0 ? 0 : 0.8 + 0.2 * open

    onCurrentIndexChanged: positionAt(currentIndex)
    // A model reset puts the view back on 0; re-sync to the tile's index.
    onRowsChanged: Qt.callLater(() => {
        view.currentIndex = Qt.binding(() => panel.currentIndex);
        positionAt(currentIndex);
    })

    // Swallow clicks so they don't reach the launcher window's close-outside area.
    MouseArea {
        anchors.fill: parent
        onWheel: wheel => wheel.accepted = false
    }

    ListView {
        id: view
        x: 8
        y: 8
        width: parent.width - 32
        height: Math.max(0, (framed ? Math.min(panel.contentH, panel.height) : panel.height) - 16)
        model: panel.rows
        opacity: panel.fade
        currentIndex: panel.currentIndex
        boundsBehavior: Flickable.StopAtBounds
        highlightFollowsCurrentItem: false
        interactive: true

        highlight: Rectangle {
            width: view.width
            height: panel.rowH
            radius: panel.rowRadius
            color: SuperTheme.glassRaised
            opacity: panel.emphasis ? 1 : 0.6
            y: view.currentItem ? view.currentItem.y : 0
            Behavior on y { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: SuperTheme.motionFast; easing.type: Easing.OutCubic } }
        }

        delegate: ListRow {
            id: row
            required property var modelData
            required property int index

            width: view.width
            size: "regular"
            radius: panel.rowRadius
            enabled: !modelData.disabled
            dim: !enabled
            swatches: modelData.swatches ?? []
            lead: modelData.lead
            icon: modelData.icon
            thumb: modelData.lead === "thumb" ? (panel.thumbs[modelData.thumb] || "") : ""
            title: modelData.title
            sub: modelData.sub
            meta: modelData.meta
            onClicked: panel.activated(index)

            property real appear: 1
            opacity: appear
            transform: Translate { y: (1 - row.appear) * 6 }

            function stagger() {
                appearAnim.stop();
                if (index > panel.maxRows + 1) {
                    appear = 1;
                    return;
                }
                appear = 0;
                appearAnim.start();
            }

            SequentialAnimation {
                id: appearAnim
                PauseAnimation { duration: panel.rowsDelay + row.index * 20 }
                NumberAnimation { target: row; property: "appear"; to: 1; duration: 220; easing.type: Easing.OutCubic }
            }

            Connections {
                target: panel
                function onEpochChanged() {
                    row.stagger();
                }
            }
        }
    }
}
