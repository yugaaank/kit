import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts

// Widgets, beside the desktop menu: lock, then the widgets kept on the desktop (the same
// list as Settings > Desktop widgets).
Item {
    id: root
    implicitHeight: col.implicitHeight + 28

    // the picture widgets: the first by its switch, the rest as list entries
    // (customImages.items), added and removed below without limit
    readonly property var widgetList: {
        Config.options.background.widgets.customImages.revision
        const base = [
            { "key": "clock", "name": "Clock", "icon": "schedule" },
            { "key": "weather", "name": "Weather", "icon": "partly_cloudy_day" },
            { "key": "worldClock", "name": "World clock", "icon": "public" },
            { "key": "resources", "name": "System resources", "icon": "monitor_heart" },
            { "key": "timers", "name": "Timers", "icon": "timer" },
            { "key": "images", "name": "Image converter", "icon": "photo_library" },
            { "key": "battery", "name": "Battery", "icon": "battery_full" },
            { "key": "deviceBatteries", "name": "Device batteries", "icon": "devices" },
            { "key": "volume", "name": "Volume level", "icon": "volume_up" },
            { "key": "brightness", "name": "Brightness level", "icon": "brightness_6" },
            { "key": "toggles", "name": "Quick toggles", "icon": "tune" },
            { "key": "workspaces", "name": "Workspaces", "icon": "workspaces" },
            { "key": "notifications", "name": "Notifications", "icon": "notifications" },
            { "key": "squircleClock", "name": "Squircle clock", "icon": "schedule" },
            { "key": "taildrop", "name": "Send to a device", "icon": "send" },
            { "key": "launcher", "name": "Search and clipboard", "icon": "search" }
        ]
        const pics = [{ "key": "customImage", "name": "Picture", "icon": "image" }]
        const items = Config.options.background.widgets.customImages.items
        for (let i = 0; i < items.length; i++)
            pics.push({ "key": "customImage#" + i, "name": `Picture ${i + 2}`, "icon": "image" })
        return [...base, ...pics, { "key": "userCard", "name": "You card", "icon": "person" }]
    }

    function addPicture() {
        const list = Config.options.background.widgets.customImages
        const nextId = list.items.reduce((m, it) => Math.max(m, it.id ?? 0), 0) + 1
        list.items = [...list.items, { "id": nextId, "placementStrategy": "free", "x": 400, "y": 100, "cornerRadius": 24,
            "width": 160, "height": 160, "path": "", "paths": [], "shape": "Cookie4Sided", "size": 200 }]
        list.revision++
        Config.writeNow()
    }
    function removePictureInstance(i) {
        const list = Config.options.background.widgets.customImages
        const items = list.items.slice()
        items.splice(i, 1)
        list.items = items
        list.revision++
        Config.writeNow()
    }

    Rectangle {
        anchors.fill: parent
        radius: Appearance.rounding.verylarge
        color: ColorUtils.transparentize(Appearance.m3colors.m3surfaceContainer, 0.04)
    }

    ColumnLayout {
        id: col
        anchors { fill: parent; margins: 14 }
        spacing: 8

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            MenuSwitch {
                glyph: Config.options.background.widgetsLocked ? "lock" : "lock_open"
                label: Translation.tr("Lock positions")
                on: Config.options.background.widgetsLocked
                onFlipped: value => Config.options.background.widgetsLocked = value
            }
        }
        MenuHairline {}
        StyledText {
            text: Translation.tr("On the desktop")
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colSubtext
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Repeater {
                model: root.widgetList
                MenuSwitch {
                    required property var modelData
                    glyph: modelData.icon
                    label: Translation.tr(modelData.name)
                    on: modelData.key.startsWith("customImage#")
                        ? true
                        : Config.options.background.widgets[modelData.key].enable
                    onFlipped: value => {
                        if (modelData.key.startsWith("customImage#")) {
                            if (!value) root.removePictureInstance(parseInt(modelData.key.split("#")[1]))
                        } else {
                            Config.options.background.widgets[modelData.key].enable = value
                        }
                    }
                }
            }
            MenuRow {
                glyph: "add_photo_alternate"
                label: Translation.tr("Add picture")
                onClicked: root.addPicture()
            }
        }
    }
}

