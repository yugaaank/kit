import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets.widgetCanvas
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.supershell

// Output volume and screen brightness in one widget: two supershell
// GlassLevel pills side by side (brightness left, volume right, as they
// sat as separate widgets). Muted reads as empty; dragging the volume
// above zero while muted unmutes.
AbstractBackgroundWidget {
    id: root
    configEntryName: "volume"
    hoverEnabled: true

    implicitWidth: 144
    implicitHeight: 192

    readonly property bool muted: Audio.sink?.audio?.muted ?? false
    readonly property real level: root.muted ? 0 : Audio.value

    readonly property var monitor: Brightness.panel ?? Brightness.monitors?.[0] ?? null
    readonly property bool brightnessLive: monitor?.ready ?? false

    Row {
        anchors.centerIn: parent
        spacing: 16

        GlassLevel {
            desktopWidget: root
            width: 64
            height: root.explicitHeight > 0 ? root.explicitHeight : 192
            level: root.monitor?.brightness ?? 0
            icon: "sun"
            opacity: root.brightnessLive ? 1 : 0.45
            onMoved: v => {
                if (!root.brightnessLive)
                    return;
                if (Hyprsunset.gamma !== 100 && (root.monitor?.brightness ?? 1) < 0.01)
                    Hyprsunset.setGamma(100);
                if (root.monitor)
                    root.monitor.setBrightness(Math.max(0.02, v));
            }
        }

        GlassLevel {
            desktopWidget: root
            width: 64
            height: root.explicitHeight > 0 ? root.explicitHeight : 192
            level: root.level
            icon: root.muted ? "volume-x" : root.level < 0.05 ? "volume-1" : "volume-2"
            onMoved: v => {
                Audio.setVolume(v);
                if (v > 0 && root.muted)
                    Audio.toggleMute();
            }
        }
    }
}
