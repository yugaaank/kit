import QtQuick
import qs.modules.ii.background.widgets.supershell

// A ghost glyph button for the notifications widget header: muted ink,
// full ink while active, generous hit area.
Item {
    id: glyphBtn

    property string glyph: ""
    property bool active: false
    signal clicked

    implicitWidth: 18
    implicitHeight: 18

    Icon {
        anchors.centerIn: parent
        name: glyphBtn.glyph
        size: 18
        color: glyphBtn.active ? SuperTheme.ink : SuperTheme.withAlpha(SuperTheme.ink, 0.62)
    }

    MouseArea {
        anchors.fill: parent
        anchors.margins: -5
        cursorShape: Qt.PointingHandCursor
        hoverEnabled: true
        onClicked: glyphBtn.clicked()
    }
}
