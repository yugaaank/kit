import QtQuick
import QtQuick.Effects
import qs.modules.common
import qs.modules.common.functions

// A line of bar text. With the bar background off it sits straight on the
// wallpaper, so it wears a soft shadow for readability; with the surface on
// it is flat (a shadow there only halos, which is why it was removed).
Text {
    id: root

    layer.enabled: !Config.options.bar.showBackground
    layer.effect: MultiEffect {
        shadowEnabled: true
        shadowColor: Appearance.colors.colShadow
        shadowBlur: 0.45
        shadowHorizontalOffset: 0
        shadowVerticalOffset: 1
    }
}
