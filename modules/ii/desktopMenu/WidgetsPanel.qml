import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts

// Widgets, beside the desktop menu: lock, then the widgets kept on the desktop (the same
// list as Settings > Desktop widgets).
Item {
    id: root
    implicitHeight: col.implicitHeight + 28

    readonly property var widgetList: [
        { "key": "volume", "name": "Volume level", "icon": "volume_up" },
        { "key": "brightness", "name": "Brightness level", "icon": "brightness_6" },
        { "key": "toggles", "name": "Quick toggles", "icon": "tune" },
        { "key": "squircleClock", "name": "Squircle clock", "icon": "schedule" },
        { "key": "launcher", "name": "Search and clipboard", "icon": "search" }
    ]

    Rectangle {
        anchors.fill: parent
        radius: Appearance.rounding.verylarge
        color: ColorUtils.transparentize(Appearance.m3colors.m3surfaceContainer, 0.04)
    }

    ColumnLayout {
        id: col
        anchors { fill: parent; margins: 14 }
        spacing: 8

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            MenuSwitch {
                glyph: Config.options.background.widgetsLocked ? "lock" : "lock_open"
                label: Translation.tr("Lock positions")
                on: Config.options.background.widgetsLocked
                onFlipped: value => Config.options.background.widgetsLocked = value
            }
        }
        MenuHairline {}
        StyledText {
            text: Translation.tr("On the desktop")
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colSubtext
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Repeater {
                model: root.widgetList
                MenuSwitch {
                    required property var modelData
                    glyph: modelData.icon
                    label: Translation.tr(modelData.name)
                    on: Config.options.background.widgets[modelData.key].enable
                    onFlipped: value => {
                        Config.options.background.widgets[modelData.key].enable = value
                    }
                }
            }
        }
    }
}
