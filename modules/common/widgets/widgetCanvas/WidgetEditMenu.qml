import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.tacit.card
import qs.modules.tacit.overlay
import qs.modules.ii.desktopMenu

// One desktop widget's right-click menu: its corner radius, the widgets lock, and
// removing it. Created on the canvas by AbstractBackgroundWidget.openWidgetMenu,
// destroyed on close (Esc, a press elsewhere, or its own buttons).
Item {
    id: root
    property var targetWidget: null
    width: 264
    implicitHeight: card.implicitHeight
    height: implicitHeight
    z: 9998
    focus: true

    readonly property string widgetName: {
        const names = {
            "clock": Translation.tr("Clock"),
            "userCard": Translation.tr("You"),
            "worldClock": Translation.tr("World clock"),
            "resources": Translation.tr("System resources"),
            "weather": Translation.tr("Weather"),
            "timers": Translation.tr("Timers"),
            "customImage": Translation.tr("Picture"),
            "images": Translation.tr("Image converter"),
            "media": Translation.tr("Media"),
            "notes": Translation.tr("Notes"),
            "todo": Translation.tr("To-do"),
            "calendar": Translation.tr("Calendar"),
            "visualizer": Translation.tr("Visualizer")
        }
        const key = targetWidget?.configEntryName ?? ""
        return names[key] ?? (key.startsWith("customImage") ? Translation.tr("Picture") : "")
    }

    function close() {
        root.destroy()
    }

    Component.onCompleted: {
        const canvas = targetWidget?.registeredCanvas
        if (!canvas) {
            root.destroy()
            return
        }
        canvas.openWidgetMenu = root
        // beside the widget, on whichever side is free of the other widgets:
        // below, above, left, right — clamped inside the canvas either way
        const margin = 16
        const clampX = x => Math.min(Math.max(x, margin), Math.max(margin, canvas.width - root.width - margin))
        const clampY = y => Math.min(Math.max(y, margin), Math.max(margin, canvas.height - root.height - margin))
        const neighbours = canvas.registeredWidgets.filter(w => w !== targetWidget && w.visible && w.enabled)
        const overlapsAny = (x, y) => neighbours.some(w => x < w.x + w.width && x + root.width > w.x
            && y < w.y + w.height && y + root.height > w.y)
        const spots = [
            Qt.point(targetWidget.x, targetWidget.y + targetWidget.height + 8),
            Qt.point(targetWidget.x, targetWidget.y - root.height - 8),
            Qt.point(targetWidget.x - root.width - 8, targetWidget.y),
            Qt.point(targetWidget.x + targetWidget.width + 8, targetWidget.y)
        ]
        let placed = null
        for (const s of spots) {
            const x = clampX(s.x)
            const y = clampY(s.y)
            if (!overlapsAny(x, y)) {
                placed = Qt.point(x, y)
                break
            }
        }
        if (!placed) placed = Qt.point(clampX(spots[0].x), clampY(spots[0].y))
        root.x = placed.x
        root.y = placed.y
        GlobalStates.desktopWidgetKeyboardFocus = true
        root.forceActiveFocus()
    }
    Component.onDestruction: {
        const canvas = targetWidget?.registeredCanvas
        if (canvas?.openWidgetMenu === root) canvas.openWidgetMenu = null
        GlobalStates.desktopWidgetKeyboardFocus = false
    }

    Keys.onEscapePressed: root.close()

    // behind the card: takes presses that land on the panel's empty ground, so the
    // canvas under it starts no selection or drag from them — but the card's own
    // buttons and slider sit above it and keep their clicks
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }

    TacitCard {
        id: card
        anchors.fill: parent
        headerHeight: 0
        headerShown: false

        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: 14
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                StyledText {
                    Layout.fillWidth: true
                    text: root.widgetName
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    color: Appearance.colors.colOnLayer0
                }
                OverlayRoundButton {
                    glyph: "close"
                    onClicked: root.close()
                }
            }

            TacitCaption {
                text: Translation.tr("Size")
            }
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                rowSpacing: 6
                columnSpacing: 6
                Repeater {
                    model: (targetWidget?.sizePresetGlyphs ?? []).map(g => ({ "glyph": g }))
                    MenuTile {
                        required property var modelData
                        required property int index
                        glyph: modelData.glyph
                        label: targetWidget?.sizePresetNames[index] ?? ""
                        on: (targetWidget?.currentSizePreset ?? 1) === index
                        onClicked: {
                            targetWidget?.applySizePreset(index)
                            root.close()
                        }
                    }
                }
            }

            MenuHairline {
                Layout.fillWidth: true
            }

            TacitCaption {
                visible: targetWidget?.radiusEditable ?? false
                text: Translation.tr("Corner radius")
            }
            RowLayout {
                visible: targetWidget?.radiusEditable ?? false
                Layout.fillWidth: true
                spacing: 10
                StyledSlider {
                    Layout.fillWidth: true
                    from: 0
                    to: 48
                    stepSize: 1
                    showTooltip: false
                    value: targetWidget?.cornerRadius ?? 24
                    onMoved: targetWidget?.setCornerRadius(Math.round(value))
                }
                TacitFigure {
                    Layout.preferredWidth: 30
                    horizontalAlignment: Text.AlignRight
                    text: Math.round(targetWidget?.cornerRadius ?? 24)
                }
            }

            MenuHairline {
                visible: targetWidget?.radiusEditable ?? false
                Layout.fillWidth: true
            }

            MenuSwitch {
                glyph: "lock"
                label: Translation.tr("Lock widgets")
                on: Config.options.background.widgetsLocked
                onFlipped: Config.options.background.widgetsLocked = !Config.options.background.widgetsLocked
            }
            MenuRow {
                glyph: "restart_alt"
                label: Translation.tr("Reset corner radius")
                visible: targetWidget?.radiusEditable ?? false
                onClicked: {
                    targetWidget?.setCornerRadius(targetWidget.cornerRadiusDefault)
                    root.close()
                }
            }
            MenuRow {
                glyph: "fullscreen"
                label: Translation.tr("Reset size")
                onClicked: {
                    targetWidget?.resetSize()
                    root.close()
                }
            }
            MenuRow {
                glyph: "hide_image"
                label: Translation.tr("Remove picture")
                visible: targetWidget?.hasRemovePicture ?? false
                onClicked: {
                    targetWidget?.removeCurrentPicture()
                    root.close()
                }
            }
            MenuRow {
                glyph: "visibility_off"
                label: Translation.tr("Remove widget")
                onClicked: {
                    targetWidget?.removeWidget()
                    root.close()
                }
            }
        }
    }
}

