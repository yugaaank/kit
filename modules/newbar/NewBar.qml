pragma ComponentBehavior: Bound
import QtQuick.Controls
import QtQuick.Effects

// The top bar: a full-width strip docked to the top edge, standing in for the notch.
// It follows Tacit Design (design.tacitos.co):
//   Materials - frost (colPanelFrost) lifted by a 6 % wash of the main ink, never a solid grey patch.
//               The frost's amount is Settings > Appearance's see-through (Solid, Frosted, Clear), so
//               the bar, the notch and the panels change look together.
//   Shape     - the panel's corner is Tacit.radius.panel (14); a strip flush to both edges has no free corner
//   Colour    - text is ranked by ink (inkMain, inkSec, inkMeta, inkFaint), never text with opacity
//   Actions   - the right-hand buttons are IconButton from the kit (36 square, a wash on hover)
//
// Zones: left (workspaces, active window), centre (clock), right (notifications, control centre).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import Tacit.Kit as K

Scope {
    id: newBar

    Variants {
        model: Quickshell.screens

        LazyLoader {
            id: barLoader
            active: true
            required property ShellScreen modelData

            component: PanelWindow {
                id: root
                screen: barLoader.modelData

                WlrLayershell.namespace: "quickshell:newbar"
                WlrLayershell.layer: WlrLayer.Top
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                // Reserve the strip's height so windows start below it and never cover it.
                // The zone is fixed, so windows never reflow while the bar is up.
                // On eswm the reserve is 3px taller than the strip: maximized
                // windows sit 3px clear below the bar (and the notch in it).
                // Hide modes reserve nothing (the strip overlays on reveal,
                // as the dock does). Ignore: at the bottom edge the dock's
                // own reserve must not push the strip up off the edge.
                exclusionMode: ExclusionMode.Ignore
                exclusiveZone: Config.options.bar.hideMode === "always"
                    ? Appearance.sizes.baseBarHeight + (WM.compositor === "eswm" ? 3 : 0) : 0
                color: "transparent"

                anchors {
                    bottom: Config.options.bar.bottom
                    top: !Config.options.bar.bottom
                    left: true
                    right: true
                }
                implicitHeight: barStrip.implicitHeight
                mask: Region { item: barStrip.maskItem }

                BarStrip {
                    id: barStrip
                    anchors.fill: parent
                    screen: root.screen
                }
            }
        }
    }
}
