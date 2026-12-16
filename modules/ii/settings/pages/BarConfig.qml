import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

/**
 * The bar and the notch. Show or hide the strip, dock it to the top or the bottom edge,
 * flat (one ground) or pilled (transparent strip, left/right groups as pills).
 * At the top the notch sits in the strip (single with it) and the taskbar keeps the
 * bottom edge; at the bottom the taskbar stays in the strip and the notch stands
 * alone at the top. When the strip is off the shell returns to the pre-bar layout
 * (control panel bottom-right, notifications at the top corner, notch standalone).
 * Height and indicators apply only while the bar is shown.
 */
ContentPage {
    id: page
    forceWidth: true

    function goTo(term) {
        const t = term.toLowerCase().trim()

        function findTarget(rootItem) {
            for (let i = 0; i < rootItem.children.length; i++) {
                const child = rootItem.children[i];
                if (child.title && child.title.toLowerCase().includes(t))
                    return child;
            }
            for (let i = 0; i < rootItem.children.length; i++) {
                const found = findTarget(rootItem.children[i]);
                if (found) return found;
            }
            return null;
        }

        const target = findTarget(page.contentItem);
        if (target) {
            const pos = target.mapToItem(page.contentItem, 0, 0);
            page.contentY = Math.max(0, pos.y);
        }
    }

    readonly property bool barShown: Config.options.bar.show

    ContentSection {
        icon: "bottom_app_bar"
        title: Translation.tr("Bar")
        shape: MaterialShape.Shape.ClamShell
        Layout.fillWidth: true

        GroupedList {
            ConfigSwitch {
                buttonIcon: "bottom_app_bar"
                text: Translation.tr("Show bar")
                checked: Config.options.bar.show
                onSwitched: value => { Config.options.bar.show = value }
            }
            ConfigSelectionArray {
                Layout.fillWidth: true
                icon: "dock_to_bottom"
                text: Translation.tr("Bar position")
                currentValue: Config.options.bar.bottom ? "bottom" : "top"
                onSelected: newValue => { Config.options.bar.bottom = newValue === "bottom"; }
                options: [
                    { displayName: Translation.tr("Top"), icon: "dock_to_top", value: "top" },
                    { displayName: Translation.tr("Bottom"), icon: "dock_to_bottom", value: "bottom" }
                ]
            }
            ConfigSelectionArray {
                Layout.fillWidth: true
                icon: "pill"
                text: Translation.tr("Bar style")
                currentValue: Config.options.bar.style
                onSelected: newValue => {
                    Config.options.bar.style = newValue;
                    if (newValue === "pilled" && Config.options.bar.drawerStyle === "attached")
                        Config.options.bar.drawerStyle = "floating";
                }
                options: [
                    { displayName: Translation.tr("Flat"), icon: "rectangle", value: "flat" },
                    { displayName: Translation.tr("Pilled"), icon: "pill", value: "pilled" }
                ]
            }
            ConfigSlider {
                visible: page.barShown
                text: Translation.tr("Pill corner rounding")
                value: Config.options.bar.pillRadius
                usePercentTooltip: false
                buttonIcon: "rounded_corner"
                from: 0
                to: 24
                stopIndicatorValues: [12]
                // Commit on release (moved), not every drag tick: a write +
                // config reload per tick raced the adapter back to defaults
                // mid-drag, flipping the bar flat. Keyboard steps still commit.
                onMoved: {
                    Config.options.bar.pillRadius = Math.round(value);
                }
                onValueChanged: {
                    if (!pressed)
                        Config.options.bar.pillRadius = Math.round(value);
                }
            }
            ConfigSelectionArray {
                visible: page.barShown && !Config.options.bar.bottom
                Layout.fillWidth: true
                icon: "visibility"
                text: Translation.tr("Taskbar hide")
                currentValue: Config.options.bar.taskbarHideMode
                onSelected: newValue => { Config.options.bar.taskbarHideMode = newValue; }
                options: [
                    { displayName: Translation.tr("Never hide"), icon: "visibility", value: "never" },
                    { displayName: Translation.tr("Always hide"), icon: "visibility_off", value: "always" },
                    { displayName: Translation.tr("Smart hide"), icon: "fullscreen", value: "smart" }
                ]
            }
            ConfigSwitch {
                buttonIcon: "wallpaper"
                text: Translation.tr("Show bar background")
                checked: Config.options.bar.showBackground
                onSwitched: value => {
                    Config.options.bar.showBackground = value
                    Config.options.island.bodyStyle = value ? "bar" : "solid"
                    if (!value) Config.options.bar.drawerStyle = "floating"
                }
            }
            ConfigSelectionArray {
                Layout.fillWidth: true
                icon: "visibility"
                text: Translation.tr("Show bar when")
                currentValue: Config.options.bar.hideMode
                onSelected: newValue => { Config.options.bar.hideMode = newValue; }
                options: [
                    { displayName: Translation.tr("Always"), icon: "visibility", value: "always" },
                    { displayName: Translation.tr("On hover"), icon: "mouse", value: "hover" },
                    { displayName: Translation.tr("Smart"), icon: "fullscreen", value: "smart" }
                ]
            }
            ConfigSelectionArray {
                Layout.fillWidth: true
                icon: "dock_to_bottom"
                text: Translation.tr("Drawer style")
                currentValue: Config.options.bar.drawerStyle
                onSelected: newValue => { Config.options.bar.drawerStyle = newValue; }
                options: (Config.options.bar.showBackground && Config.options.bar.style !== "pilled") ? [
                    { displayName: Translation.tr("Floating"), icon: "open_in_new", value: "floating" },
                    { displayName: Translation.tr("Attached"), icon: "dock_to_bottom", value: "attached" }
                ] : [
                    { displayName: Translation.tr("Floating"), icon: "open_in_new", value: "floating" }
                ]
            }
        }
    }

    ContentSection {
        visible: page.barShown
        icon: "height"
        title: Translation.tr("Height")
        shape: MaterialShape.Shape.ClamShell
        Layout.fillWidth: true

        GroupedList {
            ConfigSpinBox {
                icon: "height"
                text: Translation.tr("Bar height")
                value: Config.options.bar.height
                from: 28
                to: 56
                stepSize: 2
                onValueChanged: { Config.options.bar.height = value }
            }
        }
    }

    ContentSection {
        visible: page.barShown
        icon: "bottom_app_bar"
        title: Translation.tr("Indicators")
        shape: MaterialShape.Shape.ClamShell
        Layout.fillWidth: true

        GroupedList {
            ConfigSwitch {
                buttonIcon: "apps"
                text: Translation.tr("Taskbar app names in bar centre")
                checked: Config.options.bar.showTaskbarIcons
                onSwitched: value => { Config.options.bar.showTaskbarIcons = value }
            }
            ConfigSwitch {
                buttonIcon: "expand_more"
                text: Translation.tr("System tray button")
                checked: Config.options.bar.showTrayButton
                onSwitched: value => { Config.options.bar.showTrayButton = value }
            }
            ConfigSwitch {
                buttonIcon: "battery"
                text: Translation.tr("Battery button and drawer")
                checked: Config.options.bar.showBatteryButton
                onSwitched: value => { Config.options.bar.showBatteryButton = value }
            }
            ConfigSwitch {
                buttonIcon: "percent"
                text: Translation.tr("Show battery percentage in bar")
                checked: Config.options.bar.showBatteryPercentage
                onSwitched: value => { Config.options.bar.showBatteryPercentage = value }
            }
            ConfigSwitch {
                buttonIcon: "wifi"
                text: Translation.tr("Network button and drawer")
                checked: Config.options.bar.showNetworkButton
                onSwitched: value => { Config.options.bar.showNetworkButton = value }
            }
            ConfigSwitch {
                buttonIcon: "volume"
                text: Translation.tr("Volume button and drawer")
                checked: Config.options.bar.showVolumeButton
                onSwitched: value => { Config.options.bar.showVolumeButton = value }
            }
            ConfigSwitch {
                buttonIcon: "brightness"
                text: Translation.tr("Brightness button and drawer")
                checked: Config.options.bar.showBrightnessButton
                onSwitched: value => { Config.options.bar.showBrightnessButton = value }
            }
            ConfigSwitch {
                buttonIcon: "tune"
                text: Translation.tr("Control panel button")
                checked: Config.options.bar.showControlButton
                onSwitched: value => { Config.options.bar.showControlButton = value }
            }
            ConfigSwitch {
                buttonIcon: "bell"
                text: Translation.tr("Notifications button")
                checked: Config.options.bar.showNotificationsButton
                onSwitched: value => { Config.options.bar.showNotificationsButton = value }
            }
        }
    }
}
