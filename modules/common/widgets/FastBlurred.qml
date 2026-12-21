import QtQuick
import qs.modules.common

Item {
    id: root
    required property Item blurSource
    property int blurRadius: 7
    property real glassTint: 0.42
    property real cardRadius: 30
    property color tint: Appearance.colors.colLayer1
    property real tintOpacity: 0.15
    property real trackX: 0
    property real trackY: 0
    // off draws the blurred backdrop flat, without the liquid refraction
    property bool liquidGlass: true

    // Qt can render a cached shader without reporting Compiled on each
    // instance. Otherwise later tiles paint their fallback over the glass.
    readonly property bool ready: !!blurSource && lens.GraphicsInfo.api !== GraphicsInfo.Software
        && lens.status !== ShaderEffect.Error

    // Match Lerp's GlassSlab. The capture extends beyond the rim so mipmaps
    // sample neighbouring wallpaper instead of stretching the last texel.
    ShaderEffectSource {
        id: backdrop
        visible: false
        sourceItem: root.blurSource
        mipmap: true
        readonly property int margin: 40
        sourceRect: {
            // mapToItem alone does not track a drag.
            const xPos = root.trackX
            const yPos = root.trackY
            if (!root.blurSource) return Qt.rect(0, 0, 0, 0)
            return root.mapToItem(root.blurSource,
                Qt.rect(-margin, -margin, root.width + 2 * margin, root.height + 2 * margin))
        }
    }

    ShaderEffect {
        id: lens
        visible: !!root.blurSource && root.width > 0 && root.height > 0
        fragmentShader: Qt.resolvedUrl("LerpGlass.frag.qsb")
        readonly property var src: backdrop
        readonly property real pad: 10
        x: -pad
        y: -pad
        width: Math.max(1, root.width) + 2 * pad
        height: Math.max(1, root.height) + 2 * pad
        readonly property size itemSize: Qt.size(width, height)
        readonly property size glassSize: Qt.size(root.width, root.height)
        readonly property size srcSize: Qt.size(root.width + 2 * backdrop.margin, root.height + 2 * backdrop.margin)
        readonly property point srcOffset: Qt.point(backdrop.margin - pad, backdrop.margin - pad)
        readonly property real shortSide: Math.min(root.width, root.height)
        readonly property real radius: Math.min(root.cardRadius, shortSide / 2)
        readonly property real bezel: Math.min(36, shortSide * 0.48)
        readonly property real thickness: Math.min(16 * 1.6, shortSide * 0.36)
        readonly property real dispersion: 0.09
        readonly property real magnify: 0.05 * 1.6
        readonly property real rim: 0.1125
        readonly property real splay: 0.55
        readonly property real grain: 0.03 * 0.2
        readonly property real blurPx: root.blurRadius
        readonly property real tintMix: root.glassTint * 0.55
        readonly property real saturation: 1.25
        readonly property real dark: Appearance.m3colors.darkmode ? 1 : 0
        readonly property real debug: 0
        readonly property real shadowAmt: 0
        readonly property real flatMode: root.liquidGlass ? 0 : 1
        readonly property real rimTint: 1
        readonly property real ringW: 0
    }

    Rectangle {
        anchors.fill: parent
        visible: !root.ready
        radius: root.cardRadius
        color: root.tint
        opacity: root.tintOpacity
    }
}
