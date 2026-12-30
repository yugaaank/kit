import QtQuick
import Qt5Compat.GraphicalEffects
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

/**
 * The wallpaper selector (SUPER+,): a strip docked into the bottom edge, and behind it the
 * whole screen showing the picture pointed at. Enter or a click keeps it;
 * Esc, or a click outside the strip, puts back what you had.
 * Dragging the picture on the screen moves the part of it that is shown (kept with the wallpaper, Wallpapers.setFocus).
 * Only pictures assigned to the active colour scheme are offered.
 * The palette's edge and shape (SearchWidget.qml) on a near-opaque ground, as WindowDialog.qml's
 * box: the picture behind changes and is often bright.
 */
Item {
    id: root
    signal closeRequested()

    property bool shown: false
    // Image.sourceSize is in device pixels, so a screen at 1.5x or 2x needs the picture decoded larger
    readonly property real pixelRatio: root.Window.window?.devicePixelRatio ?? 1
    property int pointed: 0
    property bool darkMode: Appearance.m3colors.darkmode
    property bool searching: false
    property string filter: ""
    readonly property var items: {
        const term = root.filter.toLowerCase();
        return Wallpapers.themedWallpapers.filter(path => path.split("/").pop().toLowerCase().includes(term));
    }
    readonly property string currentPath: root.items[root.pointed] ?? ""
    readonly property string previewSource: root.currentPath ? FileUtils.fileUrl(root.currentPath) : ""
    readonly property string pointedName: root.currentPath.split("/").pop()
    property real panX: 0.5
    property real panY: 0.5
    function storedFocus() {
        return root.currentPath.length > 0 ? Wallpapers.focusFor(root.currentPath) : Qt.point(0.5, 0.5);
    }
    onCurrentPathChanged: {
        root.panX = root.storedFocus().x;
        root.panY = root.storedFocus().y;
    }
    readonly property string wallpaperNow: Config.options.background.wallpaperPath ?? ""

    function selectCurrent() {
        root.pointed = Math.max(0, root.items.indexOf(root.wallpaperNow));
        if (root.items.length) list.positionViewAtIndex(root.pointed, ListView.Contain);
    }
    onItemsChanged: Qt.callLater(root.selectCurrent)
    Component.onCompleted: {
        root.selectCurrent();
        strip.forceActiveFocus();
    }


    // A tile sliding under a resting pointer (the keys scrolled the strip, or it just opened) also
    // sends enter, and would take the pointing from the keys. Only a pointer that moved, seen in
    // the strip's own coordinates, points; the first sighting only notes where it is.
    property point pointerAt: Qt.point(-1, -1)
    function pointerMoved(area) {
        const p = area.mapToItem(strip, area.mouseX, area.mouseY);
        const moved = root.pointerAt.x >= 0 && (p.x !== root.pointerAt.x || p.y !== root.pointerAt.y);
        root.pointerAt = p;
        return moved;
    }

    function move(delta) {
        if (root.items.length === 0)
            return;
        root.pointed = Math.max(0, Math.min(root.items.length - 1, root.pointed + delta));
        list.positionViewAtIndex(root.pointed, ListView.Contain);
    }
    function shuffle() {
        if (root.items.length > 1)
            root.pointed = Math.floor(Math.random() * root.items.length);
        list.positionViewAtIndex(root.pointed, ListView.Center);
    }
    function keep() {
        const path = root.currentPath;
        if (!path) return;
        if (GlobalStates.wallpaperSelectorTarget === "lockWall") {
            // the old settings panel's "lock screen wallpaper" choice
            Wallpapers.select(path, root.darkMode, finalPath => Config.options.background.lockWall = finalPath);
            GlobalStates.wallpaperSelectorTarget = "wallpaper";
        } else {
            const was = root.storedFocus();
            if (Math.abs(root.panX - was.x) > 0.001 || Math.abs(root.panY - was.y) > 0.001)
                Wallpapers.setFocus(path, root.panX, root.panY);
            Wallpapers.select(path, root.darkMode);
        }
        // The full-screen picture is a preview, not a second wallpaper source. The async
        // selection below will apply the chosen path, while this removes any older preview now.
        Wallpapers.stopPreview();
        root.closeRequested();
    }

    // ------------------------------------------------------------------ the screen shows the picture
    Item {
        id: curtain
        anchors.fill: parent
        opacity: root.shown ? 1 : 0
        scale: root.shown ? 1 : 1.03
        Behavior on scale {
            NumberAnimation { duration: Appearance.animationCurves.expressiveSlowSpatialDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.animationCurves.expressiveSlowSpatial }
        }
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
        Rectangle {
            anchors.fill: parent
            color: Appearance.m3colors.m3background
        }
        // two pictures, the new one fading in over the last, so moving along never flashes empty
        property bool useA: true
        // a picture covering the screen, moved inside it to show the chosen part (WallpaperImage.qml does the same
        // for the desktop); the shape is read from a tiny copy first so the real one is decoded at the covering size
        component PanPic: Item {
            id: pane
            property string src: ""
            property real fx: 0.5
            property real fy: 0.5
            readonly property alias status: img.status
            readonly property real coverW: img.width
            readonly property real coverH: img.height
            anchors.fill: parent
            clip: true
            Image {
                id: probe
                visible: false
                asynchronous: true
                source: pane.src
                sourceSize: Qt.size(64, 64)
            }
            Image {
                id: img
                readonly property real aspect: probe.status === Image.Ready && probe.implicitHeight > 0 ? probe.implicitWidth / probe.implicitHeight : 0
                readonly property bool wide: img.aspect > root.width / root.height
                asynchronous: true
                source: img.aspect > 0 ? pane.src : ""
                sourceSize: Qt.size(Math.ceil(width * root.pixelRatio), Math.ceil(height * root.pixelRatio))
                width: img.wide ? root.height * img.aspect : root.width
                height: img.aspect <= 0 ? root.height : img.wide ? root.height : root.width / img.aspect
                x: -(width - root.width) * pane.fx
                y: -(height - root.height) * pane.fy
            }
        }
        PanPic {
            id: picA
            opacity: curtain.useA ? 1 : 0
            Behavior on opacity {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }
            onStatusChanged: if (status === Image.Ready && !curtain.useA && src === root.previewSource) curtain.useA = true
        }
        PanPic {
            id: picB
            opacity: curtain.useA ? 0 : 1
            Behavior on opacity {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }
            onStatusChanged: if (status === Image.Ready && curtain.useA && src === root.previewSource) curtain.useA = false
        }
        Connections {
            target: root
            function onPreviewSourceChanged() {
                if (root.previewSource.length === 0)
                    return;
                const into = curtain.useA ? picB : picA;
                into.fx = root.storedFocus().x;
                into.fy = root.storedFocus().y;
                into.src = root.previewSource;
                // stepping back to the picture the idle one still holds loads nothing, so no status change comes
                if (into.status === Image.Ready)
                    curtain.useA = into === picA;
            }
        }
        Component.onCompleted: {
            picA.fx = root.storedFocus().x;
            picA.fy = root.storedFocus().y;
            picA.src = root.previewSource;
        }
        // a click outside the strip puts back what you had; a drag moves the picture instead
        MouseArea {
            id: dragArea
            property real downX: 0
            property real downY: 0
            property real fx0: 0.5
            property real fy0: 0.5
            property bool moved: false
            anchors.fill: parent
            cursorShape: dragArea.pressed && dragArea.moved ? Qt.ClosedHandCursor : Qt.ArrowCursor
            onPressed: mouse => {
                dragArea.downX = mouse.x;
                dragArea.downY = mouse.y;
                dragArea.fx0 = root.panX;
                dragArea.fy0 = root.panY;
                dragArea.moved = false;
            }
            onPositionChanged: mouse => {
                if (!dragArea.pressed || root.currentPath.length === 0)
                    return;
                if (!dragArea.moved && Math.hypot(mouse.x - dragArea.downX, mouse.y - dragArea.downY) < 6)
                    return;
                dragArea.moved = true;
                const pane = curtain.useA ? picA : picB;
                const spanX = pane.coverW - root.width;
                const spanY = pane.coverH - root.height;
                // the picture follows the pointer, so the part shown moves the other way
                if (spanX > 1)
                    root.panX = Math.max(0, Math.min(1, dragArea.fx0 - (mouse.x - dragArea.downX) / spanX));
                if (spanY > 1)
                    root.panY = Math.max(0, Math.min(1, dragArea.fy0 - (mouse.y - dragArea.downY) / spanY));
                pane.fx = root.panX;
                pane.fy = root.panY;
            }
            onClicked: if (!dragArea.moved) root.closeRequested()
        }
    }

    // ------------------------------------------------------------------ the strip
    Item {
        id: strip
        readonly property real fillet: 12
        readonly property real fullWidth: Math.min(1180, root.width - 96)
        readonly property real fullHeight: 214
        // Grows out of the bottom edge the way the notch opens out of the top one
        // (IslandContent.qml:153-158): the expressive spatial spring to open, the notch's close
        // curve to fold back. The content is laid out at full size and uncovered as it grows.
        width: root.shown ? strip.fullWidth : 360
        height: root.shown ? strip.fullHeight : 0
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        focus: true
        readonly property int duration: root.shown ? Appearance.animationCurves.expressiveDefaultSpatialDuration : 450
        readonly property list<real> curve: root.shown ? Appearance.animationCurves.expressiveDefaultSpatial : Appearance.animationCurves.emphasizedDecel
        Behavior on width {
            NumberAnimation { duration: strip.duration; easing.type: Easing.BezierSpline; easing.bezierCurve: strip.curve }
        }
        Behavior on height {
            NumberAnimation { duration: strip.duration; easing.type: Easing.BezierSpline; easing.bezierCurve: strip.curve }
        }

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                if (root.searching) {
                    root.searching = false;
                    searchField.clear();
                } else {
                    root.closeRequested();
                }
            } else if (event.key === Qt.Key_Left) {
                root.move(-1);
            } else if (event.key === Qt.Key_Right) {
                root.move(1);
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                root.keep();
            } else if (event.text.length === 1 && event.text.trim().length === 1 && !(event.modifiers & Qt.ControlModifier)) {
                root.searching = true;
                searchField.text = event.text;
                searchField.forceActiveFocus();
            } else {
                return;
            }
            event.accepted = true;
        }

        MouseArea {   // the strip keeps its clicks off the curtain
            anchors.fill: parent
            // a mouse wheel notch is 120; a touchpad sends many small ones, a step for each 120
            property real wheelSum: 0
            onWheel: wheel => {
                wheelSum -= wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : wheel.angleDelta.x;
                const steps = Math.trunc(wheelSum / 120);
                if (steps !== 0) {
                    wheelSum -= steps * 120;
                    root.move(steps);
                }
            }
        }

        DockedRect {
            anchors.fill: parent
            edge: "bottom"
            cornerRadius: Appearance.rounding.verylarge
            fillet: strip.fillet
            color: ColorUtils.transparentize(Appearance.m3colors.m3surfaceContainer, Appearance.glassLook === "solid" ? 0 : 0.04)
        }

        Item {
            id: clipper
            anchors.fill: parent
            clip: true
        Item {
            id: body
            width: strip.fullWidth
            height: strip.fullHeight
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            opacity: root.shown ? 1 : 0
            Behavior on opacity {
                SequentialAnimation {
                    PauseAnimation { duration: root.shown ? 120 : 0 }
                    NumberAnimation { duration: Appearance.animationCurves.expressiveEffectsDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.animationCurves.expressiveEffects }
                }
            }

        StyledText {
            x: 24
            y: 16
            height: 26
            width: Math.max(0, actions.x - x - 16)
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            text: MaterialThemeLoader.presetName
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: Font.DemiBold
            color: Tacit.inkMain
        }

        Row {
            id: actions
            anchors.right: parent.right
            anchors.rightMargin: 22
            y: 16
            height: 26
            spacing: 16
            StyledText {
                visible: !root.searching
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, 420)
                elide: Text.ElideMiddle
                text: root.pointedName
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colSubtext
            }
            ToolbarTextField {
                id: searchField
                visible: root.searching
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: 300
                implicitHeight: 26
                padding: 0
                colBackground: "transparent"
                placeholderText: Translation.tr("Search by name")
                font.pixelSize: Appearance.font.pixelSize.smallie
                onTextChanged: root.filter = text
                onAccepted: strip.forceActiveFocus()
                Keys.onEscapePressed: {
                    root.searching = false;
                    searchField.clear();
                    strip.forceActiveFocus();
                }
            }
            Repeater {
                model: [
                    { "glyph": "search", "run": () => { root.searching = !root.searching; if (root.searching) searchField.forceActiveFocus(); else { searchField.clear(); strip.forceActiveFocus(); } } },
                    { "glyph": "shuffle", "run": () => root.shuffle() },
                    { "glyph": "palette", "run": () => Wallpapers.nextPreset() }
                ]
                MaterialSymbol {
                    id: act
                    required property var modelData
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.glyph
                    iconSize: 20
                    color: actArea.containsMouse ? Appearance.colors.colOnLayer0 : Appearance.colors.colSubtext
                    MouseArea {
                        id: actArea
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: act.modelData.run()
                    }
                }
            }
        }

        // the pictures
        ListView {
            id: list
            x: 12
            y: 56
            width: strip.fullWidth - 24
            height: 124
            clip: true
            orientation: ListView.Horizontal
            spacing: 14
            leftMargin: 12
            rightMargin: 12
            model: root.items
            // tiles are reused and the next ones decoded ahead, so stepping and scrolling
            // never wait on a picture being made or read
            reuseItems: true
            cacheBuffer: Math.max(0, width * 1.5)
            boundsBehavior: Flickable.StopAtBounds
            delegate: Item {
                id: cell
                required property string modelData
                required property int index
                readonly property bool isPointed: cell.index === root.pointed
                width: 184
                height: 124
                // no staged arrival: a tile shows as soon as its picture is decoded
                Item {
                    id: frame
                    width: 184
                    height: 104
                    anchors.verticalCenter: parent.verticalCenter
                    scale: cell.isPointed ? 1.06 : 1
                    Behavior on scale {
                        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                    }
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -3
                        radius: Appearance.rounding.normal + 3
                        color: "transparent"
                        border.width: cell.isPointed ? 2 : 0
                        border.color: Appearance.colors.colPrimary
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: Appearance.rounding.normal
                        color: ColorUtils.transparentize(Appearance.m3colors.m3onSurface, 0.93)
                    }
                    ThumbnailImage {
                        anchors.fill: parent
                        // without this a thumbnail that was missing on first load stays
                        // failed in the pixmap cache even once it has been made
                        cache: false
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(368, 208)
                        sourcePath: cell.modelData
                        layer.enabled: true
                        layer.effect: OpacityMask {
                            maskSource: Rectangle {
                                width: frame.width
                                height: frame.height
                                radius: Appearance.rounding.normal
                            }
                        }
                    }
                    // the wallpaper you have now
                    Rectangle {
                        visible: cell.modelData === root.wallpaperNow
                        anchors.left: parent.left
                        anchors.bottom: parent.bottom
                        anchors.margins: 7
                        width: 22
                        height: 22
                        radius: 11
                        color: Appearance.colors.colPrimary
                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "check"
                            iconSize: 15
                            color: Appearance.colors.colOnPrimary
                        }
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: if (root.pointerMoved(this))
                        root.pointed = cell.index
                    onPositionChanged: if (root.pointerMoved(this))
                        root.pointed = cell.index
                    onClicked: {
                        root.pointed = cell.index;
                        root.keep();
                    }
                }
            }
        }

        // nothing to show
        StyledText {
            visible: root.items.length === 0
            anchors.centerIn: list
            text: root.filter.length > 0 ? Translation.tr("No picture is called that") : Translation.tr("No wallpapers for this theme")
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colSubtext
        }

        StyledText {
            x: 24
            y: 186
            text: Translation.tr("Enter keeps it · Esc goes back · ← → to look through")
                + (root.currentPath.length > 0 ? " · " + Translation.tr("Drag the picture to choose the part") : "")
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colSubtext
        }
        }
        }
    }
}
