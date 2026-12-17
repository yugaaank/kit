pragma Singleton

import QtQuick
import Quickshell

// Design tokens ported from supershell (github.com/d1rshan/supershell, MIT).
// One fixed dark, monochrome palette. Nothing here follows the wallpaper.
Singleton {
    id: root

    function withAlpha(baseColor, opacity) {
        return Qt.rgba(baseColor.r, baseColor.g, baseColor.b, opacity);
    }

    function mix(a, b, t) {
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t);
    }

    // ─── palette ─────────────────────────────────────────────────────

    readonly property color ground: "#0B0D10"
    readonly property color ink: "#F5F5F7"
    readonly property color inkMuted: Qt.rgba(245 / 255, 245 / 255, 247 / 255, 0.62)
    readonly property color inkFaint: Qt.rgba(245 / 255, 245 / 255, 247 / 255, 0.36)
    readonly property color glassRaised: Qt.rgba(1, 1, 1, 0.10)   // rows, chips, selected row
    readonly property color line: Qt.rgba(1, 1, 1, 0.10)          // 1px hairline
    readonly property color lineStrong: Qt.rgba(1, 1, 1, 0.18)
    readonly property color activeFill: "#F5F5F7"                     // active fill (white = on)
    readonly property color onActive: "#0B0D10"
    readonly property color danger: "#FF453A"
    readonly property color tile: Qt.rgba(22 / 255, 24 / 255, 29 / 255, 0.78)  // glass tile fill
    readonly property color toggleOff: Qt.rgba(1, 1, 1, 0.14)
    readonly property color highlight: Qt.rgba(1, 1, 1, 0.08)     // inner top highlight
    readonly property color dash: Qt.rgba(1, 1, 1, 0.22)          // dropzone outline
    readonly property color field: Qt.rgba(0, 0, 0, 0.28)         // input fill
    readonly property color shadow: Qt.rgba(0, 0, 0, 0.32)        // tiles: 0 18 48
    readonly property color shadowSmall: Qt.rgba(0, 0, 0, 0.30)   // circles/pills: 0 12 32

    // Opaque chips (toast icon, toast buttons).
    readonly property color raised: "#1F2227"
    readonly property color raisedHover: "#2A2D33"

    // ─── shape ───────────────────────────────────────────────────────

    readonly property int radiusSm: 10       // buttons
    readonly property int radiusPanel: 32    // launcher results, wifi / bt card
    readonly property int radiusWidget: 40   // every glass tile
    readonly property int radiusFull: 999

    // ─── type ────────────────────────────────────────────────────────

    readonly property string sans: "Inter"
    readonly property string mono: "Geist Mono"

    readonly property int textXs: 12
    readonly property int textSm: 13
    readonly property int textBase: 15
    readonly property int textLg: 18

    // ─── motion ──────────────────────────────────────────────────────

    readonly property int motionFast: 120    // content fades inside a morphing surface
    readonly property int motionBase: 220    // enter, morphs, color
    readonly property int motionSlow: 260    // large surfaces
    readonly property int motionExit: 160    // leave; ease-in
    readonly property int motionEnter: Easing.OutCubic
    readonly property int motionLeave: Easing.InCubic
    readonly property int motionMorph: Easing.OutExpo
    readonly property int motionSpring: Easing.OutBack
    readonly property real motionOvershoot: 1.2

    // ─── overlay geometry (1920×1080 design px) ──────────────────────

    readonly property int overlayWidth: 600
    readonly property real overlayTop: 249 / 1080   // fraction of screen height
    readonly property int col: 90
    readonly property int gap: 12

    // ─── popups ──────────────────────────────────────────────────────

    readonly property int edgeMargin: 10     // toasts off the screen edge

    readonly property int toastTimeout: 5000
    readonly property int toastWidth: 360
    readonly property int toastMaxVisible: 3
}
