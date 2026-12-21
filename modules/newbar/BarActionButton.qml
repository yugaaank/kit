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
    // An unread count on the glyph's corner (the notification bell): 0 shows nothing.
    property int badge: 0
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
        size: 16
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

    // The badge anchors to the glyph's own 16 px box, not the button: anchoring it to the
    // (taller, pill- or bar-height) button would put it beside the glyph like a second icon.
    Item {
        id: glyphBox
        anchors.centerIn: parent
        width: 16
        height: 16
    }
    Rectangle {
        anchors {
            right: glyphBox.right
            top: glyphBox.top
            rightMargin: -2
            topMargin: -2
        }
        implicitWidth: Math.max(13, badgeCount.implicitWidth + 4)
        implicitHeight: 13
        width: implicitWidth
        height: implicitHeight
        radius: height / 2
        // The count sits on the accent fill, so it needs no shadow: BarText's layer effect smeared it inside this small badge.
        color: Tacit.accent
        visible: root.badge > 0

        StyledText {
            id: badgeCount
            anchors.centerIn: parent
            text: root.badge > 99 ? "99+" : String(root.badge)
            color: Tacit.inkOnAccent
            font.family: Tacit.font.main
            font.pixelSize: 8
            font.weight: Font.Medium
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
