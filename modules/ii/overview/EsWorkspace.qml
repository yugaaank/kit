pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.functions
import QtQuick

// Miniatures retain their spatial layout. The selected desktop spreads out.
Item {
    id: desktop
    required property Item host
    required property var workspace
    property bool miniature: false
    readonly property var entries: WM.windowList.filter(w => w.workspaceId === workspace?.id)
    clip: true

    readonly property var outputGeometry: host.output?.geometry
    readonly property real sx: width / (outputGeometry?.width || host.screen.width)
    readonly property real sy: height / (outputGeometry?.height || host.screen.height)
    readonly property var origins: entries.map(win => {
        const f = win.targetRect?.width > 1 && win.targetRect.height > 1 ? win.targetRect : win.rect;
        if (!(f?.width > 1 && f.height > 1)) {
            const w = desktop.width * 0.6;
            return {x: (desktop.width - w) / 2, y: (desktop.height - w / 1.6) / 2, width: w, height: w / 1.6};
        }
        return {x: (f.x - (desktop.outputGeometry?.x ?? 0)) * desktop.sx,
                y: (f.y - (desktop.outputGeometry?.y ?? 0)) * desktop.sy,
                width: f.width * desktop.sx, height: f.height * desktop.sy};
    })

    // Fit every row at one common scale. A small window remains small
    // even when it has an entire row to itself.
    function spread(items, aw, ah, gap) {
        const n = items.length;
        if (!n || aw <= 0 || ah <= 0) return [];
        const windows = items.map((f, index) => ({
            index, width: f.width, height: f.height,
            cx: f.x + f.width / 2, cy: f.y + f.height / 2
        }));
        windows.sort((a,b) => a.cy - b.cy || a.cx - b.cx || a.index - b.index);
        let bestScale = 0, bestRows = [], bestGap = 0, bestHeight = 0;
        for (let count = 1; count <= n; ++count) {
            const spacing = Math.min(gap, ah / (2 * count), aw / (2 * Math.ceil(n / count)));
            const rows = [];
            let factor = 1, totalHeight = 0;
            for (let r = 0; r < count; ++r) {
                const row = windows.slice(Math.round(r*n/count), Math.round((r+1)*n/count));
                const width = row.reduce((sum,w) => sum + w.width, 0);
                const height = row.reduce((max,w) => Math.max(max, w.height), 0);
                factor = Math.min(factor, (aw - (row.length - 1) * spacing) / width);
                totalHeight += height;
                rows.push({row, width, height});
            }
            factor = Math.min(factor, (ah - (count - 1) * spacing) / totalHeight);
            if (factor > bestScale) {
                bestScale = factor;
                bestRows = rows;
                bestGap = spacing;
                bestHeight = factor * totalHeight + (count - 1) * spacing;
                if (factor === 1) break;
            }
        }
        const boxes = [];
        let y = (ah - bestHeight) / 2;
        for (const line of bestRows) {
            line.row.sort((a,b) => a.cx - b.cx || a.index - b.index);
            let x = (aw - line.width * bestScale - (line.row.length - 1) * bestGap) / 2;
            for (const w of line.row) {
                boxes[w.index] = {x, y: y + (line.height - w.height) * bestScale / 2, factor: bestScale};
                x += w.width * bestScale + bestGap;
            }
            y += line.height * bestScale + bestGap;
        }
        return boxes;
    }
    readonly property var targets: miniature ? [] : spread(origins, host.areaWidth, host.areaHeight, host.gap)

    Image {
        anchors.fill: parent
        visible: desktop.miniature
        source: desktop.miniature ? desktop.host.wallpaper : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        sourceSize.width: 480
    }
    Rectangle {
        anchors.fill: parent
        visible: desktop.miniature
        color: ColorUtils.applyAlpha(Appearance.colors.colLayer0Base, 0.133)
    }
    Repeater {
        model: desktop.entries.length
        delegate: Rectangle {
            id: tile
            required property int index
            readonly property var win: desktop.entries[index]
            readonly property var origin: desktop.origins[index]
            readonly property var target: desktop.targets[index]
            readonly property real motion: target ? desktop.host.progress : 0
            readonly property real startX: origin?.x ?? 0
            readonly property real startY: origin?.y ?? 0
            width: origin?.width ?? 0
            height: origin?.height ?? 0
            transformOrigin: Item.TopLeft
            scale: target ? 1 + (target.factor - 1) * motion : 1
            x: target ? startX + (2 * desktop.host.gap + target.x - startX) * motion : startX
            y: target ? startY + (desktop.host.topInset + target.y - startY) * motion : startY
            z: win?.focused ? 3 : win?.mode === "floating" ? 2 : 1
            opacity: desktop.host.dragging && desktop.host.grabbed?.id === win?.id ? 0.28 : win?.minimized ? 0.48 : 1
            color: Appearance.colors.colLayer1
            clip: true
            Text {
                anchors.centerIn: parent
                width: parent.width * 0.9
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                textFormat: Text.PlainText
                visible: !desktop.miniature && tile.front === null
                color: Tacit.inkMain
                font.pixelSize: 16
                text: tile.win?.title || tile.win?.appId || ""
            }
            // Decode into the hidden image. Only a complete frame can
            // replace the current one, even if capture skips a refresh.
            property Image front: null
            readonly property var windowId: win?.id
            readonly property string captureKey: win?.captureId ?? ""
            readonly property string incoming: desktop.host.frames[captureKey] ?? ""
            onCaptureKeyChanged: {
                front = null;
                Qt.callLater(stageFrame);
            }
            onWindowIdChanged: {
                front = null;
                Qt.callLater(stageFrame);
            }
            onIncomingChanged: Qt.callLater(stageFrame)
            function stageFrame() {
                if (!incoming || windowId === undefined) return;
                const next = front === first ? second : first;
                next.source = incoming;
                if (next.status === Image.Ready) front = next;
            }
            Image {
                id: first
                anchors.fill: parent
                cache: false
                asynchronous: !tile.incoming.startsWith("image://espreview/")
                smooth: true
                mipmap: desktop.miniature || (tile.target?.factor ?? 1) < 0.68
                visible: tile.front === first
                onStatusChanged: if (status === Image.Ready && source.toString() === tile.incoming) tile.front = first
            }
            Image {
                id: second
                anchors.fill: parent
                cache: false
                asynchronous: !tile.incoming.startsWith("image://espreview/")
                smooth: true
                mipmap: desktop.miniature || (tile.target?.factor ?? 1) < 0.68
                visible: tile.front === second
                onStatusChanged: if (status === Image.Ready && source.toString() === tile.incoming) tile.front = second
            }
            Rectangle {
                anchors.fill: parent
                color: "transparent"
                border.width: hit.containsMouse && !desktop.miniature ? 3 : 1
                border.color: hit.containsMouse
                    ? Appearance.colors.colPrimary
                    : ColorUtils.transparentize(Appearance.colors.colOnLayer1, 0.733)
            }
            EsWindowInput {
                id: hit
                host: desktop.host
                entry: tile.win
                miniature: desktop.miniature
                anchors.fill: parent
            }
        }
    }
}
