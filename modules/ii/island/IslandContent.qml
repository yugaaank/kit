pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

/**
 * The quiet notch, after boring.notch (ContentView.swift). One 34px header docked into the
 * top edge, the time always in its centre; a sheet opens under it.
 *
 *   rest    [art]  time · glyph  [spectrum]      wings only while playing
 *   peek    [icon + name]  time  [bar + %]       width only, 1.5-4s, then back
 *   hover   the sheet opens (0.3s dwell) and closes 100ms after the pointer leaves
 *   click   opens too; a click on a peek dismisses it
 *
 * The sheet OVERLAYS windows like a menu (no reflow, nothing moves under the pointer); the
 * reserve is the header alone. Shape first, content after.
 */
Item {
    id: root

    // boring.notch: minimumHoverDuration 0.3s opens (Constants.swift:79, openNotchOnHover
    // default true); leaving closes after 100ms (ContentView.swift handleHover). While open,
    // peeks do not touch the header (their sneak peek is suppressed when open).
    property bool open: false
    // No tabs: the notch decides. A drag over it, or files already parked, and the sheet IS the
    // shelf; empty the shelf and the next open is the player. The choice is made when the sheet
    // opens and stays until it closes, so clearing the shelf or a drag leaving never swaps the
    // content under the pointer.
    property bool dragOver: false
    property bool droppedThisDrag: false
    property string view: "home"
    // the recording's sheet (states/IslandRecord.qml): "choose" from Super+Shift+R, "saved" when one has just ended
    property string recordMode: "choose"
    property bool recordActed: false
    // A tile being dragged OUT of the shelf keeps the sheet open until the drag ends, and a
    // sheet opened for a drop on the desktop stays until the pointer has visited it.
    property bool rowDragging: false  // a recents row being dragged out
    // the key last pressed to open this sheet (IslandController.openRequested: "space", "media"): pressed again, it
    // puts the sheet away; however else the sheet closes, it is forgotten
    property string keySheet: ""

    // Keyboard: the selected row while the sheet was opened from a key. Up/Down move over
    // sessions then arrivals, Enter does what a click does, Esc closes. Focus is released
    // the moment the sheet closes, however it closes.
    property int selected: -1
    readonly property int rowCount: IslandController.openRecents.length
    // Which screen this notch is on, and whether the keyboard belongs to it: a key-driven open
    // is one sheet on one monitor, and only that one may take the keyboard or give it back.
    property ShellScreen screenData: null
    readonly property bool keyScreen: root.screenData === null
        || IslandController.keyboardScreen === ""
        || IslandController.keyboardScreen === root.screenData.name
    // Another screen just took the keyboard: this notch's key-driven sheet is not the one being
    // typed into any more, so it does not stay open behind it.
    onKeyScreenChanged: if (!root.keyScreen && root.open && (root.view === "address" || root.view === "record")) root.open = false;
    // Locking destroys this notch with the sheet still up; an unplugged screen
    // does the same to the keyboard flag: the notch that comes back would take the keys on a hover.
    Component.onDestruction: {
        if (root.open && root.keyScreen)
            IslandController.keyboard = false;
    }
    onOpenChanged: {
        root.addressFollow();
        if (!root.open) {
            root.selected = -1;
            root.keySheet = "";
            if (root.keyScreen)
                IslandController.keyboard = false;
            // the card went unused: it folds away into a line
            if (root.view === "record" && root.recordMode === "saved" && !root.recordActed && root.keyScreen) {
                const dir = Persistent.states.record.file.replace(/\/[^\/]*$/, "").replace(/^.*\//, "");
                IslandController.request("recordSaved", { "text": `Recording saved · in ${dir}`, "icon": "movie" }, 60);
            }
        } else if (IslandController.keyboard && root.view !== "address") {
            root.selected = root.nextRow(-1, 1);
            root.forceActiveFocus();
        }
    }
    focus: IslandController.keyboard && root.open
    Keys.onPressed: event => {
        if (!IslandController.keyboard || !root.open)
            return;
        // Ask owns its own navigation keys, so the row handling below must stay out of its
        // way - but Escape has to work wherever focus sits inside the sheet (a question
        // card's own text field, for one), or the sheet cannot be closed at all. So does the
        // browser's address.
        if (root.view === "address" || root.view === "record") {
            if (event.key === Qt.Key_Escape) {
                root.pinnedUntilVisit = false;
                root.open = false;
                event.accepted = true;
            } else if (root.view === "record" && sheetLoader.item?.keyPressed) {
                sheetLoader.item.keyPressed(event);
            }
            return;
        }
        // the sign-in's ask field had the keys: Esc gives them back to the page
        if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
            if (root.rowCount > 0)
                root.selected = root.nextRow(root.selected, 1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) {
            if (root.rowCount > 0)
                root.selected = root.nextRow(root.selected, -1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.activateSelected();
            event.accepted = true;
        } else if (event.key === Qt.Key_Escape) {
            root.pinnedUntilVisit = false;
            root.open = false;
            event.accepted = true;
        }
    }
    // The row after `from` in direction dir (wrapping). -1 when no row is left.
    function nextRow(from, dir) {
        const c = root.rowCount;
        if (c === 0)
            return -1;
        return (((from + dir) % c) + c) % c;
    }
    function activateSelected() {
        if (root.selected < 0)
            return;
        Recents.activate(IslandController.openRecents[root.selected]);
        root.pinnedUntilVisit = false;
        root.open = false;
    }
    readonly property bool draggingOut: (sheetLoader.item?.draggingOut ?? false) || root.rowDragging
    property bool pinnedUntilVisit: false
    onDraggingOutChanged: {
        if (!root.draggingOut && !islandHover.hovered)
            leaveTimer.restart();
    }
    // One line per transition in ~/.cache/qs-startup.log; cheap, and the only way to tell a
    // stuck sheet from a spurious hover after the fact.

    readonly property bool peekShowing: IslandController.transientShowing && !root.open
    // A peek does not open the notch, so the dwell timer is not armed while one is up - and the
    // pointer arriving during one is an edge that never comes again. Watch the condition: when
    // the peek resolves and the pointer is still here, the dwell starts then.
    onPeekShowingChanged: {
        if (root.peekShowing)
            hoverTimer.stop();
        else if (islandHover.hovered && Config.options.island.hoverExpand && !IslandController.recording)
            hoverTimer.restart();
    }
    readonly property string headerState: root.open
        ? (root.view === "address" ? "address" : root.view === "record" ? "recordSheet" : "open")
        : (root.peekShowing ? IslandController.transientState : "idle")

    readonly property var headerGeometry: IslandController.geometryFor(root.headerState)
    readonly property var openGeometry: IslandController.geometryFor("open")
    // Bar shown + "Follow the bar": the notch wears the bar's material, so the body starts at
    // the bar's underside and the 34 px header stays clear (the bar's own pixels). Bar off, or
    // "Dark": the notch stands alone at the screen's top edge with its pre-bar coves/reserve.
    readonly property bool flushWithBar: Config.options.bar.show && IslandController.barBody
    readonly property real barBand: Appearance.sizes.baseBarHeight
    property real radius: root.open ? root.openGeometry.r : root.headerGeometry.r
    // The cove stays 6 open and closed (theirs grows to 19; see IslandController.geometryFor).
    // The browser's address sheet is the exception: r 24 with 19 px coves, as its render has it.
    property real fillet: root.open ? (root.view === "address" ? 19 : root.openGeometry.f) : root.headerGeometry.f

    // boring.notch: open = spring(response 0.42, damping 0.8) - a touch of overshoot; close =
    // spring(0.45, damping 1.0) - none (ContentView.swift:123-124). Peeks morph on the fast
    // spatial curve like every other width change in the shell.
    // Once the address sheet is open, its rows changing per keystroke move only its height,
    // on the browser card's StandardSmall.
    readonly property bool sheetSettled: root.addressSettled
    readonly property int geometryDuration: root.open
        ? (root.sheetSettled ? Appearance.animationCurves.smallDuration : Appearance.animationCurves.expressiveDefaultSpatialDuration)
        : (root.peekShowing ? Appearance.animationCurves.expressiveFastSpatialDuration : 450)
    readonly property list<real> geometryCurve: root.open
        ? (root.sheetSettled ? Appearance.animationCurves.standard : Appearance.animationCurves.expressiveDefaultSpatial)
        : (root.peekShowing ? Appearance.animationCurves.expressiveFastSpatial : Appearance.animationCurves.emphasizedDecel)

    implicitWidth: root.open ? (root.view === "address" ? 680 : root.view === "record" ? (root.recordMode === "saved" ? 520 : 660) : root.openGeometry.w) : root.headerGeometry.w
    onViewChanged: { root.addressFollow(); }
    // The browser's address (states/IslandAddress.qml): its height is its item's; it stays opaque
    // (IslandController.addressOut) until the shape has folded back.
    readonly property real addressHeight: sheetLoader.item && root.view === "address" ? sheetLoader.item.implicitHeight : 312
    property bool addressSettled: false
    Timer {
        id: addressSettle
        interval: Appearance.animationCurves.expressiveDefaultSpatialDuration
        onTriggered: root.addressSettled = root.open && root.view === "address"
    }
    Timer {
        id: addressFold
        interval: 450
        onTriggered: if (!(root.open && root.view === "address")) IslandController.addressOut = false
    }
    function addressFollow() {
        root.addressSettled = false;
        if (root.open && root.view === "address") {
            addressSettle.restart();
            addressFold.stop();
        } else if (root.keyScreen) {
            addressFold.restart();
        }
    }

    readonly property bool timerRunning: IslandController.focusHeld
    // For the session rows' "since" column; ticks only while the sheet is up.
    property real now: Date.now()
    Timer {
        running: root.open
        interval: 30000
        repeat: true
        triggeredOnStart: true
        onTriggered: root.now = Date.now()
    }
    function elapsed(since) {
        const m = Math.max(0, Math.round((root.now - since) / 60000));
        return m < 1 ? "now" : m < 60 ? `${m}m` : `${Math.floor(m / 60)}h ${m % 60}m`;
    }
    // The shelf keeps its 150 whole: the session and arrival rows under it (the loader
    // reserves openRowsHeight) add to the sheet, they do not cut into the tiles.
    // The spring overshoots its target by design, and the target is already the ceiling: the
    // animated value is clamped here or the compositor slices the bottom of a streaming answer.
    // an app not answering: the prompt's body under the header
    readonly property real promptHeight: root.peekShowing && root.headerState === "notAnswering" ? 108 : 0
    implicitHeight: 34 + root.promptHeight + (root.open ? (root.view === "shelf" ? 150 + IslandController.openRowsHeight + (root.timerRunning ? 36 : 0) : root.view === "address" ? root.addressHeight : root.view === "record" ? (root.recordMode === "saved" ? 94 : 82) : root.openGeometry.h) : 0)

    Behavior on implicitWidth {
        NumberAnimation {
            duration: root.geometryDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.geometryCurve
        }
    }
    Behavior on implicitHeight {
        id: heightBehavior
        NumberAnimation {
            duration: root.geometryDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.geometryCurve
        }
    }
    Behavior on radius {
        NumberAnimation {
            duration: root.geometryDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.geometryCurve
        }
    }
    Behavior on fillet {
        NumberAnimation {
            duration: root.geometryDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.geometryCurve
        }
    }

    // Compile the sheets once at startup so the first open is never cold.
    property var warmStates: []
    Component.onCompleted: {
        const c = Qt.createComponent(Qt.resolvedUrl("states/IslandSheet.qml"), Component.Asynchronous);
        root.warmStates.push(c);
        // The shelf is the heaviest of the three and the one a drag always loads.
        root.warmStates.push(Qt.createComponent(Qt.resolvedUrl("states/IslandShelf.qml"), Component.Asynchronous));
        const d = Qt.createComponent(Qt.resolvedUrl("states/IslandAddress.qml"), Component.Asynchronous);
        d.statusChanged.connect(() => { if (d.status === Component.Error) console.warn("[Island] Address:", d.errorString()); });
        root.warmStates.push(d);
        const r = Qt.createComponent(Qt.resolvedUrl("states/IslandRecord.qml"), Component.Asynchronous);
        r.statusChanged.connect(() => { if (r.status === Component.Error) console.warn("[Island] Record:", r.errorString()); });
        root.warmStates.push(r);
    }

    // The browser's address floats over the page (its render): a soft shadow under the sheet.
    // Not while flush with the bar: the sheet is the bar's surface and the shadow's top would
    // darken the strip right above the join, which is the one place that must not show a seam.
    RectangularShadow {
        x: 12
        y: 30
        width: Math.max(0, root.width - 24)
        height: Math.max(0, root.height - 30)
        radius: 24
        blur: 34
        offset: Qt.vector2d(0, 14)
        color: ColorUtils.transparentize(Appearance.m3colors.m3shadow, 0.64)
        visible: opacity > 0
        opacity: root.open && root.view === "address" && !root.flushWithBar ? 1 : 0
        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }
    }

    // Docked into the top edge as ONE silhouette (body + coves, one fill) -- see DockedRect.qml.
    // At rest it is the 34 px header: a chip floating over the strip at the screen's top edge. No
    // coves cut into the bar. Open, the same body grows down into the sheet.
    // Flush to the bar: the shape starts at the bar's underside (no body at rest, hangs open
    // with square join). Standalone (bar off / Dark): the pre-bar notch at the screen's top edge
    // with its coves.
    DockedRect {
        id: background
        // Explicit, not anchored: with the bottom anchored, the item's y is derived from its
        // height and the offset below the bar was silently dropped (the body stayed 0 px high).
        x: 0
        // When the notch is open flush with the bar, extend to y=0 so the surface is one
        // continuous piece (avoids a double-blur seam at the bar boundary). At rest, start at
        // barBand so bar widgets remain visible through the transparent top region.
        y: (root.flushWithBar && root.open) ? 0 : (root.flushWithBar ? root.barBand : 0)
        width: parent.width
        height: Math.max(0, root.height - y)
        // Render the silhouette into its own antialiased layer so the compositor blends a smooth
        // edge instead of the stair-step of dark dashes the Shape's CurveRenderer left here.
        layer.enabled: true
        layer.smooth: true
        antialiasing: true
        visible: !GlobalStates.gridOver
        // The sheet keeps its designed corners when open (24) as well as the chip's when
        // closed (14). Flush to the bar joins with a straight edge (no cove); standalone keeps
        // the notch's coves.
        cornerRadius: root.radius
        fillet: root.flushWithBar ? 0 : root.fillet
        Behavior on cornerRadius {
            NumberAnimation { duration: 220 }
        }
        // The chip stays present; the grid takes the notch over entirely while it is out.
        opacity: 1
        color: IslandController.bodyColor
        Behavior on color {
            ColorAnimation {
                duration: Appearance.animationCurves.expressiveDefaultEffectsDuration
            }
        }
        // No outline. Neither reference has one (boring.notch is a black cut-out, caelestia's
        // panels are unstroked), and ours was darker than a light window behind the sheet, so
        // it read as a black fringe down the right wall and around the bottom-right curve.
        // The frost over the compositor blur is the separation.
        borderWidth: 0

    }
    // The fold's first step: the body's colour fades in over the page through the hole, so the page leaves without a
    // cut, and the fold follows as soon as it has gone (closed in one frame, then the empty sheet waited for the page:
    // the owner, 2026-10-02, "when it's dismissing it's not smooth")

    // Hover lives on a handler, not on the MouseArea below: buttons in the strip and the sheet
    // would otherwise steal the hover and fold the notch as the pointer reaches them.
    HoverHandler {
        id: islandHover
        onHoveredChanged: {
            // a recording widens the notch for its Stop only while the hand is on it, so at rest the time keeps the
            // middle (IslandController.centreWidth)
            IslandController.notchHovered = islandHover.hovered;
            if (islandHover.hovered) {
                leaveTimer.stop();
                if (root.pinnedUntilVisit) {
                    root.pinnedUntilVisit = false;
                    pinTimer.stop();
                }
                // boring.notch: hovering a sneak peek does not open the notch. Nor does hovering a recording: the
                // resting notch is its Stop.
                if (Config.options.island.hoverExpand && !root.peekShowing && !IslandController.recording)
                    hoverTimer.restart();
            } else {
                hoverTimer.stop();
                leaveTimer.restart();
            }
        }
    }

    Timer {
        id: hoverTimer
        interval: 300
        repeat: false
        // a window held by its band on the way to the notch must not meet the sheet opening over it
        onTriggered: if (!IslandController.recording && !IslandController.recordArming && WindowBand.dragAddress === "") root.openSheet()
    }

    function openSheet() {
        if (!root.open) {
            root.view = (root.dragOver || DropShelf.items.length > 0) ? "shelf" : "home";
            IslandController.snapshotRows(!root.dragOver, root.view === "shelf");
        }
        root.open = true;
    }

    Timer {
        id: leaveTimer
        interval: 100
        repeat: false
        onTriggered: root.fold()
    }

    // Ask, the address and the recording's choice are held open for what is typed or chosen in them
    // (fold() keeps them too): a drag over the notch must not swap them for the shelf.
    readonly property bool sheetHeld: root.open && (root.view === "address"
        || (root.view === "record" && root.recordMode === "choose"))

    function fold() {
        hoverTimer.stop();
        leaveTimer.stop();
        if (root.draggingOut || root.pinnedUntilVisit)
            return;
        if (root.view === "address" && root.open)   // the address closes when you say so (Esc, ↗, the shortcut), not on leave
            return;
        if (root.view === "record" && root.recordMode === "choose" && root.open)   // so does the recording's choice
            return;
        root.open = false;
    }

    // Files dropped on the desktop used to open a floating shelf window at the drop point; the
    // notch is the shelf now. Open here, pinned until the pointer comes and goes, or 6s.
    // The flag is a pulse, not a state: it is cleared here the moment it arrives. The old window
    // (dropover/DropShelfPanel) binds its visibility to the same flag, so the panel family loads
    // it only when the notch is off.
    Connections {
        target: GlobalStates

        function onDropShelfOpenChanged() {
            if (!GlobalStates.dropShelfOpen)
                return;
            // only the notch of the screen the files were dropped on opens, and it clears the flag. A screen Settings >
            // Notch leaves without a notch has nobody to clear it, so any notch does, opening nothing: left set, no later
            // drop could set it again and the shelf never opened until the next lock.
            if (GlobalStates.dropShelfScreen && root.screenData && GlobalStates.dropShelfScreen.name !== root.screenData.name) {
                const list = Config.options.island.screenList;
                if (list && list.length > 0 && !list.includes(GlobalStates.dropShelfScreen.name))
                    GlobalStates.dropShelfOpen = false;
                return;
            }
            GlobalStates.dropShelfOpen = false;
            // the files are on the shelf; the address and the recording's choice keep the sheet
            if (root.sheetHeld)
                return;
            root.view = "shelf";
            if (!root.open)
                IslandController.snapshotRows(false, true);
            root.open = true;
            root.pinnedUntilVisit = true;
            pinTimer.restart();
        }
    }

    Connections {
        id: requests
        target: IslandController

        function onOpenRequested(key) {
            if (!root.keyScreen)
                return;
            // Super+Space or Super+M again: the sheet that key opened goes (the address has its own key)
            if (key && root.open && root.keySheet === key && (root.view === "home" || root.view === "shelf")) {
                pinTimer.stop();
                root.pinnedUntilVisit = false;
                root.open = false;
                return;
            }
            root.openSheet();
            if (key && root.open)
                root.keySheet = key;
            root.pinnedUntilVisit = true;
            pinTimer.restart();
        }

        function onCloseRequested() {
            pinTimer.stop();
            root.pinnedUntilVisit = false;
            root.open = false;
        }

        function onFoldRequested() {
            root.fold();
        }

        // the browser's Ctrl+L: the sheet as its address, with the keyboard
        function onAddressRequested() {
            if (!root.keyScreen)
                return;
            pinTimer.stop();
            root.pinnedUntilVisit = false;
            root.view = "address";
            root.open = true;
            if (sheetLoader.item && sheetLoader.item.focusInput)
                sheetLoader.item.focusInput();
        }

        // Super+Shift+R: the recording's choice, with the keyboard; the key again puts it away
        function onRecordRequested() {
            if (!root.keyScreen)
                return;
            pinTimer.stop();
            root.pinnedUntilVisit = false;
            if (root.open && root.view === "record" && root.recordMode === "choose") {
                root.open = false;
                return;
            }
            root.recordMode = "choose";
            root.view = "record";
            root.open = true;
            root.forceActiveFocus();
        }

        // a recording ended: its card, until the pointer has come and gone (or 6 s); over another open sheet only the line
        function onRecordSaved() {
            if (!root.keyScreen)
                return;
            if (root.open) {
                IslandController.request("recordSaved", { "text": "Recording saved", "icon": "movie" }, 60);
                return;
            }
            root.recordActed = false;
            root.recordMode = "saved";
            root.view = "record";
            root.open = true;
            root.pinnedUntilVisit = true;
            pinTimer.restart();
        }

        // the shortcut again, with nothing new to attach, puts Ask away
    }

    Timer {
        id: pinTimer
        interval: 6000
        repeat: false
        onTriggered: {
            root.pinnedUntilVisit = false;
            // a sheet that holds the keyboard closes with Esc, not under someone still arrowing
            if (!islandHover.hovered && !(IslandController.keyboard && root.keyScreen))
                root.fold();
        }
    }

    // Interactions sit under the content, so buttons inside the strip and the sheet win the click.
    MouseArea {
        id: islandMouseArea
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton

        onWheel: event => {
            if (!Config.options.island.scrollVolume)
                return;
            if (event.angleDelta.y > 0)
                Audio.incrementVolume();
            else if (event.angleDelta.y < 0)
                Audio.decrementVolume();
        }
        onClicked: event => {
            if (event.button === Qt.MiddleButton) {
                MprisController.togglePlaying();
                return;
            }
            root.activate();
        }
    }

    function activate() {
        // A click on a peek dismisses it (a running job is told "not now" and keeps going in
        // the glyph slot). Otherwise a click opens without waiting for the dwell, or closes.
        if (root.peekShowing) {
            // A file that just arrived: the click opens it. Everything else: "not now".
            const path = IslandController.transientState === "download" ? (IslandController.payload?.path ?? "") : "";
            if (path.length > 0)
                Quickshell.execDetached(["xdg-open", path]);
            if (IslandController.transientState === "activity")
                IslandController.demoteActivity();
            // the not-answering prompt is answered with its buttons, never by a click beside them
            if (IslandController.transientState === "notAnswering")
                return;
            // memory full: Activity, on what holds it
            if (IslandController.transientState === "memory") {
                Quickshell.execDetached(["activity-open", "now"]);
                IslandController.dismiss();
                return;
            }
            if (IslandController.transientState === "wallpaper") {
                IslandController.wallpaperUndo();
                return;
            }
            // Flow listening or writing: a click cancels it
            if (IslandController.transientState === "flow") {
                Dictation.cancel();
                IslandController.dismiss();
                return;
            }
            IslandController.dismiss();
            return;
        }
        // boring.notch: a tap only ever opens (ContentView.swift onTapGesture -> doOpen); an
        // open notch closes by leaving or Esc, never by a click that might have been aimed at
        // a control.
        hoverTimer.stop();
        root.openSheet();
    }

    // Files dragged over the notch: open on the shelf (boring.notch onChange(anyDropZoneTargeting)
    // -> currentView = .shelf; doOpen()). A drag that leaves without dropping closes the notch
    // 500ms later; a drop keeps it open until the pointer leaves as usual.
    // Files dropped here park on the shelf. TEXT dropped here (a sentence, a paragraph, a
    // link dragged out of Zen) becomes the task of a new Claude session: the notch is where
    // work is handed to an agent, not a place to store text.
    property bool textDragOver: false
    // the sheet's height is the controller's: it needs to know to keep the hint's band
    onTextDragOverChanged: IslandController.textDragOver = root.textDragOver
    function isOwn(item) {
        for (let p = item; p; p = p.parent)
            if (p === root)
                return true;
        return false;
    }
    function hasFiles(drag) {
        return drag.hasUrls && drag.urls.some(u => (u + "").startsWith("file://"));
    }
    DropArea {
        anchors.fill: parent
        keys: ["text/uri-list", "text/plain"]

        onEntered: drag => {
            // the address and the recording's choice hold the sheet: a file dragged onto the notch is ignored
            if (root.sheetHeld) {
                drag.accepted = false;
                return;
            }
            // a link or a picture dragged out of a browser comes as its https address beside its text: only file
            // addresses are files for the shelf (DropShelf.addItems parks nothing else), the rest is text for Praxis
            const files = root.hasFiles(drag);
            const text = !files && drag.hasText;
            drag.accepted = files || text;
            if (!drag.accepted)
                return;
            leaveTimer.stop();
            hoverTimer.stop();
            root.dragOver = files;
            root.textDragOver = text;
            root.droppedThisDrag = false;
            root.view = files ? "shelf" : "home";
            // Every other opening path snapshots the rows; without it the drag opens on the
            // rows the last open left behind - sessions that have ended, files that are gone.
            if (!root.open)
                IslandController.snapshotRows(false, files);
            root.open = true;
        }
        onExited: {
            root.dragOver = false;
            root.textDragOver = false;
            dragLeaveTimer.restart();
        }
        onDropped: drop => {
            // a drop sends no exited, so the drag state ends here, whatever the drop turns out to be
            root.dragOver = false;
            root.textDragOver = false;
            // A tile dragged off the shelf and let go on the notch itself: nothing to do, and
            // touching the list here would destroy the tile mid-drop.
            if (root.isOwn(drop.source)) {
                drop.accepted = false;
                return;
            }
            if (root.hasFiles(drop)) {
                // a WireGuard .conf is a VPN to add, not a file to park (an .ovpn is not taken: Vpn.qml)
                const vpnFiles = drop.urls.filter(u => (u + "").startsWith("file://") && Vpn.isVpnFile(u));
                for (const u of vpnFiles)
                    Vpn.importFile(u);
                const rest = drop.urls.filter(u => !vpnFiles.includes(u));
                if (rest.length > 0)
                    DropShelf.addItems(rest);
            } else if (drop.hasText && (drop.text + "").trim().length > 0) {
                Recents.handText(drop.text);
                root.pinnedUntilVisit = false;
                root.open = false;
            } else {
                drop.accepted = false;
                return;
            }
            drop.accept();
            root.droppedThisDrag = true;
        }
    }

    Timer {
        id: dragLeaveTimer
        interval: 500
        repeat: false
        onTriggered: {
            if (root.droppedThisDrag) {
                root.droppedThisDrag = false;
                return;
            }
            if (!islandHover.hovered)
                root.fold();
        }
    }

    // quickshell:islandCollapse (Esc). The island never takes keyboard focus, so Esc reaches it
    // through a compositor global shortcut owned by IslandController.
    Connections {
        target: IslandController

        function onCollapseExpansion() {
            // fold() refuses to close Ask on purpose, so that leaving with the pointer does
            // not throw away a half-typed question. Escape is an explicit ask to close, and
            // it is the only way out while the sheet holds the keyboard: close it here.
            if ((root.view === "address" || root.view === "record") && root.open) {
                root.pinnedUntilVisit = false;
                root.open = false;
                return;
            }
            // a sheet opened pinned (IPC, a corner, a drop) has no key held: Esc is its way out too
            if (root.open) {
                pinTimer.stop();
                root.pinnedUntilVisit = false;
            }
            root.fold();
        }
    }

    // Stencil/shader rounded clipping from Quickshell.Widgets. color must stay transparent -
    // ClippingRectangle paints its own background under the content and defaults to opaque white.
    ClippingRectangle {
        id: contentHolder
        anchors.fill: parent
        color: "transparent"
        radius: root.radius
        topLeftRadius: 0
        topRightRadius: 0

        // Flow listening: the voice as sand behind the time (SandLayer.qml). Without the component (an older shell
        // start), the load fails and the notch keeps Flow's level bars.
        Loader {
            id: sandLayer
            anchors.fill: parent
            active: Dictation.active
            source: "SandLayer.qml"
            onStatusChanged: IslandController.sandReady = status === Loader.Ready
        }

        // The header: the time in the centre, wings for the state. Always the top 34px.
        IslandHeader {
            id: header
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 34
            notchState: root.headerState
            // the window's middle (the screen's), here: the notch moves a whole pixel at a time while its width
            // changes, and the time keeps to this, not to the notch's own middle
            windowMid: root.parent ? root.parent.width / 2 - root.x : width / 2
        }

        // An app stopped answering (Hyprland's detection, brought here by scripts/activity/hyprland-dialog):
        // which, for how long, Wait or Close it, and Details in Activity. Activity v7 mock, state 09.
        Item {
            id: promptBody
            anchors.top: header.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 108
            readonly property var n: IslandController.notAnswering
            readonly property int secs: IslandController.notAnsweringFor
            visible: opacity > 0
            opacity: root.promptHeight > 0 ? 1 : 0
            Behavior on opacity {
                Anim {
                    type: Anim.DefaultEffects
                }
            }
            Column {
                x: 28
                y: 6
                spacing: 4
                StyledText {
                    text: `${promptBody.n?.name ?? ""} isn't answering`
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                    color: IslandController.contentColor
                }
                StyledText {
                    text: {
                        const s = Math.max(1, promptBody.secs);
                        if (s < 60)
                            return s === 1 ? "It stopped 1 second ago." : `It stopped ${s} seconds ago.`;
                        const m = Math.round(s / 60);
                        return m === 1 ? "It stopped 1 minute ago." : `It stopped ${m} minutes ago.`;
                    }
                    font.pixelSize: 14
                    color: IslandController.subtextColor
                }
            }
            Row {
                x: 28
                y: 58
                spacing: 10
                Verb {
                    text: "Wait"
                    px: 15
                    onClicked: IslandController.answerNotAnswering("wait")
                }
                Verb {
                    text: "Close it"
                    px: 15
                    onClicked: IslandController.answerNotAnswering("close")
                }
            }
            StyledText {
                anchors.right: parent.right
                anchors.rightMargin: 28
                y: 68
                text: "Details ›"
                font.pixelSize: 14
                color: detailsArea.containsMouse ? IslandController.contentColor : IslandController.subtextColor
                MouseArea {
                    id: detailsArea
                    anchors.fill: parent
                    anchors.margins: -8
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: IslandController.notAnsweringDetails()
                }
            }
        }

        // The sheet, under the header. boring.notch: scale 0.8 from the top + opacity, 350ms.
        Item {
            id: sheetHolder
            anchors.top: header.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            opacity: root.open ? 1 : 0
            // the address's contents rise into place instead (states/IslandAddress.qml)
            scale: root.open || root.view === "address" ? 1 : 0.8
            transformOrigin: Item.Top
            Behavior on opacity {
                Anim {
                    type: Anim.DefaultEffects
                }
            }
            Behavior on scale {
                Anim {}
            }

            // One drag source for everything the notch hands out. The sheet is destroyed the
            // moment the notch folds, and Qt reads the source's mime data when the target asks
            // for the file: a tile whose sheet had gone took the shell down in
            // QWaylandDataSource::data_source_send. This item stays as long as the notch does.
            Item {
                id: dragProxy
                Drag.dragType: Drag.Automatic
                Drag.supportedActions: Qt.CopyAction
            }

            Loader {
                id: sheetLoader
                anchors.fill: parent
                anchors.bottomMargin: root.view === "address" || root.view === "record" ? 0 : (root.timerRunning ? 38 : 0) + IslandController.openRowsHeight
                active: root.open || sheetHolder.opacity > 0
                // Ask's height follows its item, so an asynchronous load opens the sheet to the
                // 150px placeholder and re-animates when the item lands. Its component is
                // pre-compiled above, so loading it in place costs nothing visible. The address
                // takes keys from the first frame, so it loads in place too.
                asynchronous: root.view !== "address" && root.view !== "record"
                source: root.view === "shelf" ? "states/IslandShelf.qml" : root.view === "address" ? "states/IslandAddress.qml" : root.view === "record" ? "states/IslandRecord.qml" : "states/IslandSheet.qml"
                onLoaded: {
                    if (root.view === "address") {
                        item.close.connect(() => { root.pinnedUntilVisit = false; root.open = false; });
                        item.focusInput();
                    }
                    if (root.view === "record") {
                        item.mode = Qt.binding(() => root.recordMode);
                        item.screenName = root.screenData?.name ?? "";
                        item.dragProxy = dragProxy;
                        item.close.connect(() => { root.pinnedUntilVisit = false; root.open = false; });
                        item.acted.connect(() => root.recordActed = true);
                    }
                    if (root.view === "home") {
                        item.raise.connect(() => root.fold());
                        item.textDragOver = Qt.binding(() => root.textDragOver);
                    }
                    if (root.view === "shelf") {
                        item.dragProxy = dragProxy;
                        item.dragOver = Qt.binding(() => root.dragOver);
                        item.openFile.connect(path => {
                            if (path.length > 0)
                                Quickshell.execDetached(["xdg-open", path]);
                            root.pinnedUntilVisit = false;
                            root.open = false;
                        });
                        DropShelf.prune();
                    }
                }
            }

            // Agent sessions (IslandController.sessionRows): state glyph, task, folder · since.
            // A click focuses the session's window and folds the notch.
            Column {
                id: sessionRows
                visible: root.view !== "address" && root.view !== "record"
                anchors.left: parent.left
                anchors.leftMargin: 20
                anchors.right: parent.right
                anchors.rightMargin: 20
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8 + (root.timerRunning ? 38 : 0)
                spacing: 0



                // Just happened (Recents): type glyph, label, source app, age, one side action.
                // Click does the obvious thing (open / back on the clipboard) and folds; middle
                // click goes back to the window it came from; right click drops the row. Every
                // row drags out (text or file), like a shelf tile.
                Repeater {
                    model: IslandController.openRecents
                    delegate: Item {
                        id: recentRow
                        required property var modelData
                        required property int index
                        readonly property var item: modelData
                        // right-clicked away: the list is frozen at open, so the row stays where it is, greyed and inert
                        property bool removed: false
                        enabled: !recentRow.removed
                        opacity: recentRow.removed ? 0.4 : 1
                        readonly property bool draggable: item.kind !== "image" && item.kind !== "secret" && item.kind !== "downloading"
                        width: sessionRows.width
                        height: 34

                        // unseen: a dot in the left margin, primary
                        Rectangle {
                            anchors.right: parent.left
                            anchors.rightMargin: 7
                            anchors.verticalCenter: parent.verticalCenter
                            width: 6
                            height: 6
                            radius: 3
                            visible: !recentRow.item.seen
                            color: Appearance.colors.colPrimary
                        }

                        Rectangle {
                            id: recentCard
                            width: parent.width
                            height: parent.height
                            radius: 8
                            color: recentArea.containsMouse || root.selected === IslandController.openSessions.length + recentRow.index ? Appearance.colors.colLayer1Hover : "transparent"

                            Drag.active: recentRow.draggable && recentArea.drag.active
                            Drag.dragType: Drag.Automatic
                            // Rows come and go while a drag is out; a dead source segfaults Qt.
                            Component.onDestruction: if (recentCard.Drag.active) recentCard.Drag.cancel()
                            Drag.mimeData: recentRow.item.path.length > 0
                                ? { "text/uri-list": FileUtils.fileUrl(recentRow.item.path) }
                                : { "text/plain": recentRow.item.text }
                            Drag.supportedActions: Qt.CopyAction

                            // type: a swatch for a colour, a glyph for everything else
                            Rectangle {
                                id: swatch
                                anchors.left: parent.left
                                anchors.leftMargin: 1
                                anchors.verticalCenter: parent.verticalCenter
                                width: 16
                                height: 16
                                radius: 5
                                visible: recentRow.item.kind === "color"
                                color: visible ? Recents.swatch(recentRow.item.text) : "transparent"
                                border.width: 1
                                border.color: Appearance.colors.colOutlineVariant
                            }
                            MaterialSymbol {
                                id: recentGlyph
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                visible: recentRow.item.kind !== "color"
                                text: Recents.glyphFor(recentRow.item.kind)
                                iconSize: 18
                                color: recentRow.item.kind === "error" ? Appearance.colors.colError
                                    : recentRow.item.kind === "secret" ? Appearance.colors.colTertiary : IslandController.subtextColor
                            }
                            StyledText {
                                anchors.left: parent.left
                                anchors.leftMargin: 26
                                anchors.right: recentMeta.left
                                anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                text: Recents.label(recentRow.item)
                                horizontalAlignment: Text.AlignLeft   // right-to-left text must not drift to the edge
                                elide: Text.ElideRight
                                font.family: recentRow.item.kind === "command" || recentRow.item.kind === "error"
                                    ? Appearance.font.family.monospace : Appearance.font.family.main
                                font.pixelSize: recentRow.item.kind === "command" || recentRow.item.kind === "error" ? 14 : 15
                                color: IslandController.contentColor
                            }
                            Row {
                                id: recentMeta
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 8
                                // where it came from
                                IconImage {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: recentRow.item.app.length > 0
                                    implicitSize: 16
                                    source: recentRow.item.app.length > 0
                                        ? Quickshell.iconPath(AppSearch.guessIcon(recentRow.item.app), "image-missing") : ""
                                }
                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Recents.age(recentRow.item)
                                    font.family: Appearance.font.family.numbers
                                    font.pixelSize: 14
                                    color: IslandController.subtextColor
                                }
                                // the one side action: a command goes to a terminal prompt,
                                // everything else can be handed to Claude
                                IslandControlButton {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: recentRow.item.kind === "command" || Recents.canHand(recentRow.item)
                                    implicitWidth: 26
                                    implicitHeight: 26
                                    glyph: recentRow.item.kind === "command" ? "play_arrow" : "smart_toy"
                                    iconSize: 16
                                    onActivated: {
                                        if (recentRow.item.kind === "command")
                                            Recents.run(recentRow.item);
                                        else
                                            Recents.hand(recentRow.item);
                                        root.pinnedUntilVisit = false;
                                        root.open = false;
                                    }
                                }
                            }
                            MouseArea {
                                id: recentArea
                                anchors.fill: parent
                                anchors.rightMargin: recentRow.item.kind === "command" || Recents.canHand(recentRow.item) ? 34 : 0
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                drag.target: recentRow.draggable ? parent : null
                                drag.threshold: 8
                                onPressed: event => {
                                    if (event.button === Qt.LeftButton && recentRow.draggable)
                                        parent.grabToImage(() => {});
                                }
                                onReleased: {
                                    if (parent.Drag.active)
                                        parent.Drag.drop();
                                    parent.x = 0;
                                    parent.y = 0;
                                }
                                onClicked: event => {
                                    if (event.button === Qt.LeftButton) {
                                        Recents.activate(recentRow.item);
                                        root.pinnedUntilVisit = false;
                                        root.open = false;
                                    } else if (event.button === Qt.MiddleButton) {
                                        Recents.back(recentRow.item);
                                        root.pinnedUntilVisit = false;
                                        root.open = false;
                                    } else {
                                        Recents.remove(recentRow.item);
                                        recentRow.removed = true;
                                    }
                                }
                                drag.onActiveChanged: root.rowDragging = recentArea.drag.active
                            }
                        }
                    }
                }
            }

            // A running or paused timer gets its own row under whichever view is open: time left, pause or resume, stop.
            Item {
                id: timerRow
                anchors.left: parent.left
                anchors.leftMargin: 20
                anchors.right: parent.right
                anchors.rightMargin: 20
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8
                height: 30
                visible: root.timerRunning && root.view !== "address" && root.view !== "record"

                // the running timer's, else the paused one's; a pomodoro when both are paused
                readonly property bool pomodoro: TimerService.pomodoroRunning || (!TimerService.countdownRunning && TimerService.pomodoroPaused)
                readonly property bool running: pomodoro ? TimerService.pomodoroRunning : TimerService.countdownRunning
                readonly property int secondsLeft: pomodoro ? TimerService.pomodoroSecondsLeft : TimerService.countdownSecondsLeft

                MaterialSymbol {
                    id: timerGlyph
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: timerRow.pomodoro && TimerService.pomodoroBreak ? "coffee" : "timer"
                    iconSize: 18
                    color: Appearance.colors.colTertiary
                }
                StyledText {
                    anchors.left: timerGlyph.right
                    anchors.leftMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: `${TimerService.formatSeconds(Math.max(0, timerRow.secondsLeft))} · ${timerRow.pomodoro ? (TimerService.pomodoroBreak ? "break" : "focus") : "countdown"}${timerRow.running ? "" : " · paused"}`
                    font.pixelSize: 14
                    color: IslandController.contentColor
                }
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    IslandControlButton {
                        implicitWidth: 28
                        implicitHeight: 28
                        glyph: timerRow.running ? "pause" : "play_arrow"
                        iconSize: 16
                        onActivated: timerRow.pomodoro ? TimerService.togglePomodoro() : TimerService.toggleCountdown()
                    }
                    IslandControlButton {
                        implicitWidth: 28
                        implicitHeight: 28
                        glyph: "stop"
                        iconSize: 16
                        onActivated: timerRow.pomodoro ? TimerService.resetPomodoro() : TimerService.resetCountdown()
                    }
                }
            }
        }
    }
}
