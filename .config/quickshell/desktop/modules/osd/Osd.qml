import QtQuick
import Quickshell.Hyprland
import "../../config"
import "../../services"
import "../../ui"

// Volume / microphone / brightness indicator. Volume changes show on the
// focused monitor; brightness shows on the monitor being adjusted.
Item {
    id: root

    required property HyprlandMonitor monitor
    required property string screenName

    property string kind: "volume"   // volume | mic | brightness | custom
    property string icon: ""
    property string label: ""
    property real value: 0
    property bool muted: false
    property bool ready: false
    property bool suppressed: false   // a popout with its own sliders is open

    readonly property bool focused: monitor?.focused ?? false
    readonly property vector4d blobRect: Qt.vector4d(0, 0, 0, 0)
    readonly property int segments: 50

    function show(kind: string, icon: string, value: real, muted: bool): void {
        if (!ready || suppressed)
            return;
        root.kind = kind;
        root.icon = icon;
        root.value = Math.max(0, Math.min(1, value));
        root.muted = muted;
        if (!panel.shown || panel.hiding)
            panel.show(220);
        hide.restart();
    }

    function volumeIcon(): string {
        if (Audio.muted)
            return "volume_off";
        return Audio.volume > 0.5 ? "volume_up" : Audio.volume > 0 ? "volume_down" : "volume_mute";
    }

    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: 96
    width: 640
    height: 110

    Timer {
        id: hide

        interval: Config.osd.hideDelay
        onTriggered: panel.hide(180)
    }

    // ignore the values that arrive while services initialise
    Timer {
        interval: 1500
        running: true
        onTriggered: root.ready = true
    }

    Connections {
        target: Audio

        function onVolumeChanged(): void {
            if (root.focused)
                root.show("volume", root.volumeIcon(), Audio.volume, Audio.muted);
        }

        function onMutedChanged(): void {
            if (root.focused)
                root.show("volume", root.volumeIcon(), Audio.volume, Audio.muted);
        }

        function onSourceVolumeChanged(): void {
            if (root.focused)
                root.show("mic", Audio.sourceMuted ? "mic_off" : "mic", Audio.sourceVolume, Audio.sourceMuted);
        }

        function onSourceMutedChanged(): void {
            if (root.focused)
                root.show("mic", Audio.sourceMuted ? "mic_off" : "mic", Audio.sourceVolume, Audio.sourceMuted);
        }
    }

    Connections {
        target: Brightness

        function onChanged(name: string, value: real): void {
            const mine = name === root.screenName || (name === "internal" && root.focused);
            if (mine)
                root.show("brightness", value > 0.66 ? "brightness_high" : value > 0.33 ? "brightness_medium" : "brightness_low", value, false);
        }
    }

    Connections {
        target: Requests

        function onOsd(label: string, icon: string, value: real): void {
            if (!root.focused)
                return;
            root.label = label;
            root.show("custom", icon, value, false);
        }
    }

    Wipe {
        id: panel

        dir: "up"
        progress: 0
        anchors.fill: parent

        Rectangle {
            anchors.fill: parent
            color: Tokens.surface
            border.width: 1
            border.color: Tokens.line2

            Corners {}
        }

        Rectangle {
            id: iconBlock

            width: 76
            height: parent.height
            color: root.muted ? Tokens.warn : Tokens.inv

            Icon {
                anchors.centerIn: parent
                text: root.icon
                color: root.muted ? "#111214" : Tokens.invFg
                font.pixelSize: 30
            }
        }

        Item {
            id: middle

            x: iconBlock.width + 18
            width: parent.width - iconBlock.width - number.width - 36
            height: parent.height

            Row {
                y: 14
                spacing: 10

                Tag {
                    text: root.muted ? "MUTED" : root.kind === "volume" ? "VOLUME" : root.kind === "mic" ? "INPUT" : root.kind === "brightness" ? "BRIGHTNESS" : root.label
                }
                Txt {
                    visible: Tokens.zh
                    y: 2
                    text: root.muted ? "靜音" : root.kind === "volume" ? "音量" : root.kind === "mic" ? "麥克風" : root.kind === "brightness" ? "亮度" : ""
                    color: Tokens.mute
                    font.family: Tokens.cjk
                    font.pixelSize: 11
                }
            }
            Lbl {
                anchors.right: parent.right
                y: 18
                width: Math.min(implicitWidth, parent.width - 200)
                elide: Text.ElideRight
                text: root.kind === "volume" ? `PIPEWIRE · ${Audio.sink?.description ?? Audio.sink?.name ?? ""}` : root.kind === "mic" ? `PIPEWIRE · ${Audio.source?.description ?? ""}` : root.kind === "brightness" ? `DDC/CI · ${root.screenName}` : ""
            }

            Row {
                y: 46
                spacing: 3

                Repeater {
                    model: root.segments

                    Rectangle {
                        required property int index
                        readonly property int k: Math.round(root.value * root.segments)

                        width: (middle.width - (root.segments - 1) * 3) / root.segments
                        height: 22
                        color: root.muted ? "transparent" : index < k ? (index === k - 1 ? Tokens.accent : Tokens.fg) : Tokens.line2
                        border.width: root.muted ? 1 : 0
                        border.color: Tokens.line2
                    }
                }
            }
            Repeater {
                model: 5

                Lbl {
                    required property int index

                    x: index * (middle.width / 4) - (index === 4 ? implicitWidth : index === 0 ? 0 : implicitWidth / 2)
                    y: 76
                    text: index * 25
                    size: 9
                }
            }
        }

        Rectangle {
            x: number.x
            width: 1
            height: parent.height
            color: Tokens.line2
        }
        Item {
            id: number

            anchors.right: parent.right
            width: 150
            height: parent.height

            Roll {
                anchors.centerIn: parent
                value: String(Math.round(root.value * 100)).padStart(3, "0")
                family: Tokens.display
                weight: Tokens.heavy
                pixelSize: 56
                color: root.muted ? Tokens.mute : Tokens.fg
            }
        }
    }
}
