import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import qs.modules.ii.background.widgets.supershell

// List row (supershell, MIT; Theme is SuperTheme here). regular (launcher/
// clipboard): h56, chip or thumb lead, title + sub. compact: h40 pill, bare
// icon, title only. selected = glassRaised bg, hover = glassRaised @ .5.
Item {
    id: root

    property string size: "regular"   // regular | compact
    property var swatches: []
    property string lead: "icon"      // icon | thumb
    property string icon: ""
    property url thumb: ""
    property string title: ""
    property string sub: ""
    property string meta: ""
    property string trailIcon: ""
    property bool selected: false
    property bool busy: false
    property bool dim: false
    // regular rows: match the container (outer radius − padding)
    property real radius: compact ? height / 2 : SuperTheme.radiusPanel - 8
    signal clicked

    readonly property bool compact: size === "compact"
    readonly property bool hovered: mouse.containsMouse

    implicitWidth: 320
    implicitHeight: compact ? 40 : 56

    Rectangle {
        anchors.fill: parent
        radius: Math.min(root.radius, height / 2)
        color: SuperTheme.glassRaised
        opacity: root.selected ? 1 : root.hovered ? 0.5 : 0
        Behavior on opacity { NumberAnimation { duration: SuperTheme.motionFast; easing.type: Easing.OutCubic } }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: root.compact ? 12 : 10
        anchors.rightMargin: root.compact ? 12 : 14
        spacing: root.compact ? 10 : 14

        // lead
        Item {
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: root.compact ? 18 : root.lead === "thumb" ? 52 : 36
            implicitHeight: root.compact ? 18 : root.lead === "thumb" ? 38 : 36

            Rectangle {
                anchors.fill: parent
                visible: !root.compact && root.lead !== "thumb"
                radius: width / 2
                color: SuperTheme.glassRaised
            }

            Icon {
                id: leadIcon
                visible: root.compact || root.lead === "icon"
                anchors.centerIn: parent
                name: root.busy ? "loader-circle" : root.icon
                size: root.compact ? 18 : 20
                color: root.dim ? SuperTheme.inkFaint : root.compact ? SuperTheme.withAlpha(SuperTheme.ink, 0.85) : SuperTheme.ink
                RotationAnimator on rotation {
                    running: root.busy && leadIcon.visible
                    from: 0
                    to: 360
                    duration: 900
                    loops: Animation.Infinite
                    onRunningChanged: if (!running) leadIcon.rotation = 0
                }
            }

            Grid {
                anchors.centerIn: parent
                columns: 2
                spacing: 2
                Repeater {
                    model: root.swatches
                    Rectangle {
                        required property string modelData
                        width: 13
                        height: 13
                        radius: 3
                        color: modelData
                    }
                }
            }

            Image {
                id: thumbImg
                visible: !root.compact && root.lead === "thumb"
                anchors.fill: parent
                source: visible ? root.thumb : ""
                sourceSize: Qt.size(104, 76)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                smooth: true
                layer.enabled: visible
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: thumbMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }
            }

            Rectangle {
                id: thumbMask
                anchors.fill: parent
                radius: 9
                visible: false
                layer.enabled: true
            }
        }

        // text
        Column {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 1

            Text {
                width: parent.width
                text: root.title
                font.family: SuperTheme.sans
                font.pixelSize: SuperTheme.textSm
                font.weight: root.compact ? Font.Medium : Font.DemiBold
                color: root.dim ? SuperTheme.inkFaint : SuperTheme.ink
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                visible: !root.compact && text !== ""
                text: root.sub
                font.family: SuperTheme.sans
                font.pixelSize: SuperTheme.textXs
                color: root.dim ? SuperTheme.inkFaint : SuperTheme.inkMuted
                elide: Text.ElideRight
            }
        }

        Text {
            Layout.alignment: Qt.AlignVCenter
            visible: text !== ""
            text: root.meta
            font.family: SuperTheme.sans
            font.pixelSize: SuperTheme.textXs
            font.features: { "tnum": 1 }
            color: SuperTheme.inkFaint
        }

        Icon {
            Layout.alignment: Qt.AlignVCenter
            visible: root.trailIcon !== ""
            name: root.trailIcon
            size: 16
            color: SuperTheme.withAlpha(SuperTheme.ink, 0.6)
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
        // A hover-enabled MouseArea grabs wheel events; pass them on so a
        // ListView of rows still scrolls (touchpad / mouse wheel).
        onWheel: wheel => wheel.accepted = false
    }
}
