import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets.widgetCanvas

AbstractWidget {
    id: root

    required property string configEntryName
    required property int screenWidth
    required property int screenHeight
    required property int scaledScreenWidth
    required property int scaledScreenHeight
    required property real wallpaperScale

    property Item wallpaperItem: null

    // a dynamically added instance (picture widgets past the first): its entry is
    // a plain object in customImages.items, found by a stable id (positions shift
    // when an earlier instance is removed), so writes bump configRevision (for
    // this widget's own bindings) and the list's revision (which makes Config save)
    property var instanceId: null
    readonly property int instanceIndex: root.instanceId === null ? -1
        : Config.options.background.widgets.customImages.items.findIndex(it => it.id === root.instanceId)
    property int configRevision: 0
    function bumpConfig() {
        root.configRevision++
        if (root.instanceId !== null) {
            const list = Config.options.background.widgets.customImages
            // a fresh array identity each write: the adapter serialises what it
            // was last told about, and plain-object mutations inside the old
            // array are invisible to it (pictures lost on restart)
            list.items = list.items.slice()
            list.revision++
        }
    }
    // Write entry fields through a fresh items array. Reading items off the
    // adapter hands back copies, so mutating configEntry's object directly
    // would mutate a throwaway: read-modify-reassign is the only write that
    // reaches the adapter (and therefore the file).
    function writeInstanceFields(fields) {
        if (root.instanceIndex >= 0) {
            const list = Config.options.background.widgets.customImages
            const items = list.items.slice()
            const entry = items[root.instanceIndex]
            if (!entry) return
            for (const k in fields) entry[k] = fields[k]
            list.items = items
        } else if (root.configEntry) {
            for (const k in fields) root.configEntry[k] = fields[k]
        }
    }
    function writeInstanceField(key, value) {
        const fields = {}
        fields[key] = value
        root.writeInstanceFields(fields)
    }
    function removeInstance() {
        if (root.instanceIndex < 0) return
        const list = Config.options.background.widgets.customImages
        const items = list.items.slice()
        items.splice(root.instanceIndex, 1)
        list.items = items
        list.revision++
        Config.writeNow()
    }
    function removeWidget() {
        if (root.instanceIndex >= 0) root.removeInstance()
        else if (root.configEntry) root.configEntry.enable = false
    }

    // widgets that hold pictures offer removing the shown one in their menu
    property bool hasRemovePicture: false
    function removeCurrentPicture() {}

    // this widget's own corner radius, saved in its config entry and edited from its
    // right-click menu; the card widgets bind their card's radius to it
    property bool radiusEditable: true
    property real cornerRadiusDefault: 24
    property real cornerRadius: {
        root.configRevision
        return configEntry?.cornerRadius ?? cornerRadiusDefault
    }
    function setCornerRadius(value) {
        if (!configEntry) return
        root.writeInstanceFields({ "cornerRadius": value })
        root.bumpConfig()
    }

    // a size chosen from the edit menu's presets or by dragging the corner grip.
    // Two sizes only: Single is the widget's designed square, Double is two
    // of those squares side by side with the standard widget gap between
    // them (the same gap widgets keep from each other), at the square's
    // height. The grip lands on the nearer of the two; untouched widgets
    // (no saved size) keep their content's own size until one is picked.
    resizable: true
    property real explicitWidth: {
        root.configRevision
        return configEntry?.width ?? 0
    }
    property real explicitHeight: {
        root.configRevision
        return configEntry?.height ?? 0
    }
    width: explicitWidth > 0 ? explicitWidth : implicitWidth
    height: explicitHeight > 0 ? explicitHeight : implicitHeight
    property var sizePresetNames: [Translation.tr("Single"), Translation.tr("Double")]
    property var sizePresetGlyphs: ["stop", "splitscreen_right"]
    // the one module every widget's Single is built from: all singles are
    // the same square and all doubles the same height — only length changes
    property int squareSize: 160
    readonly property int sizePresetSide: root.squareSize
    function sizePresetWidth(index) {
        return [root.sizePresetSide, root.sizePresetSide * 2 + root.snapGap][index] ?? 0
    }
    function sizePresetHeight(index) {
        // both sizes share the square's height
        return [root.sizePresetSide, root.sizePresetSide][index] ?? 0
    }
    readonly property int currentSizePreset: {
        if (!root.explicitWidth) return -1
        let bestI = 1
        let bestD = Infinity
        for (let i = 0; i < root.sizePresetNames.length; i++) {
            const d = Math.abs(root.sizePresetWidth(i) - root.explicitWidth)
            if (d < bestD) {
                bestD = d
                bestI = i
            }
        }
        return bestI
    }
    function applySizePreset(index) {
        if (!configEntry) return
        root.writeInstanceFields({ "width": root.sizePresetWidth(index), "height": root.sizePresetHeight(index) })
        root.bumpConfig()
    }
    function commitSize(w, h) {
        if (!configEntry) return
        // two sizes only: the grip's free drag (w, h) lands on the nearer preset
        const idx = Math.abs(w - root.sizePresetWidth(0)) <= Math.abs(w - root.sizePresetWidth(1)) ? 0 : 1
        root.writeInstanceFields({ "width": root.sizePresetWidth(idx), "height": root.sizePresetHeight(idx) })
        root.bumpConfig()
        Config.writeSoon()
    }
    function resetSize() {
        root.applySizePreset(1)
    }

    hasWidgetMenu: true
    function openWidgetMenu() {
        const canvas = root.registeredCanvas
        if (!canvas) return
        canvas.closeWidgetMenu()
        widgetMenuComponent.createObject(canvas, { "targetWidget": root })
    }
    Component {
        id: widgetMenuComponent
        WidgetEditMenu {}
    }
    Component.onDestruction: root.registeredCanvas?.closeWidgetMenu()

    property bool visibleWhenLocked: Config.options.lock.showWidgets
    property var configEntry: root.instanceIndex >= 0
        ? (Config.options.background.widgets.customImages.items[root.instanceIndex] ?? null)
        : Config.options.background.widgets[root.configEntryName]
    property string placementStrategy: {
        root.configRevision
        return configEntry?.placementStrategy ?? "free"
    }
    property real targetX: {
        root.configRevision
        return Math.max(0, Math.min(configEntry?.x ?? 0, scaledScreenWidth - width))
    }
    property real targetY: {
        root.configRevision
        return Math.max(0, Math.min(configEntry?.y ?? 0, scaledScreenHeight - height))
    }
    x: targetX
    y: targetY
    visible: opacity > 0
    opacity: (GlobalStates.screenLocked && !visibleWhenLocked) ? 0 : 1
    Behavior on opacity {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }
    scale: (draggable && containsPress) ? 1.05 : 1
    Behavior on scale {
        animation: Appearance.animation.elementResize.numberAnimation.createObject(this)
    }

    draggable: placementStrategy === "free" && !Config.options.background.widgetsLocked
    function restoreXYBinding() {
        root.x = Qt.binding(() => root.targetX);
        root.y = Qt.binding(() => root.targetY);
    }

    // the saved position; a placement script's answer replaces this binding until it is put back.
    // Restored positions are not snapped: rounding each widget on its own would shrink or
    // stretch the gaps of a saved stack, since heights are not grid multiples.
    function bindTargetToConfig() {
        root.targetX = Qt.binding(() => {
            root.configRevision
            return Math.max(0, Math.min(configEntry?.x ?? 0, scaledScreenWidth - width))
        });
        root.targetY = Qt.binding(() => {
            root.configRevision
            return Math.max(0, Math.min(configEntry?.y ?? 0, scaledScreenHeight - height))
        });
    }

    function commitPosition() {
        if (!configEntry) return;
        root.writeInstanceFields({ "x": root.x, "y": root.y });
        root.bumpConfig();
        // coalesced: a group drag's end commits every member in one tick,
        // and a writeNow per member loses all but the first (see Config.writeSoon)
        Config.writeSoon()
        root.bindTargetToConfig();
        root.restoreXYBinding();
    }

    // release is handled in AbstractWidget: it cancels a press that never
    // became a drag, then calls this commitPosition

    // Switched on while the desktop runs (Background.qml's switchedOn), a widget whose saved spot lies under one
    // already shown takes the next free spot: every widget's saved spot starts at 400,100, so a second one switched on
    // sat exactly over the first. The spots tried are beside those shown, to the right of each and below it, in reading
    // order; the first that is on the screen and clear of them all is saved. With none, it stays where it was.
    function takeFreeSpot() {
        const canvas = root.registeredCanvas;
        if (!canvas || root.placementStrategy !== "free") return;
        const shown = canvas.registeredWidgets.filter(w => w !== root && w.visible && w.enabled);
        const clear = (x, y) => x >= 0 && y >= 0
            && x + root.width <= root.scaledScreenWidth && y + root.height <= root.scaledScreenHeight
            && !shown.some(w => canvas.rectsIntersect(Qt.rect(x, y, root.width, root.height),
                Qt.rect(w.x, w.y, w.width, w.height)));
        if (clear(root.targetX, root.targetY)) return;
        // placed from the neighbour's own rect: flush on the cross axis, exactly one
        // widget gap along the placement axis, whatever either widget's size is
        const gap = root.snapGap;
        const spots = [];
        for (const w of shown) spots.push(Qt.point(w.x + w.width + gap, w.y), Qt.point(w.x, w.y + w.height + gap));
        const spot = spots.sort((a, b) => a.y - b.y || a.x - b.x).find(p => clear(p.x, p.y));
        if (!spot) return;
        root.writeInstanceFields({ "x": spot.x, "y": spot.y });
        root.bumpConfig();
    }
    readonly property string switchedOnKey: root.configEntryName + (root.instanceId !== null ? "@" + root.instanceId : "")
    Component.onCompleted: {
        const canvas = root.findCanvas(root.parent);
        if (!canvas?.switchedOn?.[root.switchedOnKey]) return;
        canvas.switchedOn[root.switchedOnKey] = false;
        // once its content has given it a size
        Qt.callLater(root.takeFreeSpot);
    }

    property bool needsColText: false
    property color dominantColor: Appearance.colors.colPrimary
    property bool dominantColorIsDark: dominantColor.hslLightness < 0.5
    property color colText: {
        const onNormalBackground = (GlobalStates.screenLocked && Config.options.lock.blur.enable)
        const adaptiveColor = ColorUtils.colorWithLightness(Appearance.colors.colPrimary, (dominantColorIsDark ? 0.8 : 0.12))
        return onNormalBackground ? Appearance.colors.colOnLayer0 : adaptiveColor;
    }

    property string wallpaperPath: Config.options.background.wallpaperPath
    
    onWallpaperPathChanged: refreshPlacementIfNeeded()
    onPlacementStrategyChanged: refreshPlacementIfNeeded()
    Connections {
        target: Config
        function onReadyChanged() { refreshPlacementIfNeeded() }
    }
    function refreshPlacementIfNeeded() {
        if (!Config.ready) return;
        if (root.placementStrategy === "free") root.bindTargetToConfig();
        if (root.placementStrategy === "free" && !root.needsColText) return;
        leastBusyRegionProc.wallpaperPath = root.wallpaperPath;
        leastBusyRegionProc.running = false;
        leastBusyRegionProc.running = true;
    }
    Process {
        id: leastBusyRegionProc
        property string wallpaperPath: root.wallpaperPath
        // TODO: make these less arbitrary
        property int contentWidth: 300
        property int contentHeight: 300
        property int horizontalPadding: 200
        property int verticalPadding: 200
        command: [Quickshell.shellPath("scripts/images/least-busy-region-venv.sh")
            , "--screen-width", Math.round(root.scaledScreenWidth)
            , "--screen-height", Math.round(root.scaledScreenHeight)
            , "--width", contentWidth
            , "--height", contentHeight
            , "--horizontal-padding", horizontalPadding
            , "--vertical-padding", verticalPadding
            , wallpaperPath
            , ...(root.placementStrategy === "mostBusy" ? ["--busiest"] : [])
        ]
        stdout: StdioCollector {
            id: leastBusyRegionOutputCollector
            onStreamFinished: {
                const output = leastBusyRegionOutputCollector.text;
                if (output.length === 0) return;
                const parsedContent = JSON.parse(output);
                root.dominantColor = parsedContent.dominant_color || Appearance.colors.colPrimary;
                if (root.placementStrategy === "free") return;
                root.targetX = parsedContent.center_x * root.wallpaperScale - root.width / 2;
                root.targetY  = parsedContent.center_y * root.wallpaperScale - root.height / 2;
            }
        }
    }
}