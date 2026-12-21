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
    property int snapGap: 12
    // how close the pointer must be before a neighbour takes over, in px: a
    // full widget gap, so alignment grabs while aiming past a neighbour
    // (flush, centred, or a standard gap away) instead of only when the
    // drop lands almost exactly on the spot
    property int snapThreshold: 12
    property bool snapEnabled: true
    readonly property bool dragging: drag.active
    // the current press became a drag: distinguishes a plain click (which
    // must cancel the group starts recorded at press) from a drag's release
    property bool activatedThisPress: false

    property bool selected: false
    property bool groupDragActive: false

    // geometry snapshots for snapping: plain values refreshed when a drag or
    // resize starts; snapping itself runs in the proxy's change handlers, never
    // in a binding (reading bound geometry there trips Qt's loop detector and
    // the drag freezes). The proxy mirrors feed it the cross-axis position.
    property var snapRects: []
    property real snapW: 0
    property real snapH: 0
    property real proxyX: 0
    property real proxyY: 0
    onWidthChanged: root.snapW = width
    onHeightChanged: root.snapH = height
    function refreshSnapRects() {
        const canvas = findCanvas(root.parent)
        root.snapW = root.width
        root.snapH = root.height
        root.proxyX = dragProxy.x
        root.proxyY = dragProxy.y
        // co-selected widgets move along, so their start rects are not snap targets
        root.snapRects = canvas ? canvas.registeredWidgets
            .filter(w => w !== root && w.visible && w.enabled && !(root.selected && w.selected))
            .map(w => ({ "x": w.x, "y": w.y, "width": w.width, "height": w.height })) : []
    }

    // bottom-right corner drag resizing (the desktop widgets persist their size);
    // commitSize is the subclass's save, like commitPosition for a move
    property bool resizable: false
    property bool resizing: false
    property real resizeW: 0
    property real resizeH: 0
    property real resizeStartW: 0
    property real resizeStartH: 0
    property point resizeStartPoint: Qt.point(0, 0)
    function commitSize(w, h) {}

    // a widget with its own edit menu (the desktop widgets) opens it on right click;
    // the rest keep the lock toggle there
    property bool hasWidgetMenu: false
    function openWidgetMenu() {}

    acceptedButtons: Qt.LeftButton | Qt.RightButton
    drag.target: draggable ? dragProxy : undefined
    cursorShape: (draggable && containsPress) ? Qt.ClosedHandCursor : draggable ? Qt.OpenHandCursor : Qt.ArrowCursor

    // record the group's start spots at press, before the drag moves
    // anything: at activation the initiator may already have taken the
    // proxy's first jump, and starts recorded then leave the members that
    // jump behind for the whole drag
    onPressed: {
        root.activatedThisPress = false
        const canvas = findCanvas(root.parent)
        if (canvas && root.draggable && root.selected)
            canvas.beginGroupDrag(root)
    }

    // release: a press that never became a drag cancels the group starts
    // recorded at press; either way the subclass's commitPosition saves
    // this widget (the desktop widgets' override writes their place)
    onReleased: {
        if (!root.activatedThisPress) {
            const canvas = findCanvas(root.parent)
            if (canvas) canvas.cancelGroupDrag()
        } else if (root.snapEnabled) {
            // final snap at the drop point, before the commit below writes
            // it: a release can carry the pointer past the last move event,
            // and without this the widget keeps that event's position a
            // few pixels short of the candidate it was aimed at
            const canvas = findCanvas(root.parent)
            if (canvas) {
                root.x = root.snapAxis(dragProxy.x, true, root.proxyY)
                root.y = root.snapAxis(dragProxy.y, false, root.proxyX)
                canvas.updateGroupDrag(root)
            }
        }
        root.activatedThisPress = false
        root.commitPosition()
    }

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
        const size = horizontal ? root.snapW : root.snapH
        const crossSize = horizontal ? root.snapH : root.snapW
        let best = value
        let bestScore = root.snapThreshold
        let bestGuides = []
        // nearest wins; alignment beats gap/equal on near-ties (the bonus), so
        // the target does not flip-flop between neighbours a few px apart
        const consider = (c, guides, bonus) => {
            const d = Math.abs(c - value)
            const s = d - (bonus ?? 0)
            if (d <= root.snapThreshold && s < bestScore) {
                best = c
                bestScore = s
                bestGuides = guides ?? []
            }
        }
        // neighbours count when in the same row/column or one widget gap
        // from it: a stacked neighbour (touching ranges, no overlap) must
        // still engage column alignment, or a double under a single could
        // never line its edges up with the single's; a widget in a farther
        // column stays out, so it never pulls this one
        const overlaps = (aAt, aSpan, bAt, bSpan) => {
            const gap = Math.max(aAt, bAt) - Math.min(aAt + aSpan, bAt + bSpan)
            return gap <= root.snapGap
        }

        // the canvas edges, at the same 16px inset a dragged widget rests against
        consider(16, [16], 2)
        consider((horizontal ? canvas.width : canvas.height) - 16 - size, [(horizontal ? canvas.width : canvas.height) - 16], 2)
        // the canvas centre (its guides already highlight as it nears)
        consider((horizontal ? canvas.width : canvas.height) / 2 - size / 2,
            [(horizontal ? canvas.width : canvas.height) / 2], 2)

        const neighbours = []
        for (const w of root.snapRects) {
            if (!overlaps(crossValue, crossSize, horizontal ? w.y : w.x, horizontal ? w.height : w.width)) continue
            neighbours.push(w)
            const at = horizontal ? w.x : w.y
            const span = horizontal ? w.width : w.height
            consider(at, [at], 3)
            consider(at + span - size, [at + span], 3)
            consider(at + (span - size) / 2, [at + span / 2], 3)
            consider(at + span, [at + span], 3)
            consider(at - size, [at], 3)
            consider(at + span + root.snapGap, [at + span], 1)
            consider(at - size - root.snapGap, [at], 1)
        }
        // equal gaps to the neighbours either side: the spot where the space
        // before this widget matches the space after it
        for (const a of neighbours) {
            for (const b of neighbours) {
                if (a === b) continue
                const aEnd = (horizontal ? a.x : a.y) + (horizontal ? a.width : a.height)
                const bStart = horizontal ? b.x : b.y
                if (bStart - size <= aEnd) continue
                consider((aEnd + bStart - size) / 2, [aEnd, bStart], 2)
            }
        }
        if (horizontal) canvas.snapGuidesX = bestGuides
        else canvas.snapGuidesY = bestGuides
        return Math.round(best)
    }

    // resizing snaps the moving edge the same way: horizontally to the widget's
    // nearest size preset (free between them), vertically to a neighbour's edge
    // or the canvas edge, as moving does
    function snapSizeAxis(rawSize, horizontal) {
        const canvas = findCanvas(root.parent)
        if (!canvas) return Math.round(rawSize)
        // preset widgets have two sizes only, both at the square's height:
        // the height grip is fixed, the width grip lands on a preset below
        if (!horizontal && typeof root.sizePresetHeight === "function")
            return root.sizePresetHeight(0)
        const pos = horizontal ? root.x : root.y
        const crossPos = horizontal ? root.y : root.x
        const crossSize = horizontal ? root.snapH : root.snapW
        let best = rawSize
        let bestDist = horizontal ? 16 : root.snapThreshold
        let bestGuides = []
        const consider = (c, guides) => {
            const d = Math.abs(c - rawSize)
            if (d < bestDist) {
                best = c
                bestDist = d
                bestGuides = guides ?? []
            }
        }
        if (horizontal && typeof root.sizePresetWidth === "function") {
            bestDist = Infinity
            for (let i = 0; i < root.sizePresetNames.length; i++) {
                const pw = root.sizePresetWidth(i) || root.implicitWidth
                consider(pw, [pos + pw])
            }
        } else {
            const edge = (horizontal ? canvas.width : canvas.height) - 16
            consider(edge - pos, [edge])
            for (const w of root.snapRects) {
                const cAt = horizontal ? w.y : w.x
                const cSpan = horizontal ? w.height : w.width
                const overlapLen = Math.min(crossPos + crossSize, cAt + cSpan) - Math.max(crossPos, cAt)
                if (overlapLen < Math.min(crossSize, cSpan) / 2) continue
                const at = horizontal ? w.x : w.y
                const span = horizontal ? w.width : w.height
                consider(at + span - pos, [at + span])
                consider(at - pos - root.snapGap, [at])
                consider(at + span - pos + root.snapGap, [at + span])
            }
        }
        if (horizontal) canvas.snapGuidesX = bestGuides
        else canvas.snapGuidesY = bestGuides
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

    // no binding to root.x/y here: imperative sync only (root's change handlers
    // when idle, here at drag end) — a binding would close a loop through the
    // snap handlers below and freeze the drag
    Item {
        id: dragProxy
        parent: root.parent

        // snapping is applied here, imperatively: inside a Binding it reads
        // enough bound geometry to trip Qt's loop detector, which then refuses
        // to apply the value at all and the widget freezes mid-drag
        onXChanged: {
            root.proxyX = x
            if (root.dragging) {
                root.updateCenterHighlight()
                root.x = root.snapEnabled ? root.snapAxis(x, true, root.proxyY) : x
            }
        }
        onYChanged: {
            root.proxyY = y
            if (root.dragging) {
                root.updateCenterHighlight()
                root.y = root.snapEnabled ? root.snapAxis(y, false, root.proxyX) : y
            }
        }
    }

    // while the corner handle is dragged, the size is the handle's say; letting go
    // commits it to the config, whose binding then carries the same size
    Binding {
        target: root
        property: "width"
        value: root.resizeW
        when: root.resizing && root.resizable
        restoreMode: Binding.RestoreBinding
    }
    Binding {
        target: root
        property: "height"
        value: root.resizeH
        when: root.resizing && root.resizable
        restoreMode: Binding.RestoreBinding
    }

    onXChanged: {
        if (!root.dragging) {
            dragProxy.x = x
            return
        }
        var canvas = findCanvas(root.parent)
        if (canvas) canvas.updateGroupDrag(root)
    }
    onYChanged: {
        if (!root.dragging) {
            dragProxy.y = y
            return
        }
        var canvas = findCanvas(root.parent)
        if (canvas) canvas.updateGroupDrag(root)
    }

    onDraggingChanged: {
        var canvas = findCanvas(root.parent)
        if (canvas) canvas.setDragging(dragging)

        if (dragging) {
            root.activatedThisPress = true
            root.refreshSnapRects()
            // starts were recorded at press; record here only if they were not
            if (canvas && !canvas.groupDragPending) canvas.beginGroupDrag(root)
        } else {
            if (canvas) canvas.endGroupDrag()
            if (canvas) canvas.clearSnapGuides()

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

        // back onto the widget: the proxy syncs imperatively (root's change
        // handlers above keep it following whenever the widget itself moves)
        dragProxy.x = root.x
        dragProxy.y = root.y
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

    // the resize grip: two strokes in the corner, shown on hover or while dragging.
    // Its own MouseArea takes the press, so the widget does not also start a move.
    Item {
        id: resizeHandle
        visible: root.resizable
        anchors {
            right: parent.right
            bottom: parent.bottom
            margins: 2
        }
        width: 22
        height: 22
        z: 9998
        opacity: (resizeArea.containsMouse || root.resizing) ? 0.9 : 0
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }

        Rectangle {
            width: 11
            height: 2
            radius: 1
            rotation: -45
            anchors {
                right: parent.right
                rightMargin: 2
                bottom: parent.bottom
                bottomMargin: 7
            }
            color: Appearance.colors.colSubtext
        }
        Rectangle {
            width: 6
            height: 2
            radius: 1
            rotation: -45
            anchors {
                right: parent.right
                rightMargin: 5
                bottom: parent.bottom
                bottomMargin: 3
            }
            color: Appearance.colors.colSubtext
        }

        MouseArea {
            id: resizeArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.SizeFDiagCursor
            preventStealing: true
            onPressed: mouse => {
                const canvas = findCanvas(root.parent)
                if (!canvas) return
                root.refreshSnapRects()
                root.resizeStartPoint = mapToItem(canvas, mouse.x, mouse.y)
                root.resizeStartW = root.width
                root.resizeStartH = root.height
                root.resizeW = root.width
                root.resizeH = root.height
                root.resizing = true
            }
            onPositionChanged: mouse => {
                if (!root.resizing) return
                const canvas = findCanvas(root.parent)
                if (!canvas) return
                const p = mapToItem(canvas, mouse.x, mouse.y)
                const minW = Math.max(120, root.implicitWidth)
                const minH = Math.max(80, root.implicitHeight)
                const rawW = Math.min(Math.max(root.resizeStartW + (p.x - root.resizeStartPoint.x), minW), Math.max(minW, canvas.width - root.x))
                const rawH = Math.min(Math.max(root.resizeStartH + (p.y - root.resizeStartPoint.y), minH), Math.max(minH, canvas.height - root.y))
                root.resizeW = root.snapSizeAxis(rawW, true)
                root.resizeH = root.snapSizeAxis(rawH, false)
            }
            onReleased: {
                if (!root.resizing) return
                root.resizing = false
                const canvas = findCanvas(root.parent)
                if (canvas) canvas.clearSnapGuides()
                root.commitSize(root.resizeW, root.resizeH)
            }
        }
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