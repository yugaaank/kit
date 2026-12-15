import QtQuick
import qs.modules.common

MouseArea {
    id: root
    property int gridSize: 24
    property bool showGrid: false
    readonly property bool isWidgetCanvas: true
    readonly property bool gridVisible: showGrid && Config.options.background.showGrid

    property bool centerXActive: false
    property bool centerYActive: false

    property var registeredWidgets: []
    property bool selecting: false
    property point selectionStartPoint: Qt.point(0, 0)
    property rect selectionRect: Qt.rect(0, 0, 0, 0)

    property var groupDragMemberStarts: []
    property real groupDragStartX: 0
    property real groupDragStartY: 0
    // the dragged group's combined rect at drag start, for clamping the
    // shared delta (see updateGroupDrag)
    property rect groupDragStartRect: Qt.rect(0, 0, 0, 0)
    // group starts were recorded (at press, see AbstractWidget.onPressed):
    // drag activation must not record them again, by then the initiator
    // may already have taken the drag's first jump past the members' spots
    property bool groupDragPending: false

    // the one widget edit menu out at a time (WidgetEditMenu.qml), if any
    property var openWidgetMenu: null
    function closeWidgetMenu() {
        if (root.openWidgetMenu) root.openWidgetMenu.destroy()
    }

    // live alignment guides of the widget being moved or resized (AbstractWidget
    // sets these from the snap it picked; cleared when the drag ends)
    property var snapGuidesX: []
    property var snapGuidesY: []
    function clearSnapGuides() {
        root.snapGuidesX = []
        root.snapGuidesY = []
    }

    function setDragging(active) {
        root.showGrid = active
        if (!active) {
            root.centerXActive = false
            root.centerYActive = false
        }
    }

    function setCenterActive(xActive, yActive) {
        root.centerXActive = xActive
        root.centerYActive = yActive
    }

    function registerWidget(widget) {
        root.registeredWidgets = root.registeredWidgets.concat([widget])
    }

    function unregisterWidget(widget) {
        root.registeredWidgets = root.registeredWidgets.filter(w => w !== widget)
    }

    function clearSelection() {
        for (const widget of root.registeredWidgets) widget.selected = false
    }

    function rectsIntersect(a, b) {
        return a.x < b.x + b.width && a.x + a.width > b.x
            && a.y < b.y + b.height && a.y + a.height > b.y
    }

    // a hidden widget is not picked up by the rubber band, or a group drag would move it unseen; nor one that takes
    // no pointer (the visualizer), which a click could never pick either
    function selectWithinRect(rect) {
        for (const widget of root.registeredWidgets) {
            const widgetRect = Qt.rect(widget.x, widget.y, widget.width, widget.height)
            widget.selected = widget.visible && widget.enabled && root.rectsIntersect(rect, widgetRect)
        }
    }

    function beginGroupDrag(initiator) {
        if (!initiator.selected) {
            root.groupDragMemberStarts = []
            root.groupDragStartRect = Qt.rect(0, 0, 0, 0)
            root.groupDragPending = false
            return
        }
        root.groupDragPending = true
        root.groupDragStartX = initiator.x
        root.groupDragStartY = initiator.y
        root.groupDragMemberStarts = root.registeredWidgets
            .filter(w => w.selected && w !== initiator)
            .map(w => ({ widget: w, startX: w.x, startY: w.y }))
        for (const entry of root.groupDragMemberStarts) entry.widget.groupDragActive = true
        let minX = root.groupDragStartX, minY = root.groupDragStartY
        let maxX = minX + initiator.width, maxY = minY + initiator.height
        for (const entry of root.groupDragMemberStarts) {
            minX = Math.min(minX, entry.startX)
            minY = Math.min(minY, entry.startY)
            maxX = Math.max(maxX, entry.startX + entry.widget.width)
            maxY = Math.max(maxY, entry.startY + entry.widget.height)
        }
        root.groupDragStartRect = Qt.rect(minX, minY, maxX - minX, maxY - minY)
    }

    function updateGroupDrag(initiator) {
        if (root.groupDragMemberStarts.length === 0) return
        const r = root.groupDragStartRect
        let dx = initiator.x - root.groupDragStartX
        let dy = initiator.y - root.groupDragStartY
        // keep the whole group on the canvas: clamp the shared delta to the
        // group's start rect. Without this a member pushed off-screen is
        // pulled back alone by its own commit clamp on release, landing it
        // on top of its neighbour instead of beside it.
        if (r.x + dx < 0) dx = -r.x
        else if (r.x + r.width + dx > root.width) dx = root.width - r.x - r.width
        if (r.y + dy < 0) dy = -r.y
        else if (r.y + r.height + dy > root.height) dy = root.height - r.y - r.height
        initiator.x = root.groupDragStartX + dx
        initiator.y = root.groupDragStartY + dy
        for (const entry of root.groupDragMemberStarts) {
            entry.widget.x = entry.startX + dx
            entry.widget.y = entry.startY + dy
        }
    }

    function endGroupDrag() {
        for (const entry of root.groupDragMemberStarts) {
            entry.widget.groupDragActive = false
            entry.widget.commitPosition()
        }
        root.groupDragMemberStarts = []
        root.groupDragStartRect = Qt.rect(0, 0, 0, 0)
        root.groupDragPending = false
    }

    // a press that began a group drag but never became one (a plain click
    // on a selected widget): drop the recorded starts without committing
    function cancelGroupDrag() {
        if (!root.groupDragPending && root.groupDragMemberStarts.length === 0) return
        for (const entry of root.groupDragMemberStarts) entry.widget.groupDragActive = false
        root.groupDragMemberStarts = []
        root.groupDragStartRect = Qt.rect(0, 0, 0, 0)
        root.groupDragPending = false
    }

    function beginSelection(x, y, modifiers) {
        if (Config.options.background.widgetsLocked) return
        root.selecting = true
        root.selectionStartPoint = Qt.point(x, y)
        root.selectionRect = Qt.rect(x, y, 0, 0)
        if (!(modifiers & Qt.ControlModifier)) root.clearSelection()
    }

    function updateSelection(x, y) {
        if (!root.selecting) return
        const startX = root.selectionStartPoint.x
        const startY = root.selectionStartPoint.y
        const rectX = Math.min(startX, x)
        const rectY = Math.min(startY, y)
        const rectW = Math.abs(x - startX)
        const rectH = Math.abs(y - startY)
        root.selectionRect = Qt.rect(rectX, rectY, rectW, rectH)
        root.selectWithinRect(root.selectionRect)
    }

    onPressed: mouse => {
        // a press anywhere but on the menu itself puts its widget's menu away
        const menu = root.openWidgetMenu
        if (menu && (mouse.x < menu.x || mouse.x > menu.x + menu.width || mouse.y < menu.y || mouse.y > menu.y + menu.height))
            root.closeWidgetMenu()
        root.beginSelection(mouse.x, mouse.y, mouse.modifiers)
    }
    onPositionChanged: mouse => root.updateSelection(mouse.x, mouse.y)

    onReleased: {
        root.selecting = false
    }

    Repeater {
        model: root.gridVisible ? Math.ceil(root.width / root.gridSize) : 0
        delegate: Rectangle {
            required property int index
            x: index * root.gridSize
            width: 1
            height: root.height
            color: Appearance.colors.colLayer0Border
        }
    }

    Repeater {
        model: root.gridVisible ? Math.ceil(root.height / root.gridSize) : 0
        delegate: Rectangle {
            required property int index
            y: index * root.gridSize
            width: root.width
            height: 1
            color: Appearance.colors.colLayer0Border
        }
    }

    Rectangle {
        id: centerLineV
        visible: root.gridVisible
        x: root.width / 2 - width / 2
        width: root.centerXActive ? 2 : 1
        height: root.height
        color: root.centerXActive ? Appearance.colors.colPrimary : Appearance.colors.colLayer0Border
        opacity: root.centerXActive ? 1 : 0.6

        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
        Behavior on width {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
    }

    Rectangle {
        id: centerLineH
        visible: root.gridVisible
        y: root.height / 2 - height / 2
        width: root.width
        height: root.centerYActive ? 2 : 1
        color: root.centerYActive ? Appearance.colors.colPrimary : Appearance.colors.colLayer0Border
        opacity: root.centerYActive ? 1 : 0.6

        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
        Behavior on height {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
    }

    Repeater {
        model: root.snapGuidesX
        delegate: Rectangle {
            required property real modelData
            x: modelData
            width: 1
            height: root.height
            color: Appearance.colors.colPrimary
            opacity: 0.9
            z: 9997
        }
    }
    Repeater {
        model: root.snapGuidesY
        delegate: Rectangle {
            required property real modelData
            y: modelData
            height: 1
            width: root.width
            color: Appearance.colors.colPrimary
            opacity: 0.9
            z: 9997
        }
    }

    Rectangle {
        id: selectionRectVisual
        visible: root.selecting
        x: root.selectionRect.x
        y: root.selectionRect.y
        width: root.selectionRect.width
        height: root.selectionRect.height
        color: Qt.rgba(Appearance.colors.colPrimary.r, Appearance.colors.colPrimary.g, Appearance.colors.colPrimary.b, 0.15)
        border.width: 1
        border.color: Appearance.colors.colPrimary
        z: 9999
    }

    Component {
        id: flashLineComponent
        Rectangle {
            id: flashLine
            property bool vertical: true
            property real linePos: 0
            color: Appearance.colors.colPrimary
            x: vertical ? linePos : 0
            y: vertical ? 0 : linePos
            width: vertical ? 2 : root.width
            height: vertical ? root.height : 2

            NumberAnimation on opacity {
                from: 0.9
                to: 0
                duration: 2000
                easing.type: Easing.OutCubic
                running: true
                onFinished: flashLine.destroy()
            }
        }
    }

    function flashLines(verticalPositions, horizontalPositions) {
        for (let i = 0; i < verticalPositions.length; i++)
            flashLineComponent.createObject(root, { vertical: true, linePos: verticalPositions[i] })
        for (let i = 0; i < horizontalPositions.length; i++)
            flashLineComponent.createObject(root, { vertical: false, linePos: horizontalPositions[i] })
    }
}