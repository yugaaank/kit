import QtQuick
Item {
    width: 256; height: 128
    property int step: 0
    Image {
        id: picture
        cache: false
        onStatusChanged: {
            if (status === Image.Error) Qt.exit(4)
            if (status === Image.Ready) {
                if (sourceSize.width !== 256 || sourceSize.height !== 128) Qt.exit(5)
                else Qt.callLater(() => stream.request("second", 256))
            }
        }
    }
    Native {
        id: stream
        onReady: (id, url) => {
            if (id !== "second") { Qt.exit(2); return; }
            if (step++ === 0) {
                if (!url) Qt.exit(3);
                else picture.source = url;
            } else {
                stream.prune([]);
                stream.stop();
                Qt.exit(url ? 6 : 0);
            }
        }
    }
    Component.onCompleted: stream.request("second", 256)
    Timer { running: true; interval: 2000; onTriggered: Qt.exit(7) }
}
