import QtQuick
import QtQuick.Shapes
import qs.modules.ii.background.widgets.supershell

// Taildrop target (supershell, MIT): 48 glass circle, device icon only.
// Dashed inner ring (idle), solid white ring + scale (hover), white flash
// on drop (done; emits flashFinished). `progress` ≥ 0 sweeps a white arc
// around the inner ring. `hovered` is added for callers' tooltips.
GlassTile {
    id: root

    property string icon: "laptop"
    property string name: ""
    property string zoneState: "idle"   // idle | hover | done
    property real progress: -1
    signal flashFinished

    property bool _flash: false
    readonly property bool _hover: zoneState === "hover"
    readonly property bool hovered: zoneHover.hovered

    implicitWidth: 48
    implicitHeight: 48
    radius: height / 2
    small: true
    scale: _hover ? 1.06 : 1

    Behavior on scale { NumberAnimation { duration: SuperTheme.motionFast; easing.type: Easing.OutCubic } }

    HoverHandler { id: zoneHover }

    onZoneStateChanged: if (zoneState === "done") {
        _flash = true;
        flashTimer.restart();
    }

    Timer {
        id: flashTimer
        interval: 180
        onTriggered: {
            root._flash = false;
            root.flashFinished();
        }
    }

    Item {
        id: inner
        anchors.fill: parent
        anchors.margins: 4

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: root._hover ? SuperTheme.withAlpha(SuperTheme.ink, 0.12) : "transparent"
            Behavior on color { ColorAnimation { duration: SuperTheme.motionFast; easing.type: Easing.OutCubic } }
        }

        Shape {
            id: outline
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            readonly property real sw: 1.5
            readonly property real w: width - sw
            readonly property real h: height - sw
            // dash length tuned so the period divides the perimeter evenly (≈ [3,3])
            readonly property real perimeter: 2 * Math.max(0, w - h) + Math.PI * h
            readonly property real dash: perimeter / (2 * sw * Math.max(1, Math.round(perimeter / (2 * sw * 3))))

            ShapePath {
                strokeWidth: outline.sw
                strokeColor: root._hover || root._flash ? SuperTheme.activeFill : SuperTheme.dash
                strokeStyle: root._hover || root._flash ? ShapePath.SolidLine : ShapePath.DashLine
                dashPattern: [outline.dash, outline.dash]
                capStyle: ShapePath.FlatCap
                fillColor: "transparent"
                PathRectangle {
                    x: outline.sw / 2
                    y: outline.sw / 2
                    width: outline.w
                    height: outline.h
                    radius: outline.h / 2
                }
            }
        }

        Icon {
            anchors.centerIn: parent
            name: root.icon
            size: 18
            color: root._hover ? SuperTheme.ink : SuperTheme.withAlpha(SuperTheme.ink, 0.8)
        }

        Shape {
            id: ring
            anchors.fill: parent
            visible: root.progress >= 0
            preferredRendererType: Shape.CurveRenderer
            property real sweep: 360 * Math.max(0, Math.min(1, root.progress))
            Behavior on sweep { NumberAnimation { duration: SuperTheme.motionBase; easing.type: Easing.OutCubic } }

            ShapePath {
                strokeWidth: 2
                strokeColor: SuperTheme.activeFill
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: inner.width / 2
                    centerY: inner.height / 2
                    radiusX: inner.width / 2 - 1
                    radiusY: inner.height / 2 - 1
                    startAngle: -90
                    sweepAngle: ring.sweep
                }
            }
        }

        // drop flash: white pill + dark content, shown at once, fades after 180ms
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: SuperTheme.activeFill
            opacity: root._flash ? 1 : 0
            Behavior on opacity {
                enabled: !root._flash
                NumberAnimation { duration: SuperTheme.motionFast; easing.type: Easing.OutCubic }
            }

            Icon {
                anchors.centerIn: parent
                name: root.icon
                size: 18
                color: SuperTheme.onActive
            }
        }
    }
}
