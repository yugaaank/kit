import QtQuick
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets.widgetCanvas
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.supershell

// The pack as supershell's battery pill (github.com/d1rshan/supershell,
// MIT): one glass circle, ring gauge and fill glyph, breathing while it
// charges, danger red when low. The device is this shell's Battery
// service's own (the EC read, not UPower's display average). With no
// battery the pill would hide entirely; a desktop widget stays reachable,
// so it shows the warning glyph faint instead.
AbstractBackgroundWidget {
    id: root
    configEntryName: "battery"
    hoverEnabled: true

    implicitWidth: 48
    implicitHeight: 48

    // a picked size fills the pill; untouched it is supershell's 48
    readonly property real pillSize: (root.explicitWidth > 0 || root.explicitHeight > 0)
        ? Math.min(root.explicitWidth > 0 ? root.explicitWidth : 9999,
                   root.explicitHeight > 0 ? root.explicitHeight : 9999)
        : 48

    BatteryPill {
        desktopWidget: root
        anchors.centerIn: parent
        width: root.pillSize
        height: root.pillSize
        device: Battery.device
    }

    GlassTile {
        desktopWidget: root
        visible: !Battery.available
        anchors.centerIn: parent
        width: root.pillSize
        height: root.pillSize
        radius: height / 2
        small: true

        Icon {
            anchors.centerIn: parent
            name: "battery-warning"
            size: Math.round(18 * (root.pillSize / 48))
            color: SuperTheme.withAlpha(SuperTheme.ink, 0.5)
        }
    }
}
