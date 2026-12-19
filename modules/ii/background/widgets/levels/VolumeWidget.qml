import QtQuick
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets.widgetCanvas
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.supershell

// Output level as supershell's GlassLevel pill (MIT): white fill rising
// from the bottom, the volume glyph turning dark once the fill covers
// it. Muted reads as empty; dragging above zero while muted unmutes.
AbstractBackgroundWidget {
    id: root
    configEntryName: "volume"
    hoverEnabled: true

    implicitWidth: 90
    implicitHeight: 192

    readonly property bool muted: Audio.sink?.audio?.muted ?? false
    readonly property real level: root.muted ? 0 : Audio.value

    GlassLevel {
        desktopWidget: root
        anchors.centerIn: parent
        width: root.explicitWidth > 0 ? Math.min(90, root.explicitWidth) : 90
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
