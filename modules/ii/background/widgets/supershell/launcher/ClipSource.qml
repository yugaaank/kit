import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions

// Clipboard rows (supershell, MIT) from cliphist (newest first, capped).
// Text → `text` / `link` icon; images → thumbnail decoded once into the
// shell's cache (Directories.cache/cliphist). cliphist has no timestamps, so
// rows carry no age. A missing cliphist binary (or an empty db) just gives an
// empty list. Sensitive entries are already skipped by `cliphist store`
// (CLIPBOARD_STATE=sensitive). Copy only, no synthetic paste: wl-copy
// outlives the launcher and keeps the offer.
Item {
    id: src

    property string query: ""
    readonly property string bin: "cliphist"
    readonly property int cap: 200
    // A plain path (Directories.cache is a file:// URL): the shell script
    // that decodes thumbnails into it wants a filesystem path.
    readonly property string cacheDir: FileUtils.trimFileProtocol(Directories.cache + "/cliphist")

    // { id, line, text, image, fmt, w, h, key }
    property var entries: []
    // thumb key -> file url
    property var thumbs: ({})
    property var pending: []
    property var batch: []

    readonly property var rows: {
        const words = src.query.trim().toLowerCase().split(/\s+/).filter(w => w.length > 0);
        const out = [];
        for (const e of src.entries) {
            const hay = (e.image ? "image " + e.w + "x" + e.h : e.text).toLowerCase();
            if (!words.every(w => hay.indexOf(w) >= 0))
                continue;
            if (e.image)
                out.push({
                    "key": e.id,
                    "lead": "thumb",
                    "icon": "image",
                    "thumb": e.key,
                    "title": "Image",
                    "sub": e.w > 0 ? "Image · " + e.w + "×" + e.h : "Image",
                    "meta": "",
                    "entry": e
                });
            else {
                const link = /^(https?:\/\/|www\.)\S+$/i.test(e.text);
                out.push({
                    "key": e.id,
                    "lead": "icon",
                    "icon": link ? "link" : "text",
                    "thumb": "",
                    "title": e.text,
                    "sub": link ? "Link" : "Text",
                    "meta": "",
                    "entry": e
                });
            }
        }
        return out;
    }

    function refresh() {
        lister.running = false;
        lister.running = true;
    }

    function parse(raw) {
        const list = [];
        for (const line of raw.split("\n")) {
            const tab = line.indexOf("\t");
            if (tab <= 0)
                continue;
            const id = line.slice(0, tab);
            if (!/^\d+$/.test(id))
                continue;
            const preview = line.slice(tab + 1);
            const bin = /^\[\[ binary data [\d.]+ \S+(?: ([\w+-]+))?(?: (\d+)x(\d+))? \]\]$/.exec(preview);
            if (bin) {
                const fmt = bin[1] || "";
                if (["png", "jpeg", "jpg", "gif", "bmp", "webp"].indexOf(fmt) < 0)
                    continue;   // non-image binary: nothing useful to show
                const w = bin[2] ? parseInt(bin[2]) : 0;
                const h = bin[3] ? parseInt(bin[3]) : 0;
                list.push({ "id": id, "line": line, "text": "", "image": true, "fmt": fmt, "w": w, "h": h, "key": id + "-" + w + "x" + h });
            } else {
                const text = preview.replace(/\s+/g, " ").trim();
                if (text.length === 0)
                    continue;
                list.push({ "id": id, "line": line, "text": text, "image": false, "fmt": "", "w": 0, "h": 0, "key": id });
            }
        }
        src.entries = list;
        for (const e of list)
            if (e.image)
                src.wantThumb(e);
    }

    // ─── thumbnails (lazy, generated once, batched) ──────────────────

    function wantThumb(e) {
        if (src.thumbs[e.key] || src.pending.some(p => p.key === e.key) || src.batch.some(p => p.key === e.key))
            return;
        src.pending = src.pending.concat([e]);
        src.kick();
    }

    function kick() {
        if (thumber.running || src.pending.length === 0)
            return;
        src.batch = src.pending;
        src.pending = [];
        thumber.command = ["sh", "-c", src.thumbScript, "sh", src.bin, src.cacheDir].concat(src.batch.map(e => e.id + ":" + e.key));
        thumber.running = true;
    }

    readonly property string thumbScript: 'b="$1"; d="$2"; shift 2; command -v "$b" >/dev/null 2>&1 || exit 0; mkdir -p "$d"\n'
        + 'for a; do id=${a%%:*}; k=${a#*:}; o="$d/$k.png"\n'
        + '  if [ ! -s "$o" ]; then t="$o.tmp"\n'
        + '    "$b" decode "$id" > "$t" 2>/dev/null || { rm -f "$t"; continue; }\n'
        + '    if command -v magick >/dev/null 2>&1 && magick "$t" -thumbnail "208x152^" -gravity center -extent 208x152 "png:$o" 2>/dev/null; then rm -f "$t"; else mv "$t" "$o"; fi\n'
        + '  fi\n'
        + '  [ -s "$o" ] && printf "%s\\n" "$k"\n'
        + 'done\n'

    // ─── actions ─────────────────────────────────────────────────────

    function mimeFor(fmt) {
        return fmt === "jpg" ? "image/jpeg" : "image/" + fmt;
    }

    // Copy only (no paste). wl-copy outlives the launcher and keeps the offer.
    function activate(row) {
        if (!row || !row.entry)
            return false;
        const e = row.entry;
        if (e.image)
            Quickshell.execDetached(["sh", "-c", '"$1" decode "$2" | wl-copy --type "$3"', "sh", src.bin, e.id, src.mimeFor(e.fmt)]);
        else
            Quickshell.execDetached(["sh", "-c", '"$1" decode "$2" | wl-copy', "sh", src.bin, e.id]);
        return true;
    }

    function remove(row) {
        if (!row || !row.entry)
            return;
        const e = row.entry;
        Quickshell.execDetached(["sh", "-c", 'command -v "$1" >/dev/null 2>&1 && printf "%s\\n" "$2" | "$1" delete', "sh", src.bin, e.line]);
        src.entries = src.entries.filter(x => x.id !== e.id);
    }

    Process {
        id: lister
        command: ["sh", "-c", 'command -v "$1" >/dev/null 2>&1 || exit 0; "$1" list 2>/dev/null | head -n "$2"', "sh", src.bin, String(src.cap)]
        stdout: StdioCollector {
            onStreamFinished: src.parse(text)
        }
    }

    Process {
        id: thumber
        stdout: StdioCollector {
            onStreamFinished: {
                const done = text.split("\n").filter(k => k.length > 0);
                if (done.length > 0) {
                    const next = {};
                    for (const k in src.thumbs)
                        next[k] = src.thumbs[k];
                    for (const k of done)
                        next[k] = "file://" + src.cacheDir + "/" + k + ".png";
                    src.thumbs = next;
                }
            }
        }
        onExited: {
            src.batch = [];
            src.kick();
        }
    }
}
