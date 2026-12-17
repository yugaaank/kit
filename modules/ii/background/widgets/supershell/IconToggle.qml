import QtQuick
import qs.modules.ii.background.widgets.supershell

// 64×64 round toggle (supershell, MIT): on = white fill + dark icon,
// off = .14 fill + ink icon.
Rectangle {
    id: root

    property bool on: false
    property string icon: ""
    property int iconSize: 26
    signal clicked

    implicitWidth: 64
    implicitHeight: 64
    radius: width / 2
    color: on ? SuperTheme.activeFill : SuperTheme.toggleOff
    scale: mouse.pressed ? 0.94 : 1

    Behavior on color { ColorAnimation { duration: 180; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2 } }

    Icon {
        anchors.centerIn: parent
        name: root.icon
        size: root.iconSize
        color: root.on ? SuperTheme.onActive : SuperTheme.withAlpha(SuperTheme.ink, 0.85)
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
