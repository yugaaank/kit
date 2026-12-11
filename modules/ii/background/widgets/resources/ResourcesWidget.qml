import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.widgetCanvas
import qs.modules.tacit.card
import qs.modules.ii.background.widgets

AbstractBackgroundWidget {
    id: root
    configEntryName: "resources"
    smallSize: 240
    hoverEnabled: true

    implicitWidth: card.implicitWidth
    implicitHeight: card.implicitHeight

    readonly property var items: [
        { glyph: "memory", label: "CPU" },
        { glyph: "developer_board", label: "RAM" },
        { glyph: "hard_drive", label: "Disk" },
        { glyph: "battery_full", label: Translation.tr("Battery") }
    ]
    // Read inside each row, so a new figure changes a binding and not the model.
    function valueFor(i) {
        return [ResourceUsage.cpuUsage, ResourceUsage.memoryUsedPercentage, ResourceUsage.diskUsedPercentage, Battery.percentage][i];
    }

    WidgetCard {
        id: card
        anchors.fill: parent
        configKey: "resources"
        cornerRadius: root.cornerRadius
        contentWidth: root.explicitWidth

        ColumnLayout {
            width: parent.width
            spacing: 10

            Repeater {
                model: Battery.available ? 4 : 3
                delegate: ColumnLayout {
                    required property int index
                    Layout.fillWidth: true
                    spacing: 5

                    TacitHair {
                        visible: index > 0
                        Layout.fillWidth: true
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        MaterialSymbol {
                            text: root.items[index].glyph
                            iconSize: 16
                            color: Appearance.colors.colSubtext
                        }
                        StyledText {
                            text: root.items[index].label
                            font.pixelSize: 15
                            color: Appearance.colors.colOnLayer0
                        }
                        Item {
                            Layout.fillWidth: true
                        }
                        TacitFigure {
                            horizontalAlignment: Text.AlignRight
                            text: Math.round(root.valueFor(index) * 100) + "%"
                            font.pixelSize: 15
                        }
                    }
                    TacitMeter {
                        Layout.fillWidth: true
                        value: root.valueFor(index)
                    }
                }
            }
        }
    }
}
