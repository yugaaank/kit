import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.widgetCanvas
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.supershell

// Send files to a Tailscale peer by dropping them on its circle
// (supershell's DropZones, MIT): one 48 glass circle per online peer,
// dashed ring idle, solid ring and a sweep while sending, a white flash
// on drop. Dragging a file over a circle is how a peer is told, so this
// row is peek-only in spirit — it just sits on the desktop. With nobody
// online it keeps one faint send circle so it stays findable.
AbstractBackgroundWidget {
    id: root
    configEntryName: "taildrop"
    hoverEnabled: true

    implicitWidth: Taildrop.peers.length > 0 ? row.implicitWidth : 48
    implicitHeight: 48

    Component.onCompleted: Taildrop.refresh()

    Timer {
        interval: 30000
        running: root.visible
        repeat: true
        onTriggered: Taildrop.refresh()
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 12

        Repeater {
            model: Taildrop.peers

            Item {
                id: zoneItem
                required property var modelData
                implicitWidth: 48
                implicitHeight: 48

                DropZone {
                    desktopWidget: root
                    id: zone
                    anchors.fill: parent
                    icon: zoneItem.modelData.icon ?? "laptop"
                    name: zoneItem.modelData.name ?? ""
                    zoneState: zoneItem.flashing ? "done" : zoneItem.dragOver ? "hover" : "idle"
                    progress: Taildrop.sending && Taildrop.sendingTo === zoneItem.modelData.address
                        ? Math.max(0, Taildrop.progress) : -1
                    onFlashFinished: zoneItem.flashing = false
                }

                property bool dragOver: false
                property bool flashing: false

                Timer {
                    id: flashTimer
                    interval: 220
                    onTriggered: zoneItem.flashing = false
                }

                DropArea {
                    anchors.fill: parent
                    keys: ["text/uri-list"]
                    onEntered: drag => {
                        if (!drag.hasUrls || Taildrop.sending) {
                            drag.accepted = false;
                            return;
                        }
                        drag.accept(Qt.CopyAction);
                        zoneItem.dragOver = true;
                    }
                    onExited: zoneItem.dragOver = false
                    onDropped: drop => {
                        zoneItem.dragOver = false;
                        if (!drop.hasUrls || !Taildrop.send(zoneItem.modelData, drop.urls))
                            return;
                        drop.accept(Qt.CopyAction);
                        zoneItem.flashing = true;
                        flashTimer.restart();
                    }
                }

                PopupToolTip {
                    anchorEdges: Edges.Bottom
                    extraVisibleCondition: zone.hovered
                    text: zoneItem.modelData.name ?? ""
                }
            }
        }
    }

    DropZone {
        desktopWidget: root
        visible: Taildrop.peers.length === 0
        anchors.centerIn: parent
        width: 48
        height: 48
        icon: "send"
        opacity: 0.35
    }
}
