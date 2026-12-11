pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.tacit.card
import qs.modules.tacit.overlay
import qs.modules.ii.background.widgets

// A picture on the desktop: no ground of its own, the image cropped to fill the
// widget's corners. Dropping pictures adds them (several at once welcome);
// they then cycle with a fade, and the widget fits itself to a new picture's
// proportions when one lands. Corner, size and removal live in the right-click menu.
AbstractBackgroundWidget {
    id: root

    // which picture slot this instance is ("customImage", "customImage2", ...):
    // each slot has its own config entry, pictures, place and size
    property string slotName: "customImage"
    configEntryName: slotName
    smallSize: 160
    hoverEnabled: true
    hasRemovePicture: true

    // picture presets: designed aspect boxes (the corner grip still drags free
    // between them and snaps its width to the nearest)
    sizePresetNames: [Translation.tr("Square"), Translation.tr("Landscape"), Translation.tr("Portrait"), Translation.tr("Wide")]
    sizePresetGlyphs: ["stop", "aspect_ratio", "smartphone", "monitor"]
    function sizePresetWidth(index) {
        return [160, 320, 240, 384][index] ?? 0
    }
    function sizePresetHeight(index) {
        return [160, 240, 320, 216][index] ?? 0
    }

    readonly property var imageList: {
        root.configRevision
        const stored = root.configEntry?.paths ?? []
        if (stored.length > 0) return stored
        const legacy = root.configEntry?.path ?? ""
        return legacy !== "" ? [legacy] : []
    }
    property int currentIndex: 0
    readonly property string currentPath: root.imageList[Math.min(root.currentIndex, Math.max(0, root.imageList.length - 1))] ?? ""
    property real widgetSize: {
        root.configRevision
        return root.configEntry?.size ?? 200
    }
    property real imageAspect: 0
    property bool fitOnReady: false
    property bool dropHover: false
    property bool useA: true

    implicitWidth: root.widgetSize
    implicitHeight: root.imageAspect > 0 ? widgetSize / root.imageAspect : widgetSize

    // the first dropped files that are pictures, added to the list (never replacing)
    function setPictures(urls) {
        var accepted = ["png","jpg","jpeg","webp","avif","bmp","gif","tiff","tif"]
        var fresh = []
        for (var i = 0; i < urls.length; i++) {
            var cleanPath = urls[i].toString().replace(/^file:\/\//, "")
            var ext = cleanPath.split(".").pop().toLowerCase()
            if (accepted.indexOf(ext) !== -1) fresh.push(cleanPath)
        }
        if (fresh.length === 0 || !root.configEntry) return
        // before the write: a cached picture can become Ready synchronously
        // during it, and the probe must already know to fit itself
        root.fitOnReady = true
        root.currentIndex = root.imageList.length
        root.writeInstanceField("paths", root.imageList.concat(fresh))
        root.bumpConfig()
        // flush now: the paths are a plain-object mutation the debounced write
        // would carry later, and a file reload landing first would revert them
        Config.writeNow()
    }

    function removeCurrentPicture() {
        if (!root.configEntry) return
        const list = root.imageList.slice()
        if (list.length === 0) return
        const idx = Math.min(root.currentIndex, list.length - 1)
        list.splice(idx, 1)
        root.writeInstanceField("paths", list)
        if (list.length === 0) root.writeInstanceField("path", "")
        root.currentIndex = Math.min(idx, Math.max(0, list.length - 1))
        root.bumpConfig()
        Config.writeNow()
    }

    // size the widget to the shown picture's proportions at its current width;
    // a size the user picked (preset or grip) wins over a drop's fit
    function fitImage(force) {
        if (root.imageAspect <= 0) return
        if (!force && root.explicitWidth > 0) return
        const w = Math.max(root.widgetSize, Math.round(root.width))
        root.commitSize(w, Math.max(80, Math.round(w / root.imageAspect)))
    }
    function resetSize() {
        root.fitImage(true)
    }

    // the shown picture's shape, read small first (as the wallpaper preview does)
    Image {
        id: probe
        visible: false
        asynchronous: true
        sourceSize: Qt.size(64, 64)
        source: root.currentPath !== "" ? FileUtils.fileUrl(root.currentPath) : ""
        onStatusChanged: {
            if (status !== Image.Ready || implicitHeight <= 0) return
            root.imageAspect = implicitWidth / implicitHeight
            if (root.fitOnReady) {
                root.fitOnReady = false
                Qt.callLater(() => root.fitImage(false))
            }
        }
    }

    // two pictures fading through each other, so cycling never flashes empty
    TacitPicture {
        id: picA
        anchors.fill: parent
        radius: root.cornerRadius
        opacity: root.useA ? 1 : 0
        cache: false
        source: ""
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
        Component.onCompleted: source = root.currentPath
    }
    TacitPicture {
        id: picB
        anchors.fill: parent
        radius: root.cornerRadius
        opacity: root.useA ? 0 : 1
        cache: false
        source: ""
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
    }
    Connections {
        target: root
        function onCurrentPathChanged() {
            if (root.currentPath.length === 0) return
            const into = root.useA ? picB : picA
            const was = root.useA
            into.source = root.currentPath
            root.useA = !was
        }
    }
    Timer {
        interval: 6000
        running: root.imageList.length > 1 && !root.dragging && !root.resizing && root.visible
        repeat: true
        onTriggered: root.currentIndex = (root.currentIndex + 1) % root.imageList.length
    }

    // shown only while there is no picture to show
    Rectangle {
        anchors.fill: parent
        radius: root.cornerRadius
        visible: root.imageList.length === 0
        color: ColorUtils.transparentize(Appearance.m3colors.m3onSurface, root.dropHover ? 0.86 : 0.93)
        Column {
            anchors.centerIn: parent
            spacing: 6
            MaterialSymbol {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.dropHover ? "download" : "add_photo_alternate"
                iconSize: 28
                color: root.dropHover ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
            }
            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Translation.tr("Drop pictures here")
                font.pixelSize: 13
                color: Appearance.colors.colSubtext
            }
        }
    }

    DropArea {
        anchors.fill: parent
        keys: ["text/uri-list"]
        onEntered: (drag) => {
            drag.accept(Qt.CopyAction)
            root.dropHover = true
        }
        onExited: {
            root.dropHover = false
        }
        onDropped: (drop) => {
            if (drop.hasUrls && drop.urls.length > 0)
                root.setPictures(drop.urls)
            root.dropHover = false
        }
    }

    // the close button, floating on the picture on hover (as WidgetCard's does)
    Row {
        anchors {
            top: parent.top
            right: parent.right
            margins: 10
        }
        spacing: 4
        opacity: (root.containsMouse || root.dragging) ? 1 : 0
        visible: opacity > 0
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
        OverlayRoundButton {
            glyph: "close"
            onClicked: root.removeWidget()
        }
    }
}
