pragma Singleton

import QtQuick
import Quickshell
import qs.modules.common

// Design tokens ported from supershell (github.com/d1rshan/supershell, MIT):
// the widget shapes, type sizes and motion are supershell's, but every colour
// below is kit's palette (Appearance/Tacit roles), so the ported widgets and
// the launcher follow the wallpaper/theme colours and the see-through
// setting (Settings > Appearance) like every other panel here. Supershell's
// fixed dark monochrome (#0B0D10 ground, #F5F5F7 ink, white washes, 0.78
// tile) is gone; each token names the kit role with the same job.
Singleton {
    id: root

    function withAlpha(baseColor, opacity) {
        return Qt.rgba(baseColor.r, baseColor.g, baseColor.b, opacity);
    }

    function mix(a, b, t) {
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t);
    }

    // ─── palette ─────────────────────────────────────────────────────

    // The backdrop dim's base (SuperLauncher's scrim) and the darkest ground.
    readonly property color ground: Appearance.m3colors.m3background
    // Text inks, solved by kit for contrast on the panel ground (never
    // opacity): main, secondary facts, faint meta.
    readonly property color ink: Tacit.inkMain
    readonly property color inkMuted: Tacit.inkSec
    readonly property color inkFaint: Tacit.inkFaint
    // Washes over the tile fill: the main ink at supershell's amounts, so
    // they read as light washes in dark mode and dark washes in light mode.
    readonly property color glassRaised: root.withAlpha(Tacit.inkMain, 0.10)   // rows, chips, selected row
    readonly property color line: root.withAlpha(Tacit.inkMain, 0.10)          // 1px hairline
    readonly property color lineStrong: root.withAlpha(Tacit.inkMain, 0.18)
    // "On" — a toggle on, a level filled, the current workspace: kit's accent,
    // the colour of the current place, with its own ink on it.
    readonly property color activeFill: Tacit.accent                     // active fill (accent = on)
    readonly property color onActive: Tacit.inkOnAccent
    // A failure, solved for the ground (kit's risk ink; battery-low and kin).
    readonly property color danger: Tacit.kitRisk
    // Glass tile fill: kit's panel material itself — surfaceContainerHigh at
    // the see-through setting's amount (Solid opaque, Frosted ~0.24 through,
    // Clear the hand-set amount). Colour and transparency both follow
    // Settings > Appearance, as the bar and the panels do.
    readonly property color tile: Appearance.colors.colPanelFrost
    readonly property color toggleOff: root.withAlpha(Tacit.inkMain, 0.14)
    readonly property color highlight: root.withAlpha(Tacit.inkMain, 0.08)     // inner top highlight
    readonly property color dash: root.withAlpha(Tacit.inkMain, 0.22)          // dropzone outline
    // Input fill: a step down from the tile (surfaceContainerLowest) at the
    // tile's own alpha, so it recedes in every look.
    readonly property color field: root.withAlpha(Appearance.m3colors.m3surfaceContainerLowest, root.tile.a)
    readonly property color shadow: root.withAlpha(Appearance.m3colors.m3shadow, 0.32)       // tiles: 0 18 48
    readonly property color shadowSmall: root.withAlpha(Appearance.m3colors.m3shadow, 0.30)   // circles/pills: 0 12 32

    // Opaque chips (toast icon, toast buttons): kit's raised grounds.
    readonly property color raised: Tacit.raised
    readonly property color raisedHover: Tacit.raisedHot

    // ─── shape ───────────────────────────────────────────────────────

    readonly property int radiusSm: 10       // buttons
    readonly property int radiusPanel: 32    // launcher results, wifi / bt card
    readonly property int radiusWidget: 40   // every glass tile
    readonly property int radiusFull: 999

    // ─── type ────────────────────────────────────────────────────────

    readonly property string sans: Tacit.font.main
    readonly property string mono: "Geist Mono"

    readonly property int textXs: 12
    readonly property int textSm: 13
    readonly property int textBase: 15
    readonly property int textLg: 18

    // ─── motion ──────────────────────────────────────────────────────

    readonly property int motionFast: 170    // content fades inside a morphing surface
    readonly property int motionBase: 320    // enter, morphs, color
    readonly property int motionSlow: 380    // large surfaces
    readonly property int motionExit: 260    // leave; responsive ease-out
    readonly property int motionEnter: Easing.OutCubic
    readonly property int motionLeave: Easing.OutCubic
    readonly property int motionMorph: Easing.OutExpo
    readonly property int motionSpring: Easing.OutBack
    readonly property real motionOvershoot: 1.2

    // Latch morphs (supershell storyboard): 300ms on cubic-bezier(.2,.9,.25,1),
    // exit = reverse in 200ms ease-in.
    readonly property int latchIn: 420
    readonly property int latchOut: 280
    readonly property var latchCurve: [0.2, 0.9, 0.25, 1, 1, 1]   // Easing.BezierSpline

    // ─── overlay geometry (1920×1080 design px) ──────────────────────

    readonly property int overlayWidth: 1120
    readonly property real overlayTop: 249 / 1080   // fraction of screen height
    readonly property int col: 90
    readonly property int gap: 12

    // ─── popups ──────────────────────────────────────────────────────

    readonly property int edgeMargin: 10     // toasts off the screen edge

    readonly property int toastTimeout: 5000
    readonly property int toastWidth: 360
    readonly property int toastMaxVisible: 3
}
