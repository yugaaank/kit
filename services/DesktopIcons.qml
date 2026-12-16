pragma Singleton
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions

/**
 * The files of the person's Desktop folder, shown on the desktop as a grid of icons
 * (modules/ii/desktopIcons, the Ambxst way: square cells, column-major). This keeps what the
 * grid needs: the list, the order the icons sit in (saved by file name in
 * state/user/desktopicons.json), what is selected, and the actions. Every file operation is a
 * Files job (Jobs, scripts/files/job.sh), so each one has its Undo and reports as Files' do.
 * A file with no saved place joins the end of the order; dragging icons reorders it. (The grid
 * order replaced Tacit's freeform places: an old desktopicons.json migrates on first load.)
 * In free mode the same drags drop the icons where they let go instead: places are saved as
 * fractions of the screen (freePlaces, same file), so they survive a resolution change, and the
 * order is kept untouched — switching back to the grid shows it again.
 */
Singleton {
    id: root

    readonly property string home: FileUtils.trimFileProtocol(Directories.home)
    property string dir: root.home + "/Desktop"
    property bool hidden: false
    property bool freeMode: false       // false: the grid; true: icons sit where they were dropped
    property var order: []             // file names in grid order (the saved arrangement)
    property var freePlaces: ({})      // file name -> [x, y] as fractions of the screen, free mode only
    property var legacyPlaces: ({})    // pre-grid freeform places, migrated to order on first load
    property bool migrated: false
    property var entries: []           // [{ name, path, dir, glyph, picture, icon, label }], folders first, then oldest first
    property var displayed: []         // entries in grid order: saved order first, newcomers at the end
    property var desktopInfo: ({})     // .desktop path -> { label, icon } parsed from the file itself
    property string parsedSet: ""
    property var iconFiles: ({})       // bare icon name -> file path in the GTK theme ("" = the theme has none)
    property var iconPending: []       // names the resolver in flight was asked for
    property var selected: []          // names
    property string cursor: ""         // the keyboard's tag
    property string editing: ""        // the tag whose name is a field
    property int dropCount: 0          // files held over the desktop (the ghost tag says what letting go does)
    property bool dropArmed: false     // a picture held long enough to become the wallpaper: no ghost then
    readonly property bool dropShown: root.dropCount > 0 && !root.dropArmed && !root.hidden
    property string undoJob: ""        // the last finished job of ours that has an undo
    signal said(string text, string words)   // the line for the Notice; words "Undo" or ""

    // ------------------------------------------------------------------ the folder
    Process {
        id: whereProc
        running: true
        command: ["bash", "-c", "d=$(xdg-user-dir DESKTOP 2>/dev/null); [ -z \"$d\" -o \"$d\" = \"$HOME\" ] && d=\"$HOME/Desktop\"; mkdir -p \"$d\"; printf '%s' \"$d\""]
        stdout: StdioCollector {
            onStreamFinished: if (text.trim().length > 0) root.dir = text.trim()
        }
    }
    FolderListModel {
        id: folder
        folder: "file://" + root.dir.split("/").map(encodeURIComponent).join("/")
        showDirs: true
        showFiles: true
        showHidden: false
        showDotAndDotDot: false
        sortField: FolderListModel.Name
    }
    Connections {
        target: folder
        function onCountChanged() { rebuild.restart(); }
        function onStatusChanged() { rebuild.restart(); }
        function onDataChanged() { rebuild.restart(); }
    }
    Timer { id: rebuild; interval: 40; onTriggered: root.refresh() }

    function refresh() {
        const list = [];
        for (let i = 0; i < folder.count; i++) {
            const name = folder.get(i, "fileName");
            const isDir = folder.get(i, "fileIsDir");
            const path = FileUtils.trimFileProtocol(folder.get(i, "filePath").toString());
            const kind = Things.kindOf(path + (isDir ? "/" : ""));
            // the icon the grid shows: a picture beats all (below); otherwise the
            // GTK theme's icon for the kind (or the launcher's own Icon=), resolved
            // to a file path by iconResolve; an absolute Icon= passes straight through.
            // Until resolution lands (or the theme has no such icon), the glyph shows.
            let iconName = root.iconNameFor(kind);
            let label = name;
            let glyph = Things.glyphFor(kind);
            if (!isDir && name.endsWith(".desktop")) {
                // a launcher: its own Name=/Icon= win (parsed async into desktopInfo),
                // then the installed app's; the glyph is the fallthrough picture
                const info = root.desktopInfo[path] ?? null;
                const de = DesktopEntries.byId(name.slice(0, -8)) ?? DesktopEntries.byId(name);
                iconName = (info && info.icon.length > 0) ? info.icon : (de?.icon ?? "application-x-executable");
                glyph = "launch";
                label = (info && info.label.length > 0) ? info.label : (de?.name ?? name);
            }
            const icon = iconName.startsWith("/") ? iconName : (root.iconFiles[iconName] ?? "");
            list.push({
                "name": name, "path": path, "dir": isDir,
                "glyph": glyph,
                "picture": !isDir && /\.(jpe?g|png|webp|gif|bmp)$/i.test(name) ? "file://" + path.split("/").map(encodeURIComponent).join("/") : "",
                "icon": icon, "iconName": iconName, "label": label,
                "at": folder.get(i, "fileModified").getTime()
            });
        }
        // folders first, then the oldest: a new file joins the end of the order
        list.sort((a, b) => (a.dir === b.dir ? 0 : a.dir ? -1 : 1) || a.at - b.at || a.name.localeCompare(b.name));
        root.entries = list;
        // one-time migration: Tacit's freeform places become a grid order, read
        // column by column (leftmost column first, top to bottom within it)
        if (!root.migrated && root.loaded) {
            root.migrated = true;
            if (root.order.length === 0 && Object.keys(root.legacyPlaces).length > 0) {
                const placed = list.filter(e => root.legacyPlaces[e.name] !== undefined);
                placed.sort((a, b) => {
                    const pa = root.legacyPlaces[a.name], pb = root.legacyPlaces[b.name];
                    return (Math.round(pa[0] / 120) - Math.round(pb[0] / 120)) || pa[1] - pb[1] || a.name.localeCompare(b.name);
                });
                root.order = placed.map(e => e.name);
                root.save();
            }
        }
        const byName = ({});
        list.forEach(e => byName[e.name] = e);
        const inOrder = new Set(root.order);
        root.displayed = root.order.filter(n => byName[n] !== undefined).map(n => byName[n])
            .concat(list.filter(e => !inOrder.has(e.name)));
        // resolve bare icon names through the GTK theme (the one GTK apps use),
        // once per name; entries pick the paths up on the refresh that follows
        const wanted = [...new Set(list.map(e => e.iconName).filter(n => n.length > 0 && !n.startsWith("/") && !(n in root.iconFiles)))];
        if (wanted.length > 0 && !iconResolve.running) {
            root.iconPending = wanted;
            const script = [
                "import gi, sys",
                "gi.require_version('Gtk', '3.0')",
                "from gi.repository import Gtk",
                "Gtk.init([])",
                "t = Gtk.IconTheme.get_default()",
                "for n in sys.argv[1:]:",
                "    i = t.lookup_icon(n, 48, 0)",
                "    print(n + chr(9) + (i.get_filename() if i else ''), flush=True)",
            ].join("\n");
            iconResolve.command = ["python3", "-c", script].concat(wanted);
            iconResolve.running = true;
        }
        // (re)parse launchers whose set changed: Name=/Icon= from the files themselves
        const launchers = list.filter(e => !e.dir && e.name.endsWith(".desktop")).map(e => e.path);
        const key = launchers.join("\n");
        if (key !== root.parsedSet) {
            root.parsedSet = key;
            if (launchers.length > 0) {
                desktopParse.command = ["bash", "-c",
                    "for f in \"$@\"; do icon=$(grep -m1 '^Icon=' -- \"$f\" 2>/dev/null | cut -d= -f2-); nm=$(grep -m1 '^Name=' -- \"$f\" 2>/dev/null | cut -d= -f2-); printf '%s\t%s\t%s\n' \"$f\" \"$icon\" \"$nm\"; done",
                    "bash"].concat(launchers);
                desktopParse.running = true;
            }
        }
        const have = list.map(e => e.name);
        root.selected = root.selected.filter(n => have.includes(n));
        if (!have.includes(root.cursor))
            root.cursor = "";
    }
    function entry(name) { return root.entries.find(e => e.name === name) ?? null; }

    // bare icon-theme names per kind; .desktop Icon= and app icons join these
    // and are resolved through the GTK theme below (Ambxst's table on Things' kinds)
    function iconNameFor(kind) {
        switch (kind) {
        case "folder": return "folder";
        case "image": return "image-x-generic";
        case "video": return "video-x-generic";
        case "audio": return "audio-x-generic";
        case "pdf": return "application-pdf";
        case "doc": return "x-office-document";
        case "archive": return "package-x-generic";
        case "code": return "text-x-script";
        case "text": return "text-x-generic";
        }
        return "application-octet-stream";
    }

    // bare name -> file path in the theme GTK apps are using right now
    // (Gtk.IconTheme default: follows gsettings/settings.ini, so a theme
    // change applies from the next shell start). Unanswered names settle
    // as "" (the glyph shows) and are not asked twice.
    Process {
        id: iconResolve
        stdout: StdioCollector {
            onStreamFinished: {
                const files = Object.assign({}, root.iconFiles);
                let changed = false;
                for (const line of text.split("\n")) {
                    const parts = line.split("\t");
                    if (parts.length === 2 && parts[0].length > 0 && files[parts[0]] !== parts[1]) {
                        files[parts[0]] = parts[1];
                        changed = true;
                    }
                }
                for (const n of root.iconPending) {
                    if (!(n in files)) {
                        files[n] = "";
                        changed = true;
                    }
                }
                root.iconPending = [];
                root.iconFiles = files;
                if (changed)
                    root.refresh();
            }
        }
    }

    // .desktop Name=/Icon= for every launcher on the Desktop, one pass:
    // "path<TAB>icon<TAB>name" per line, fed back through desktopInfo + refresh
    Process {
        id: desktopParse
        stdout: StdioCollector {
            onStreamFinished: {
                const info = ({});
                for (const line of text.split("\n")) {
                    const parts = line.split("\t");
                    if (parts.length === 3 && parts[0].length > 0)
                        info[parts[0]] = { "icon": parts[1], "label": parts[2] };
                }
                const changed = JSON.stringify(info) !== JSON.stringify(root.desktopInfo);
                root.desktopInfo = info;
                if (changed)
                    root.refresh();
            }
        }
    }

    // ------------------------------------------------------------------ what is saved
    readonly property string filePath: FileUtils.trimFileProtocol(`${Directories.state}/user/desktopicons.json`)
    property bool loaded: false
    function save() {
        if (root.loaded)
            saveTimer.restart();
    }
    Timer {
        id: saveTimer; interval: 400
        onTriggered: {
            const fp = ({});
            for (const n in root.freePlaces)
                if (root.entry(n) !== null)
                    fp[n] = root.freePlaces[n];
            stateFile.setText(JSON.stringify({ "hidden": root.hidden, "mode": root.freeMode ? "free" : "snap", "order": root.order.filter(n => root.entry(n) !== null), "freePlaces": fp }));
        }
    }
    FileView {
        id: stateFile
        path: Qt.resolvedUrl(root.filePath)
        // watched: Settings is its own process and writes this file too (its Desktop page
        // carries the same toggles); without this the shell would only see them on a restart
        watchChanges: true
        onLoaded: {
            try {
                const s = JSON.parse(stateFile.text());
                const nextOrder = Array.isArray(s.order) ? s.order.filter(n => typeof n === "string") : root.order;
                const fp = ({});
                for (const k in (s.freePlaces ?? ({})))
                    if (Array.isArray(s.freePlaces[k]) && s.freePlaces[k].length === 2 && typeof s.freePlaces[k][0] === "number" && typeof s.freePlaces[k][1] === "number")
                        fp[k] = s.freePlaces[k];
                const p = ({});
                for (const k in (s.places ?? ({})))
                    if (Array.isArray(s.places[k]) && s.places[k].length === 2)
                        p[k] = s.places[k];
                // our own saves echo back through the watcher; applying the same state
                // again would rebuild every icon for nothing
                const same = (s.hidden === true) === root.hidden && (s.mode === "free") === root.freeMode
                    && JSON.stringify(nextOrder) === JSON.stringify(root.order)
                    && JSON.stringify(fp) === JSON.stringify(root.freePlaces)
                    && JSON.stringify(p) === JSON.stringify(root.legacyPlaces);
                if (!same) {
                    root.hidden = s.hidden === true;
                    root.freeMode = s.mode === "free";
                    root.order = nextOrder;
                    root.freePlaces = fp;
                    root.legacyPlaces = p;
                    root.refresh();   // the saved order applies as soon as it lands
                }
            } catch (e) {}
            root.loaded = true;
        }
        onLoadFailed: root.loaded = true
        Component.onCompleted: reload()
    }
    function setHidden(v) {
        root.hidden = v;
        root.save();
    }
    function setFreeMode(v) {
        if (root.freeMode === v)
            return;
        root.freeMode = v;
        root.save();
    }
    // free places land as a batch: the dragged names -> [fx, fy]; one save, one rebuild
    // of the board (the reassignment is what the board's bindings listen for)
    function setFreePlaces(places) {
        const merged = Object.assign({}, root.freePlaces);
        for (const n in places)
            merged[n] = places[n];
        root.freePlaces = merged;
        root.save();
    }
    // For the Settings app, which runs in its own process: its toggles are asked of the shell
    // over IPC (a file write alone does not reach a running shell; the watcher misses writes
    // that land while it reloads), and saved here as usual.
    IpcHandler {
        target: "desktopIcons"
        function freeOn(): bool {
            return root.freeMode;
        }
        function applyFree(on: bool): void {
            root.setFreeMode(on);
        }
        function applyHidden(hidden: bool): void {
            root.setHidden(hidden);
        }
    }
    // drag-drop: the dragged names (the selection, in display order) land as a
    // block starting at target in the grid order; everyone else closes up
    function moveTo(names, target) {
        const seq = root.displayed.map(e => e.name);
        const moving = seq.filter(n => names.includes(n));
        if (moving.length === 0)
            return;
        const rest = seq.filter(n => !names.includes(n));
        const at = Math.max(0, Math.min(target, rest.length));
        root.order = rest.slice(0, at).concat(moving, rest.slice(at));
        root.save();
    }

    // ------------------------------------------------------------------ selection
    function selectOnly(name) { root.selected = name === "" ? [] : [name]; root.cursor = name; }
    function toggle(name) {
        root.selected = root.selected.includes(name) ? root.selected.filter(n => n !== name) : root.selected.concat([name]);
        root.cursor = name;
    }
    function extendTo(name) {
        const names = root.displayed.map(e => e.name);
        const a = names.indexOf(root.cursor === "" ? name : root.cursor), b = names.indexOf(name);
        if (a < 0 || b < 0) { root.selectOnly(name); return; }
        root.selected = names.slice(Math.min(a, b), Math.max(a, b) + 1);
        root.cursor = name;
    }
    function selectAll() { root.selected = root.entries.map(e => e.name); }
    function clear() { root.selected = []; root.cursor = ""; root.editing = ""; }

    // ------------------------------------------------------------------ actions (Files' jobs)
    readonly property var mine: ({})    // job id -> the sentence to say when it is done ("" = the job's own)
    function run(op, args, sentence) {
        const id = Jobs.start(op, args);
        root.mine[id] = sentence ?? "";
        return id;
    }
    Connections {
        target: Jobs
        function onJobFinished(job) {
            if (root.mine[job.id] === undefined)
                return;
            const sentence = root.mine[job.id];
            delete root.mine[job.id];
            if (job.undo)                                      // a stopped or failed copy: the undo of what it finished
                root.undoJob = job.id;
            if (job.state === "done" && job.op === "rename" && job.undo)
                return;                                        // the name changing in the tag is the answer
            root.said(job.state === "done" && sentence.length > 0 ? sentence : Jobs.label(job), job.undo ? "Undo" : "");
        }
    }
    Connections {
        target: Things
        function onOpenFailed(path, why) { if (path.startsWith(root.dir + "/")) root.said(why, ""); }
    }
    function undo() {
        if (root.undoJob.length === 0)
            return;
        const id = Jobs.undo(root.undoJob);
        root.undoJob = "";
        if (id)
            root.mine[id] = "";
    }
    function open(name) {
        const e = root.entry(name);
        if (!e)
            return;
        if (e.dir)
            Files.open(e.path, "");
        else
            Things.open(e.path);
    }
    function trash(names) {
        const paths = names.map(n => root.entry(n)?.path ?? "").filter(p => p.length > 0);
        if (paths.length === 0)
            return;
        root.run("trash", paths);
        root.selected = [];
    }
    function nameTaken(name, except) {
        return root.entries.some(e => e.name === name && e.name !== except);
    }
    function rename(name, to) {
        const e = root.entry(name);
        const clean = (to ?? "").trim();
        root.editing = "";
        if (!e || clean.length === 0 || clean === name || clean.includes("/") || root.nameTaken(clean, name))
            return;
        root.order = root.order.map(n => n === name ? clean : n);
        if (root.freePlaces[name] !== undefined) {
            const fp = Object.assign({}, root.freePlaces);
            fp[clean] = fp[name];
            delete fp[name];
            root.freePlaces = fp;
        }
        if (root.order.includes(clean))
            root.save();
        root.selected = [clean];
        root.cursor = clean;
        root.run("rename", [e.path, clean]);
    }
    // files dropped on the desktop: Files' own drag moves, others copy; Ctrl forces a copy, Shift a move. A picture or a
    // link dragged from a web page comes as its https address, not a file: there is nothing to copy (as on the drop shelf)
    function put(urls, modifiers, internal) {
        const paths = urls.filter(u => u.toString().startsWith("file://")).map(u => FileUtils.trimFileProtocol((() => { try { return decodeURIComponent(u.toString()); } catch (e) { return u.toString(); } })()))
            .filter(p => p.length > 0 && p !== root.dir && !root.dir.startsWith(p + "/"));
        const op = (modifiers & Qt.ControlModifier) ? "copy" : (modifiers & Qt.ShiftModifier) ? "move" : (internal ? "move" : "copy");
        const list = paths.filter(p => !(op === "move" && Files.parent(p) === root.dir));
        if (list.length === 0)
            return;
        root.run(op, ["keep", root.dir].concat(list), list.length === 1 ? Translation.tr("Put 1 file on the Desktop")
            : Translation.tr("Put %1 files on the Desktop").arg(list.length));
    }
}
