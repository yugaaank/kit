import QtQuick
import qs.modules.ii.background.widgets.supershell

// Workspace dot (supershell, MIT): active = 24×8 white, occupied .45,
// empty .14.
Rectangle {
    id: root

    property string dotState: "empty"   // active | occupied | empty

    width: dotState === "active" ? 24 : 8
    height: 8
    radius: 4
    color: dotState === "active" ? SuperTheme.activeFill : dotState === "occupied" ? SuperTheme.withAlpha(SuperTheme.ink, 0.45) : SuperTheme.withAlpha(SuperTheme.ink, 0.14)

    Behavior on width { NumberAnimation { duration: SuperTheme.motionBase; easing.type: Easing.OutCubic } }
    Behavior on color { ColorAnimation { duration: SuperTheme.motionBase; easing.type: Easing.OutCubic } }
}
