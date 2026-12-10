pragma Singleton
import QtQuick
import Quickshell

/**
 * Runtime-only Hyprland option writes (`hyprctl keyword`), replacing Tacit's
 * version, which rewrote the session's config files through a Python helper
 * — files this standalone shell does not own. The Settings app's Windows
 * page is the only caller (set/setMany). Under a non-Hyprland compositor
 * hyprctl simply fails and the writes go nowhere. Resets reload the user's
 * own config, which is the runtime equivalent of undoing the overrides.
 */
Singleton {
    id: root

    signal reloaded

    function set(key, value) {
        Quickshell.execDetached(["hyprctl", "keyword", key, String(value)]);
    }

    function setMany(map) {
        for (const k in map)
            set(k, map[k]);
    }

    function reset(key) {
        Quickshell.execDetached(["hyprctl", "reload"]);
    }

    function resetMany(keys) {
        Quickshell.execDetached(["hyprctl", "reload"]);
    }
}
