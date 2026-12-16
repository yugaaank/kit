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
    hoverEnabled: true

    implicitWidth: card.implicitWidth
    implicitHeight: card.implicitHeight

    readonly property var items: [
        { glyph: "developer_board", label: "CPU" },
        { glyph: "memory", label: "RAM" },
        { glyph: "hard_drive", label: "Disk" }
    ]
    // Read inside each row, so a new figure changes a binding and not the model.
    function valueFor(i) {
        return [ResourceUsage.cpuUsage, ResourceUsage.memoryUsedPercentage, ResourceUsage.diskUsedPercentage][i];
    }

    WidgetCard {
        id: card
        anchors.fill: parent
        configKey: "resources"
        cornerRadius: root.cornerRadius
        contentWidth: root.explicitWidth

        ColumnLayout {
            width: parent.width
            spacing: 12

            Repeater {
                model: 3
                delegate: ColumnLayout {
                    required property int index
                    Layout.fillWidth: true
                    spacing: 7

                    TacitHair {
                        visible: index > 0
                        Layout.fillWidth: true
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        MaterialSymbol {
                            text: root.items[index].glyph
                            iconSize: 18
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
                            font.pixelSize: 17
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
