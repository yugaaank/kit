import QtQuick
import QtQuick.Shapes
import Quickshell.Services.UPower
import qs.modules.ii.background.widgets.supershell

// Battery (supershell, MIT): 48 glass circle. A ring around the inside is
// the gauge; a vertical battery glyph in the middle fills with the charge
// (a bolt instead while plugged in). Charging = the ring breathes, low
// (≤15%) = danger. Hidden with no battery. With `icon` set it shows a
// peripheral (UPower device, e.g. AirPods): that icon replaces the glyph.
// Geometry scales with the pill's size (_s = width/48), so the drawn
// shapes stay supershell's at 48 and grow cleanly on a bigger preset.
GlassTile {
    id: pill

    property var device: UPower.displayDevice
    property string icon: ""
    readonly property bool peripheral: icon !== ""
    readonly property var battery: device
    readonly property bool present: !!battery && (peripheral ? battery.percentage > 0 : (battery.isLaptopBattery !== false && battery.isPresent))
    readonly property int percent: {
        if (!present)
            return 0;
        const raw = battery.percentage;
        return Math.round(raw <= 1 ? raw * 100 : raw);
    }
    readonly property bool charging: present && (battery.state === UPowerDeviceState.Charging || battery.state === UPowerDeviceState.PendingCharge || battery.state === UPowerDeviceState.FullyCharged)
    readonly property bool low: !charging && percent <= 15

    visible: present
    radius: height / 2
    small: true
    implicitWidth: present ? 48 : 0
    implicitHeight: 48

    readonly property real _s: width > 0 ? width / 48 : 1

    property real level: percent / 100
    Behavior on level { NumberAnimation { duration: SuperTheme.motionBase; easing.type: Easing.OutCubic } }

    readonly property color tint: low ? SuperTheme.danger : SuperTheme.activeFill
    readonly property real r: width / 2 - 6 * _s

    Shape {
        id: gauge
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        // track
        ShapePath {
            strokeWidth: 2.5 * pill._s
            strokeColor: SuperTheme.withAlpha(SuperTheme.ink, 0.14)
            fillColor: "transparent"
            PathAngleArc {
                centerX: pill.width / 2
                centerY: pill.height / 2
                radiusX: pill.r
                radiusY: pill.r
                startAngle: 0
                sweepAngle: 360
            }
        }

        // charge, clockwise from the top
        ShapePath {
            strokeWidth: 2.5 * pill._s
            strokeColor: pill.tint
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: pill.width / 2
                centerY: pill.height / 2
                radiusX: pill.r
                radiusY: pill.r
                startAngle: -90
                sweepAngle: 360 * Math.max(0, Math.min(1, pill.level))
            }
        }

        SequentialAnimation on opacity {
            running: pill.charging
            loops: Animation.Infinite
            onRunningChanged: if (!running) gauge.opacity = 1
            NumberAnimation { to: 0.5; duration: 1100; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1; duration: 1100; easing.type: Easing.InOutSine }
        }
    }

    // Vertical battery glyph: outline + nub. Inside: the charge fill, or a
    // bolt while plugged in.
    Icon {
        visible: pill.peripheral
        anchors.centerIn: parent
        name: pill.icon
        size: Math.round(18 * pill._s)
        color: pill.low ? SuperTheme.danger : SuperTheme.withAlpha(SuperTheme.ink, 0.9)
    }

    Item {
        id: glyph
        visible: !pill.peripheral
        anchors.centerIn: parent
        anchors.verticalCenterOffset: pill._s
        width: 12 * pill._s
        height: 18 * pill._s
        readonly property color ink: pill.low ? SuperTheme.danger : SuperTheme.withAlpha(SuperTheme.ink, 0.9)
        readonly property real _s: pill._s

        // nub
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: body.top
            width: 5 * glyph._s
            height: 2 * glyph._s
            radius: glyph._s
            color: glyph.ink
        }

        Rectangle {
            id: body
            anchors.fill: parent
            radius: 3.5 * glyph._s
            color: "transparent"
            border.width: 1.5 * glyph._s
            border.color: glyph.ink
            antialiasing: true

            Rectangle {
                visible: !pill.charging
                readonly property real inner: body.height - 6 * glyph._s
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 3 * glyph._s
                width: body.width - 6 * glyph._s
                height: Math.max(pill.level > 0 ? 1.5 * glyph._s : 0, inner * Math.max(0, Math.min(1, pill.level)))
                radius: glyph._s
                color: pill.low ? SuperTheme.danger : SuperTheme.activeFill
            }

            Shape {
                id: bolt
                visible: pill.charging
                anchors.centerIn: parent
                width: 7 * glyph._s
                height: 12 * glyph._s
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: -1
                    fillColor: SuperTheme.activeFill
                    startX: 4.6 * glyph._s; startY: 0
                    PathLine { x: 0; y: 7 * glyph._s }
                    PathLine { x: 3.1 * glyph._s; y: 7 * glyph._s }
                    PathLine { x: 2.4 * glyph._s; y: 12 * glyph._s }
                    PathLine { x: 7 * glyph._s; y: 4.8 * glyph._s }
                    PathLine { x: 3.9 * glyph._s; y: 4.8 * glyph._s }
                    PathLine { x: 4.6 * glyph._s; y: 0 }
                }
            }
        }
    }
}
