import QtQuick
import Quickshell
import qs.modules.common

/*
 * Widget to be placed on a WidgetCanvas
 */
MouseArea {
    id: root
    property alias animateXPos: xBehavior.enabled
    property alias animateYPos: yBehavior.enabled
    property bool draggable: true
    // the uniform space between widgets; snapping is to other widgets' edges
    // (flush, centred, or exactly this gap away), never to a fixed grid
    property int snapGap: 24
    // how close the pointer must be before a neighbour takes over, in px: tight
    // enough that landing near a spot stays put instead of jumping to it
    property int snapThreshold: 8
    property bool snapEnabled: true
    readonly property bool dragging: drag.active

    property bool selected: false
    property bool groupDragActive: false

    // a widget with its own edit menu (the desktop widgets) opens it on right click;
    // the rest keep the lock toggle there
    property bool hasWidgetMenu: false
    function openWidgetMenu() {}

    acceptedButtons: Qt.LeftButton | Qt.RightButton
    drag.target: draggable ? dragProxy : undefined
    cursorShape: (draggable && containsPress) ? Qt.ClosedHandCursor : draggable ? Qt.OpenHandCursor : Qt.ArrowCursor

    onClicked: (mouse) => {
        if (mouse.button === Qt.RightButton) {
            if (root.hasWidgetMenu) root.openWidgetMenu()
            else Config.options.background.widgetsLocked = !Config.options.background.widgetsLocked
        } else if (mouse.modifiers & Qt.ControlModifier) {
            root.selected = !root.selected
        } else {
            var canvas = findCanvas(root.parent)
            if (canvas) canvas.clearSelection()
            root.selected = true
        }
    }

    function center() {
        root.x = (root.parent.width - root.width) / 2
        root.y = (root.parent.height - root.height) / 2
    }

    // A dropped position snaps to its neighbours, not to a grid, in the usual
    // smart-guide ways, nearest first within snapThreshold:
    //   flush with a neighbour's near or far edge, or centred on it;
    //   exactly snapGap from its edge;
    //   centred between two neighbours so both gaps come out equal.
    // Only neighbours overlapping on the other axis count, so a widget in another
    // column never pulls this one. Equal spacing then lands equal whatever the
    // widgets' sizes are.
    function snapAxis(value, horizontal, crossValue) {
        const canvas = findCanvas(root.parent)
        if (!canvas) return value
        const size = horizontal ? root.width : root.height
        const crossSize = horizontal ? root.height : root.width
        let best = value
        let bestDist = root.snapThreshold
        const consider = c => {
            const d = Math.abs(c - value)
            if (d < bestDist) {
                best = c
                bestDist = d
            }
        }
        const overlaps = (aAt, aSpan, bAt, bSpan) => aAt < bAt + bSpan && aAt + aSpan > bAt

        // the screen edges themselves
        consider(0)
        consider((horizontal ? canvas.width : canvas.height) - size)

        const neighbours = []
        for (const w of canvas.registeredWidgets) {
            if (w === root || !w.visible || !w.enabled) continue
            if (!overlaps(crossValue, crossSize, horizontal ? w.y : w.x, horizontal ? w.height : w.width)) continue
            neighbours.push(w)
            const at = horizontal ? w.x : w.y
            const span = horizontal ? w.width : w.height
            consider(at)
            consider(at + span - size)
            consider(at + (span - size) / 2)
            consider(at + span + root.snapGap)
            consider(at - size - root.snapGap)
        }
        // equal gaps to the neighbours either side: the spot where the space
        // before this widget matches the space after it
        for (const a of neighbours) {
            for (const b of neighbours) {
                if (a === b) continue
                const aEnd = (horizontal ? a.x : a.y) + (horizontal ? a.width : a.height)
                const bStart = horizontal ? b.x : b.y
                if (bStart - size <= aEnd) continue
                consider((aEnd + bStart - size) / 2)
            }
        }
        return Math.round(best)
    }

    function findCanvas(item) {
        var p = item
        while (p) {
            if (p.isWidgetCanvas === true) return p
            p = p.parent
        }
        return null
    }

    function updateCenterHighlight() {
        var canvas = findCanvas(root.parent)
        if (!canvas) return
        var widgetCenterX = dragProxy.x + root.width / 2
        var widgetCenterY = dragProxy.y + root.height / 2
        var threshold = root.snapThreshold
        var nearX = Math.abs(widgetCenterX - canvas.width / 2) < threshold
        var nearY = Math.abs(widgetCenterY - canvas.height / 2) < threshold
        canvas.setCenterActive(nearX, nearY)
    }

    function commitPosition() {}

    // kept from registration: the parent is already gone when the widget is destroyed, so the canvas can't be found then
    property var registeredCanvas: null

    Component.onCompleted: {
        var canvas = findCanvas(root.parent)
        if (canvas) canvas.registerWidget(root)
        root.registeredCanvas = canvas
    }

    Component.onDestruction: {
        if (root.registeredCanvas) root.registeredCanvas.unregisterWidget(root)
    }

    Item {
        id: dragProxy
        parent: root.parent
        x: root.x
        y: root.y

        onXChanged: if (root.dragging) root.updateCenterHighlight()
        onYChanged: if (root.dragging) root.updateCenterHighlight()
    }

    Binding {
        target: root
        property: "x"
        value: root.snapEnabled ? root.snapAxis(dragProxy.x, true, dragProxy.y) : dragProxy.x
        when: root.dragging
        restoreMode: Binding.RestoreNone
    }
    Binding {
        target: root
        property: "y"
        value: root.snapEnabled ? root.snapAxis(dragProxy.y, false, dragProxy.x) : dragProxy.y
        when: root.dragging
        restoreMode: Binding.RestoreNone
    }

    onXChanged: {
        if (!root.dragging) return
        var canvas = findCanvas(root.parent)
        if (canvas) canvas.updateGroupDrag(root)
    }
    onYChanged: {
        if (!root.dragging) return
        var canvas = findCanvas(root.parent)
        if (canvas) canvas.updateGroupDrag(root)
    }

    onDraggingChanged: {
        var canvas = findCanvas(root.parent)
        if (canvas) canvas.setDragging(dragging)

        if (dragging) {
            if (canvas) canvas.beginGroupDrag(root)
        } else {
            if (canvas) canvas.endGroupDrag()

            var left = root.x
            var right = root.x + root.width
            var top = root.y
            var bottom = root.y + root.height
            var verticalLines = [left, right]
            var horizontalLines = [top, bottom]

            var widgetCenterX = root.x + root.width / 2
            var widgetCenterY = root.y + root.height / 2
            if (canvas && Math.abs(widgetCenterX - canvas.width / 2) < root.snapThreshold)
                verticalLines.push(canvas.width / 2)
            if (canvas && Math.abs(widgetCenterY - canvas.height / 2) < root.snapThreshold)
                horizontalLines.push(canvas.height / 2)

            if (canvas && Config.options.background.showSnapLines)
                canvas.flashLines(verticalLines, horizontalLines)
        }

        // back onto the widget and following it again: a plain assignment dropped the binding for good, so after a
        // group drag, a clamp to the screen or a restored position the next drag started from where the last one ended
        dragProxy.x = Qt.binding(() => root.x)
        dragProxy.y = Qt.binding(() => root.y)
    }

    Rectangle {
        anchors.fill: parent
        visible: root.selected
        color: "transparent"
        border.width: 2
        border.color: Appearance.colors.colPrimary
        radius: Appearance.rounding?.verylarge ?? 30
        z: 9999
    }

    Behavior on x {
        id: xBehavior
        enabled: !root.dragging && !root.groupDragActive
        animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
    }
    Behavior on y {
        id: yBehavior
        enabled: !root.dragging && !root.groupDragActive
        animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
    }
}