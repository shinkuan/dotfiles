import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../config"
import "../../services"
import "../../ui"

// The wallpaper is drawn, not loaded: paper or ink, a field of crosses, a
// ruled left rail, the activity letter and real host data in the corners.
// It only moves when the workspace changes; idle, it is a still frame.
PanelWindow {
    id: root

    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(screen)
    readonly property var ipc: monitor?.lastIpcObject ?? ({})
    readonly property var cell: KGrid.parse(monitor?.activeWorkspace?.name ?? "")
    readonly property int actIndex: Math.max(0, KGrid.activities.findIndex(a => a.id === cell?.activity))
    readonly property string actName: cell ? (cell.activity === "main" ? "MAIN" : KGrid.labelFor(cell.activity).toUpperCase()) : "—"
    readonly property string glyph: cell ? (cell.activity === "main" ? "M" : cell.activity.charAt(0).toUpperCase()) : ""
    readonly property int cx: cell?.x ?? 1
    readonly property int cy: cell?.y ?? 1
    readonly property int screenNo: Quickshell.screens.indexOf(screen) + 1
    readonly property real railX: 400
    readonly property real ruleY: height - 240

    function p2(n: int): string {
        return String(n).padStart(2, "0");
    }

    function dateLine(d: date): string {
        const days = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"];
        const months = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"];
        return `${days[d.getDay()]} · ${d.getFullYear()}.${p2(d.getMonth() + 1)}.${p2(d.getDate())} · ${months[d.getMonth()]}`;
    }

    WlrLayershell.namespace: "desktop-wall"
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: Tokens.bg
    mask: Region {}

    Component.onCompleted: Hyprland.refreshMonitors()

    // light falls from the upper left; two crossed gradients stand in for a radial one
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Tokens.alpha(Tokens.surface, 0.5) }
            GradientStop { position: 0.35; color: Tokens.alpha(Tokens.surface, 0.55) }
            GradientStop { position: 1; color: Tokens.alpha(Tokens.surface, 0) }
        }
    }
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: Tokens.alpha(Tokens.surface, 0.35) }
            GradientStop { position: 0.45; color: Tokens.alpha(Tokens.surface, 0.2) }
            GradientStop { position: 1; color: Tokens.alpha(Tokens.bg, 0) }
        }
    }

    // crosses every 160 px; the field drifts a fraction of a cell per step
    Item {
        id: field

        readonly property int pitch: 160
        x: -2 * pitch - (root.cx - 1) * 32 - root.actIndex * 12
        y: -2 * pitch - (root.cy - 1) * 32
        width: root.width + 5 * pitch
        height: root.height + 5 * pitch
        opacity: 0.4

        Behavior on x { NumberAnimation { duration: Tokens.ms(500); easing.type: Easing.BezierSpline; easing.bezierCurve: Tokens.ease } }
        Behavior on y { NumberAnimation { duration: Tokens.ms(500); easing.type: Easing.BezierSpline; easing.bezierCurve: Tokens.ease } }

        Repeater {
            model: Math.ceil(field.width / field.pitch) * Math.ceil(field.height / field.pitch)

            Item {
                required property int index
                readonly property int cols: Math.ceil(field.width / field.pitch)

                x: (index % cols) * field.pitch + field.pitch / 2 - 7
                y: Math.floor(index / cols) * field.pitch + field.pitch / 2 - 7
                width: 15
                height: 15

                Rectangle { x: 7; width: 1; height: 15; color: Tokens.line3 }
                Rectangle { y: 7; width: 15; height: 1; color: Tokens.line3 }
            }
        }
    }

    // the activity letter, outlined and cropped by the screen edge
    Text {
        id: letter

        property real shift: 0
        visible: Config.appearance.glyph
        anchors.right: parent.right
        anchors.rightMargin: -60
        anchors.bottom: parent.bottom
        anchors.bottomMargin: -560 + shift
        text: ""
        color: "transparent"
        style: Text.Outline
        styleColor: Tokens.glyph
        font.family: Tokens.display
        font.weight: Tokens.heavy
        font.pixelSize: 1500
        renderType: Text.QtRendering
        Component.onCompleted: text = root.glyph
    }

    SequentialAnimation {
        id: swapGlyph

        ParallelAnimation {
            NumberAnimation { target: letter; property: "opacity"; to: 0; duration: Tokens.ms(240); easing.type: Easing.BezierSpline; easing.bezierCurve: Tokens.easeIn }
            NumberAnimation { target: letter; property: "shift"; to: 60; duration: Tokens.ms(240); easing.type: Easing.BezierSpline; easing.bezierCurve: Tokens.easeIn }
        }
        ScriptAction { script: { letter.text = root.glyph; letter.shift = -60; } }
        ParallelAnimation {
            NumberAnimation { target: letter; property: "opacity"; to: 1; duration: Tokens.ms(520); easing.type: Easing.BezierSpline; easing.bezierCurve: Tokens.ease }
            NumberAnimation { target: letter; property: "shift"; to: 0; duration: Tokens.ms(520); easing.type: Easing.BezierSpline; easing.bezierCurve: Tokens.ease }
        }
    }
    onGlyphChanged: if (letter.text !== root.glyph) swapGlyph.restart()

    // left rail: a rule with a ruler, crossed by the bottom rule at an accent node
    Rectangle { x: root.railX; width: 1; height: parent.height; color: Tokens.line2 }
    Rectangle { x: root.railX; y: root.ruleY; width: parent.width - root.railX; height: 1; color: Tokens.line2 }
    Rectangle { x: root.railX - 4; y: root.ruleY - 4; width: 9; height: 9; color: Tokens.accent }

    Repeater {
        model: Math.ceil(root.height / 16)

        Rectangle {
            required property int index
            readonly property bool major: index % 10 === 0

            x: root.railX + 1
            y: index * 16
            width: major ? 14 : 6
            height: 1
            color: major ? Tokens.line3 : Tokens.line2

            Lbl {
                visible: parent.major
                x: 20
                y: 4
                text: root.p2(parent.index / 10)
            }
        }
    }

    Column {
        x: 56
        y: 52
        spacing: 0

        Txt {
            text: Sys.host.toUpperCase()
            font.family: Tokens.display
            font.weight: Tokens.bold
            font.pixelSize: 40
            font.letterSpacing: 2
        }
        Lbl {
            topPadding: 10
            text: "HYPRLAND · WAYLAND SESSION"
            color: Tokens.fg2
            size: 11
        }
        Row {
            topPadding: 6
            spacing: 10

            Txt {
                text: "DISPLAY"
                font.family: Tokens.display
                font.weight: Tokens.thin
                font.pixelSize: 34
                font.letterSpacing: 1
            }
            Txt {
                text: root.p2(root.screenNo)
                font.family: Tokens.display
                font.weight: Tokens.heavy
                font.pixelSize: 34
            }
        }
    }

    Column {
        anchors.right: parent.right
        anchors.rightMargin: 56
        y: 56
        spacing: 4

        Lbl {
            anchors.right: parent.right
            text: `${root.ipc.name ?? root.screen.name} · ${root.ipc.make ?? ""} ${root.ipc.model ?? ""}`
        }
        Lbl {
            anchors.right: parent.right
            text: `${root.ipc.width ?? 0}×${root.ipc.height ?? 0} @ ${Math.round(root.ipc.refreshRate ?? 0)}HZ · SCALE ×${root.ipc.scale ?? 1}`
        }
        Rectangle {
            anchors.right: parent.right
            width: 48
            height: 3
            color: Tokens.fg
        }
    }

    // where this screen is in the grid
    Column {
        x: 56
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 60
        width: 300
        spacing: 0

        Row {
            spacing: 8

            Lbl {
                text: "ACTIVITY"
            }
            Txt {
                text: "活動"
                color: Tokens.mute
                font.family: Tokens.cjk
                font.pixelSize: 11
            }
        }
        Item {
            width: parent.width
            height: actNo.height + 10

            Roll {
                id: actNo

                y: 10
                value: root.p2(root.actIndex + 1)
                family: Tokens.display
                weight: Tokens.heavy
                pixelSize: 72
            }
            Lbl {
                anchors.left: actNo.right
                anchors.leftMargin: 10
                anchors.bottom: actNo.bottom
                anchors.bottomMargin: 10
                text: `/${root.p2(KGrid.activities.length || 10)}`
                size: 14
            }
            Tag {
                anchors.right: parent.right
                anchors.bottom: actNo.bottom
                anchors.bottomMargin: 12
                text: root.actName
            }
        }
        Row {
            topPadding: 18
            bottomPadding: 16
            spacing: 6

            Repeater {
                model: KGrid.activities.length || 10

                Rectangle {
                    required property int index
                    readonly property bool cur: index === root.actIndex

                    width: 14
                    height: 14
                    color: cur ? Tokens.fg : "transparent"
                    border.width: cur ? 0 : 1
                    border.color: Tokens.line2

                    Rectangle {
                        visible: parent.cur
                        width: 5
                        height: 5
                        color: Tokens.accent
                    }
                }
            }
        }
        Rectangle {
            width: parent.width
            height: 1
            color: Tokens.line2
        }
        Item {
            width: parent.width
            height: 40

            Lbl {
                y: 18
                text: "CELL"
            }
            Row {
                x: 46
                y: 12

                Txt {
                    text: "X-"
                    font.family: Tokens.display
                    font.weight: Tokens.bold
                    font.pixelSize: 22
                }
                Roll {
                    value: root.p2(root.cx)
                    family: Tokens.display
                    weight: Tokens.bold
                    pixelSize: 22
                }
                Txt {
                    text: " · Y-"
                    font.family: Tokens.display
                    font.weight: Tokens.bold
                    font.pixelSize: 22
                }
                Roll {
                    value: root.p2(root.cy)
                    family: Tokens.display
                    weight: Tokens.bold
                    pixelSize: 22
                }
            }
            Lbl {
                anchors.right: parent.right
                y: 18
                text: `WS ${String(root.monitor?.activeWorkspace?.id ?? 0).padStart(3, "0")}`
            }
        }
    }

    // the desktop clock
    Column {
        visible: ShellState.desktopClock
        anchors.right: parent.right
        anchors.rightMargin: 64
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 56
        spacing: 14

        SystemClock {
            id: clock

            precision: SystemClock.Minutes
        }

        Row {
            anchors.right: parent.right

            Roll {
                value: root.p2(clock.hours)
                family: Tokens.display
                weight: Tokens.thin
                pixelSize: 190
            }
            Txt {
                text: ":"
                color: Tokens.mute
                font.family: Tokens.display
                font.weight: Tokens.thin
                font.pixelSize: 190
            }
            Roll {
                value: root.p2(clock.minutes)
                family: Tokens.display
                weight: Tokens.thin
                pixelSize: 190
            }
        }
        Row {
            anchors.right: parent.right
            spacing: 12

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 6
                height: 6
                color: Tokens.accent
            }
            Lbl {
                strong: true
                size: 14
                text: root.dateLine(clock.date)
            }
        }
        Lbl {
            anchors.right: parent.right
            text: `UPTIME ${Sys.uptime} · ${Sys.kernel}`
        }
    }

    Item {
        anchors.fill: parent
        anchors.margins: 16

        Corners {
            len: 28
            inset: 0
            color: Tokens.line3
        }
    }
}
