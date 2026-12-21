import QtQuick
import qs.modules.ii.background.widgets.supershell

// 64×192 level pill (volume/brightness) (supershell, MIT): white fill rises
// from the bottom; icon turns dark once the fill covers it. Click / drag
// sets the level from the pointer's height, scroll steps it 5%; both emit
// `moved(v)` (0..1).
GlassTile {
    id: root

    property real level: 0
    property string icon: "volume-2"
    property real step: 0.05
    signal moved(real v)

    implicitWidth: 64
    implicitHeight: 192
    radius: width / 2

    readonly property real _fillH: Math.max(0, Math.min(1, level)) * height
    property real _shownH: _fillH
    // follows the pointer tightly while dragging, glides otherwise
    Behavior on _shownH { NumberAnimation { duration: drag.pressed ? 60 : SuperTheme.motionBase; easing.type: Easing.OutCubic } }

    // a touch of press feedback
    scale: drag.pressed ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: SuperTheme.motionFast; easing.type: Easing.OutCubic } }

    function _at(y) {
        return Math.max(0, Math.min(1, 1 - y / height));
    }

    MouseArea {
        id: drag
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        preventStealing: true
        onPressed: mouse => root.moved(root._at(mouse.y))
        onPositionChanged: mouse => {
            if (pressed)
                root.moved(root._at(mouse.y));
        }
        onWheel: wheel => {
            const notches = (wheel.angleDelta.y + wheel.angleDelta.x) / 120;
            if (notches !== 0)
                root.moved(Math.max(0, Math.min(1, root.level + notches * root.step)));
        }
    }

    // Rect clip of a full-height rounded rect: flat top, correct rounded bottom.
    Item {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: root._shownH
        clip: true

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: root.height
            radius: root.width / 2
            color: SuperTheme.activeFill
        }
    }

    Icon {
        id: glyph
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 22
        name: root.icon
        size: 24
        color: root._fillH >= 22 + size ? SuperTheme.onActive : SuperTheme.ink
    }
}
