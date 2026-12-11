import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.tacit.card
import qs.modules.tacit.overlay

// The desktop widgets' card: Super+G's card (TacitCard) holding only the widget's content,
// as a platform widget does — no title strip. The close button and any extra buttons float
// in the top-right corner and appear on hover, like widget edit chrome; the widget can
// always be switched off again from the Widgets panel or Settings.
Item {
    id: root
    required property string configKey
    property real bodyWidth: 336
    property bool closable: true
    // this widget's own saved corner radius (AbstractBackgroundWidget.cornerRadius)
    property real cornerRadius: 24
    // the widget's chosen preset width (0 = auto): the body narrows with it
    // instead of holding the desktop width and overflowing a Compact pick
    property real contentWidth: 0
    // Buttons beside the close button, in the floating corner cluster.
    property alias buttons: extraButtons.data
    default property alias content: body.data
    readonly property alias body: body

    implicitWidth: card.implicitWidth
    implicitHeight: card.implicitHeight

    HoverHandler {
        id: hover
    }

    TacitCard {
        id: card
        anchors.fill: parent
        cornerRadius: root.cornerRadius
        headerHeight: 0
        headerShown: false
        masked: false

        Item {
            id: body
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            Layout.margins: 16
            implicitWidth: root.contentWidth > 0 ? Math.max(0, root.contentWidth - 32) : root.bodyWidth
            implicitHeight: childrenRect.height
        }
    }

    Row {
        id: controls
        anchors {
            top: parent.top
            right: parent.right
            margins: 10
        }
        spacing: 4
        opacity: hover.hovered ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }

        Row {
            id: extraButtons
            spacing: 4
        }
        OverlayRoundButton {
            visible: root.closable
            glyph: "close"
            onClicked: Config.options.background.widgets[root.configKey].enable = false
        }
    }
}
