import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets.widgetCanvas
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.supershell

// The squircle clock (supershell's ClockWidget, MIT): a 192 glass tile
// (radius 40) holding 60 second ticks spaced by equal arc length around a
// squircle (n=4), the lit ones filling as the minute passes, with the
// date over a bold 12-hour time and AM/PM under it. Scales with a picked
// size: the face stays square and centred in the widget's rect.
AbstractBackgroundWidget {
    id: root
    configEntryName: "squircleClock"
    hoverEnabled: true

    implicitWidth: 192
    implicitHeight: 192

    readonly property real faceSize: (root.explicitWidth > 0 || root.explicitHeight > 0)
        ? Math.min(root.explicitWidth > 0 ? root.explicitWidth : 9999,
                   root.explicitHeight > 0 ? root.explicitHeight : 9999, 360)
        : 192
    readonly property real k: root.faceSize / 192
    readonly property date now: clock.date
    readonly property int second: now.getSeconds()

    SystemClock {
        id: clock
        precision: SystemClock.Seconds
    }

    // Unit tick geometry (r=1), equal arc length along |x|^n + |y|^n = 1,
    // each tick along the curve's outward normal so corners don't bunch.
    readonly property var tickGeom: {
        const n = 4, steps = 2400, pts = [], len = [0];
        const at = t => {
            const s = Math.sin(t), c = Math.cos(t);
            return [Math.sign(s) * Math.pow(Math.abs(s), 2 / n), -Math.sign(c) * Math.pow(Math.abs(c), 2 / n)];
        };
        for (let i = 0; i <= steps; i++) {
            pts.push(at(i / steps * 2 * Math.PI));
            if (i > 0)
                len.push(len[i - 1] + Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]));
        }
        const total = len[steps], out = [];
        let j = 0;
        for (let i = 0; i < 60; i++) {
            const want = total * i / 60;
            while (j < steps && len[j + 1] < want)
                j++;
            const f = (want - len[j]) / Math.max(1e-9, len[j + 1] - len[j]);
            const x = pts[j][0] + (pts[j + 1][0] - pts[j][0]) * f;
            const y = pts[j][1] + (pts[j + 1][1] - pts[j][1]) * f;
            let nx = Math.sign(x) * Math.pow(Math.abs(x), n - 1), ny = Math.sign(y) * Math.pow(Math.abs(y), n - 1);
            const m = Math.hypot(nx, ny) || 1;
            out.push([x, y, nx / m, ny / m]);
        }
        return out;
    }

    GlassTile {
        desktopWidget: root
        anchors.fill: parent

        Item {
            id: face
            anchors.centerIn: parent
            width: root.faceSize
            height: root.faceSize

            Canvas {
                id: ticks
                anchors.fill: parent
                antialiasing: true
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    const k = root.k, c = 96 * k, R = 80 * k, L = 8 * k, lit = root.second;
                    ctx.lineWidth = 2.5 * k;
                    ctx.lineCap = "round";
                    for (const on of [false, true]) {
                        ctx.strokeStyle = SuperTheme.withAlpha(SuperTheme.ink, on ? 1 : 0.22);
                        ctx.beginPath();
                        for (let i = 0; i < 60; i++) {
                            if ((i <= lit) !== on)
                                continue;
                            const g = root.tickGeom[i], ox = c + g[0] * R, oy = c + g[1] * R;
                            ctx.moveTo(ox, oy);
                            ctx.lineTo(ox - g[2] * L, oy - g[3] * L);
                        }
                        ctx.stroke();
                    }
                }
                Connections {
                    target: root
                    function onSecondChanged() { ticks.requestPaint(); }
                    function onFaceSizeChanged() { ticks.requestPaint(); }
                }
            }

            Column {
                anchors.centerIn: parent
                spacing: 2 * root.k

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDateTime(root.now, "ddd d MMM").toUpperCase()
                    font.family: SuperTheme.sans
                    font.pixelSize: 11 * root.k
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1 * root.k
                    color: SuperTheme.inkMuted
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: (root.now.getHours() % 12 || 12) + ":" + String(root.now.getMinutes()).padStart(2, "0")
                    width: 128 * root.k
                    horizontalAlignment: Text.AlignHCenter
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 36 * root.k
                    font.pixelSize: 56 * root.k
                    font.weight: Font.Bold
                    font.letterSpacing: -2 * root.k
                    font.features: { "tnum": 1 }
                    lineHeight: 1
                    color: SuperTheme.ink
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.now.getHours() < 12 ? "AM" : "PM"
                    font.family: SuperTheme.sans
                    font.pixelSize: 12 * root.k
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1 * root.k
                    color: SuperTheme.inkMuted
                }
            }
        }
    }
}
