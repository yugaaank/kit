import QtQuick
import qs.services
import qs.modules.common.widgets

QuickToggleModel {
    name: Translation.tr("Colour scheme")
    statusText: MaterialThemeLoader.presetName
    toggled: false
    icon: "palette"
    mainAction: () => Wallpapers.nextPreset()
    tooltipText: Translation.tr("Next colour scheme")
}
