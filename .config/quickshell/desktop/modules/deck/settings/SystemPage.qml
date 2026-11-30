import QtQuick
import Quickshell
import Quickshell.Io
import "../../../config"
import "../../../services"
import "../../../ui"

// The node itself: versions read once when the page opens, and where the
// shell keeps its files.
Item {
    id: root

    property var info: ({})

    function read(key: string, cmd: list<string>): void {
        const p = probe.createObject(root, { key, command: cmd });
        p.running = true;
    }

    Component.onCompleted: {
        read("hyprland", ["sh", "-c", "hyprctl version -j | sed -n 's/.*\"tag\": *\"\\([^\"]*\\)\".*/\\1/p' | head -1"]);
        read("quickshell", ["sh", "-c", "qs --version 2>/dev/null | head -1"]);
        read("qt", ["sh", "-c", "pacman -Q qt6-base 2>/dev/null | cut -d' ' -f2"]);
        read("packages", ["sh", "-c", "pacman -Qq | wc -l; pacman -Qqe | wc -l; pacman -Qqm | wc -l"]);
        read("cpu", ["sh", "-c", "sed -n 's/^model name\\s*: //p' /proc/cpuinfo | head -1"]);
        read("gpu", ["sh", "-c", "nvidia-smi --query-gpu=name,driver_version --format=csv,noheader 2>/dev/null | head -1"]);
        read("mem", ["sh", "-c", "free -b | awk '/Mem:/{print $2}'"]);
        read("os", ["sh", "-c", ". /etc/os-release; echo \"$PRETTY_NAME\""]);
    }

    Component {
        id: probe

        Process {
            id: proc

            property string key

            stdout: StdioCollector {
                onStreamFinished: {
                    const copy = Object.assign({}, root.info);
                    copy[proc.key] = text.trim();
                    root.info = copy;
                    proc.destroy();
                }
            }
        }
    }

    Row {
        width: parent.width
        spacing: 48

        Column {
            width: (parent.width - 48) * 0.5

            Lbl {
                text: Tokens.bi("NODE", "節點")
            }
            Txt {
                topPadding: 4
                text: Sys.host.toUpperCase()
                font.family: Tokens.display
                font.weight: Tokens.heavy
                font.pixelSize: 120
                font.letterSpacing: -2
            }
            Lbl {
                bottomPadding: 24
                strong: true
                text: `${Sys.user} · ${root.info.os ?? "…"} · UP ${Sys.uptime}`
            }
            Sub {
                width: parent.width
                en: "HARDWARE"
                zh: "硬體"
            }
            Repeater {
                model: [["CPU", root.info.cpu ?? "…"], ["GPU", root.info.gpu ? root.info.gpu.replace(",", " · DRIVER") : "—"], ["MEMORY", root.info.mem ? `${(parseFloat(root.info.mem) / 1073741824).toFixed(1)} GIB` : "…"], ["DISPLAYS", Array.from(Quickshell.screens).map(s => `${s.name} ${s.width}×${s.height}`).join(" · ")]]

                KV {
                    required property var modelData

                    width: (root.width - 48) * 0.5
                    k: modelData[0]
                    v: modelData[1]
                }
            }
        }

        Column {
            width: (parent.width - 48) * 0.5

            Sub {
                width: parent.width
                en: "SOFTWARE"
                zh: "軟體"
            }
            Repeater {
                model: {
                    const p = (root.info.packages ?? "").split("\n");
                    return [["KERNEL", Sys.kernel], ["HYPRLAND", root.info.hyprland ?? "…"], ["QUICKSHELL", (root.info.quickshell ?? "…").replace(/^quickshell\s*/i, "")], ["QT", root.info.qt ?? "…"], ["PACKAGES", p.length === 3 ? `${p[0]} · ${p[1]} EXPLICIT · ${p[2]} FOREIGN` : "…"]];
                }

                KV {
                    required property var modelData

                    width: (root.width - 48) * 0.5
                    k: modelData[0]
                    v: modelData[1]
                }
            }
            Item {
                width: 1
                height: 30
            }
            Sub {
                width: parent.width
                en: "SHELL"
                zh: "桌面殼層"
                extra: "QS -C DESKTOP"
            }
            KV {
                width: parent.width
                k: "CONFIG DIR"
                v: Quickshell.shellDir
            }
            KV {
                width: parent.width
                k: "SETTINGS"
                v: Quickshell.shellDir + "/config.json"
            }
            KV {
                width: parent.width
                k: "STATE"
                v: ShellState.dir
            }
            KV {
                width: parent.width
                k: "STYLE"
                v: `${Config.appearance.style.toUpperCase()} · ${Config.appearance.mode.toUpperCase()} · ${Config.appearance.accent.toUpperCase()} · ${Config.appearance.type.toUpperCase()}`
            }
            Row {
                topPadding: 18
                spacing: 8

                Btn {
                    text: "OPEN CONFIG DIR"
                    icon: "folder_open"
                    onClicked: Launcher.run(["xdg-open", Quickshell.shellDir])
                }
                Btn {
                    text: "RELOAD SHELL"
                    icon: "refresh"
                    onClicked: Quickshell.reload(false)
                }
            }
        }
    }
}
