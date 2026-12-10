import QtQuick
import QtQuick.Effects
import qs.modules.common
import qs.modules.common.functions

// A line of bar text. With the bar background off it sits straight on the
// wallpaper, so it wears a soft shadow for readability; with the surface on
// it is flat (a shadow there only halos, which is why it was removed).
Text {
    id: root

    layer.enabled: !Config.options.bar.showBackground && Config.options.bar.showShadow
    layer.effect: MultiEffect {
        shadowEnabled: true
        shadowColor: root.color.hslLightness > 0.5 ? Qt.rgba(0, 0, 0, 0.85) : Qt.rgba(1, 1, 1, 0.85)
        shadowBlur: 0.75
        shadowHorizontalOffset: 0
        shadowVerticalOffset: 2
    }
}
