import QtQuick
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets.widgetCanvas
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.supershell

// Four quick toggles in a 2×2 glass tile (supershell's TogglesTile, MIT):
// Wi-Fi, Bluetooth, silence (Do not disturb) and caffeine (stay awake), on
// white when on and a faint fill when off. No labels, as there.
AbstractBackgroundWidget {
    id: root
    configEntryName: "toggles"
    hoverEnabled: true

    implicitWidth: 192
    implicitHeight: 192

    GlassTile {
        desktopWidget: root
        anchors.fill: parent

        Grid {
            anchors.centerIn: parent
            columns: 2
            spacing: 22
            // the fixed 2x2 of 64px toggles is 150px across; shrink it with
            // the tile when a smaller Single is picked
            readonly property real fill: Math.min(root.width, root.height)
            transformOrigin: Item.Center
            scale: fill > 0 ? Math.min(1, fill / 180) : 1

            IconToggle {
                on: Network.wifiEnabled
                icon: Network.wifiEnabled ? "wifi" : "wifi-off"
                onClicked: Network.toggleWifi()
            }
            IconToggle {
                on: BluetoothStatus.enabled
                icon: BluetoothStatus.enabled ? "bluetooth" : "bluetooth-off"
                opacity: BluetoothStatus.available ? 1 : 0.4
                onClicked: BluetoothStatus.togglePower()
            }
            IconToggle {
                on: Notifications.silent
                icon: Notifications.silent ? "bell-off" : "moon"
                onClicked: Notifications.silent = !Notifications.silent
            }
            IconToggle {
                on: Idle.inhibit
                icon: "coffee"
                onClicked: Idle.toggleInhibit()
            }
        }
    }
}
