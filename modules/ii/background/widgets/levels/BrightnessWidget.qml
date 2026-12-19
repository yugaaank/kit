import QtQuick
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets.widgetCanvas
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.supershell

// Screen backlight as supershell's GlassLevel pill (MIT): the panel
// monitor's level, the same one the brightness drawer drives.
AbstractBackgroundWidget {
    id: root
    configEntryName: "brightness"
    hoverEnabled: true

    implicitWidth: 90
    implicitHeight: 192

    readonly property var monitor: Brightness.panel ?? Brightness.monitors?.[0] ?? null
    readonly property bool live: monitor?.ready ?? false

    GlassLevel {
        desktopWidget: root
        anchors.centerIn: parent
        width: root.explicitWidth > 0 ? Math.min(90, root.explicitWidth) : 90
        height: root.explicitHeight > 0 ? root.explicitHeight : 192
        level: root.monitor?.brightness ?? 0
        icon: "sun"
        opacity: root.live ? 1 : 0.45
        onMoved: v => {
            if (!root.live)
                return;
            if (Hyprsunset.gamma !== 100 && (root.monitor?.brightness ?? 1) < 0.01)
                Hyprsunset.setGamma(100);
            if (root.monitor)
                root.monitor.setBrightness(Math.max(0.02, v));
        }
    }
}
