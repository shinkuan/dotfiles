pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import "../config"

// cliphist history for the clipboard panel (SUPER+V): the entries sorted
// into kinds, the full text of the selected one, and paste — copy the entry,
// close, and send the paste keys to the window that had focus (Ctrl+Shift+V
// for terminals, Ctrl+V elsewhere).
Singleton {
    id: root

    property bool open: false
    property list<var> entries: []   // { id, line, preview, kind, format, w, h, size }
    property string query: ""
    property string filter: "all"    // all | text | link | image
    property int selected: 0
    property string target: ""       // class of the window a paste goes to
    property bool wipeArmed: false
    property string body: ""         // the selected text in full (up to 64 KiB)
    property string bodyId: ""
    readonly property list<string> filters: ["all", "text", "link", "image"]
    readonly property list<var> shown: entries.filter(e => (filter === "all" || e.kind === filter || (filter === "text" && (e.kind === "colour" || e.kind === "file"))) && (query === "" || e.preview.toLowerCase().includes(query.toLowerCase())))
    readonly property var current: shown[Math.min(selected, shown.length - 1)] ?? null
    readonly property string cacheDir: `${Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache"}/desktop-shell/clip`
    readonly property list<string> terminals: ["foot", "footclient", "kitty", "Alacritty", "alacritty", "org.wezfurlong.wezterm", "com.mitchellh.ghostty", "xterm", "konsole", "org.kde.konsole", "org.gnome.Console", "gnome-terminal-server", "org.gnome.Terminal"]

    function show(): void {
        query = "";
        filter = "all";
        selected = 0;
        wipeArmed = false;
        // the wayland app id is there at once; Hyprland's IPC copy may be stale
        target = ToplevelManager.activeToplevel?.appId || Hyprland.activeToplevel?.lastIpcObject?.class || "";
        list.running = true;
        open = true;
    }

    function hide(): void {
        open = false;
    }

    function toggle(): void {
        if (open)
            hide();
        else
            show();
    }

    function count(kind: string): int {
        return kind === "all" ? entries.length : entries.filter(e => e.kind === kind || (kind === "text" && (e.kind === "colour" || e.kind === "file"))).length;
    }

    function move(delta: int): void {
        selected = Math.max(0, Math.min(shown.length - 1, selected + delta));
    }

    function nextFilter(delta: int): void {
        const i = filters.indexOf(filter);
        filter = filters[(i + delta + filters.length) % filters.length];
        selected = 0;
    }

    function classify(preview: string): string {
        if (/^\[\[ binary data .* (png|jpe?g|webp|bmp|gif) /.test(preview))
            return "image";
        if (/^(https?|ftp):\/\/\S+$/.test(preview.trim()))
            return "link";
        if (/^file:\/\//.test(preview))
            return "file";
        if (/^#([0-9a-f]{3}|[0-9a-f]{6}|[0-9a-f]{8})$/i.test(preview.trim()))
            return "colour";
        return "text";
    }

    function imageFile(id: string): string {
        return `${cacheDir}/${id}.img`;
    }

    // decode an image into the cache once; the rename keeps a half-written
    // file from ever being read while another row decodes the same clip
    function decodeCommand(id: string): list<string> {
        return ["sh", "-c", '[ -s "$1" ] || { mkdir -p "$(dirname "$1")" && cliphist decode "$2" > "$1.$$" && mv -f "$1.$$" "$1"; }; echo "$1"', "_", imageFile(id), id];
    }

    function copy(e): void {
        if (!e)
            return;
        Quickshell.execDetached(["sh", "-c", 'cliphist decode "$1" | wl-copy', "_", e.id]);
        hide();
    }

    // closing hands focus back to the window first; the keys follow it
    function paste(e): void {
        if (!e)
            return;
        const keys = terminals.includes(target) ? "-M ctrl -M shift -k v -m shift -m ctrl" : "-M ctrl -k v -m ctrl";
        hide();
        Quickshell.execDetached(["sh", "-c", `cliphist decode "$1" | wl-copy && sleep 0.15 && wtype ${keys}`, "_", e.id]);
    }

    // to the AirDrop target picked in the AirDrop panel
    function airdrop(e): void {
        if (!e || !AirDrop.available)
            return;
        hide();
        AirDrop.shareClip(e.line);
    }

    function remove(e): void {
        if (!e)
            return;
        Quickshell.execDetached(["sh", "-c", "printf '%s\\n' \"$1\" | cliphist delete", "_", e.line]);
        entries = entries.filter(x => x.id !== e.id);
        selected = Math.min(selected, Math.max(0, shown.length - 1));
    }

    // the whole history, on a second press
    function wipe(): void {
        if (!wipeArmed) {
            wipeArmed = true;
            disarm.restart();
            return;
        }
        wipeArmed = false;
        Quickshell.execDetached(["cliphist", "wipe"]);
        entries = [];
    }

    onQueryChanged: selected = 0
    onCurrentChanged: {
        if (current && current.kind !== "image" && current.id !== bodyId) {
            body = "";
            bodyId = current.id;
            fetch.command = ["sh", "-c", 'cliphist decode "$1" | head -c 65536', "_", current.id];
            fetch.running = true;
        }
    }

    Timer {
        id: disarm

        interval: 3000
        onTriggered: root.wipeArmed = false
    }

    Process {
        id: list

        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                for (const line of text.split("\n")) {
                    const tab = line.indexOf("\t");
                    if (tab < 0)
                        continue;
                    const preview = line.slice(tab + 1);
                    const img = preview.match(/^\[\[ binary data (.*?) (png|jpe?g|webp|bmp|gif) (\d+)x(\d+) \]\]$/);
                    out.push({
                        id: line.slice(0, tab),
                        line,
                        preview: img ? `${img[2].toUpperCase()} ${img[3]}×${img[4]}` : preview,
                        kind: img ? "image" : root.classify(preview),
                        format: img ? img[2].toUpperCase() : "",
                        size: img ? img[1].toUpperCase() : "",
                        w: img ? +img[3] : 0,
                        h: img ? +img[4] : 0
                    });
                }
                root.entries = out;
            }
        }
    }

    Process {
        id: fetch

        stdout: StdioCollector {
            onStreamFinished: root.body = text
        }
    }

    IpcHandler {
        target: "clipboard"

        function toggle(): void {
            root.toggle();
        }

        function open(): void {
            root.show();
        }

        function close(): void {
            root.hide();
        }
    }
}
