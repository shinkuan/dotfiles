pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Appearance constants plus the hot-loaded config.json (any key may be
// omitted; the defaults declared on the adapter apply).
Singleton {
    id: root

    readonly property string fontFamily: Theme.font
    readonly property string fontFamilyMono: Theme.fontMono
    readonly property string iconFont: Theme.lab ? "Material Symbols Sharp" : "Material Symbols Rounded"
    readonly property int fontSize: 13
    readonly property int iconSize: 21

    readonly property int radius: Theme.radiusItem
    readonly property int radiusLarge: Theme.radius
    readonly property int padding: Theme.padding

    readonly property real animSpeed: adapter.animation.scale
    readonly property int animDurationFast: Math.round(150 * animSpeed)
    readonly property int animDuration: Math.round(300 * animSpeed)
    readonly property int animDurationSlow: Math.round(500 * animSpeed)

    readonly property int borderThickness: adapter.border.thickness
    readonly property int borderRounding: adapter.border.rounding
    readonly property int barWidth: Theme.barSpan
    readonly property int barPinThreshold: adapter.bar.pinThreshold

    readonly property alias bar: adapter.bar
    readonly property alias appearance: adapter.appearance
    readonly property alias popouts: adapter.popouts
    readonly property alias dashboard: adapter.dashboard
    readonly property alias osd: adapter.osd
    readonly property alias kgrid: adapter.kgrid
    readonly property alias desktopClock: adapter.desktopClock
    readonly property alias calendar: adapter.calendar
    readonly property alias notifications: adapter.notifications
    readonly property alias idle: adapter.idle
    readonly property alias launcher: adapter.launcher
    readonly property alias screenshot: adapter.screenshot
    readonly property alias resources: adapter.resources
    readonly property alias brightness: adapter.brightness
    readonly property alias lock: adapter.lock
    readonly property alias player: adapter.player
    readonly property list<string> styles: ["lab", "rim", "ledger", "capsule", "signal", "poster", "frame", "classic"]

    // writes config.json back through the adapter (keys are preserved)
    function setStyle(name: string): void {
        if (!styles.includes(name)) {
            console.warn("Config: unknown style", name);
            return;
        }
        adapter.appearance.style = name;
        file.writeAdapter();
    }

    IpcHandler {
        target: "theme"

        function set(name: string): void {
            root.setStyle(name);
        }

        function get(): string {
            return adapter.appearance.style;
        }

        function cycle(): void {
            const i = root.styles.indexOf(adapter.appearance.style);
            root.setStyle(root.styles[(i + 1) % root.styles.length]);
        }

        function mode(name: string): void {
            root.setAppearance("mode", name, ["paper", "ink"]);
        }

        function accent(name: string): void {
            root.setAppearance("accent", name, Object.keys(Tokens.accents));
        }

        function type(name: string): void {
            root.setAppearance("type", name, ["geometric", "industrial", "technical"]);
        }
    }

    // writes one key of config.json through the adapter
    function setValue(section: string, key: string, value): void {
        adapter[section][key] = value;
        file.writeAdapter();
    }

    function setAppearance(key: string, value: string, allowed: list<string>): void {
        if (!allowed.includes(value)) {
            console.warn("Config: unknown", key, value);
            return;
        }
        adapter.appearance[key] = value;
        file.writeAdapter();
    }

    FileView {
        id: file

        path: Quickshell.shellDir + "/config.json"
        watchChanges: true
        atomicWrites: true
        onFileChanged: reload()
        onLoadFailed: err => {
            if (err !== FileViewError.FileNotFound)
                console.warn("Config: cannot load config.json:", FileViewError.toString(err));
        }

        adapter: JsonAdapter {
            id: adapter

            property JsonObject appearance: JsonObject {
                property string style: "lab"   // lab | rim | ledger | capsule | signal | poster | frame | classic
                property real opacity: 1       // panel alpha multiplier; below 1 the compositor blur shows through
                property string mode: "paper"   // paper | ink
                property string accent: "lime"  // lime | cyan | magenta | amber | violet
                property string type: "geometric"   // geometric | industrial | technical
                property bool glyph: true       // the activity letter drawn on the wallpaper
            }
            property JsonObject animation: JsonObject {
                property real scale: 0.8
            }
            property JsonObject border: JsonObject {
                property int thickness: 10
                property int rounding: 25
            }
            property JsonObject bar: JsonObject {
                property int width: 44
                property int pinThreshold: 20
                property bool autoHide: true   // false keeps the bar out permanently
                property bool trayCompact: true   // tray icons fold behind a chevron
                property bool showResources: true
                property string position: "left"   // left | right | top
                // order of bar entries; unknown ids are skipped
                property list<string> entries: ["kgrid", "spacer", "tray", "status", "clock", "power"]
            }
            property JsonObject dashboard: JsonObject {
                property bool showOnHover: true   // top-centre edge reveals it
                property int hotspot: 480          // width of that edge strip
                property int width: 1160
            }
            property JsonObject popouts: JsonObject {
                property bool showOnHover: true
                property int width: 340
                property int listHeight: 320
            }
            property JsonObject osd: JsonObject {
                property int hideDelay: 2000
            }
            property JsonObject kgrid: JsonObject {
                property bool osd: true
                property int hideDelay: 250
            }
            property JsonObject desktopClock: JsonObject {
                property string position: "bottom-right"
                property int margin: 48
                property int size: 112   // time height in px; the date scales with it
            }
            property JsonObject calendar: JsonObject {
                property string dir: ""   // empty: $XDG_DATA_HOME/desktop-shell/calendar
                property string url: ""   // CalDAV server (Radicale): root, principal or calendar-home URL; empty = local sources only
                property string username: ""
                property string passwordCommand: ""   // prints the password; empty = the systemd-creds file from `desktop-calendar set-password`
                property list<string> collections: []   // calendar names to show; empty = all of them
                property string todoList: ""   // calendar that takes new tasks; empty = the first one accepting tasks
                property int refreshMinutes: 10
                property int upcomingDays: 7
                property int doneDays: 7   // completed tasks stay listed this long
            }
            property JsonObject notifications: JsonObject {
                property int timeout: 5000
                property int criticalTimeout: 0
                property int maxHistory: 200
                property int width: 380
                property string position: "top-right"   // top-right | bottom-right | top-left | bottom-left
            }
            property JsonObject idle: JsonObject {
                property bool inhibitWhenAudio: true
                property int joystickHold: 60
            }
            property JsonObject launcher: JsonObject {
                property int maxResults: 9
                property string position: "top"   // top (upper third) | center (search field on the screen's centre line)
                property string actionPrefix: ">"
                property string calcPrefix: "="
                property string clipPrefix: ";"
                property string emojiPrefix: ":"
                property string emojiFile: "/usr/share/unicode/emoji/emoji-test.txt"
                property bool fuzzy: true
                property bool showDangerous: false
                property var actions: []
            }
            property JsonObject screenshot: JsonObject {
                property string directory: "Pictures/Screenshots"
            }
            property JsonObject resources: JsonObject {
                property int interval: 2000
            }
            property JsonObject player: JsonObject {
                property bool lyrics: true   // synced lyrics from lrclib.net (sends title / artist / album / length)
            }
            property JsonObject lock: JsonObject {
                property string pam: "login"     // PAM service that authenticates the lock
                property string pamDir: ""       // empty: /etc/pam.d
            }
            property JsonObject brightness: JsonObject {
                property bool external: true
                property int step: 5
            }
        }
    }
}
