import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import Tacit.Kit as K

Item {
    id: root

    property bool show: true
    property string symbol: ""
    property string label: ""
    property bool active: false
    property color ink: Tacit.inkMain
    // square, following the bar's own height (Appearance.sizes.baseBarHeight)
    property real buttonWidth: Appearance.sizes.baseBarHeight
    property real buttonHeight: Appearance.sizes.baseBarHeight
    property bool barBottom: false
    signal activated()

    visible: show
    Layout.alignment: Qt.AlignVCenter
    implicitWidth: buttonWidth
    implicitHeight: buttonHeight
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: label
    Keys.onReturnPressed: root.activated()
    Keys.onSpacePressed: root.activated()

    HoverHandler { id: hover }

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.active
            ? ColorUtils.applyAlpha(root.ink, Tacit.wash.action)
            : (hover.hovered || root.activeFocus) ? ColorUtils.applyAlpha(root.ink, Tacit.wash.hoverSmall)
            : "transparent"
    }

    K.Symbol {
        anchors.centerIn: parent
        text: root.symbol
        size: 18
        color: root.ink
        // filled glyphs + shadow while the bar surface is off: bolder, readable on wallpaper
        filled: !Config.options.bar.showBackground
        visible: root.symbol !== ""
        // readable straight on the wallpaper when the bar surface is off
        layer.enabled: !Config.options.bar.showBackground && Config.options.bar.showShadow
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: root.ink.hslLightness > 0.5 ? Qt.rgba(0, 0, 0, 0.85) : Qt.rgba(1, 1, 1, 0.85)
            shadowBlur: 0.75
            shadowHorizontalOffset: 0
            shadowVerticalOffset: 2
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }

    PopupToolTip {
        anchorEdges: root.barBottom ? Edges.Top : Edges.Bottom
        extraVisibleCondition: hover.hovered || root.activeFocus
        text: root.label
    }
}
