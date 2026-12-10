pragma Singleton

import QtQuick
import qs.modules.common
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

/**
 * The power mode, chosen for the charger and for the battery, as Windows has it: Settings > Battery sets both, the
 * control panel the one in use now, and plugging in or out switches between them. This singleton remembers the two
 * choices in its own state file and applies the one in use with power-profiles-daemon (powerprofilesctl), so the
 * daemon must be installed and running; without it the rows do nothing. Without a choice: fastest on the charger,
 * balanced on battery.
 */
Singleton {
    id: root

    // KIT_POWER_MODE (or the old TACIT_POWER_MODE): another file, for a test. The file only remembers the two
    // choices; power-profiles-daemon is what applies them.
    readonly property string path: Quickshell.env("KIT_POWER_MODE") || Quickshell.env("TACIT_POWER_MODE") || `${Directories.state}/user/power-mode`
    // power-profiles-daemon answered the probe (powerprofilesctl get): without it the rows do nothing
    property bool available: false
    property string onCharger: "fastest"
    property string onBattery: "balanced"
    // the last profile could not be set (no daemon, or it refused): Settings' rows say so instead of
    // only snapping back
    property bool refused: false

    readonly property bool charging: !UPower.onBattery
    readonly property string current: root.charging ? root.onCharger : root.onBattery
    // plugging in or out applies the choice remembered for that side
    onChargingChanged: root.applyCurrent()

    // power-profiles-daemon's names for this shell's three modes
    function profileOf(mode: string): string {
        return mode === "saver" ? "power-saver" : mode === "fastest" ? "performance" : "balanced";
    }
    function applyCurrent(): void {
        if (!root.available) {
            probe.running = true;
            return;
        }
        Quickshell.execDetached(["powerprofilesctl", "set", root.profileOf(root.current)]);
    }

    Process {
        id: probe
        command: ["powerprofilesctl", "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                const got = this.text.trim();
                root.available = ["power-saver", "balanced", "performance", "custom"].includes(got);
                root.refused = !root.available;
                if (root.available)
                    root.applyCurrent();
            }
        }
    }

    Component.onCompleted: probe.running = true

    readonly property var modes: [
        { value: "saver", label: "Saves battery", glyph: "energy_savings_leaf" },
        { value: "balanced", label: "Balanced", glyph: "airwave" },
        { value: "fastest", label: "Fastest", glyph: "speed" }
    ]
    function labelOf(mode: string): string {
        return (root.modes.find(m => m.value === mode) ?? root.modes[1]).label;
    }
    function glyphOf(mode: string): string {
        return (root.modes.find(m => m.value === mode) ?? root.modes[1]).glyph;
    }
    // what a mode does, in a line
    function say(mode: string): string {
        switch (mode) {
        case "fastest": return "Full speed. Uses more power, and the fan may run";
        case "saver": return "Slower and cooler, so the battery lasts longer";
        default: return "Speeds up for work and slows down when there is none";
        }
    }

    function set(source: string, mode: string): void {
        if (!root.modes.some(m => m.value === mode))
            return;
        if (source === "charger")
            root.onCharger = mode;
        else
            root.onBattery = mode;
        modeFile.setText(`charger=${root.onCharger}\nbattery=${root.onBattery}\n`);
        if (root.charging === (source === "charger"))
            root.applyCurrent();
    }
    // the control panel: the mode for whichever is in use now
    function setCurrent(mode: string): void {
        root.set(root.charging ? "charger" : "battery", mode);
    }
    function cycleCurrent(): void {
        const order = ["saver", "balanced", "fastest"];
        root.setCurrent(order[(order.indexOf(root.current) + 1) % order.length]);
    }

    FileView {
        id: modeFile
        path: root.path
        watchChanges: true
        printErrors: false
        // in place, as the file was under the old root-owned folder
        atomicWrites: false
        onFileChanged: reload()
        // the state file could not be written: show the modes the file really holds
        onSaveFailed: {
            root.refused = true;
            reload();
        }
        onLoaded: {
            for (const line of text().split("\n")) {
                const [key, value] = line.split("=");
                if (!root.modes.some(m => m.value === value))
                    continue;
                if (key === "charger")
                    root.onCharger = value;
                else if (key === "battery")
                    root.onBattery = value;
            }
            root.applyCurrent();
        }
        onLoadFailed: root.applyCurrent()
    }
}
