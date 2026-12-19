import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets.widgetCanvas
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.supershell
import qs.modules.ii.background.widgets.notifications

// The notification history as supershell's NotificationsTile panel (MIT):
// a glass tile (radius 40) with the count at its header's right, hairline
// rows under it — app glyph or picture, bold summary, muted body, faint
// age — newest first, scrolling when the stack outgrows the cap. Click a
// row for its default action (this shell's open: its file, its link, else
// its app), right-click or the hover × dismisses it. The header keeps
// supershell's count and adds its two keys (silent, clear all) as ghost
// glyphs, since a desktop widget has no latch keys.
AbstractBackgroundWidget {
    id: root
    configEntryName: "notifications"
    hoverEnabled: true

    implicitWidth: 360
    implicitHeight: panelCol.implicitHeight + 24

    // newest first, as supershell's log reads
    readonly property var newest: Notifications.list.slice().reverse()

    GlassTile {
        desktopWidget: root
        anchors.fill: parent
        clipContent: true

        ColumnLayout {
            id: panelCol
            anchors {
                fill: parent
                leftMargin: 24
                rightMargin: 24
                topMargin: 18
                bottomMargin: 6
            }
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Text {
                    text: Translation.tr("Notifications")
                    font.family: SuperTheme.sans
                    font.pixelSize: SuperTheme.textSm
                    font.weight: Font.DemiBold
                    color: SuperTheme.ink
                }
                Text {
                    visible: Notifications.list.length > 0
                    text: Notifications.list.length
                    font.family: SuperTheme.sans
                    font.pixelSize: SuperTheme.textXs
                    font.features: { "tnum": 1 }
                    color: SuperTheme.inkFaint
                }
                Item {
                    Layout.fillWidth: true
                }
                HeaderGlyph {
                    glyph: Notifications.silent ? "bell-off" : "bell"
                    active: Notifications.silent
                    onClicked: Notifications.silent = !Notifications.silent
                }
                HeaderGlyph {
                    visible: Notifications.list.length > 0
                    glyph: "trash-2"
                    onClicked: Notifications.discardAllNotifications()
                }
            }

            Text {
                visible: Notifications.list.length === 0
                Layout.topMargin: 14
                text: Translation.tr("Nothing")
                font.family: SuperTheme.sans
                font.pixelSize: SuperTheme.textSm
                color: SuperTheme.inkMuted
            }

            Flickable {
                Layout.fillWidth: true
                Layout.topMargin: 10
                Layout.preferredHeight: Math.min(rowsCol.implicitHeight, 320)
                visible: Notifications.list.length > 0
                contentHeight: rowsCol.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                clip: true

                ColumnLayout {
                    id: rowsCol
                    width: parent.width
                    spacing: 0

                    Repeater {
                        model: root.newest

                        NotificationRow {
                            required property var modelData
                            notif: modelData
                        }
                    }
                }
            }
        }
    }
}
