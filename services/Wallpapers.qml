import qs
import qs.modules.common
import qs.modules.common.models
import qs.modules.common.functions
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
pragma Singleton
pragma ComponentBehavior: Bound

/**
 * Keeps the wallpaper library grouped by preset, and applies pictures through the renderer.
 */
Singleton {
    id: root

    property string thumbgenScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/thumbnails/thumbgen-venv.sh`
    property string generateThumbnailsMagickScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/thumbnails/generate-thumbnails-magick.sh`
    property alias directory: folderModel.folder
    readonly property string effectiveDirectory: FileUtils.trimFileProtocol(folderModel.folder.toString())
    readonly property string libraryDirectory: {
        const settings = Config.options.wallpaperSelector;
        if (settings.organizedPath) return settings.organizedPath;
        if (/\/Wallpapers\/?$/i.test(settings.userPath)) return settings.userPath;
        return `${FileUtils.trimFileProtocol(Directories.pictures)}/Wallpapers`;
    }
    readonly property string themeDirectory: `${root.libraryDirectory}/By Theme/${MaterialThemeLoader.selectedPreset}`
    property url defaultFolder: FileUtils.fileUrl(root.themeDirectory)
    property var wallpaperGroups: ({})
    // Shared pictures belong to no individual preset.
    readonly property var themeCounts: {
        const counts = {};
        for (const [path, file] of Object.entries(root.wallpaperGroups)) {
            if (!root.hiddenByWorkSafety(path))
                counts[file.group] = (counts[file.group] ?? 0) + 1;
        }
        return counts;
    }
    readonly property var availablePresets: MaterialThemeLoader.presets.filter(p => root.themeCounts[p.value] > 0)
    readonly property var themedWallpapers: Object.keys(root.wallpaperGroups).filter(path => {
        const group = root.wallpaperGroups[path].group;
        return group === MaterialThemeLoader.selectedPreset && !root.hiddenByWorkSafety(path);
    })
    property bool managesLibrary: false
    property bool sortPending: false
    property var assignments: []
    readonly property bool sorting: sortProc.running || root.sortPending
    property string sortingError: ""
    property bool indexMissing: false
    onLibraryDirectoryChanged: {
        if (!root.managesLibrary) return;
        if (libraryWatch.running) {
            libraryWatch.stopping = true;
            libraryWatch.running = false;
        }
        watchRestart.restart();
        root.sortWallpapers();
    }
    onThemeDirectoryChanged: root.directory = FileUtils.fileUrl(root.themeDirectory)

    // Only explicit choices start a switch. Loading saved settings or moving a
    // picture during sorting must never pick a second wallpaper.
    property string pendingPicture: ""
    property string pendingTheme: ""

    function nextPreset() {
        const presets = root.availablePresets;
        if (!presets.length) return;
        const index = presets.findIndex(p => p.value === MaterialThemeLoader.selectedPreset);
        root.selectPreset(presets[(index + 1) % presets.length].value);
    }

    function selectPreset(value) {
        if (!root.availablePresets.some(p => p.value === value)
                || value === MaterialThemeLoader.selectedPreset) return;
        root.pendingPicture = "";
        root.pendingTheme = "";
        Config.options.appearance.palette.preset = value;
        if (Config.options.wallpaperSelector.linkTheme) {
            root.pendingTheme = value;
            root.sortWallpapers();
        }
        Config.writeNow();
    }

    function matchPicture(group) {
        if (Config.options.wallpaperSelector.linkTheme
                && MaterialThemeLoader.presets.some(p => p.value === group))
            Config.options.appearance.palette.preset = group;
    }

    function finishMatch(result) {
        if (!Config.options.wallpaperSelector.linkTheme) {
            root.pendingPicture = root.pendingTheme = "";
            return;
        }
        const current = Config.options.background.wallpaperPath;
        if (root.pendingPicture && root.pendingPicture === current && result.groups[current]) {
            root.pendingPicture = "";
            root.matchPicture(result.groups[current]);
            Config.writeNow();
        }
        if (!root.pendingTheme || root.pendingTheme !== MaterialThemeLoader.selectedPreset) return;
        const theme = root.pendingTheme;
        root.pendingTheme = "";
        const available = Object.keys(result.groups).filter(path => path !== current && !root.hiddenByWorkSafety(path));
        const matches = available.filter(path => result.groups[path] === theme);
        if (matches.length) root.apply(matches[Math.floor(Math.random() * matches.length)], true, false);
    }

    function followMoves(moved, groups) {
        if (!Object.keys(moved).length) return;
        const background = Config.options.background;
        const focus = Object.assign({}, background.wallpaperFocus ?? {});
        for (const [from, to] of Object.entries(moved)) {
            if (focus[from]) {
                focus[to] = focus[from];
                delete focus[from];
            }
        }
        background.wallpaperFocus = focus;
        if (moved[background.lockWall]) background.lockWall = moved[background.lockWall];
        if (moved[root.previewPath]) root.previewPath = moved[root.previewPath];
        root.used = [...new Set(root.used.map(path => moved[path] ?? path))];
        usedFile.setText(JSON.stringify(root.used));
        const current = moved[background.wallpaperPath];
        if (moved[root.pendingPicture]) root.pendingPicture = moved[root.pendingPicture];
        if (current) {
            if (!root.pendingTheme) root.matchPicture(groups[current]);
            root.apply(current, true, false);
        }
        else Config.writeNow();
    }

    function groupFor(path) {
        const record = root.wallpaperGroups[path];
        if (record) return record.group;
        const prefix = `${root.libraryDirectory}/By Theme/`;
        return path.startsWith(prefix) ? path.slice(prefix.length).split("/")[0] : "shared";
    }
    function sortWallpapers(path = "", group = "") {
        if (!Config.ready) return;
        if (path.length > 0 && group.length > 0)
            root.assignments.push([path, group]);
        root.sortPending = true;
        sortLater.restart();
    }
    FileView {
        id: sortedIndex
        path: `${root.libraryDirectory}/By Theme/.index.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            root.indexMissing = false;
            try { root.wallpaperGroups = JSON.parse(text()).files ?? {}; }
            catch (error) { root.sortingError = "Could not read the wallpaper groups"; }
        }
        onLoadFailed: {
            root.indexMissing = true;
            root.wallpaperGroups = ({});
        }
    }
    Timer {
        interval: 2000
        repeat: true
        running: root.indexMissing && Config.ready
        // An app opened during the first scan has no index file to watch yet.
        onTriggered: sortedIndex.reload()
    }
    Timer {
        id: sortLater
        interval: 100
        onTriggered: {
            if (sortProc.running || !root.sortPending) return;
            root.sortPending = false;
            const command = ["bash", `${Directories.scriptPath}/colors/image-python.sh`,
                `${Directories.scriptPath}/colors/sort_wallpapers.py`, "--source", root.libraryDirectory];
            const current = Config.options.background.wallpaperPath;
            if (current.length > 0) command.push("--include", current);
            const assignment = root.assignments.shift();
            if (assignment) command.push("--assign", assignment[0], assignment[1]);
            sortProc.library = root.libraryDirectory;
            sortProc.exec(command);
        }
    }
    Process {
        id: sortProc
        property string library
        stdout: StdioCollector { id: sortOutput }
        stderr: StdioCollector { id: sortErrors }
        onExited: code => {
            root.sortingError = code === 0 ? "" : "Could not sort the wallpapers";
            if (code === 0) {
                try {
                    const result = JSON.parse(sortOutput.text);
                    root.followMoves(result.moved, result.groups);
                    if (sortProc.library === root.libraryDirectory && !root.sortPending)
                        root.finishMatch(result);
                    if (result.errors.length > 0)
                        root.sortingError = `${result.errors.length} wallpaper(s) could not be sorted`;
                } catch (error) { root.sortingError = "Could not read the sorting result"; }
            } else console.error(sortErrors.text);
            sortedIndex.reload();
            if (root.assignments.length > 0) root.sortPending = true;
            if (root.sortPending) sortLater.restart();
        }
    }
    Process {
        id: libraryWatch
        property bool stopping: false
        command: ["bash", `${Directories.scriptPath}/colors/image-python.sh`,
            `${Directories.scriptPath}/colors/watch_wallpapers.py`, "--source", root.libraryDirectory]
        stdout: SplitParser {
            onRead: line => {
                if (line === "changed") root.sortWallpapers();
            }
        }
        stderr: StdioCollector { id: watchErrors }
        onExited: code => {
            if (!libraryWatch.stopping && code !== 0)
                console.error(watchErrors.text.trim() || `Wallpaper watcher exited with code ${code}`);
            libraryWatch.stopping = false;
            watchRestart.restart();
        }
    }
    Timer {
        id: watchRestart
        interval: 1000
        onTriggered: {
            if (root.managesLibrary && Config.ready) libraryWatch.running = true;
        }
    }
    Timer {
        interval: 60000
        repeat: true
        running: root.managesLibrary && Config.ready
        // Recover from missed notifications, including a temporarily unavailable folder.
        onTriggered: root.sortWallpapers()
    }
    Connections {
        target: Config
        function onReadyChanged() {
            if (Config.ready && root.managesLibrary) {
                root.sortWallpapers();
                watchRestart.restart();
            }
        }
    }
    property alias folderModel: folderModel // Expose for direct binding when needed
    property string searchQuery: ""
    readonly property list<string> extensions: [
        "jpg", "jpeg", "png", "webp", "avif", "bmp", "svg", "gif",
        "mp4", "webm", "mkv", "mov"
    ]
    property list<string> wallpapers: [] // List of absolute file paths (without file://)
    // Work safety: a picture whose path has one of its file keywords is not shown while the network's name has one of
    // its network keywords. Everything that shows the wallpaper asks this (the desktop, its centred shape, the desktop
    // menu's pictures, the window menu's small screen); the desktop alone used to.
    function hiddenByWorkSafety(path) {
        const safety = Config.options.workSafety;
        return safety.enable.wallpaper
            && StringUtils.stringListContainsSubstring(String(path ?? "").toLowerCase(), safety.triggerCondition.fileKeywords)
            && StringUtils.stringListContainsSubstring(Network.networkName.toLowerCase(), safety.triggerCondition.networkNameKeywords);
    }
    readonly property bool thumbnailGenerationRunning: thumbgenProc.running
    property real thumbnailGenerationProgress: 0
    property string previewPath: ""  // Set during arrow navigation; empty by default
    property string confirmedPath: ""  // Holds confirmed path until config catches up

    signal changed()
    signal thumbnailGenerated(directory: string)
    signal thumbnailGeneratedFile(filePath: string)

    function load() {
        root.managesLibrary = true;
        root.sortWallpapers();
        watchRestart.restart();
        if (!Config.ready) {
            Config.readyChanged.connect(root.restoreVideo);
            return;
        }
        root.restoreVideo();
    }
    function restoreVideo() {
        if (!Config.ready) return;
        const path = Config.options.background.wallpaperPath;
        if (/\.(mp4|webm|mkv|mov|gif)$/i.test(path) && !root.hiddenByWorkSafety(path))
            Quickshell.execDetached([`${Directories.scriptPath}/apply-wallpaper-engine.sh`, "--image", path]);
    }

    function startPreview(path) {
        if (!path || path.length === 0) return;
        root.previewPath = path;
    }

    function stopPreview() {
        root.previewPath = "";
    }

    // Executions
    Process {
        id: applyProc
    }
    
    // Choosing a file for the wallpaper (or the lock): Files in pick mode, answered through
    // `wallpapers picked`. The KDE picker (kdialog in switchwall.sh) is left only for the key used
    // when the shell is dead (keybinds.lua, SUPER+,).
    property bool pickDarkMode: true
    property string pickTarget: "wallpaper"
    function openFallbackPicker(darkMode = Appearance.m3colors.darkmode, startDir = "") {
        root.pickDarkMode = darkMode;
        root.pickTarget = GlobalStates.wallpaperSelectorTarget;
        GlobalStates.wallpaperSelectorTarget = "wallpaper";
        Files.pick(startDir !== "" ? startDir : root.effectiveDirectory,
            FileUtils.trimFileProtocol(Quickshell.shellPath("shell.qml")), "wallpapers",
            root.pickTarget === "lockWall" ? "Use for the lock" : "Use as wallpaper");
    }
    function picked(paths) {
        const path = (paths ?? [])[0] ?? "";
        if (path.length === 0)
            return;
        if (root.pickTarget === "lockWall") {
            root.select(path, root.pickDarkMode, finalPath => Config.options.background.lockWall = finalPath);
            GlobalStates.wallpaperSelectorTarget = "wallpaper";
        } else {
            root.apply(path, root.pickDarkMode);
        }
    }

    // Pictures used as the wallpaper, newest first: the selector's "Yours" (WallpaperStrip.qml).
    // Kept in the user state folder, 40 at most.
    property var used: []
    FileView {
        id: usedFile
        path: `${Directories.userStateDir}/wallpapers-used.json`
        printErrors: false
        onLoaded: {
            try {
                const parsed = JSON.parse(usedFile.text());
                root.used = Array.isArray(parsed) ? parsed.filter(p => typeof p === "string") : [];
            } catch (e) {
                root.used = [];
            }
            root.remember(Config.options.background.wallpaperPath ?? "");
        }
        onLoadFailed: root.remember(Config.options.background.wallpaperPath ?? "")
    }
    // the wallpaper you have now is always the newest
    function remember(path) {
        if (!path || path.length === 0 || path.startsWith("file:"))
            return;
        if (root.used[0] === path)
            return;
        root.used = [path, ...root.used.filter(p => p !== path)].slice(0, 40);
        usedFile.setText(JSON.stringify(root.used));
    }

    // The part of a picture the desktop shows, kept per picture so it survives a restart: [x, y] in 0..1, the middle
    // when the person never chose. Newest 60 pictures are kept.
    function focusFor(path) {
        const f = Config.options.background.wallpaperFocus?.[FileUtils.trimFileProtocol(String(path ?? ""))];
        return f && f.length === 2 ? Qt.point(f[0], f[1]) : Qt.point(0.5, 0.5);
    }
    function setFocus(path, x, y) {
        const key = FileUtils.trimFileProtocol(String(path));
        const next = Object.assign({}, Config.options.background.wallpaperFocus ?? {});
        delete next[key];
        if (Math.abs(x - 0.5) > 0.002 || Math.abs(y - 0.5) > 0.002)
            next[key] = [Math.round(x * 1000) / 1000, Math.round(y * 1000) / 1000];
        const keys = Object.keys(next);
        for (let i = 0; i < keys.length - 60; i++)
            delete next[keys[i]];
        Config.options.background.wallpaperFocus = next;
        Config.writeNow();
    }

    // A picture's own size in pixels, read from its header once (Pillow is a dependency) and kept: Qt never scales a
    // decode up and gives no picture's size without decoding it, so the desktop needs it to cut a picture smaller than
    // the screen from its own pixels (WallpaperImage). (-1, -1) while it is read, (0, 0) when it cannot be.
    property var sizes: ({})
    property var sizeQueue: []
    function sizeFor(path) {
        const key = FileUtils.trimFileProtocol(String(path ?? ""));
        if (key === "")
            return Qt.size(0, 0);
        const s = root.sizes[key];
        if (s === undefined) {
            Qt.callLater(root.askSize, key);
            return Qt.size(-1, -1);
        }
        return Qt.size(s[0], s[1]);
    }
    function askSize(key) {
        if (root.sizes[key] !== undefined || root.sizeQueue.includes(key) || sizeProc.asking === key)
            return;
        root.sizeQueue.push(key);
        sizeProc.next();
    }
    Process {
        id: sizeProc
        property string asking: ""
        function next() {
            if (sizeProc.running || root.sizeQueue.length === 0)
                return;
            sizeProc.asking = root.sizeQueue.shift();
            // the path is an argument, never part of the script
            sizeProc.exec(["python3", "-I", "-c",
                "import sys\nfrom PIL import Image\ntry:\n    print(*Image.open(sys.argv[1]).size)\nexcept Exception:\n    print(0, 0)",
                sizeProc.asking]);
        }
        stdout: StdioCollector {
            onStreamFinished: {
                const n = text.trim().split(/\s+/).map(Number);
                const size = n.length === 2 && n.every(v => v >= 0) ? n : [0, 0];
                root.sizes = Object.assign({}, root.sizes, { [sizeProc.asking]: size });
            }
        }
        // after the output, and also when python3 could not start (no exited then), or the picture would wait for ever
        onRunningChanged: {
            if (sizeProc.running || sizeProc.asking === "")
                return;
            if (root.sizes[sizeProc.asking] === undefined)
                root.sizes = Object.assign({}, root.sizes, { [sizeProc.asking]: [0, 0] });
            sizeProc.asking = "";
            sizeProc.next();
        }
    }

    // An online picture (OnlineWallpapers.results item): downloaded to Pictures/Wallpapers, then
    // applied. The url and id come out of a provider's JSON: https only, the id reduced to
    // file-name characters, curl given argv (OnlineWallpaperGrid.qml did the same). A stalled transfer gives up (under
    // 1 KB/s for 30 s), or it held downloadProc and every later pick returned at the guard; and it is written beside the
    // picture's name until it is whole, so one cut off leaves no broken picture in the folder.
    function downloadAndApply(item, darkMode = Appearance.m3colors.darkmode) {
        const url = String(item?.full ?? "");
        if (downloadProc.running)
            return;
        if (!/^https:\/\//.test(url))
            return;
        const lower = url.toLowerCase().split("?")[0];
        const ext = lower.includes(".png") ? "png" : lower.includes(".webp") ? "webp" : "jpg";
        const id = String(item.id).replace(/[^A-Za-z0-9_-]/g, "_");
        const target = `${root.libraryDirectory}/${item.provider}-${id}.${ext}`;
        downloadProc.target = target;
        downloadProc.darkMode = darkMode;
        downloadProc.command = ["bash", "-c",
            'mkdir -p "$(dirname -- "$1")" || exit 1; curl -L --silent --fail --connect-timeout 10 --speed-limit 1024 --speed-time 30 -o "$1.part" -- "$2" && mv -f -- "$1.part" "$1" && exit 0; rm -f -- "$1.part"; exit 1',
            "wallpaper-download", target, url];
        downloadProc.running = true;
    }
    Process {
        id: downloadProc
        property string target: ""
        property bool darkMode: true
        onExited: exitCode => {
            if (exitCode === 0)
                root.apply(downloadProc.target, downloadProc.darkMode);
            else
                Quickshell.execDetached(["notify-send", Translation.tr("The picture did not download"), downloadProc.target, "-a", "Wallpaper"]);
        }
    }

    function apply(path, darkMode = Appearance.m3colors.darkmode, userChoice = true) {
        if (!path || path.length === 0) return;
        // A picker preview is only temporary. Clear it before changing the saved picture, or
        // Background.qml will keep preferring the preview over the picture we just chose.
        root.stopPreview();
        root.remember(path);
        if (userChoice) {
            root.pendingTheme = "";
            root.pendingPicture = "";
            if (Config.options.wallpaperSelector.linkTheme) {
                if (root.wallpaperGroups[path]) root.matchPicture(root.wallpaperGroups[path].group);
                else root.pendingPicture = path;
            }
        }
        // into the shell's own settings first, as the first run does: switchwall.sh writes the same path later, and a
        // write of its lost under the shell's left the old path on disk while confirmedPath kept the new picture on
        // screen, so it came back after a restart and Settings showed no preview (Discord 2026-10-22, Axy)
        Config.options.background.wallpaperPath = path;
        Config.writeNow();
        root.confirmedPath = path;
        Quickshell.execDetached([`${Directories.scriptPath}/apply-wallpaper-engine.sh`, "--mode", darkMode ? "dark" : "light", "--image", path]);
        root.sortWallpapers();
        root.changed()
    }

    Process {
        id: selectProc
        property string filePath: ""
        property bool darkMode: Appearance.m3colors.darkmode
        property var onFileSelected: null
        function select(filePath, darkMode = Appearance.m3colors.darkmode, onFileSelected = null) {
            selectProc.filePath = filePath
            selectProc.darkMode = darkMode
            selectProc.onFileSelected = onFileSelected
            selectProc.exec(["test", "-d", FileUtils.trimFileProtocol(filePath)])
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                setDirectory(selectProc.filePath);
                return;
            }
            if (selectProc.onFileSelected) {
                selectProc.onFileSelected(selectProc.filePath);
            } else {
                root.apply(selectProc.filePath, selectProc.darkMode);
            }
        }
    }

    function select(filePath, darkMode = Appearance.m3colors.darkmode, onFileSelected = null) {
        selectProc.select(filePath, darkMode, onFileSelected);
    }

    // Only the pictures: the folder model lists subfolders too, and a random pick that landed on
    // one just browsed into it instead of changing the wallpaper.
    function imagesInCurrentFolder() {
        const candidates = [];
        for (let i = 0; i < folderModel.count; i++) {
            if (folderModel.get(i, "fileIsDir")) continue;
            const path = folderModel.get(i, "filePath") || FileUtils.trimFileProtocol(folderModel.get(i, "fileURL"));
            // a folder that does not exist lists the working directory instead (quickshell-gotchas): only its own pictures
            if (path && path.startsWith(root.effectiveDirectory + "/")) candidates.push(path);
        }
        return candidates;
    }

    // A wallpaper that cannot be shown, said once: the background is one per screen and every screen's copy fails on
    // the same picture at the same moment (two screens, two notices). The same picture again later is said again.
    property string unloadableLast: ""
    property real unloadableAt: 0
    function reportUnloadable(path) {
        const now = Date.now();
        if (path === root.unloadableLast && now - root.unloadableAt < 10000) return;
        root.unloadableLast = path;
        root.unloadableAt = now;
        Quickshell.execDetached(["notify-send",
            Translation.tr("Wallpaper could not be loaded"),
            path,
            "-a", "Wallpaper switcher", "-c", "im.error"
        ]);
    }

    function randomFromTheme(darkMode = Appearance.m3colors.darkmode) {
        const available = root.themedWallpapers;
        const others = available.filter(path => path !== Config.options.background.wallpaperPath);
        const candidates = others.length > 0 ? others : available;
        if (candidates.length === 0) {
            Quickshell.execDetached(["notify-send",
                Translation.tr("No wallpaper to pick from"),
                root.themeDirectory, "-a", "Wallpaper switcher"
            ]);
            return;
        }
        root.apply(candidates[Math.floor(Math.random() * candidates.length)], darkMode);
    }

    function getRandomWallpaperPath(excludePath = "") {
        const excludeClean = FileUtils.trimFileProtocol(excludePath);
        const candidates = root.themedWallpapers.filter(path => path !== excludeClean);
        if (candidates.length === 0) return "";
        return candidates[Math.floor(Math.random() * candidates.length)];
    }

    Process {
        id: validateDirProc
        property string nicePath: ""
        function setDirectoryIfValid(path) {
            validateDirProc.nicePath = FileUtils.trimFileProtocol(path).replace(/\/+$/, "")
            if (/^\/*$/.test(validateDirProc.nicePath)) validateDirProc.nicePath = "/";
            // The path is typed or pasted, so it reaches the shell as an argument and never as
            // part of the script: a folder named with a quote or $(...) broke the test or ran.
            validateDirProc.exec([
                "bash", "-c",
                'if [ -d "$1" ]; then echo dir; elif [ -f "$1" ]; then echo file; else echo invalid; fi',
                "validate-dir", validateDirProc.nicePath
            ])
        }
        stdout: StdioCollector {
            onStreamFinished: {
                const result = text.trim()
                // Only a real folder moves the grid. It used to move first and read the answer
                // after, so a typo or a stale recent left an empty view and no way back.
                if (result === "dir") {
                    root.directory = Qt.resolvedUrl(validateDirProc.nicePath)
                } else if (result === "file") {
                    root.directory = Qt.resolvedUrl(FileUtils.parentDirectory(validateDirProc.nicePath))
                } else {
                    Quickshell.execDetached(["notify-send",
                        Translation.tr("No such folder"),
                        validateDirProc.nicePath, "-a", "Wallpaper switcher"
                    ]);
                }
            }
        }
    }
    function setDirectory(path) {
        validateDirProc.setDirectoryIfValid(path)
    }
    function navigateUp() {
        folderModel.navigateUp()
    }
    function navigateBack() {
        folderModel.navigateBack()
    }
    function navigateForward() {
        folderModel.navigateForward()
    }

    // Folder model
    FolderListModelWithHistory {
        id: folderModel
        folder: Qt.resolvedUrl(root.defaultFolder)
        caseSensitive: false
        // One glob per extension. Interpolating the term list straight into the template joined
        // it with a comma, so any two-word query became a glob that matched nothing.
        nameFilters: {
            const terms = root.searchQuery.split(" ").filter(s => s.length > 0);
            return root.extensions.map(ext => `*${terms.join("*")}*.${ext}`);
        }
        showDirs: true
        showDotAndDotDot: false
        showOnlyReadable: true
        sortField: FolderListModel.Time
        sortReversed: false
        onCountChanged: {
            root.wallpapers = []
            for (let i = 0; i < folderModel.count; i++) {
                const path = folderModel.get(i, "filePath") || FileUtils.trimFileProtocol(folderModel.get(i, "fileURL"))
                if (path && path.length) root.wallpapers.push(path)
            }
        }
    }

    // Thumbnail generation. The directory is explicit: setDirectory() only lands in a callback
    // after a subprocess, so a caller that set it a moment ago would generate for the old folder.
    function generateThumbnail(size: string, directory = root.effectiveDirectory) {
        if (!["normal", "large", "x-large", "xx-large"].includes(size)) throw new Error("Invalid thumbnail size");
        const dir = FileUtils.trimFileProtocol(String(directory));
        thumbgenProc.directory = dir
        thumbgenProc.running = false
        // argv, not a shell string: a folder name is user input and used to be pasted in bare.
        thumbgenProc.command = [
            "bash", "-c",
            '"$1" --size "$4" --machine_progress -d "$3" || "$2" --size "$4" -d "$3"',
            "thumbgen", root.thumbgenScriptPath, root.generateThumbnailsMagickScriptPath, dir, size,
        ]
        // console.log("[Wallpapers] Updating thumbnails with command ", thumbgenProc.command.join(" "))
        root.thumbnailGenerationProgress = 0
        thumbgenProc.running = true
    }
    Process {
        id: thumbgenProc
        property string directory
        stdout: SplitParser {
            onRead: data => {
                // print("thumb gen proc:", data)
                let match = data.match(/PROGRESS (\d+)\/(\d+)/)
                if (match) {
                    const completed = parseInt(match[1])
                    const total = parseInt(match[2])
                    root.thumbnailGenerationProgress = completed / total
                }
                match = data.match(/FILE (.+)/)
                if (match) {
                    const filePath = match[1]
                    root.thumbnailGeneratedFile(filePath)
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            // print("[Wallpapers] Thumbnail generation completed with exit code", exitCode)
            root.thumbnailGenerated(thumbgenProc.directory)
        }
    }

    // confirmedPath only bridges the wait for switchwall.sh to write config.json, and the
    // desktop prefers it over the config value. Once the config moves - to this picture or to
    // one set by a keybind, the file picker or the script from a terminal - it has to go.
    Connections {
        target: Config.options.background
        function onWallpaperPathChanged() {
            root.confirmedPath = "";
        }
    }

    // One timer for the machine. It used to live in the per-monitor Background window, so every
    // tick started one switchwall.sh per monitor at the same instant, all writing config.json.
    Timer {
        interval: Config.options.wallpaperSelector.changeInterval
        running: root.managesLibrary && Config.ready && Config.options.wallpaperSelector.changeInterval > 0
        repeat: true
        // Silent when there is nothing to pick: an unattended tick must not notify every time.
        onTriggered: if (root.themedWallpapers.length > 0) root.randomFromTheme()
    }

    IpcHandler {
        target: "wallpapers"

        function theme(value: string): void {
            root.selectPreset(value);
        }

        function apply(path: string): void {
            root.apply(path);
        }

        // Files' answer to openFallbackPicker: a JSON list of paths
        function picked(json: string): void {
            root.picked(JSON.parse(json));
        }
    }
}
