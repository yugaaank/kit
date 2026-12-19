pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Widgets
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ii.sidebarRight.calendar
import qs.modules.tacit.card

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
    // No tabs: the notch decides. A drag over it opens the sheet on the home view; the choice
    // is made when the sheet opens and stays until it closes, so a drag leaving never swaps
    // the content under the pointer.
    property bool dragOver: false
    property bool droppedThisDrag: false
    property string view: "home"
    // the recording's sheet (states/IslandRecord.qml): "choose" from Super+Shift+R, "saved" when one has just ended
    property string recordMode: "choose"
    property bool recordActed: false
    // A row being dragged OUT keeps the sheet open until the drag ends, and a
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
    Binding {
        target: IslandController
        property: "calendarHeight"
        value: root.view === "home" ? calWidget.implicitHeight : 0
    }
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
        root.flyMediaArt();
    }

    // The media art's flight between the header wing (at rest) and the player
    // card (in the home sheet): one copy morphs from the wing's 20px rect to
    // the card's 44px one on the sheet's own geometry motion, and back on
    // close. Both real arts hide while it flies (the wing's through
    // IslandHeader.artSuppressed, the card's in musicCard below).
    property bool artFlightActive: false
    property int artFlyDuration: 450
    property var artFlyCurve: Appearance.animationCurves.emphasizedDecel
    property real flyToX: 0
    property real flyToY: 0
    property real flyToW: 20
    property real flyToH: 20
    // Wing art at rest: 20x20 at the wing loader's leftMargin 10, centred in
    // the loader's 24px, itself centred in the header.
    function headerArtRect() {
        return { "x": 10, "y": (34 * IslandController.notchScale - 24) / 2 + 2, "w": 20, "h": 20 };
    }
    // Card art in the open home sheet: left margin 20 + the player column's
    // centring pad (Tacit.space.xl * 2) = 44; down the left half: header,
    // homeLeft's 12, profile 76 + gap 12, then the card's column (44 art row +
    // 20 progress + 32 controls + 2*8 spacing) centred in what is left of the
    // calendar's height. Keep in step with homeLeft/musicCard below.
    function cardArtRect() {
        const cardH = calWidget.implicitHeight - 24 - 76 - 12;
        const contentH = 44 + 20 + 32 + 16;
        return { "x": 44, "y": 34 * IslandController.notchScale + 12 + 76 + 12 + Math.max(0, (cardH - contentH) / 2), "w": 44, "h": 44 };
    }
    function flyMediaArt() {
        if (root.view !== "home" || !IslandController.mediaVisible)
            return;
        if (root.notchAtBottom)
            return; // art rects are computed top-down; no flight at the bottom edge
        if ((MprisController.activePlayer?.trackArtUrl ?? "").length === 0)
            return;
        let from, to;
        if (root.open) {
            from = root.headerArtRect();
            to = root.cardArtRect();
        } else {
            const p = phArt.mapToItem(root, 0, 0);
            from = { "x": p.x, "y": p.y, "w": phArt.width, "h": phArt.height };
            to = root.headerArtRect();
        }
        if (flyArt.visible)   // a flight interrupted: fly on from where it is
            from = { "x": flyArt.x, "y": flyArt.y, "w": flyArt.width, "h": flyArt.height };
        root.artFlyDuration = root.geometryDuration;
        root.artFlyCurve = root.geometryCurve;
        flyArt.x = from.x;
        flyArt.y = from.y;
        flyArt.width = from.w;
        flyArt.height = from.h;
        flyArt.radius = root.open ? 5 : 12;
        root.artFlightActive = true;
        flyArt.radius = root.open ? 12 : 5;
        root.flyToX = to.x;
        root.flyToY = to.y;
        root.flyToW = to.w;
        root.flyToH = to.h;
        flyAnim.restart();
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
    // The notch is always at the top. While the menu bar is at the top it
    // is single with the bar (flushWithBar: no body at rest - the header
    // sits in the strip's centre - and the sheet hangs from the strip when
    // open); with the bar at the bottom or off it stands alone with its
    // coves and its own reserve.
    readonly property bool notchAtBottom: false
    // (No bar background, or pilled style with its transparent strip: no flush -
    // the solid chip stays, readable on the wallpaper, in the strip's centre row.)
    readonly property bool flushWithBar: Config.options.bar.show && !Config.options.bar.bottom && Config.options.bar.showBackground && Config.options.bar.style !== "pilled"
    readonly property real barBand: Appearance.sizes.baseBarHeight
    // Hide modes, as the dock's: always shown; hover only while pointed at;
    // smart hidden while a maximized/fullscreen window is focused here.
    // Suppressed never hides a peek, a recording's Stop or an open sheet;
    // hover still tracks under opacity 0 (Island.qml fades by this), so
    // pointing at the resting chip's place calls it back.
    readonly property string hideMode: Config.options.island.hideMode
    readonly property bool maximizedHere: WM.isFocusedMaximized(root.screenData?.name ?? "")
    readonly property bool suppressed: ((hideMode === "smart" && maximizedHere) || hideMode === "hover")
        && !islandHover.hovered && !root.open && !root.peekShowing && !IslandController.recording
    // Hide/unhide with the control panel's motion (SidebarRight): the
    // chip slides a full chip-height into its edge (the top) and swells back
    // from it (0.96), no fade — out on the decelerated close, in on the
    // spatial spring, overshoot and all. The root's bounds never move,
    // so hover still tracks the resting chip's place while it is away.
    property real hideProgress: root.suppressed ? 0 : 1
    // far enough that the chip clears its edge entirely: the chip height,
    // and any standalone edge margin
    readonly property real hideSlide: 34 * IslandController.notchScale
        + (Config.options.bar.show ? 0 : Config.options.island.topMargin)
    Behavior on hideProgress {
        NumberAnimation {
            duration: root.suppressed ? 450 : Appearance.animationCurves.expressiveFastSpatialDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.suppressed ? Appearance.animationCurves.emphasizedDecel : Appearance.animationCurves.expressiveFastSpatial
        }
    }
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

    // The home sheet is two halves, each a calendar rail (308) plus its 20px margin
    // (656 today): the rail sits on the right, the left half holds the profile card
    // on top and the placeholder player under it (both below). The player and rows
    // under the halves use the full width.
    implicitWidth: root.open ? (root.view === "address" ? 680 : root.view === "record" ? (root.recordMode === "saved" ? 520 : 660) : root.view === "home" ? (calWidget.width + 20) * 2 : root.openGeometry.w) : root.headerGeometry.w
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
    // Under the halves (calendar, and the player in the left half within its
    // height) only the 12px breathing room before the arrival rows, which add
    // to the sheet (openRowsHeight) and do not cut into the halves.
    // The spring overshoots its target by design, and the target is already the ceiling: the
    // animated value is clamped here or the compositor slices the bottom of a streaming answer.
    // an app not answering: the prompt's body under the header
    implicitHeight: 34 * IslandController.notchScale + (root.open ? (root.view === "address" ? root.addressHeight : root.view === "record" ? (root.recordMode === "saved" ? 94 : 82) : root.view === "home" ? (IslandController.openRowsHeight + 12 + (root.focusHeld ? 36 : 0) + IslandController.calendarHeight) : root.openGeometry.h) : 0)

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
        y: root.notchAtBottom ? 0 : 30
        width: Math.max(0, root.width - 24)
        height: Math.max(0, root.height - 30)
        radius: 24
        blur: 34
        offset: Qt.vector2d(0, root.notchAtBottom ? -14 : 14)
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
        Behavior on y {
            NumberAnimation { duration: 250 }
        }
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
        edge: root.notchAtBottom ? "bottom" : "top"
        Behavior on cornerRadius {
            NumberAnimation { duration: 220 }
        }
        // The chip slides into its edge while suppressed
        // (hideProgress, above); the grid takes the notch over entirely
        // while it is out.
        opacity: 1
        scale: 1 - (1 - root.hideProgress) * 0.04
        transformOrigin: root.notchAtBottom ? Item.Bottom : Item.Top
        transform: Translate { y: (root.notchAtBottom ? 1 : -1) * (1 - root.hideProgress) * root.hideSlide }
        color: IslandController.bodyColor
        Behavior on color {
            ColorAnimation {
                duration: Appearance.animationCurves.expressiveDefaultEffectsDuration
            }
        }
        // The shared glass edge (dock, drawers, control centre): the hairline
        // token, inset on the free sides only. In this token rather than a
        // darker body shade, which read as a black fringe down the right wall.
        // The frost over the compositor blur is the separation.
        borderWidth: 1
        borderColor: Appearance.colors.colLayer0Border
        sheen: false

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
        onTriggered: {
            if (!IslandController.recording && !IslandController.recordArming && WindowBand.dragAddress === "")
                root.openSheet()
        }
    }

    function openSheet() {
        if (!root.open) {
            root.view = "home";
            IslandController.snapshotRows(!root.dragOver);
        }
        root.open = true;
    }

    Timer {
        id: leaveTimer
        interval: 100
        repeat: false
        onTriggered: root.fold()
    }

    // The address and the recording's choice are held open for what is typed or chosen in them
    // (fold() keeps them too): a drag over the notch must not swap them.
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


    Connections {
        id: requests
        target: IslandController

        function onOpenRequested(key) {
            if (!root.keyScreen)
                return;
            // Super+Space or Super+M again: the sheet that key opened goes (the address has its own key)
            if (key && root.open && root.keySheet === key && root.view === "home") {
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

    // Files dragged over the notch: open the home sheet (boring.notch onChange(anyDropZoneTargeting)
    // -> doOpen()). A drag that leaves without dropping closes the notch
    // 500ms later; a drop keeps it open until the pointer leaves as usual.
    // Files dropped here open in their default app. TEXT dropped here (a sentence, a paragraph, a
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
            // file addresses are files (opened on drop), the rest is text (copied on drop)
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
            root.view = "home";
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
            // A row dragged off the sheet and let go on the notch itself: nothing to do, and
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
                for (const u of rest)
                    Quickshell.execDetached(["xdg-open", u]);
            } else if (drop.hasText && (drop.text + "").trim().length > 0) {
                Quickshell.clipboardText = (drop.text + "").trim();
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
        // folds with the shape (background, above): the same slide into
        // its edge and swell from it, no fade of its own
        scale: 1 - (1 - root.hideProgress) * 0.04
        transformOrigin: root.notchAtBottom ? Item.Bottom : Item.Top
        transform: Translate { y: (root.notchAtBottom ? 1 : -1) * (1 - root.hideProgress) * root.hideSlide }

        // Flow listening: the voice as sand behind the time (SandLayer.qml). Without the component (an older shell
        // start), the load fails and the notch keeps Flow's level bars.
        Loader {
            id: sandLayer
            anchors.fill: parent
            active: Dictation.active
            source: "SandLayer.qml"
            onStatusChanged: IslandController.sandReady = status === Loader.Ready
        }

        // The header: the time in the centre, wings for the state. Always the chip-height,
        // at the top edge: inside the strip's band while flush with a top bar.
        IslandHeader {
            id: header
            anchors.top: root.notchAtBottom ? undefined : parent.top
            anchors.bottom: root.notchAtBottom ? parent.bottom : undefined
            anchors.left: parent.left
            anchors.right: parent.right
            height: 34 * IslandController.notchScale
            notchState: root.headerState
            artSuppressed: root.artFlightActive && !root.open
            // the window's middle (the screen's), here: the notch moves a whole pixel at a time while its width
            // changes, and the time keeps to this, not to the notch's own middle
            windowMid: root.parent ? root.parent.width / 2 - root.x : width / 2
        }


        // The sheet, under the header (above it at the bottom edge).
        // boring.notch: scale 0.8 from the header + opacity, 350ms.
        Item {
            id: sheetHolder
            anchors.top: root.notchAtBottom ? undefined : header.bottom
            anchors.bottom: root.notchAtBottom ? header.top : parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            // Content (calendar especially) is clipped to the sheet's animated
            // height, so unfolding reads as the notch extending, not calendar
            // rows overflowing under a still-growing body.
            clip: true
            opacity: root.open ? 1 : 0
            // the address's contents rise into place instead (states/IslandAddress.qml)
            scale: root.open || root.view === "address" ? 1 : 0.8
            transformOrigin: root.notchAtBottom ? Item.Bottom : Item.Top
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

            // On the right, at the sheet's 20px margin (the player and rows below
            // use the same margin); the left half beside it is homeLeft below.
            CalendarWidget {
                id: calWidget
                visible: root.view === "home"
                // top mode: at the sheet's top; bottom mode: hanging from the
                // sheet's bottom (just above the header)
                anchors.top: root.notchAtBottom ? undefined : parent.top
                anchors.bottom: root.notchAtBottom ? parent.bottom : undefined
                anchors.right: parent.right
                anchors.rightMargin: 20
                // Always extended: the full month, no week strip to unfold.
                expandable: false
            }

            // The left half, spanning the calendar's own height (its content box:
            // the 12px top and bottom margins the calendar column keeps inside
            // itself), so the halves' edges line up in a four-row month as in a
            // six-row one. Profile on top, player under it.
            Item {
                id: homeLeft
                visible: root.view === "home"
                anchors.left: parent.left
                anchors.leftMargin: 20
                anchors.right: calWidget.left
                anchors.rightMargin: Tacit.space.l
                anchors.top: root.notchAtBottom ? undefined : parent.top
                anchors.topMargin: Tacit.space.m
                anchors.bottom: root.notchAtBottom ? calWidget.top : calWidget.bottom
                anchors.bottomMargin: Tacit.space.m

                // Who this is: the desktop user card's picture and lines, compressed
                // to one row (UserCardWidget): the configured picture or ~/.face,
                // the display name or the username, and the description line Settings
                // shows (::uptime:: / ::distro:: / your own text) on the left; the
                // username@hostname and the uptime right-aligned on the right, so
                // short names do not leave the card's right half empty.
                Rectangle {
                    id: profileCard
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: root.notchAtBottom ? undefined : parent.top
                    anchors.bottom: root.notchAtBottom ? parent.bottom : undefined
                    height: 76
                    radius: Tacit.radius.slab
                    color: Appearance.colors.colLayer1

                    TacitPicture {
                        id: avatarPic
                        anchors.left: parent.left
                        anchors.leftMargin: Tacit.space.m
                        anchors.verticalCenter: parent.verticalCenter
                        width: 48
                        height: 48
                        radius: 24
                        readonly property string path: Config.options.profile.avatarPicture !== ""
                            ? Config.options.profile.avatarPicture
                            : Directories.userAvatarPathRicersAndWeirdSystems
                        // Settings copies a new picture over the same file from its own
                        // process: the file is watched, and the query changes the url,
                        // so the new picture is read again rather than the one kept for it
                        property int version: 0
                        source: `file://${avatarPic.path}?${avatarPic.version}`
                        cache: false
                        sourceSize: Qt.size(96, 96)
                        FileView {
                            path: avatarPic.path
                            preload: false
                            watchChanges: true
                            printErrors: false
                            onFileChanged: avatarPic.version++
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 24
                            visible: avatarPic.status !== Image.Ready
                            color: Appearance.colors.colLayer2
                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: "account_circle"
                                iconSize: 26
                                color: Appearance.colors.colOnLayer2
                            }
                        }
                    }
                    Column {
                        anchors.left: avatarPic.right
                        anchors.leftMargin: Tacit.space.s
                        anchors.right: profileMeta.left
                        anchors.rightMargin: Tacit.space.l
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        StyledText {
                            width: parent.width
                            text: Config.options.profile.displayName === "" ? SystemInfo.username : Config.options.profile.displayName
                            elide: Text.ElideRight
                            font.pixelSize: Tacit.size.body
                            font.weight: Font.DemiBold
                            color: Tacit.inkMain
                        }
                        StyledText {
                            width: parent.width
                            elide: Text.ElideRight
                            font.pixelSize: Tacit.size.meta
                            color: Tacit.inkSec
                            text: {
                                const d = Config.options.profile.descriptionText;
                                if (d === "::uptime::")
                                    return Translation.tr("Up • %1").arg(DateTime.uptime);
                                return d === "::distro::" ? SystemInfo.distroName : d;
                            }
                        }
                    }
                    // Sized to its longest line, so a long login squeezes the name
                    // (which elides) instead of pushing out of the card.
                    Column {
                        id: profileMeta
                        anchors.right: parent.right
                        anchors.rightMargin: Tacit.space.m
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(hostLine.implicitWidth, upLine.implicitWidth)
                        spacing: 2

                        StyledText {
                            id: hostLine
                            width: parent.width
                            horizontalAlignment: Text.AlignRight
                            text: SystemInfo.hostname !== "" ? `${SystemInfo.username}@${SystemInfo.hostname}` : SystemInfo.username
                            elide: Text.ElideLeft
                            font.pixelSize: Tacit.size.meta
                            font.weight: Font.Medium
                            color: Tacit.inkSec
                        }
                        StyledText {
                            id: upLine
                            width: parent.width
                            horizontalAlignment: Text.AlignRight
                            text: Translation.tr("Up • %1").arg(DateTime.uptime)
                            elide: Text.ElideLeft
                            font.pixelSize: Tacit.size.meta
                            color: Tacit.inkMeta
                        }
                    }
                }

                // The player, in the left half: the live track's art, title and
                // artist, its progress and the transport controls (the old
                // IslandSheet under the halves). No player: the skeleton bars
                // and 0:00 times it started as.
                Rectangle {
                    id: musicCard
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: root.notchAtBottom ? undefined : profileCard.bottom
                    anchors.topMargin: Tacit.space.m
                    anchors.bottom: root.notchAtBottom ? profileCard.top : parent.bottom
                    anchors.bottomMargin: root.notchAtBottom ? Tacit.space.m : 0
                    radius: Tacit.radius.slab
                    color: Appearance.colors.colLayer1

                    readonly property var player: MprisController.activePlayer
                    readonly property bool hasPlayer: player !== null && IslandController.mediaPresent
                    // Browsers often publish no length (Firefox: mpris:length absent, and
                    // MprisPlayer.length then mirrors the position). Without one there is
                    // no total and no fill, only the elapsed.
                    readonly property bool lengthKnown: (player?.lengthSupported ?? false) && (player?.length ?? 0) > 0
                    readonly property real length: lengthKnown ? player.length : 0
                    readonly property real position: player?.position ?? 0
                    readonly property real progress: lengthKnown ? Math.max(0, Math.min(1, position / length)) : 0

                    // MprisPlayer.position only refreshes when asked; tick only while
                    // this sheet is up and the track is playing.
                    Timer {
                        running: root.open && root.view === "home" && (musicCard.player?.isPlaying ?? false)
                        interval: 1000
                        repeat: true
                        triggeredOnStart: true
                        onTriggered: musicCard.player?.positionChanged()
                    }

                    Column {
                        anchors.centerIn: parent
                        width: parent.width - Tacit.space.xl * 2
                        spacing: Tacit.space.s

                        Item {
                            width: parent.width
                            height: 44

                            Rectangle {
                                id: phArt
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                width: 44
                                height: 44
                                radius: Tacit.radius.slab
                                color: Appearance.colors.colLayer2

                                TacitPicture {
                                    id: artPic
                                    anchors.fill: parent
                                    radius: Tacit.radius.slab
                                    source: musicCard.player?.trackArtUrl ?? ""
                                    visible: status === Image.Ready && !root.artFlightActive
                                    cache: true
                                    sourceSize: Qt.size(88, 88)
                                }
                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    visible: artPic.status !== Image.Ready && !root.artFlightActive
                                    text: "music_note"
                                    iconSize: 22
                                    color: Appearance.colors.colOnLayer2
                                }
                                // the art opens the player, as IslandSheet's did
                                MouseArea {
                                    anchors.fill: parent
                                    enabled: musicCard.hasPlayer && !root.artFlightActive
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        IslandController.raisePlayer();
                                        root.open = false;
                                    }
                                }
                            }

                            Column {
                                anchors.left: phArt.right
                                anchors.leftMargin: Tacit.space.m
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6

                                StyledText {
                                    width: parent.width
                                    visible: musicCard.hasPlayer
                                    text: musicCard.player?.trackTitle || Translation.tr("Unknown track")
                                    elide: Text.ElideRight
                                    font.family: Appearance.font.family.title
                                    font.pixelSize: 16
                                    font.weight: Font.DemiBold
                                    color: IslandController.contentColor
                                }
                                Rectangle {
                                    visible: !musicCard.hasPlayer
                                    width: parent.width * 0.62
                                    height: 11
                                    radius: 5
                                    color: Appearance.colors.colLayer2
                                }
                                StyledText {
                                    width: parent.width
                                    visible: musicCard.hasPlayer && (musicCard.player?.trackArtist ?? "").length > 0
                                    text: musicCard.player?.trackArtist ?? ""
                                    elide: Text.ElideRight
                                    font.pixelSize: 14
                                    color: IslandController.subtextColor
                                }
                                Rectangle {
                                    visible: !musicCard.hasPlayer
                                    width: parent.width * 0.42
                                    height: 9
                                    radius: 4
                                    color: Appearance.colors.colLayer2
                                }
                            }
                        }

                        Item {
                            width: parent.width
                            height: 20

                            MouseArea {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                height: 22
                                enabled: musicCard.lengthKnown && (musicCard.player?.canSeek ?? false)
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: event => {
                                    musicCard.player.position = Math.max(0, Math.min(1, event.x / width)) * musicCard.length;
                                }
                            }

                            Rectangle {
                                id: phTrack
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                height: 4
                                radius: 2
                                color: Appearance.colors.colLayer2

                                Rectangle {
                                    height: parent.height
                                    width: parent.width * musicCard.progress
                                    radius: 2
                                    color: Appearance.colors.colPrimary
                                    Behavior on width {
                                        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                                    }
                                }
                            }
                            StyledText {
                                anchors.left: parent.left
                                anchors.top: phTrack.bottom
                                anchors.topMargin: 3
                                text: musicCard.hasPlayer ? TimerService.formatSeconds(Math.round(musicCard.position)) : "0:00"
                                font.family: Appearance.font.family.numbers
                                font.pixelSize: Tacit.size.meta
                                color: Tacit.inkFaint
                            }
                            StyledText {
                                anchors.right: parent.right
                                anchors.top: phTrack.bottom
                                anchors.topMargin: 3
                                visible: musicCard.lengthKnown
                                text: TimerService.formatSeconds(Math.round(musicCard.length))
                                font.family: Appearance.font.family.numbers
                                font.pixelSize: Tacit.size.meta
                                color: Tacit.inkFaint
                            }
                            StyledText {
                                anchors.right: parent.right
                                anchors.top: phTrack.bottom
                                anchors.topMargin: 3
                                visible: !musicCard.lengthKnown
                                text: "0:00"
                                font.family: Appearance.font.family.numbers
                                font.pixelSize: Tacit.size.meta
                                color: Tacit.inkFaint
                            }
                        }

                        // The transport, as IslandSheet's slot toolbar:
                        // [shuffle] previous, play, next [repeat]; the outer
                        // slots only exist when the player supports them.
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            height: 32
                            spacing: Tacit.space.s

                            IslandControlButton {
                                anchors.verticalCenter: parent.verticalCenter
                                implicitWidth: 30
                                implicitHeight: 30
                                visible: MprisController.shuffleSupported
                                glyph: "shuffle"
                                iconSize: 18
                                toggled: MprisController.hasShuffle
                                onActivated: MprisController.setShuffle(!MprisController.hasShuffle)
                            }
                            IslandControlButton {
                                anchors.verticalCenter: parent.verticalCenter
                                implicitWidth: 30
                                implicitHeight: 30
                                glyph: "skip_previous"
                                iconSize: 20
                                enabled: MprisController.canGoPrevious
                                onActivated: MprisController.previous()
                            }
                            IslandControlButton {
                                anchors.verticalCenter: parent.verticalCenter
                                implicitWidth: 34
                                implicitHeight: 34
                                glyph: MprisController.isPlaying ? "pause" : "play_arrow"
                                iconSize: 22
                                toggled: true
                                onActivated: MprisController.togglePlaying()
                            }
                            IslandControlButton {
                                anchors.verticalCenter: parent.verticalCenter
                                implicitWidth: 30
                                implicitHeight: 30
                                glyph: "skip_next"
                                iconSize: 20
                                enabled: MprisController.canGoNext
                                onActivated: MprisController.next()
                            }
                            IslandControlButton {
                                anchors.verticalCenter: parent.verticalCenter
                                implicitWidth: 30
                                implicitHeight: 30
                                visible: MprisController.loopSupported
                                glyph: MprisController.loopState === MprisLoopState.Track ? "repeat_one" : "repeat"
                                iconSize: 18
                                toggled: MprisController.loopState !== MprisLoopState.None
                                onActivated: MprisController.setLoopState(
                                    MprisController.loopState === MprisLoopState.None ? MprisLoopState.Playlist
                                    : MprisController.loopState === MprisLoopState.Playlist ? MprisLoopState.Track
                                    : MprisLoopState.None)
                            }
                        }
                    }
                }
            }

            Loader {
                id: sheetLoader
                anchors.fill: parent
                anchors.bottomMargin: root.view === "address" || root.view === "record" ? 0 : (root.timerRunning ? 38 : 0) + IslandController.openRowsHeight
                anchors.topMargin: root.view === "home" ? calWidget.implicitHeight + 8 : 0
                active: root.open || sheetHolder.opacity > 0
                // Home loads nothing here: its halves (calendar, profile, player)
                // and the rows under them are IslandContent's own. The address
                // takes keys from the first frame, so it loads in place too.
                asynchronous: root.view !== "address" && root.view !== "record"
                source: root.view === "address" ? "states/IslandAddress.qml" : root.view === "record" ? "states/IslandRecord.qml" : ""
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
                anchors.bottom: root.notchAtBottom ? undefined : parent.bottom
                anchors.bottomMargin: root.notchAtBottom ? 0 : 8 + (root.timerRunning ? 38 : 0)
                anchors.top: root.notchAtBottom ? parent.top : undefined
                anchors.topMargin: root.notchAtBottom ? 8 + (root.timerRunning ? 38 : 0) : 0
                spacing: 0



                // Just happened (Recents): type glyph, label, source app, age, one side action.
                // Click does the obvious thing (open / back on the clipboard) and folds; middle
                // click goes back to the window it came from; right click drops the row. Every
                // row drags out (text or file).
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
                                // the one side action: a command goes to a terminal prompt
                                IslandControlButton {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: recentRow.item.kind === "command"
                                    implicitWidth: 26
                                    implicitHeight: 26
                                    glyph: "play_arrow"
                                    iconSize: 16
                                    onActivated: {
                                        Recents.run(recentRow.item);
                                        root.pinnedUntilVisit = false;
                                        root.open = false;
                                    }
                                }
                            }
                            MouseArea {
                                id: recentArea
                                anchors.fill: parent
                                anchors.rightMargin: recentRow.item.kind === "command" ? 34 : 0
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

        // The flying copy (flyMediaArt above): inside the clipping holder, so
        // it stays inside the notch's growing shape, above header and sheet.
        TacitPicture {
            id: flyArt
            z: 10
            visible: root.artFlightActive
            source: MprisController.activePlayer?.trackArtUrl ?? ""
            cache: true
            sourceSize: Qt.size(96, 96)
            Behavior on radius {
                NumberAnimation {
                    duration: root.artFlyDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: root.artFlyCurve
                }
            }
        }
        ParallelAnimation {
            id: flyAnim
            onFinished: root.artFlightActive = false

            NumberAnimation { target: flyArt; property: "x"; duration: root.artFlyDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: root.artFlyCurve; to: root.flyToX }
            NumberAnimation { target: flyArt; property: "y"; duration: root.artFlyDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: root.artFlyCurve; to: root.flyToY }
            NumberAnimation { target: flyArt; property: "width"; duration: root.artFlyDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: root.artFlyCurve; to: root.flyToW }
            NumberAnimation { target: flyArt; property: "height"; duration: root.artFlyDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: root.artFlyCurve; to: root.flyToH }
        }
    }
}
