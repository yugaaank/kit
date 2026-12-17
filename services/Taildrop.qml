pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// Taildrop service: peer discovery, sending, and the receive loop. Adapted
// from supershell (github.com/d1rshan/supershell, MIT).
//
//   peers     [{ name, host, address, os, online, icon }] — online file targets
//   refresh() rescan (cheap; ignored while a scan runs)
//   send(peer, urls) → bool   start `tailscale file cp`; result is a toast
//   sending / sendingTo (address) / progress (0..1, -1 unknown)
//
// Receiving has no UI: scripts/taildrop/receive-taildrop.py drains the inbox
// into ~/Downloads (clipboard.txt goes to the clipboard) and posts its own
// toast. The singleton is created on first use (the desktop widget), so the
// receive loop runs while that widget is on the desktop.
Singleton {
    id: root

    property var peers: []
    property bool sending: false
    property string sendingTo: ""
    property real progress: -1

    property var _peer: null
    property int _count: 0
    property string _error: ""

    function refresh() {
        if (!scan.running)
            scan.running = true;
    }

    // Short display name from a hostname: "iphone-15" → "iPhone",
    // "galaxy-tab-s9" → "Tab S9", else a prettified hostname.
    function shortName(host) {
        const h = (host || "").split(".")[0].toLowerCase();
        const word = w => /\d/.test(w) && w.length <= 4 ? w.toUpperCase() : w.charAt(0).toUpperCase() + w.slice(1);
        const words = s => s.split(/[-_\s]+/).filter(w => w.length).map(word).join(" ");
        let m;
        if (/iphone/.test(h))
            return "iPhone";
        if (/ipad/.test(h))
            return "iPad";
        if (/macbook/.test(h))
            return "MacBook";
        if ((m = h.match(/(?:galaxy-)?tab-(.+)$/)))
            return "Tab " + words(m[1]);
        if ((m = h.match(/^(?:samsung-)?galaxy-(.+)$/)))
            return "Galaxy " + words(m[1]);
        if ((m = h.match(/^(?:google-)?pixel-(.+)$/)))
            return "Pixel " + words(m[1]);
        return words(h) || host;
    }

    // Material glyph names for the widget's circles.
    function iconFor(os, name) {
        const n = (name || "").toLowerCase();
        if (/tab|pad/.test(n))
            return "tablet";
        if (os === "iOS" || os === "android")
            return "smartphone";
        return "laptop";
    }

    function _paths(urls) {
        let files = [];
        for (const url of urls) {
            const value = url.toString();
            if (!value.startsWith("file://"))
                continue;
            try {
                const path = decodeURIComponent(value.substring(7));
                if (path.startsWith("/"))
                    files.push(path);
            } catch (e) {}
        }
        return files;
    }

    function send(peer, urls) {
        const files = _paths(urls);
        if (!files.length || sending || !peer)
            return false;
        _peer = peer;
        _count = files.length;
        _error = "";
        progress = -1;
        sendingTo = peer.address;
        sending = true;
        transfer.command = ["tailscale", "file", "cp", ...files, peer.address + ":"];
        transfer.running = true;
        return true;
    }

    function _finish(ok) {
        const name = _peer ? _peer.name : "";
        notify(ok ? "Sent" : "Couldn't send",
            ok ? (_count === 1 ? "1 file" : _count + " files") + " to " + name
               : (_error || "Check Tailscale and try again"));
        if (ok)
            progress = 1;
        clearTimer.interval = ok ? 450 : 0;
        clearTimer.restart();
    }

    function notify(title, body) {
        Quickshell.execDetached(["busctl", "--user", "call", "org.freedesktop.Notifications",
            "/org/freedesktop/Notifications", "org.freedesktop.Notifications", "Notify",
            "susssasa{sv}i", "Taildrop", "0", "", title, body, "0", "0", "5000"]);
    }

    Component.onCompleted: refresh()

    Timer {
        id: clearTimer
        onTriggered: {
            root.sending = false;
            root.sendingTo = "";
            root.progress = -1;
            root._peer = null;
        }
    }

    // Online peers that accept files (`--targets`), with OS from status.
    Process {
        id: scan
        command: ["sh", "-c", "tailscale file cp --targets 2>/dev/null; echo '---'; tailscale status --json 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                const split = text.indexOf("---\n");
                if (split < 0) {
                    root.peers = [];
                    return;
                }
                let info = {};
                try {
                    const all = JSON.parse(text.substring(split + 4)).Peer || {};
                    for (const key in all) {
                        const p = all[key];
                        for (const ip of p.TailscaleIPs || [])
                            info[ip] = { os: p.OS, online: p.Online };
                    }
                } catch (e) {}
                root.peers = text.substring(0, split).split("\n").filter(l => l.trim().length).map(line => {
                    const parts = line.trim().split("\t");
                    const host = parts[1] || parts[0];
                    const i = info[parts[0]] || {};
                    return {
                        address: parts[0],
                        host: host,
                        name: root.shortName(host),
                        os: i.os || "",
                        online: !(parts[2] || "").includes("offline") && i.online !== false,
                        icon: root.iconFor(i.os, host)
                    };
                }).filter(p => p.online);
            }
        }
    }

    Process {
        id: transfer
        stderr: SplitParser {
            splitMarker: "\r"
            onRead: data => {
                const line = data.trim();
                if (!line)
                    return;
                const m = line.match(/(\d+(?:\.\d+)?)%/g);
                if (m)
                    root.progress = Math.min(1, parseFloat(m[m.length - 1]) / 100);
                else
                    root._error = line.split("\n").pop();
            }
        }
        onExited: (code, exitStatus) => root._finish(code === 0)
    }

    // Keep the inbox drained while the shell runs.
    Process {
        id: receiver
        running: true
        command: ["python3", "-I", Quickshell.shellPath("scripts/taildrop/receive-taildrop.py")]
        onExited: (code, exitStatus) => {
            receiveRetry.interval = code === 0 ? 1000 : 15000;
            receiveRetry.restart();
        }
    }
    Timer {
        id: receiveRetry
        onTriggered: receiver.running = true
    }
}
