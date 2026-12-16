import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import Quickshell
import QtQuick
import QtQuick.Layouts

// Style, beside the desktop menu: the wallpaper change effect.
Item {
    id: root
    implicitHeight: col.implicitHeight + 28

    readonly property var effects: [
        { "value": "", "name": "None", "icon": "block" },
        { "value": "magic", "name": "Magic", "icon": "auto_awesome" },
        { "value": "stripes", "name": "Stripes", "icon": "texture_minus" },
        { "value": "random", "name": "Random", "icon": "shuffle" }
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

        StyledText {
            text: Translation.tr("When the picture changes")
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colSubtext
        }
        GridLayout {
            Layout.fillWidth: true
            columns: 4
            rowSpacing: 4
            columnSpacing: 4
            Repeater {
                model: root.effects
                MenuTile {
                    required property var modelData
                    glyph: modelData.icon
                    label: Translation.tr(modelData.name)
                    on: Config.options.background.wallpaperAnimation === modelData.value
                    onClicked: Config.options.background.wallpaperAnimation = modelData.value
                }
            }
        }
    }
}
