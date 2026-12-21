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
import qs.modules.ii.background.widgets.supershell

// A picture on the desktop: no ground of its own, the image cropped to fill the
// widget's corners. Dropping pictures adds them (several at once welcome);
// they then cycle with a fade. Corner, size and removal live in the right-click menu.
AbstractBackgroundWidget {
    id: root

    // which picture slot this instance is ("customImage", "customImage2", ...):
    // each slot has its own config entry, pictures, place and size
    property string slotName: "customImage"
    configEntryName: slotName
    hoverEnabled: true
    // same corner as the glass tiles (clock, toggles, levels)
    readonly property real picRadius: Math.min(SuperTheme.radiusWidget, width / 2, height / 2)
    hasRemovePicture: true

    // sizes are the shared Single/Double (one square module for every
    // widget); the picture crops to fill either box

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

    // the shown picture's shape, read small first (as the wallpaper preview does);
    // it sizes an untouched widget (no saved size) only — a picked size stands
    Image {
        id: probe
        visible: false
        asynchronous: true
        sourceSize: Qt.size(64, 64)
        source: root.currentPath !== "" ? FileUtils.fileUrl(root.currentPath) : ""
        onStatusChanged: {
            if (status !== Image.Ready || implicitHeight <= 0) return
            root.imageAspect = implicitWidth / implicitHeight
        }
    }

    // two pictures fading through each other, so cycling never flashes empty
    TacitPicture {
        id: picA
        anchors.fill: parent
        radius: root.picRadius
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
        radius: root.picRadius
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
        radius: root.picRadius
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
