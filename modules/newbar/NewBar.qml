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
                exclusionMode: ExclusionMode.Normal
                exclusiveZone: Appearance.sizes.baseBarHeight
                color: "transparent"

                anchors {
                    top: true
                    left: true
                    right: true
                }
                implicitHeight: Appearance.sizes.baseBarHeight
                mask: Region { item: strip }
                Component.onCompleted: K.Kit.tokens = Tacit.kit

                readonly property color leftInkMain: BarContrast.inkMain("left")
                readonly property color leftInkSec: BarContrast.inkSec("left")
                readonly property color rightInkMain: BarContrast.inkMain("right")
                readonly property color rightInkSec: BarContrast.inkSec("right")
                readonly property color rightInkMeta: BarContrast.inkMeta("right")

                // The ground: the frost wearing the colour scheme (colBarFrost), then the main ink
                // at the wash's 6 % over it. The wash is drawn rather than mixed so the picture's
                // hue still comes through.
                Rectangle {
                    id: strip
                    anchors.fill: parent
                    color: Config.options.bar.showBackground ? Appearance.colors.colBarFrost : "transparent"
                }
                Rectangle {
                    anchors.fill: parent
                    visible: Config.options.bar.showBackground
                    color: ColorUtils.applyAlpha(Tacit.inkMain, Tacit.wash.action)
                }
                // Clear's blur arrives at full strength and so do the picture's colours. The veil
                // takes the colour out of them and leaves the picture in place (Clear only).
                Rectangle {
                    anchors.fill: parent
                    visible: Config.options.bar.showBackground && Appearance.colors.colBarVeil.a > 0
                    color: Appearance.colors.colBarVeil
                }

                // No-background readability: a soft gradient behind each zone, dark where
                // the wallpaper there is dark (light ink), light where it is light (dark
                // ink) — enough edge for glyphs without bringing the surface back.
                Repeater {
                    model: ["left", "center", "right"]

                    delegate: Rectangle {
                        id: zoneScrim
                        required property string modelData
                        required property int index
                        visible: !Config.options.bar.showBackground && Config.options.bar.showShadow
                        x: parent.width * index / 3
                        width: parent.width / 3
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom

                        readonly property color scrim: BarContrast.isLight(modelData) ? Qt.rgba(1, 1, 1, 0.45) : Qt.rgba(0, 0, 0, 0.5)

                        gradient: Gradient {
                            GradientStop { position: 0.0; color: zoneScrim.scrim }
                            GradientStop { position: 0.6; color: Qt.rgba(zoneScrim.scrim.r, zoneScrim.scrim.g, zoneScrim.scrim.b, zoneScrim.scrim.a * 0.55) }
                            GradientStop { position: 1.0; color: "transparent" }
                        }
                    }
                }

                // Three equal zones. Each takes a third of the width, so the centre stays the
                // centre of the screen whatever the outer zones carry.
                RowLayout {
                    anchors {
                        fill: parent
                        leftMargin: Tacit.space.m
                        rightMargin: Tacit.space.s
                    }
                    spacing: 0

                    // --- Left: workspaces, then the active window ---
                    Item {
                        id: leftZone
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        RowLayout {
                            anchors {
                                left: parent.left
                                verticalCenter: parent.verticalCenter
                            }
                            spacing: Tacit.space.m

                            // Placeholder: a circle mark that opens the app launcher.
                            // The overview's Connections treat a direct overviewOpen (as the
                            // corner's launcher button does) as the launcher's search.
                            BarActionButton {
                                id: circlePlaceholderButton
                                ink: root.leftInkMain
                                barBottom: Config.options.bar.bottom
                                symbol: "ring"
                                label: Translation.tr("App launcher")
                                onActivated: GlobalStates.overviewOpen = true
                            }

                            Row {
                                id: workspaceRow
                                spacing: Tacit.space.xs

                                // Only the workspaces that hold a window; the one in use is always
                                // listed too, so the bar still says where you are after switching to
                                // an empty workspace.
                                readonly property var shownWorkspaces: {
                                    const activeId = WM.activeWorkspaceForMonitor(root.screen?.name)?.id ?? -1;
                                    return WM.workspaces
                                        .filter(ws => ws.id === activeId || WM.windowList.some(w => w.workspaceId === ws.id))
                                        .sort((a, b) => a.id - b.id);
                                }

                                Repeater {
                                    model: workspaceRow.shownWorkspaces

                                    Item {
                                        id: chip
                                        required property var modelData
                                        readonly property bool active: modelData.id === (WM.activeWorkspaceForMonitor(root.screen?.name)?.id ?? -1)

                                        width: Math.max(20, number.implicitWidth + 10)
                                        height: 20

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: height / 2
                                            color: chip.active ? root.leftInkMain
                                                : hover.hovered ? ColorUtils.applyAlpha(root.leftInkMain, Tacit.wash.hoverSmall)
                                                : "transparent"
                                        }

                                        BarText {
                                            id: number
                                            anchors.centerIn: parent
                                            text: String(chip.modelData.id)
                                            color: chip.active ? BarContrast.onInkMain("left") : root.leftInkSec
                                            font.family: Tacit.font.main
                                            font.pixelSize: 12
                                            font.weight: chip.active ? Tacit.weight.medium : Tacit.weight.regular
                                        }

                                        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                                        TapHandler { onTapped: WM.switchWorkspace(chip.modelData.id) }
                                    }
                                }
                            }

                            // The focused window's menus when it exports any (global menu,
                            // services/GlobalMenu.qml): the bar shows them in place of the
                            // title, macOS-fashion. No menus (the common case until apps
                            // register), the title stands as before: one line, elided,
                            // capped so a long title never crowds the clock. Back to the
                            // app or Desktop when nothing is focused.
                            Item {
                                id: activeWindowItem
                                readonly property var toplevel: ToplevelManager.activeToplevel
                                readonly property string name: toplevel?.title || toplevel?.appId || Translation.tr("Desktop")
                                readonly property bool hasMenus: GlobalMenu.menus.length > 0
                                implicitWidth: hasMenus ? menusRow.implicitWidth : Math.min(title.implicitWidth, 240)
                                implicitHeight: hasMenus ? menusRow.implicitHeight : title.implicitHeight

                                Row {
                                    id: menusRow
                                    visible: activeWindowItem.hasMenus
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: Tacit.space.xs

                                    Repeater {
                                        model: GlobalMenu.menus

                                        Item {
                                            id: gmLabel
                                            required property var modelData
                                            required property int index
                                            readonly property bool active: root.gmOpen && root.gmTopIndex === index

                                            implicitWidth: gmWords.implicitWidth + Tacit.space.m * 2
                                            implicitHeight: 24

                                            Rectangle {
                                                anchors.fill: parent
                                                radius: 6
                                                color: gmLabel.active
                                                    ? ColorUtils.applyAlpha(root.leftInkMain, Tacit.wash.action)
                                                    : gmHover.hovered ? ColorUtils.applyAlpha(root.leftInkMain, Tacit.wash.hoverSmall)
                                                    : "transparent"
                                            }
                                            BarText {
                                                id: gmWords
                                                anchors.centerIn: parent
                                                text: gmLabel.modelData.label
                                                color: root.leftInkMain
                                                font.family: Tacit.font.main
                                                font.pixelSize: Tacit.size.meta
                                                font.weight: gmLabel.active ? Tacit.weight.medium : Tacit.weight.regular
                                            }

                                            HoverHandler {
                                                id: gmHover
                                                cursorShape: Qt.PointingHandCursor
                                                // while a menu is open, moving onto another label
                                                // switches to it, the way menu bars behave
                                                onHoveredChanged: {
                                                    if (gmHover.hovered && root.gmOpen && root.gmTopIndex !== gmLabel.index)
                                                        root.gmOpenTop(gmLabel, gmLabel.index);
                                                }
                                            }
                                            TapHandler {
                                                onTapped: root.gmOpen && root.gmTopIndex === gmLabel.index
                                                    ? root.gmClose() : root.gmOpenTop(gmLabel, gmLabel.index)
                                            }
                                            Accessible.role: Accessible.Button
                                            Accessible.name: gmLabel.modelData.label
                                            Accessible.onPressAction: root.gmOpenTop(gmLabel, gmLabel.index)
                                        }
                                    }
                                }

                                BarText {
                                    id: title
                                    visible: !activeWindowItem.hasMenus
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.min(implicitWidth, 240)
                                    text: activeWindowItem.name
                                    elide: Text.ElideRight
                                    color: root.leftInkMain
                                    font.family: Tacit.font.main
                                    font.pixelSize: Tacit.size.meta
                                    font.weight: Tacit.weight.regular
                                }
                            }
                        }
                    }

                    // --- Right: indicators, actions, then the clock at the end ---
                    Item {
                        id: rightZone
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        RowLayout {
                            anchors {
                                right: parent.right
                                verticalCenter: parent.verticalCenter
                            }
                            spacing: Tacit.space.xs

                            // --- Indicators ---
                            BarActionButton {
                                id: trayButton
                                show: Config.options.bar.showTrayButton
                                ink: root.rightInkMain
                                barBottom: Config.options.bar.bottom
                                symbol: "expand_more"
                                label: Translation.tr("System tray")
                                active: GlobalStates.trayOpen
                                onActivated: GlobalStates.trayOpen = !GlobalStates.trayOpen
                            }
                            Item {
                                id: batteryButton
                                visible: Config.options.bar.showBatteryButton && Battery.available
                                Layout.alignment: Qt.AlignVCenter
                                implicitWidth: Math.max(36, batteryRow.implicitWidth + Tacit.space.m)
                                implicitHeight: 36
                                readonly property bool showBatteryPercent: Config.options.bar.showBatteryPercentage && Battery.available
                                activeFocusOnTab: true
                                Accessible.role: Accessible.Button
                                Accessible.name: Battery.available ? Translation.tr("Battery %1%").arg(Math.round(Battery.percentage * 100)) : Translation.tr("Battery")
                                Keys.onReturnPressed: GlobalStates.batteryOpen = !GlobalStates.batteryOpen
                                Keys.onSpacePressed: GlobalStates.batteryOpen = !GlobalStates.batteryOpen

                                HoverHandler { id: batteryHover }

                                Rectangle {
                                    anchors.fill: parent
                                    radius: height / 2
                                    color: GlobalStates.batteryOpen
                                        ? ColorUtils.applyAlpha(root.rightInkMain, Tacit.wash.action)
                                        : (batteryHover.hovered || batteryButton.activeFocus) ? ColorUtils.applyAlpha(root.rightInkMain, Tacit.wash.hoverSmall)
                                        : "transparent"
                                }

                                Row {
                                    id: batteryRow
                                    spacing: 4
                                    anchors.centerIn: parent

                                    K.Symbol {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: Battery.iconName()
                                        size: 18
                                        color: root.rightInkMain
                                        filled: !Config.options.bar.showBackground
                                        layer.enabled: !Config.options.bar.showBackground && Config.options.bar.showShadow
                                        layer.effect: MultiEffect {
                                            shadowEnabled: true
                                            shadowColor: root.rightInkMain.hslLightness > 0.5 ? Qt.rgba(0, 0, 0, 0.85) : Qt.rgba(1, 1, 1, 0.85)
                                            shadowBlur: 0.75
                                            shadowHorizontalOffset: 0
                                            shadowVerticalOffset: 2
                                        }
                                    }

                                    BarText {
                                        visible: batteryButton.showBatteryPercent
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: `${Math.round(Battery.percentage * 100)}%`
                                        color: root.rightInkSec
                                        font.family: Tacit.font.main
                                        font.pixelSize: Tacit.size.meta
                                        font.weight: Tacit.weight.regular
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: GlobalStates.batteryOpen = !GlobalStates.batteryOpen
                                }
                                PopupToolTip {
                                    anchorEdges: root.bottom ? Edges.Top : Edges.Bottom
                                    extraVisibleCondition: batteryHover.hovered || batteryButton.activeFocus
                                    text: Battery.available ? Translation.tr("Battery %1%").arg(Math.round(Battery.percentage * 100)) : Translation.tr("Battery")
                                }
                            }
                            BarActionButton {
                                id: networkButton
                                show: Config.options.bar.showNetworkButton
                                ink: root.rightInkMain
                                barBottom: Config.options.bar.bottom
                                symbol: "wifi"
                                label: Translation.tr("Network")
                                active: GlobalStates.networkOpen
                                onActivated: GlobalStates.networkOpen = !GlobalStates.networkOpen
                            }
                            BarActionButton {
                                id: volumeButton
                                show: Config.options.bar.showVolumeButton
                                ink: root.rightInkMain
                                barBottom: Config.options.bar.bottom
                                symbol: "volume"
                                label: Translation.tr("Volume")
                                active: GlobalStates.volumeOpen
                                onActivated: GlobalStates.volumeOpen = true
                            }
                            BarActionButton {
                                id: brightnessButton
                                show: Config.options.bar.showBrightnessButton
                                ink: root.rightInkMain
                                barBottom: Config.options.bar.bottom
                                symbol: "brightness"
                                label: Translation.tr("Brightness")
                                active: GlobalStates.brightnessOpen
                                onActivated: GlobalStates.brightnessOpen = !GlobalStates.brightnessOpen
                            }

                            // The Control panel: the same surface SUPER + N reaches
                            // (quickshell:sidebarRightToggle -> GlobalStates.sidebarRightOpen).
                            BarActionButton {
                                id: controlButton
                                show: Config.options.bar.showControlButton
                                ink: root.rightInkMain
                                barBottom: Config.options.bar.bottom
                                symbol: "tune"
                                label: Translation.tr("Control panel")
                                active: GlobalStates.sidebarRightOpen
                                onActivated: GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen
                            }


                        }
                    }
                }

                // The control panel hangs off the button: publish where the button is, on the
                // screen the panel will open on. SidebarRight centres its window on this, so the
                // button is the panel's centre wherever the bar lays out its right-hand zone.
                function publishAnchor(key, button) {
                    if (root.screen?.name !== WM.focusedMonitor?.name)
                        return;
                    // Before the first layout a button has no size, and mapToGlobal returns a
                    // corner that left the notification popup under the bar's left group.
                    if (button.width <= 0 || button.height <= 0)
                        return;
                    const c = button.mapToGlobal(button.width / 2, button.height / 2);
                    GlobalStates[key] = { x: c.x, screen: root.screen.name };
                }

                Connections {
                    target: GlobalStates
                    function onSidebarRightOpenChanged() {
                        if (GlobalStates.sidebarRightOpen)
                            root.publishAnchor("controlPanelAnchor", controlButton);
                    }
                    function onVolumeOpenChanged() {
                        if (GlobalStates.volumeOpen)
                            root.publishAnchor("volumeAnchor", volumeButton);
                    }
                    function onNetworkOpenChanged() {
                        if (GlobalStates.networkOpen)
                            root.publishAnchor("networkAnchor", networkButton);
                    }
                    function onBatteryOpenChanged() {
                        if (GlobalStates.batteryOpen)
                            root.publishAnchor("batteryAnchor", batteryButton);
                    }
                    function onBrightnessOpenChanged() {
                        if (GlobalStates.brightnessOpen)
                            root.publishAnchor("brightnessAnchor", brightnessButton);
                    }
                    function onTrayOpenChanged() {
                        if (GlobalStates.trayOpen)
                            root.publishAnchor("trayAnchor", trayButton);
                    }
                }
                Connections {
                    target: controlButton
                    function onXChanged() { root.publishAnchor("controlPanelAnchor", controlButton) }
                    function onWidthChanged() { root.publishAnchor("controlPanelAnchor", controlButton) }
                }
                Connections {
                    target: volumeButton
                    function onXChanged() { root.publishAnchor("volumeAnchor", volumeButton) }
                    function onWidthChanged() { root.publishAnchor("volumeAnchor", volumeButton) }
                }
                Connections {
                    target: networkButton
                    function onXChanged() { root.publishAnchor("networkAnchor", networkButton) }
                    function onWidthChanged() { root.publishAnchor("networkAnchor", networkButton) }
                }
                Connections {
                    target: batteryButton
                    function onXChanged() { root.publishAnchor("batteryAnchor", batteryButton) }
                    function onWidthChanged() { root.publishAnchor("batteryAnchor", batteryButton) }
                }
                Connections {
                    target: brightnessButton
                    function onXChanged() { root.publishAnchor("brightnessAnchor", brightnessButton) }
                    function onWidthChanged() { root.publishAnchor("brightnessAnchor", brightnessButton) }
                }
                Connections {
                    target: trayButton
                    function onXChanged() { root.publishAnchor("trayAnchor", trayButton) }
                    function onWidthChanged() { root.publishAnchor("trayAnchor", trayButton) }
                }

                // ---- the global menu's popups. A K.Menu is a Popup in its window, and
                // the bar's window is only the strip's height, so a popup opened from it
                // would be clipped at the strip's edge. The menus therefore live in their
                // own full-screen transparent window (one fixed size, reserved space
                // nowhere): while a menu is open it takes the pointer below the strip
                // (the catcher closes on a press there) and the keyboard (Esc, arrows),
                // and gives both back the moment it closes. The strip itself stays with
                // the bar, so hovering between labels still switches menus.
                property bool gmOpen: false
                property bool gmRequesting: false
                property int gmTopIndex: -1
                property var gmTopRaw: []
                property var gmSubRaw: []
                property string gmService: ""
                property string gmPath: ""
                property var gmPendAnchor: null
                property real gmPendX: 0
                property real gmPendY: 0

                function gmClose() {
                    gmOpen = false;
                    gmRequesting = false;
                    gmTopIndex = -1;
                    gmTopRaw = [];
                    gmSubRaw = [];
                    topGmMenu.close();
                    subGmMenu.close();
                }

                // the helper's items -> the kit menu's: a separator is a rule, a
                // submenu parent keeps the menu open and carries the ›, a disabled
                // line stays open too (picking it does nothing, below)
                function gmDisplayItems(raw) {
                    return raw.map(it => {
                        if (it.separator)
                            return { "label": "", "rule": true };
                        return {
                            "label": it.label ?? "",
                            "checked": it.checked === true,
                            "keepOpen": it.hasChildren === true || it.enabled === false,
                            "detail": it.hasChildren ? "›" : ""
                        };
                    });
                }

                // the row's top inside its menu, surface padding cancelling out so a
                // submenu lines up with the row that opened it
                function gmRowOffset(items, index) {
                    let y = 0;
                    for (let i = 0; i < index; i++)
                        y += items[i].rule ? 9 : items[i].heading ? 28 : Tacit.height.menuRow;
                    return y;
                }

                function gmClampX(x, w) {
                    const sw = root.screen?.width ?? 99999;
                    return Math.max(16, Math.min(x, Math.max(16, sw - w - 16)));
                }

                function gmAnchorPos(item) {
                    try {
                        const p = gmMenuWin.itemPosition(item);
                        return { "x": p.x, "y": p.y };
                    } catch (e) {
                        const g = item.mapToGlobal(0, 0);
                        return { "x": g.x - (root.screen?.x ?? 0), "y": g.y - (root.screen?.y ?? 0) };
                    }
                }

                function gmOpenTop(anchorItem, index) {
                    const m = GlobalMenu.menus[index];
                    if (!m)
                        return;
                    gmPendAnchor = anchorItem;
                    gmTopIndex = index;
                    gmRequesting = true;
                    topGmMenu.close();
                    subGmMenu.close();
                    gmSubRaw = [];
                    gmOpen = true;
                    GlobalMenu.openTop(m.service, m.path, m.id, GlobalMenu.generation, 1);
                }

                function gmOpenSub(fromMenu, rawItem, index) {
                    gmPendX = fromMenu.x + fromMenu.width - 6;
                    gmPendY = fromMenu.y + gmRowOffset(fromMenu.items, index);
                    GlobalMenu.openTop(gmService, gmPath, rawItem.id, GlobalMenu.generation, 2);
                }

                Connections {
                    target: GlobalMenu
                    // the focused window (and its menus) changed under an open menu
                    function onMenusChanged() { root.gmClose() }
                    function onSubmenuReady(items, service, path, generation, level) {
                        if (generation !== GlobalMenu.generation)
                            return;
                        if (level === 1) {
                            root.gmRequesting = false;
                            if (!items.length || !root.gmPendAnchor) {
                                root.gmClose();
                                return;
                            }
                            root.gmTopRaw = items;
                            root.gmService = service;
                            root.gmPath = path;
                            topGmMenu.items = root.gmDisplayItems(items);
                            const p = root.gmAnchorPos(root.gmPendAnchor);
                            const x = root.gmClampX(p.x, topGmMenu.implicitWidth);
                            const y = p.y + root.gmPendAnchor.height + 4 - gmCatcher.y;
                            topGmMenu.openAt(gmCatcher, x, y);
                        } else {
                            root.gmSubRaw = items;
                            subGmMenu.items = root.gmDisplayItems(items);
                            const x = root.gmClampX(root.gmPendX, subGmMenu.implicitWidth);
                            subGmMenu.openAt(gmCatcher, x, root.gmPendY);
                        }
                    }
                }

                PanelWindow {
                    id: gmMenuWin
                    screen: root.screen
                    visible: root.gmOpen
                    color: "transparent"
                    WlrLayershell.namespace: "quickshell:globalmenu"
                    WlrLayershell.layer: WlrLayer.Top
                    WlrLayershell.keyboardFocus: root.gmOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
                    exclusionMode: ExclusionMode.Ignore
                    exclusiveZone: 0
                    anchors { top: true; bottom: true; left: true; right: true }
                    mask: Region { item: root.gmOpen ? gmCatcher : null }

                    Item {
                        id: gmCatcher
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                            bottom: parent.bottom
                            topMargin: Appearance.sizes.baseBarHeight
                        }
                        TapHandler { onTapped: root.gmClose() }
                    }

                    K.Menu {
                        id: topGmMenu
                        onPicked: i => {
                            const raw = root.gmTopRaw[i];
                            if (!raw || raw.enabled === false)
                                return;
                            if (raw.hasChildren)
                                root.gmOpenSub(topGmMenu, raw, i);
                            else {
                                GlobalMenu.trigger(root.gmService, root.gmPath, raw.id);
                                root.gmClose();
                            }
                        }
                        onClosed: if (!root.gmRequesting) root.gmClose()
                    }

                    K.Menu {
                        id: subGmMenu
                        onPicked: i => {
                            const raw = root.gmSubRaw[i];
                            if (!raw || raw.enabled === false)
                                return;
                            if (raw.hasChildren)
                                root.gmOpenSub(subGmMenu, raw, i);
                            else {
                                GlobalMenu.trigger(root.gmService, root.gmPath, raw.id);
                                root.gmClose();
                            }
                        }
                    }
                }
            }
        }
    }
}
