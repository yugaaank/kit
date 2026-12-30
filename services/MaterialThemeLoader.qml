pragma Singleton
pragma ComponentBehavior: Bound

import qs
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Loads preset colours through the shared Material role names.
 * It is necessary to run reapplyTheme() on startup because Singletons are lazily loaded.
 */
Singleton {
    id: root
    property string filePath: Directories.generatedMaterialThemePath
    // Only the desktop writes palettes and exports app themes. Other apps just watch the result.
    property bool managesPalette: false
    property var presets: []
    readonly property string selectedPreset: presets.some(p => p.value === Config.options.appearance.palette.preset)
        ? Config.options.appearance.palette.preset : "catppuccin-mocha"
    readonly property string presetName: presets.find(p => p.value === selectedPreset)?.displayName ?? "Catppuccin Mocha"
    property string themeError: ""
    property bool palettePending: false
    onManagesPaletteChanged: requestPalette()
    onSelectedPresetChanged: requestPalette()

    function requestPalette() {
        if (!root.managesPalette || !Config.ready || root.presets.length === 0) return;
        root.palettePending = true;
        paletteLater.restart();
    }

    FileView {
        path: `${Directories.assetsPath}/color-schemes.json`
        onLoaded: {
            try {
                const catalog = JSON.parse(text());
                root.presets = Object.keys(catalog).map(key => {
                    const scheme = catalog[key];
                    const c = scheme.colors;
                    return { value: key, displayName: scheme.name,
                        swatches: [c.primary, c.secondary, c.tertiary, c.background] };
                });
                root.requestPalette();
            } catch (error) {
                root.themeError = "Could not read the colour schemes";
                console.error(error);
            }
        }
    }

    Connections {
        target: Config
        function onReadyChanged() { root.requestPalette(); }
    }
    Connections {
        target: Config.options.appearance.wallpaperTheming
        function onEnableAppsAndShellChanged() { root.requestPalette(); }
        function onEnableQtAppsChanged() { root.requestPalette(); }
        function onEnableTerminalChanged() { root.requestPalette(); }
    }
    Timer {
        id: paletteLater
        interval: 50
        onTriggered: {
            if (paletteProc.running || !root.palettePending) return;
            root.palettePending = false;
            paletteProc.exec([Directories.wallpaperSwitchScriptPath, "--theme", root.selectedPreset]);
        }
    }
    Process {
        id: paletteProc
        stderr: StdioCollector { id: paletteErrors }
        onExited: code => {
            root.themeError = code === 0 ? "" : "Could not apply the colour scheme";
            if (code !== 0) {
                console.error(paletteErrors.text);
                Quickshell.execDetached(["notify-send", "Could not apply the colour scheme", root.presetName]);
            }
            themeFileView.reload();
            delayedFileRead.restart();
            if (root.palettePending) paletteLater.restart();
        }
    }

    function reapplyTheme() {
        themeFileView.reload()
    }

    // Retry a temporarily missing file while a preset is first being written.
    property int readAttempts: 0
    // the m3keys Appearance actually declares (error_dim in the file has none;
    // reading a missing QML property warns, so membership is tested against
    // this set instead of probing the object)
    property var knownM3Keys: null
    function retryRead() {
        // useLockTheme()/useLiveTheme() blank filePath for a tick; there is nothing to re-read yet
        if (root.filePath.length === 0 || root.readAttempts >= 5) return
        root.readAttempts++
        themeFileView.reload()
        delayedFileRead.restart()
    }

    function applyColors(fileContent) {
        if ((fileContent ?? "").length === 0) {
            root.retryRead()
            return
        }
        let json
        try {
            json = JSON.parse(fileContent)
        } catch (e) {
            root.retryRead()
            return
        }
        root.readAttempts = 0
        if (root.knownM3Keys === null) {
            root.knownM3Keys = new Set();
            for (const k in Appearance.m3colors)
                root.knownM3Keys.add(k);
        }
        for (const key in json) {
            if (json.hasOwnProperty(key)) {
                // Convert snake_case to CamelCase
                const camelCaseKey = key.replace(/_([a-z])/g, (g) => g[1].toUpperCase())
                const m3Key = `m3${camelCaseKey}`
                if (root.knownM3Keys.has(m3Key))
                    Appearance.m3colors[m3Key] = json[key]
            }
        }
        Appearance.m3colors.darkmode = (Appearance.m3colors.m3background.hslLightness < 0.5)
    }

    function resetFilePathNextTime() {
        resetFilePathNextWallpaperChange.enabled = true
    }

    function useLockTheme() {
        root.filePath = ""
        root.filePath = Directories.generatedLockMaterialThemePath
    }

    function useLiveTheme() {
        root.filePath = ""
        root.filePath = Directories.generatedMaterialThemePath
    }

    Connections {
        id: resetFilePathNextWallpaperChange
        enabled: false
        target: Config.options.background
        function onWallpaperPathChanged() {
            root.filePath = ""
            root.filePath = Directories.generatedMaterialThemePath
            resetFilePathNextWallpaperChange.enabled = false
        }
    }

    // A new account has no generated palette to watch yet. Re-arm the watcher until it exists.
    property string missingPath: ""
    // a different file starts again at the quick retry
    onMissingPathChanged: missingRetry.tries = 0
    Timer {
        id: missingRetry
        // 2 s, then 10 s, then 60 s: a file that never comes (theming off) is not polled every 2 s all session
        property int tries: 0
        interval: tries < 5 ? 2000 : tries < 10 ? 10000 : 60000
        repeat: true
        running: root.missingPath.length > 0
        onRunningChanged: if (!running) tries = 0
        onTriggered: {
            tries++;
            const p = root.missingPath;
            root.filePath = "";
            root.filePath = p;
        }
    }

    Timer {
        id: delayedFileRead
        interval: Config.options?.hacks?.arbitraryRaceConditionDelay ?? 100
        repeat: false
        running: false
        onTriggered: {
            root.applyColors(themeFileView.text())
        }
    }

    FileView {
        id: themeFileView
        path: Qt.resolvedUrl(root.filePath)
        watchChanges: true
        onFileChanged: {
            this.reload()
            delayedFileRead.start()
        }
        onLoadedChanged: {
            if (themeFileView.loaded)
                root.missingPath = ""
            const fileContent = themeFileView.text()
            root.applyColors(fileContent)
        }
        // Loud on purpose. A missing colors.json used to fail silently and the shell just came
        // up in Appearance.qml's literal defaults, which reads as a broken design, not a
        // missing file. The `filePath` guard keeps useLockTheme()/useLiveTheme(), which blank
        // filePath for one tick to force a reload, from firing a false alarm.
        onLoadFailed: error => {
            if (root.filePath.length > 0 && root.missingPath !== root.filePath) {
                console.error("[MaterialThemeLoader] Could not load the selected colour scheme.");
                console.error(`[MaterialThemeLoader]   missing or unreadable file: ${root.filePath}`);
                console.error(`[MaterialThemeLoader]   FileView error code: ${error}`);
                console.error(`[MaterialThemeLoader]   Apply it again with ${Directories.wallpaperSwitchScriptPath}.`);
            }
            root.resetFilePathNextTime();
            if (root.filePath.length > 0)
                root.missingPath = root.filePath;
        }
    }
}
