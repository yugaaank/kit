pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import Tacit.Kit as K

/**
 * The Desktop folder's files as a grid of icons on the desktop (the Ambxst way: square
 * cells filled column-major from the top-left, the order saved as names). A layer of its
 * own just above the wallpaper: it takes the pointer where a cell is, in the icon field
 * around them (drag there to rubber-band a selection; a click there clears it, a right
 * click there opens the desktop menu), on the open menu, and on the Notice — everywhere
 * else the wallpaper's right click and drops pass through untouched. Dragging cells
 * reorders the grid (the drop slot is ringed while it lasts), or in free mode drops the
 * selection where it lets go (DesktopIcons.freeMode: saved places, no slots); a drop will land shows the
 * ghost cell it joins. Selection, Enter, F2, Delete, Ctrl+Z and the arrows work from
 * the keyboard. DesktopIcons keeps the order, the selection and the actions.
 */
Scope {
    id: root

    PanelWindow {
        id: win
        screen: Quickshell.screens[0]
        visible: !DesktopIcons.hidden
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        anchors { top: true; bottom: true; left: true; right: true }
        WlrLayershell.namespace: "quickshell:desktopIcons"
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        mask: Region { regions: maskMaker.instances }
        Component.onCompleted: K.Kit.tokens = Tacit.kit

        Variants {
            id: maskMaker
            model: board.maskItems
            Region { required property var modelData; item: modelData }
        }

        Connections {
            target: DesktopIcons
            // Region watches the cell, not the parent that moves when its slot changes.
            // Rebuild after the position bindings have followed the new order.
            function onOrderChanged() { Qt.callLater(win.mask.changed); }
            function onDisplayedChanged() { Qt.callLater(win.mask.changed); }
            function onFreeModeChanged() { Qt.callLater(win.mask.changed); }
            function onFreePlacesChanged() { Qt.callLater(win.mask.changed); }
        }

        FocusScope {
            id: board
            anchors.fill: parent
            focus: true

            readonly property real edgeGap: Tacit.space.xl
            readonly property real topGap: Tacit.space.page
            readonly property real bottomClear: 3 * Tacit.space.xl     // keeps clear of the dock, as the notch's own margin does
            readonly property int cell: 96                              // Ambxst's square: icon 40 + label + air
            readonly property int maxRows: Math.max(1, Math.floor((board.height - board.topGap - board.bottomClear) / board.cell))
            readonly property int maxCols: Math.max(1, Math.floor((board.width - board.edgeGap - Tacit.space.xl) / board.cell))
            readonly property var freePos: DesktopIcons.freeMode ? board.computeFreePos() : []
            readonly property int iconCount: DesktopIcons.displayed.length + (DesktopIcons.dropShown ? 1 : 0)
            readonly property int colsInUse: Math.min(board.maxCols, Math.max(1, Math.ceil(board.iconCount / board.maxRows)))
            property bool dragging: false
            property real dragDx: 0
            property real dragDy: 0
            property real dragX: 0
            property real dragY: 0
            // the rubber band: from the press until the release, over the base selection
            property bool bandOn: false
            property real bandX0: 0
            property real bandY0: 0
            property real bandX1: 0
            property real bandY1: 0
            property var bandBase: []
            // the slot the snapped drag is over: the dragged icon's own cell, not the pointer's
            readonly property int hoverIndex: {
                if (!board.dragging || DesktopIcons.freeMode)
                    return -1;
                const i = DesktopIcons.displayed.findIndex(e => DesktopIcons.selected.includes(e.name));
                if (i < 0)
                    return board.gridIndexAt(board.dragX, board.dragY);
                const p = board.iconPos(i);
                return board.gridIndexAt(p.x + board.dragDxFor(i) + board.cell / 2, p.y + board.dragDyFor(i) + board.cell / 2);
            }
            property var tagItems: []
            // where the pointer lands on this layer: the cells, the icon field (drag-select,
            // click-away, the desktop menu), the open menu (the whole layer), the Notice
            readonly property var maskItems: tagItems.concat([gridArea], menu.visible ? [board] : [], notice.shown ? [notice] : [])
            readonly property var byName: ({})

            function slotX(i) { return board.edgeGap + Math.floor(i / board.maxRows) * board.cell; }
            function slotY(i) { return board.topGap + (i % board.maxRows) * board.cell; }
            function gridIndexAt(x, y) {
                const col = Math.max(0, Math.min(board.maxCols - 1, Math.floor((x - board.edgeGap) / board.cell)));
                const row = Math.max(0, Math.min(board.maxRows - 1, Math.floor((y - board.topGap) / board.cell)));
                return col * board.maxRows + row;
            }

            // ---- free mode: a saved place is a fraction of the screen, so it lands in the
            //      same spot at any resolution; an icon with no place takes the first grid
            //      slot no earlier icon sits on, so switching modes in keeps the arrangement
            function clampPos(x, y) {
                return { "x": Math.max(board.edgeGap, Math.min(x, Math.max(board.edgeGap, board.width - board.edgeGap - board.cell))),
                         "y": Math.max(board.topGap, Math.min(y, Math.max(board.topGap, board.height - board.bottomClear - board.cell))) };
            }
            function firstFreeSlot(taken) {
                for (let col = 0; col < board.maxCols; col++)
                    for (let row = 0; row < board.maxRows; row++) {
                        const p = { "x": board.slotX(col * board.maxRows + row), "y": board.slotY(col * board.maxRows + row) };
                        if (!taken.some(r => p.x < r.x + board.cell && r.x < p.x + board.cell && p.y < r.y + board.cell && r.y < p.y + board.cell))
                            return board.clampPos(p.x, p.y);
                    }
                return board.clampPos(board.slotX(taken.length), board.slotY(taken.length));
            }
            function computeFreePos() {
                const out = [];
                DesktopIcons.displayed.forEach(e => {
                    const pl = DesktopIcons.freePlaces[e.name];
                    out.push(Array.isArray(pl) ? board.clampPos(pl[0] * board.width, pl[1] * board.height) : board.firstFreeSlot(out));
                });
                return out;
            }
            // where icon i sits: its grid slot, or its free place in free mode
            function iconPos(i) {
                return DesktopIcons.freeMode ? (board.freePos[i] ?? { "x": board.slotX(i), "y": board.slotY(i) }) : { "x": board.slotX(i), "y": board.slotY(i) };
            }
            // the icon field in free mode runs out to the furthest icon, plus a spare cell,
            // capped as the grid's field is (one spare column past the last icon)
            function fieldWidth() {
                let right = board.edgeGap;
                for (let i = 0; i < DesktopIcons.displayed.length; i++)
                    right = Math.max(right, board.iconPos(i).x + board.cell);
                return Math.min(board.width - board.edgeGap - Tacit.space.xl, right - board.edgeGap + board.cell);
            }
            // ---- snap dragging: in the grid a drag does not follow the pointer pixel by
            //      pixel; the dragged icons step from slot to slot (their delta quantised
            //      to whole cells), so they sit only at particular positions while it lasts
            function snappedDelta(base, d, origin) {
                return Math.round((base + d - origin) / board.cell) * board.cell + origin - base;
            }
            function dragDxFor(i) {
                return DesktopIcons.freeMode ? board.dragDx : board.snappedDelta(board.iconPos(i).x, board.dragDx, board.edgeGap);
            }
            function dragDyFor(i) {
                return DesktopIcons.freeMode ? board.dragDy : board.snappedDelta(board.iconPos(i).y, board.dragDy, board.topGap);
            }
            function fieldHeight() {
                let bottom = board.topGap;
                for (let i = 0; i < DesktopIcons.displayed.length; i++)
                    bottom = Math.max(bottom, board.iconPos(i).y + board.cell);
                return Math.min(Math.max(0, board.height - board.topGap - board.bottomClear), bottom - board.topGap + board.cell);
            }

            function register(name, tag) {
                board.byName[name] = tag;
                board.tagItems = board.tagItems.concat([tag]);
            }
            function unregister(name, tag) {
                if (board.byName[name] === tag)
                    delete board.byName[name];
                board.tagItems = board.tagItems.filter(t => t !== tag);
            }

            // ---- a drag ends: in the grid the selection lands as a block at the drop slot;
            //      in free mode it lands where it lets go, saved as fractions of the screen
            function commitDrop() {
                console.log("DESKDBG commitDrop free=", DesktopIcons.freeMode, "hover=", board.hoverIndex, "dragX=", board.dragX, "dragY=", board.dragY, "dx=", board.dragDx, "dy=", board.dragDy, "sel=", JSON.stringify(DesktopIcons.selected), "order=", JSON.stringify(DesktopIcons.order));
                if (DesktopIcons.freeMode) {
                    const places = ({});
                    if (board.width > 0 && board.height > 0)
                        DesktopIcons.selected.forEach(n => {
                            const i = DesktopIcons.displayed.findIndex(e => e.name === n);
                            if (i < 0)
                                return;
                            const p = board.iconPos(i), at = board.clampPos(p.x + board.dragDx, p.y + board.dragDy);
                            places[n] = [at.x / board.width, at.y / board.height];
                        });
                    if (Object.keys(places).length > 0)
                        DesktopIcons.setFreePlaces(places);
                } else {
                    DesktopIcons.moveTo(DesktopIcons.selected, board.hoverIndex >= 0 ? board.hoverIndex : board.gridIndexAt(board.dragX, board.dragY));
                }
                board.dragging = false;
                board.dragDx = 0;
                board.dragDy = 0;
                board.dragX = 0;
                board.dragY = 0;
            }

            // ---- the icon field: takes the pointer only in the grid's columns
            // (one spare column past the last icon; in free mode out to the furthest
            // icon), so the rest of the wallpaper keeps its own clicks. Invisible;
            // the mask carries it.
            Item {
                id: gridArea
                x: board.edgeGap
                y: board.topGap
                width: DesktopIcons.freeMode ? board.fieldWidth() : Math.min(board.width - board.edgeGap - Tacit.space.xl, board.colsInUse * board.cell)
                height: DesktopIcons.freeMode ? board.fieldHeight() : Math.max(0, board.height - board.topGap - board.bottomClear)
                opacity: 0
            }

            // ---- empty-field pointer work: drag-select, click clears, right click is
            //      the desktop menu (the same GlobalStates the wallpaper's own area sets)
            MouseArea {
                id: boardMouse
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                enabled: !menu.visible
                property point pressAt
                property bool plain: true
                property bool moved: false
                onPressed: mouse => {
                    board.forceActiveFocus();
                    K.Kit.focusVisible = false;
                    if (mouse.button === Qt.RightButton) {
                        GlobalStates.desktopMenuScreen = win.screen;
                        GlobalStates.desktopMenuX = mouse.x;
                        GlobalStates.desktopMenuY = mouse.y;
                        GlobalStates.desktopMenuOpen = true;
                        return;
                    }
                    pressAt = Qt.point(mouse.x, mouse.y);
                    board.bandX0 = mouse.x;
                    board.bandY0 = mouse.y;
                    board.bandX1 = mouse.x;
                    board.bandY1 = mouse.y;
                    board.bandBase = DesktopIcons.selected.slice();
                    plain = !(mouse.modifiers & (Qt.ControlModifier | Qt.ShiftModifier));
                    moved = false;
                }
                onPositionChanged: mouse => {
                    if (!(pressedButtons & Qt.LeftButton))
                        return;
                    board.bandX1 = mouse.x;
                    board.bandY1 = mouse.y;
                    if (!moved && Math.hypot(mouse.x - pressAt.x, mouse.y - pressAt.y) <= Tacit.space.s)
                        return;
                    moved = true;
                    board.bandOn = true;
                    const x0 = Math.min(board.bandX0, board.bandX1), x1 = Math.max(board.bandX0, board.bandX1);
                    const y0 = Math.min(board.bandY0, board.bandY1), y1 = Math.max(board.bandY0, board.bandY1);
                    const hits = [];
                    DesktopIcons.displayed.forEach((e, i) => {
                        const p = board.iconPos(i);
                        if (p.x < x1 && p.x + board.cell > x0 && p.y < y1 && p.y + board.cell > y0)
                            hits.push(e.name);
                    });
                    DesktopIcons.selected = (mouse.modifiers & Qt.ControlModifier)
                        ? board.bandBase.concat(hits.filter(n => !board.bandBase.includes(n))) : hits;
                    if (hits.length > 0)
                        DesktopIcons.cursor = hits[hits.length - 1];
                }
                onReleased: mouse => {
                    if (mouse.button !== Qt.LeftButton)
                        return;
                    board.bandOn = false;
                    if (!moved && plain)
                        DesktopIcons.clear();
                }
                onCanceled: {
                    board.bandOn = false;
                    if (moved)
                        DesktopIcons.selected = board.bandBase;
                }
            }

            Rectangle {
                visible: board.bandOn
                x: Math.min(board.bandX0, board.bandX1)
                y: Math.min(board.bandY0, board.bandY1)
                width: Math.abs(board.bandX1 - board.bandX0)
                height: Math.abs(board.bandY1 - board.bandY0)
                radius: Tacit.radius.row
                color: Qt.alpha(Tacit.accent, 0.10)
                border.width: 1
                border.color: Qt.alpha(Tacit.accent, 0.55)
            }

            // the slot a drag would land in, ringed while it lasts (free mode has no slots)
            Rectangle {
                visible: board.hoverIndex >= 0 && !DesktopIcons.freeMode
                x: board.slotX(Math.max(0, board.hoverIndex))
                y: board.slotY(Math.max(0, board.hoverIndex))
                width: board.cell
                height: board.cell
                radius: Tacit.radius.panel
                color: "transparent"
                border.width: Tacit.state.focusRing
                border.color: Tacit.accent
            }

            // ---- the tag menu
            function openMenu(x, y) {
                const one = DesktopIcons.selected.length === 1;
                // the words are translated, so the pick goes by act
                const open = { "label": Translation.tr("Open"), "act": "open" };
                const trash = { "label": Translation.tr("Move to the trash"), "act": "trash" };
                menu.items = one ? [open, { "label": Translation.tr("Rename"), "act": "rename" }, trash] : [open, trash];
                menu.openAt(board, x, y);
                // A right click while the menu is open only moves it: no size or visibility changes, so it is put
                // back inside here as well.
                menu.keepInside();
            }
            K.Menu {
                id: menu
                // The menu is a window of its own over the board, and what hangs past the board's edge is cut.
                // Its size is only known once it opens (a closed popup is not laid out), so it moves back inside
                // then, while it is still fading in.
                function keepInside() {
                    const gap = Tacit.space.s;
                    menu.x = Math.max(gap, Math.min(menu.x, board.width - menu.width - gap));
                    menu.y = Math.max(gap, Math.min(menu.y, board.height - menu.height - gap));
                }
                onVisibleChanged: if (menu.visible) keepInside()
                onWidthChanged: keepInside()
                onHeightChanged: keepInside()
                onPicked: i => {
                    const w = menu.items[i].act;
                    if (w === "open") DesktopIcons.selected.forEach(n => DesktopIcons.open(n));
                    else if (w === "rename") DesktopIcons.editing = DesktopIcons.selected[0];
                    else DesktopIcons.trash(DesktopIcons.selected);
                }
                onClosed: if (DesktopIcons.editing === "") board.forceActiveFocus()
            }

            // ---- the keys
            function move(dx, dy) {
                const names = DesktopIcons.entries.map(e => e.name).filter(n => board.byName[n]);
                if (names.length === 0)
                    return;
                const from = board.byName[DesktopIcons.cursor];
                if (!from) {
                    DesktopIcons.selectOnly(names[0]);
                    return;
                }
                const c = from.mapToItem(board, from.width / 2, from.height / 2);
                let best = "", score = Infinity;
                for (const n of names) {
                    if (n === DesktopIcons.cursor)
                        continue;
                    const t = board.byName[n], p = t.mapToItem(board, t.width / 2, t.height / 2);
                    const along = (p.x - c.x) * dx + (p.y - c.y) * dy, across = Math.abs((p.x - c.x) * dy) + Math.abs((p.y - c.y) * dx);
                    if (along <= 0)
                        continue;
                    const s = along + 2 * across;
                    if (s < score) { score = s; best = n; }
                }
                if (best !== "")
                    DesktopIcons.selectOnly(best);
            }
            Keys.onPressed: event => {
                K.Kit.focusVisible = true;
                const ctrl = event.modifiers & Qt.ControlModifier;
                event.accepted = true;
                if (ctrl && event.key === Qt.Key_A) DesktopIcons.selectAll();
                else if (ctrl && event.key === Qt.Key_Z) DesktopIcons.undo();
                else if (event.key === Qt.Key_Escape) DesktopIcons.clear();
                else if (event.key === Qt.Key_Left) board.move(-1, 0);
                else if (event.key === Qt.Key_Right) board.move(1, 0);
                else if (event.key === Qt.Key_Up) board.move(0, -1);
                else if (event.key === Qt.Key_Down) board.move(0, 1);
                else if (event.key === Qt.Key_Home && DesktopIcons.entries.length > 0) DesktopIcons.selectOnly(DesktopIcons.entries[0].name);
                else if (event.key === Qt.Key_End && DesktopIcons.entries.length > 0) DesktopIcons.selectOnly(DesktopIcons.entries[DesktopIcons.entries.length - 1].name);
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) DesktopIcons.selected.forEach(n => DesktopIcons.open(n));
                else if (event.key === Qt.Key_F2 && DesktopIcons.selected.length === 1) DesktopIcons.editing = DesktopIcons.selected[0];
                else if (event.key === Qt.Key_Delete) DesktopIcons.trash(DesktopIcons.selected);
                else event.accepted = false;
            }

            // ---- a drop that lands on a cell is a drop on the desktop
            DropArea {
                anchors.fill: parent
                keys: ["text/uri-list"]
                onEntered: drag => { drag.accepted = drag.hasUrls; DesktopIcons.dropCount = drag.urls.length; }
                onExited: DesktopIcons.dropCount = 0
                onDropped: drop => {
                    drop.accept();
                    DesktopIcons.put(drop.urls ?? [], drop.keyboardModifiers, drop.source !== null);
                    DesktopIcons.dropCount = 0;
                }
            }

            // ---- the grid: every icon in its slot, in order
            Repeater {
                model: DesktopIcons.displayed
                DesktopFile {
                    required property var modelData
                    info: modelData
                    desk: board
                }
            }

            // ---- the cell a drop will land in
            Item {
                visible: DesktopIcons.dropShown
                x: DesktopIcons.freeMode ? board.firstFreeSlot(board.freePos).x : board.slotX(DesktopIcons.displayed.length)
                y: DesktopIcons.freeMode ? board.firstFreeSlot(board.freePos).y : board.slotY(DesktopIcons.displayed.length)
                width: board.cell
                height: board.cell

                Behavior on x { enabled: !board.dragging; Anim {} }
                Behavior on y { enabled: !board.dragging; Anim {} }

                DesktopTag {
                    anchors.fill: parent
                    ghost: true
                    name: DesktopIcons.dropCount === 1 ? Translation.tr("Put 1 file on the Desktop")
                        : Translation.tr("Put %1 files on the Desktop").arg(DesktopIcons.dropCount)
                }
            }

            DesktopNotice {
                id: notice
                anchors.bottomMargin: board.bottomClear + Tacit.space.l
                onActivated: DesktopIcons.undo()
            }
            Connections {
                target: DesktopIcons
                function onSaid(text, words) { notice.show(text, words); }
            }
        }
    }
}
