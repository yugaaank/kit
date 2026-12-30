pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import qs.modules.common
import qs.modules.common.widgets as Widgets
import qs.modules.ii.background.widgets.supershell

// Glass tile base (supershell, MIT): `tile` fill, 1px hairline, 1px inner
// top highlight, soft drop shadow (layer on the background rect only).
// `small` = circle/pill shadow.
Item {
    id: root

    property real radius: SuperTheme.radiusWidget
    property bool small: false
    property color fill: SuperTheme.tile
    property color borderColor: SuperTheme.line
    property bool innerHighlight: true   // the 1px crescent inside the top edge
    property bool shadow: true
    property bool clipContent: false
    default property alias content: body.data

    readonly property real _r: Math.max(0, Math.min(radius, width / 2, height / 2))

    // Desktop tiles refract the wallpaper here. ESWM handles separate shell layers.
    property Item desktopWidget: null
    Loader {
        id: glass
        readonly property bool ready: visible && status === Loader.Ready && (item as Widgets.FastBlurred).ready
        anchors.fill: parent
        visible: root.fill.a < 1
        active: root.desktopWidget !== null && !!root.desktopWidget.wallpaperItem
            && Config.options.background.widgets.blurWidgets
        sourceComponent: Widgets.FastBlurred {
            blurSource: root.desktopWidget?.wallpaperItem ?? null
            trackX: root.desktopWidget?.x ?? 0
            trackY: root.desktopWidget?.y ?? 0
            cardRadius: root._r
            liquidGlass: Config.options.background.widgets.liquidGlass ?? true
            // The shader replaces the tile fill, so it must follow its opacity.
            glassTint: root.fill.a
            tintOpacity: 0
        }
    }

    Rectangle {
        id: bg
        visible: !glass.ready
        anchors.fill: parent
        radius: root._r
        color: root.fill
        border.width: 1
        border.color: root.borderColor
        layer.enabled: root.shadow
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: root.small ? SuperTheme.shadowSmall : SuperTheme.shadow
            shadowBlur: 1.0
            blurMax: root.small ? 32 : 48
            shadowVerticalOffset: root.small ? 12 : 18
        }
    }

    // Inner top highlight: crescent between the top edge and itself shifted 1px
    // down (= CSS `inset 0 1px 0`), drawn inside the border.
    Shape {
        id: hl
        x: 1
        y: 1
        width: root.width - 2
        height: root.height - 2
        visible: root.innerHighlight && !glass.ready && width > 0 && height > 0
        preferredRendererType: Shape.CurveRenderer
        readonly property real r: Math.max(0, root._r - 1)

        ShapePath {
            strokeWidth: -1
            fillColor: SuperTheme.highlight
            startX: 0
            startY: hl.r
            PathArc { x: hl.r; y: 0; radiusX: hl.r; radiusY: hl.r }
            PathLine { x: hl.width - hl.r; y: 0 }
            PathArc { x: hl.width; y: hl.r; radiusX: hl.r; radiusY: hl.r }
            PathLine { x: hl.width; y: hl.r + 1 }
            PathArc { x: hl.width - hl.r; y: 1; radiusX: hl.r; radiusY: hl.r; direction: PathArc.Counterclockwise }
            PathLine { x: hl.r; y: 1 }
            PathArc { x: 0; y: hl.r + 1; radiusX: hl.r; radiusY: hl.r; direction: PathArc.Counterclockwise }
            PathLine { x: 0; y: hl.r }
        }
    }

    Item {
        id: body
        anchors.fill: parent
        clip: root.clipContent
    }
}
