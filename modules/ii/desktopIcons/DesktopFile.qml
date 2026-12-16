import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import Tacit.Kit as K

/**
 * One Desktop file in its cell: a press selects (Ctrl adds, Shift extends), a drag moves
 * the selection (in the grid the dragged cells step slot to slot while it lasts and letting
 * go reorders it; in free mode they follow freely and land where they let go), a double click opens,
 * a right click opens the tag's menu. The cell's place comes from the board (iconPos: its
 * slot in the order, animated like Ambxst's, or its saved free place).
 */
Item {
    id: entry
    required property var info          // DesktopIcons.displayed[i]
    required property Item desk         // the board: slots, drag, menu, registry
    required property int index         // this cell's place in the grid order
    readonly property string name: info.name
    width: desk.cell
    height: desk.cell
    x: desk.iconPos(index).x
    y: desk.iconPos(index).y

    Behavior on x { enabled: !entry.desk.dragging; Anim {} }
    Behavior on y { enabled: !entry.desk.dragging; Anim {} }

    DesktopTag {
        id: tag
        anchors.fill: parent
        name: entry.name
        label: entry.info.label ?? ""
        glyph: entry.info.glyph
        icon: entry.info.icon ?? ""
        picture: entry.info.picture
        selected: DesktopIcons.selected.includes(entry.name)
        hovered: area.containsMouse && !entry.desk.dragging
        editing: DesktopIcons.editing === entry.name
        ring: DesktopIcons.cursor === entry.name
        nameTaken: n => DesktopIcons.nameTaken(n, entry.name)
        z: entry.desk.dragging && selected ? 10 : 0
        transform: Translate { x: entry.desk.dragging && tag.selected ? entry.desk.dragDxFor(entry.index) : 0; y: entry.desk.dragging && tag.selected ? entry.desk.dragDyFor(entry.index) : 0 }
        onRenamed: to => { DesktopIcons.rename(entry.name, to); entry.desk.forceActiveFocus(); }
        onEditDone: { DesktopIcons.editing = ""; entry.desk.forceActiveFocus(); }
        Component.onCompleted: entry.desk.register(entry.name, tag)
        Component.onDestruction: entry.desk.unregister(entry.name, tag)

        MouseArea {
            id: area
            anchors.fill: parent
            enabled: !tag.editing
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            property point pressAt
            property bool wasSelected: false
            property bool plain: true
            onPressed: mouse => {
                entry.desk.forceActiveFocus();
                K.Kit.focusVisible = false;
                if (mouse.button === Qt.RightButton) {
                    if (!tag.selected)
                        DesktopIcons.selectOnly(entry.name);
                    const p = area.mapToItem(entry.desk, mouse.x, mouse.y);
                    entry.desk.openMenu(p.x, p.y);
                    return;
                }
                pressAt = area.mapToItem(entry.desk, mouse.x, mouse.y);
                entry.desk.dragX = pressAt.x;
                entry.desk.dragY = pressAt.y;
                wasSelected = tag.selected;
                plain = !(mouse.modifiers & (Qt.ControlModifier | Qt.ShiftModifier));
                if (mouse.modifiers & Qt.ControlModifier)
                    DesktopIcons.toggle(entry.name);
                else if (mouse.modifiers & Qt.ShiftModifier)
                    DesktopIcons.extendTo(entry.name);
                else if (!tag.selected)
                    DesktopIcons.selectOnly(entry.name);
                else
                    DesktopIcons.cursor = entry.name;
            }
            onPositionChanged: mouse => {
                if (!(pressedButtons & Qt.LeftButton) || !tag.selected)
                    return;
                const p = area.mapToItem(entry.desk, mouse.x, mouse.y);
                entry.desk.dragX = p.x;
                entry.desk.dragY = p.y;
                if (!entry.desk.dragging && Math.hypot(p.x - pressAt.x, p.y - pressAt.y) > Tacit.space.s)
                    entry.desk.dragging = true;
                if (entry.desk.dragging) {
                    entry.desk.dragDx = p.x - pressAt.x;
                    entry.desk.dragDy = p.y - pressAt.y;
                }
            }
            onReleased: mouse => {
                if (entry.desk.dragging)
                    entry.desk.commitDrop();
                else if (plain && wasSelected && mouse.button === Qt.LeftButton)
                    DesktopIcons.selectOnly(entry.name);
            }
            onCanceled: entry.desk.dragging = false
            onDoubleClicked: mouse => { if (mouse.button === Qt.LeftButton) DesktopIcons.open(entry.name); }
        }
    }
}
