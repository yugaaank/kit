import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.ii.background.widgets.supershell

// One supershell notification row (MIT) over this shell's notification
// wrappers: hairline on top, app glyph or picture, bold summary, muted
// body, faint age. Click for the default action, right-click or the
// hover × to dismiss.
Item {
    id: rowItem

    required property var notif

    readonly property string glyphSource: notif.image !== ""
        ? (notif.image.startsWith("file://") || notif.image.startsWith("image://") ? notif.image : "file://" + notif.image)
        : notif.appIcon !== "" ? "image://icon/" + notif.appIcon : ""

    Layout.fillWidth: true
    implicitHeight: rowCol.implicitHeight + 26

    function ageText(t) {
        const s = Math.max(0, (Date.now() - t) / 1000);
        if (s < 45)
            return Translation.tr("now");
        const m = Math.floor(s / 60);
        if (m < 60)
            return m + "m";
        const h = Math.floor(m / 60);
        if (h < 24)
            return h + "h";
        const d = Math.floor(h / 24);
        if (d === 1)
            return Translation.tr("Yesterday");
        if (d < 7)
            return Qt.formatDateTime(new Date(t), "ddd");
        return Qt.formatDateTime(new Date(t), "d MMM");
    }

    // hairline on top of every row, as there
    Rectangle {
        width: parent.width
        height: 1
        color: SuperTheme.line
    }

    Item {
        id: glyph
        x: 0
        y: 15
        width: 18
        height: 18

        Icon {
            visible: img.status !== Image.Ready
            anchors.fill: parent
            name: "bell"
            size: 18
            color: SuperTheme.withAlpha(SuperTheme.ink, 0.85)
        }

        Image {
            id: img
            anchors.fill: parent
            visible: status === Image.Ready
            source: rowItem.glyphSource
            sourceSize: Qt.size(36, 36)
            fillMode: Image.PreserveAspectCrop
            smooth: true
            layer.enabled: visible
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: imgMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }
        }

        Rectangle {
            id: imgMask
            anchors.fill: parent
            radius: 5
            visible: false
            layer.enabled: true
        }
    }

    Column {
        id: rowCol
        x: 32
        y: 13
        width: parent.width - 32 - (timeText.implicitWidth + 14)
        spacing: 2

        Text {
            width: parent.width
            text: rowItem.notif.summary !== "" ? rowItem.notif.summary : rowItem.notif.appName
            elide: Text.ElideRight
            font.family: SuperTheme.sans
            font.pixelSize: SuperTheme.textSm
            font.weight: Font.DemiBold
            color: SuperTheme.ink
        }

        Text {
            width: parent.width
            visible: text !== ""
            text: rowItem.notif.body
            elide: Text.ElideRight
            maximumLineCount: 1
            font.family: SuperTheme.sans
            font.pixelSize: SuperTheme.textSm
            color: SuperTheme.inkMuted
        }
    }

    Text {
        id: timeText
        anchors.right: parent.right
        y: 15
        text: rowItem.ageText(rowItem.notif.time)
        opacity: rowArea.containsMouse ? 0 : 1
        font.family: SuperTheme.sans
        font.pixelSize: SuperTheme.textXs
        font.features: { "tnum": 1 }
        color: SuperTheme.inkFaint
    }

    // the hover × takes the age's place
    Item {
        anchors.right: parent.right
        y: 13
        width: 18
        height: 18
        visible: rowArea.containsMouse

        Icon {
            anchors.centerIn: parent
            name: "x"
            size: 14
            color: SuperTheme.withAlpha(SuperTheme.ink, 0.85)
        }

        MouseArea {
            anchors.fill: parent
            anchors.margins: -4
            cursorShape: Qt.PointingHandCursor
            onClicked: Notifications.discardNotification(rowItem.notif.notificationId)
        }
    }

    MouseArea {
        id: rowArea
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                Notifications.discardNotification(rowItem.notif.notificationId);
            else
                Notifications.open(rowItem.notif);
        }
    }
}
