import QtQuick
import Quickshell
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.background.widgets.supershell

// One 48 glass circle door (supershell's search circle, MIT): raised fill
// on hover, Lucide glyph centred, tooltip naming the door.
GlassTile {
    id: btn

    property string glyph: ""
    property string tip: ""
    signal activated

    width: 48
    height: 48
    radius: height / 2
    small: true
    fill: hover.containsMouse
        ? SuperTheme.mix(SuperTheme.tile, SuperTheme.withAlpha(SuperTheme.ink, SuperTheme.tile.a), SuperTheme.glassRaised.a)
        : SuperTheme.tile
    Behavior on fill { ColorAnimation { duration: SuperTheme.motionFast; easing.type: Easing.OutCubic } }

    Icon {
        anchors.centerIn: parent
        name: btn.glyph
        size: 22
        color: SuperTheme.withAlpha(SuperTheme.ink, 0.9)
    }

    MouseArea {
        id: hover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: btn.activated()
    }

    PopupToolTip {
        anchorEdges: Edges.Bottom
        extraVisibleCondition: hover.containsMouse
        text: btn.tip
    }
}
