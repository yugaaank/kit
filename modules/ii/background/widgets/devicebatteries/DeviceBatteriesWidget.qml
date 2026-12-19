import QtQuick
import Quickshell.Services.UPower
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets.widgetCanvas
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.supershell

// Peripheral batteries (supershell's DeviceBatteries, MIT): one 48 glass
// circle per UPower device that is not the laptop pack or a charger —
// ring gauge and the device's Lucide glyph. Bluetooth devices arrive
// through BlueZ's Battery1 (needs bluetooth Experimental = true).
// AirPods still need librepods, which this shell does not run, so no
// AirPodsPill. With nothing connected the row would vanish; the widget
// keeps one faint bluetooth circle so it stays findable and removable.
AbstractBackgroundWidget {
    id: root
    configEntryName: "deviceBatteries"
    hoverEnabled: true

    implicitWidth: devices.length > 0 ? row.implicitWidth : 48
    implicitHeight: 48

    function iconFor(t) {
        switch (t) {
        case UPowerDeviceType.Headset:
        case UPowerDeviceType.Headphones:
        case UPowerDeviceType.OtherAudio:
            return "headphones";
        case UPowerDeviceType.Speakers:
            return "speaker";
        case UPowerDeviceType.Mouse:
        case UPowerDeviceType.Touchpad:
            return "mouse";
        case UPowerDeviceType.Keyboard:
            return "keyboard";
        case UPowerDeviceType.GamingInput:
            return "gamepad-2";
        case UPowerDeviceType.Phone:
            return "smartphone";
        case UPowerDeviceType.Tablet:
            return "tablet";
        case UPowerDeviceType.Wearable:
            return "watch";
        case UPowerDeviceType.Pen:
            return "pen-tool";
        default:
            return "bluetooth";
        }
    }

    readonly property var devices: UPower.devices.values.filter(d => d && !d.isLaptopBattery
        && d.type !== UPowerDeviceType.LinePower && d.percentage > 0)

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 12

        Repeater {
            model: root.devices

            BatteryPill {
                desktopWidget: root
                required property var modelData
                device: modelData
                icon: root.iconFor(modelData.type)
                width: 48
                height: 48
            }
        }
    }

    GlassTile {
        desktopWidget: root
        visible: root.devices.length === 0
        anchors.centerIn: parent
        width: 48
        height: 48
        radius: height / 2
        small: true

        Icon {
            anchors.centerIn: parent
            name: "bluetooth"
            size: 18
            color: SuperTheme.withAlpha(SuperTheme.ink, 0.36)
        }
    }
}
