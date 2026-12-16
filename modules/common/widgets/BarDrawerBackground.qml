import QtQuick
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

Item {
    id: root

    property string edge: Config.options.bar.bottom ? "bottom" : "top"
    property real cornerRadius: Appearance.rounding.verylarge
    property real fillet: 12
    property color backgroundColor: Appearance.colors.colBarSurface
    property color borderColor: Appearance.colors.colLayer0Border
    // Override for surfaces that track barShown as a property (which can update on a
    // different frame than Config.options.bar.show on a bar toggle). -1 = auto.
    property int floatingOverride: -1
    property bool floating: (floatingOverride >= 0 ? (floatingOverride === 1) : (Config.options.bar.show && (!Config.options.bar.showBackground || Config.options.bar.style === "pilled" || Config.options.bar.drawerStyle !== "attached")))

    anchors.fill: parent

    // Attached: the silhouette's own inset hairline and sheen (DockedRect).
    DockedRect {
        anchors.fill: parent
        visible: !root.floating
        edge: root.edge
        cornerRadius: root.cornerRadius
        fillet: root.fillet
        color: root.backgroundColor
        borderWidth: 1
        borderColor: root.borderColor
        sheen: true
    }

    Rectangle {
        anchors.fill: parent
        visible: root.floating
        radius: root.cornerRadius
        color: root.backgroundColor
        border.width: 1
        border.color: root.borderColor
    }

    // Floating: the same sheen the attached silhouette wears, strongest at
    // the docked edge (top for a bar drawer, bottom for a bottom drawer).
    Rectangle {
        anchors.fill: parent
        visible: root.floating
        radius: root.cornerRadius
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop { position: 0.0; color: root.edge === "bottom" || root.edge === "bottom-right" || root.edge === "bottom-left" ? "transparent" : ColorUtils.transparentize(Tacit.inkMain, 0.90) }
            GradientStop { position: 0.45; color: "transparent" }
            GradientStop { position: 1.0; color: root.edge === "bottom" || root.edge === "bottom-right" || root.edge === "bottom-left" ? ColorUtils.transparentize(Tacit.inkMain, 0.90) : "transparent" }
        }
    }
}
