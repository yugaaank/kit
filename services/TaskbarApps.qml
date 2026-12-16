pragma Singleton

import qs.modules.common
import qs.services
import QtQuick
import Quickshell
import Quickshell.Wayland

Singleton {
    id: root

    // Entry ids are lower-cased below, while the config keeps whatever the user wrote
    // ("org.kde.Dolphin"), so every comparison against the pinned list folds case.
    function isPinned(appId) {
        const target = (appId ?? "").toLowerCase();
        return (Config.options.bar.pinnedApps ?? []).some(id => id.toLowerCase() === target);
    }

    function togglePin(appId) {
        const pins = Config.options.bar.pinnedApps ?? [];
        const target = (appId ?? "").toLowerCase();
        if (root.isPinned(appId)) {
            Config.options.bar.pinnedApps = pins.filter(id => id.toLowerCase() !== target)
        } else {
            Config.options.bar.pinnedApps = pins.concat([appId])
        }
    }

    property var _entriesById: ({})
    // One program under two ids: Thyris is pinned as "thyris" (its package's entry; "browser" on a development
    // machine) while its window says "browser-cef" (the engine's id); its windows go on the pinned one rather than a
    // second Thyris
    readonly property var aliases: ({ "browser-cef": root.isPinned("thyris") ? "thyris" : "browser" })

    // On eswm the dock backend is the source: its per-window entries
    // (active workspace, creation order, authoritative minimized/focused)
    // grouped per app here. Null until the first dock.entries reply, and
    // on Hyprland always — both keep the ToplevelManager path below.
    // (via WM.backend: EsBackend is a plain type WM instantiates, not a singleton)
    readonly property bool useDockBackend: WM.compositor === "eswm" && WM.backend?.dockEntries != null

    // A dock entry as a toplevel for the dock/taskbar consumers: the real
    // Quickshell toplevel when one matches by id, else a plain stand-in
    // carrying the backend's fields and an activate() that goes through
    // the backend's dock.activate (focus + un-minimize).
    function backendWindow(entry) {
        const top = ToplevelManager.toplevels.values.find(t => String(t.id) === String(entry.id));
        if (top)
            return top;
        const id = entry.id;
        return {
            "id": id,
            "appId": entry.appId,
            "title": entry.title,
            "minimized": entry.minimized,
            "focused": entry.focused,
            "activated": entry.focused,
            "mapped": !entry.minimized,
            "activate": () => WM.activateWindow(id)
        };
    }

    property list<var> apps: {
        var map = new Map();

        // Pinned apps
        const pinnedApps = Config.options?.bar.pinnedApps ?? [];
        for (const appId of pinnedApps) {
            if (!map.has(appId.toLowerCase())) map.set(appId.toLowerCase(), ({
                pinned: true,
                toplevels: []
            }));
        }

        // Ignored apps
        const ignoredRegexStrings = Config.options?.bar.ignoredAppRegexes ?? [];
        // a config list is a Qt sequence: it has map and filter, not flatMap (which threw and emptied the dock)
        const ignoredRegexes = ignoredRegexStrings.map(pattern => {
            try {
                return new RegExp(pattern, "i");
            } catch (e) {
                return null;
            }
        }).filter(re => re !== null);
        // Open windows: eswm's dock entries when the backend feeds them,
        // else the toplevel manager's windows. The backend lists only the
        // active workspace, so windows on other workspaces join from the
        // window list (same refresh batch) — the taskbar/dock keep showing
        // every opened app and only the active marking follows the switch.
        if (root.useDockBackend) {
            const seen = new Set();
            for (const entry of WM.backend.dockEntries) {
                if (ignoredRegexes.some(re => re.test(entry.appId))) continue;
                const key = root.aliases[(entry.appId ?? "").toLowerCase()] ?? (entry.appId ?? "").toLowerCase();
                if (!map.has(key)) map.set(key, ({
                    pinned: false,
                    toplevels: []
                }));
                map.get(key).toplevels.push(root.backendWindow(entry));
                seen.add(String(entry.id));
            }
            for (const w of WM.windowList) {
                if (seen.has(String(w.id)) || ignoredRegexes.some(re => re.test(w.appId))) continue;
                const key = root.aliases[(w.appId ?? "").toLowerCase()] ?? (w.appId ?? "").toLowerCase();
                if (!map.has(key)) map.set(key, ({
                    pinned: false,
                    toplevels: []
                }));
                map.get(key).toplevels.push(root.backendWindow({
                    "id": w.id, "appId": w.appId, "title": w.title,
                    "minimized": w.minimized, "focused": w.focused
                }));
            }
        } else {
            for (const toplevel of ToplevelManager.toplevels.values) {
                if (ignoredRegexes.some(re => re.test(toplevel.appId))) continue;
                const key = root.aliases[toplevel.appId.toLowerCase()] ?? toplevel.appId.toLowerCase();
                if (!map.has(key)) map.set(key, ({
                    pinned: false,
                    toplevels: []
                }));
                map.get(key).toplevels.push(toplevel);
            }
        }

        var values = [];

        // Reuse the entry object for an id instead of building a new one: the dock's delegates
        // keep their hover state and click-to-cycle position only while identity survives, and
        // this binding re-runs on every window open and close.
        for (const [key, value] of map) {
            let entry = root._entriesById[key];
            if (entry) {
                entry.toplevels = value.toplevels;
                entry.pinned = value.pinned;
            } else {
                entry = appEntryComp.createObject(root, { appId: key, toplevels: value.toplevels, pinned: value.pinned });
                root._entriesById[key] = entry;
            }
            values.push(entry);
        }
        for (const key of Object.keys(root._entriesById)) {
            if (!map.has(key)) {
                root._entriesById[key].destroy();
                delete root._entriesById[key];
            }
        }

        return values;
    }

    component TaskbarAppEntry: QtObject {
        id: wrapper
        required property string appId
        required property list<var> toplevels
        required property bool pinned
    }
    Component {
        id: appEntryComp
        TaskbarAppEntry {}
    }
}