import QtQuick
import qs.modules.common

// The first part of the drawer's reveal is a bead falling away from its button.
// Match the growing panel's bounds before handing over to its glass and controls.
Rectangle {
    id: drop
    required property Item panel
    required property bool opened
    required property real buttonX
    required property bool fromBottom
    property real gap: 0
    property real cove: 0
    property bool useDrop: true

    // Run the same clock backwards on dismissal, including mid-flight reversals.
    property real elapsed: 0
    readonly property real duration: useDrop ? 750 : 700
    readonly property real progress: useDrop ? smooth((elapsed - 280) / 470) : smooth(elapsed / duration)
    function play() {
        clock.stop()
        clock.to = opened ? duration : 0
        clock.duration = Math.round(Math.abs(clock.to - elapsed))
        clock.start()
    }
    onOpenedChanged: if (clock) play()
    Component.onCompleted: play()
    NumberAnimation {
        id: clock
        target: drop
        property: "elapsed"
        easing.type: Easing.Linear
    }

    function smooth(t: real): real {
        const p = Math.max(0, Math.min(1, t))
        return p * p * (3 - 2 * p)
    }

    readonly property real diameter: Appearance.sizes.baseBarHeight
    readonly property real fall: smooth(elapsed / 200)
    readonly property real spread: smooth((elapsed - 280) / 205)
    readonly property real panelOpacity: useDrop ? smooth((elapsed - 440) / 100) : 1
    readonly property real zoom: 0.9 + 0.1 * progress
    readonly property real startX: Math.max(diameter / 2, Math.min(panel.width - diameter / 2, buttonX))
    readonly property real inset: ((gap + diameter * 1.8) * fall - diameter) * (1 - spread) + gap * zoom * spread

    visible: elapsed > 0 && panelOpacity < 1
    opacity: 1 - panelOpacity
    width: diameter + ((panel.width - cove) * zoom - diameter) * spread
    height: diameter + (Math.max(0, panel.height - gap - cove) * zoom - diameter) * spread
    x: panel.x + (startX - diameter / 2) * (1 - spread)
        + (buttonX * (1 - zoom) + cove * zoom) * spread
    y: fromBottom ? panel.y + panel.height - inset - height : panel.y + inset
    radius: Math.min(width / 2, height / 2, diameter / 2 + (Appearance.rounding.verylarge - diameter / 2) * spread)
    color: Appearance.colors.colLayer0Base
    border.color: Appearance.colors.colLayer0Border
    border.width: 1
}
