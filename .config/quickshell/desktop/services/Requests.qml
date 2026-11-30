pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "../config"

// Keyboard / IPC entry points. Per-screen surfaces listen and act only when
// they sit on the focused monitor.
Singleton {
    id: root

    signal popout(string id)
    signal closePopouts()
    signal session()
    signal dashboard(string action)
    signal osd(string label, string icon, real value)
    signal deck(string view)   // deck | dashboard | settings | player; empty closes

    GlobalShortcut {
        appid: "desktop"
        name: "launcher"
        description: "Toggle the launcher"
        onPressed: Launcher.toggle()
    }

    // bare SUPER is bound on release, which arrives as a lone "released"
    // event; it needs its own shortcut so SUPER+Space does not fire twice
    GlobalShortcut {
        appid: "desktop"
        name: "launcherRelease"
        description: "Toggle the launcher from a key release"
        onReleased: Launcher.toggle()
    }

    GlobalShortcut {
        appid: "desktop"
        name: "clipboard"
        description: "Open clipboard history"
        onPressed: {
            Launcher.show();
            Launcher.query = Config.launcher.clipPrefix;
        }
    }

    GlobalShortcut {
        appid: "desktop"
        name: "session"
        description: "Open the session / power menu"
        onPressed: root.session()
    }

    GlobalShortcut {
        appid: "desktop"
        name: "audio"
        description: "Open the audio popout"
        onPressed: root.popout("audio")
    }

    GlobalShortcut {
        appid: "desktop"
        name: "network"
        description: "Open the network popout"
        onPressed: root.popout("network")
    }

    GlobalShortcut {
        appid: "desktop"
        name: "bluetooth"
        description: "Open the bluetooth popout"
        onPressed: root.popout("bluetooth")
    }

    GlobalShortcut {
        appid: "desktop"
        name: "notifications"
        description: "Open the notification centre"
        onPressed: root.popout("notifications")
    }

    GlobalShortcut {
        appid: "desktop"
        name: "kgrid"
        description: "Open the KGrid popout"
        onPressed: root.popout("kgrid")
    }

    GlobalShortcut {
        appid: "desktop"
        name: "dashboard"
        description: "Toggle the top-centre dashboard"
        onPressed: root.dashboard("toggle")
    }

    GlobalShortcut {
        appid: "desktop"
        name: "overview"
        description: "Toggle the workspace overview"
        onPressed: Overview.toggle()
    }

    IpcHandler {
        target: "dashboard"

        function toggle(): void {
            root.dashboard("toggle");
        }

        function open(): void {
            root.dashboard("open");
        }

        function close(): void {
            root.dashboard("close");
        }
    }

    IpcHandler {
        target: "deck"

        function open(view: string): void {
            root.deck(view || "deck");
        }

        // closes when that view is already up
        function toggle(view: string): void {
            root.deck("toggle:" + (view || "deck"));
        }

        function close(): void {
            root.deck("");
        }
    }

    // for scripts with values of their own (keyboard backlight, a fan curve)
    IpcHandler {
        target: "osd"

        function display(label: string, icon: string, value: real): void {
            root.osd(label, icon, value);
        }
    }

    IpcHandler {
        target: "popout"

        function open(id: string): void {
            root.popout(id);
        }

        function close(): void {
            root.closePopouts();
        }
    }

    IpcHandler {
        target: "screenshot"

        function region(): void {
            Picker.start("save");
        }

        function regionCopy(): void {
            Picker.start("copy");
        }

        function cancel(): void {
            Picker.cancel();
        }

        // global logical coordinates, read from the live screen; mode "save" or "copy"
        function capture(mode: string, x: int, y: int, w: int, h: int): void {
            Picker.mode = mode === "copy" ? "copy" : "save";
            Picker.captureLive(x, y, w, h);
        }
    }

    GlobalShortcut {
        appid: "desktop"
        name: "screenshot"
        description: "Region screenshot (satty)"
        onPressed: Picker.start("save")
    }

    GlobalShortcut {
        appid: "desktop"
        name: "screenshotCopy"
        description: "Region screenshot to clipboard"
        onPressed: Picker.start("copy")
    }
}
