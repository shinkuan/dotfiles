import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../config"
import "../../services"
import "../../ui"

// The deck: opening the launcher pulls the desktop back into a live card
// and lays the table around it — the grid above, the system to the left,
// quick settings to the right, the launcher shelf and what is playing below.
// The overlay first shows the composite exactly over the real desktop, then
// the camera moves; closing runs it back and drops the overlay.
PanelWindow {
    id: root

    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(screen)
    readonly property bool wanted: Launcher.open && (monitor?.focused ?? false)
    readonly property var cell: KGrid.parse(monitor?.activeWorkspace?.name ?? "")
    property real cam: 0      // 0 the desktop as it is, 1 the card
    property real reveal: 0   // the regions around it
    property bool up: false
    property bool ready: false   // the composite has frames and may cover the desktop

    // where the card sits: a quarter in from the sides, a sixth from the top
    readonly property real cardX: Math.round(width / 4)
    readonly property real cardY: Math.round(height * 0.172)
    readonly property real cardW: Math.round(width / 2)
    readonly property real cardH: Math.round(height / 2)

    function p2(n: int): string {
        return String(n).padStart(2, "0");
    }

    function open(): void {
        closeAnim.stop();
        Hyprland.refreshToplevels();
        up = true;
        desk.live = true;
        if (cam > 0)
            openAnim.restart();
        else
            settle.restart();
    }

    function close(): void {
        openAnim.stop();
        settle.stop();
        closeAnim.restart();
    }

    onWantedChanged: wanted ? open() : close()

    visible: up
    WlrLayershell.namespace: "desktop-deck"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: wanted ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    // the captures need a frame before the composite can replace the desktop
    Timer {
        id: settle

        interval: 90
        onTriggered: {
            root.ready = true;
            openAnim.restart();
        }
    }

    ParallelAnimation {
        id: openAnim

        NumberAnimation {
            target: root
            property: "cam"
            to: 1
            duration: Tokens.ms(560)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Tokens.ease
        }
        SequentialAnimation {
            PauseAnimation {
                duration: Tokens.ms(140)
            }
            NumberAnimation {
                target: root
                property: "reveal"
                to: 1
                duration: Tokens.ms(420)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Tokens.ease
            }
        }
    }

    SequentialAnimation {
        id: closeAnim

        ParallelAnimation {
            NumberAnimation {
                target: root
                property: "reveal"
                to: 0
                duration: Tokens.ms(180)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Tokens.easeIn
            }
            NumberAnimation {
                target: root
                property: "cam"
                to: 0
                duration: Tokens.ms(440)
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Tokens.ease
            }
        }
        ScriptAction {
            script: {
                root.up = false;
                root.ready = false;
                desk.live = false;
            }
        }
    }

    Item {
        id: stage

        anchors.fill: parent
        focus: true
        // until the captures have frames the overlay stays clear and the real
        // desktop shows; from then on the composite stands exactly over it
        opacity: root.ready ? 1 : 0

        Keys.onPressed: e => {
            const k = e.key;
            if (k === Qt.Key_Escape)
                Launcher.hide();
            else if (k === Qt.Key_Return || k === Qt.Key_Enter)
                Launcher.activate(Launcher.selected);
            else if (k === Qt.Key_Right || (k === Qt.Key_Tab && !(e.modifiers & Qt.ShiftModifier)) || k === Qt.Key_Down)
                Launcher.move(1);
            else if (k === Qt.Key_Left || k === Qt.Key_Backtab || k === Qt.Key_Up)
                Launcher.move(-1);
            else if (k === Qt.Key_Backspace)
                Launcher.query = (e.modifiers & Qt.ControlModifier) ? "" : Launcher.query.slice(0, -1);
            else if (e.text.length > 0 && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)))
                Launcher.query += e.text;
            e.accepted = true;
        }

        // the table under the card
        Rectangle {
            anchors.fill: parent
            color: Tokens.sunk

            Repeater {
                model: Math.ceil(root.width / 160) + 1

                Rectangle {
                    required property int index

                    x: index * 160
                    width: 1
                    height: root.height
                    color: Tokens.line
                }
            }
            Repeater {
                model: Math.ceil(root.height / 160) + 1

                Rectangle {
                    required property int index

                    y: index * 160
                    width: root.width
                    height: 1
                    color: Tokens.line
                }
            }
            Lbl {
                anchors.right: parent.right
                anchors.rightMargin: 24
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 18
                text: `TABLE · ${root.screen.name} · ${root.width}×${root.height}`
            }
        }

        Desk {
            id: desk

            screen: root.screen
            monitor: root.monitor
            transformOrigin: Item.TopLeft
            x: root.cardX * root.cam
            y: root.cardY * root.cam
            scale: 1 - (1 - root.cardW / root.width) * root.cam
        }

        // the frame around the card and a click to go back
        Item {
            x: root.cardX
            y: root.cardY
            width: root.cardW
            height: root.cardH
            opacity: root.reveal

            Rectangle {
                anchors.fill: parent
                color: "transparent"
                border.width: 1
                border.color: Tokens.fg
            }
            Corners {
                inset: -10
                len: 18
            }
            Row {
                anchors.bottom: parent.top
                anchors.bottomMargin: 14
                spacing: 10

                Tag {
                    text: "LIVE"
                }
                Lbl {
                    anchors.verticalCenter: parent.verticalCenter
                    strong: true
                    text: root.screen.name
                }
                Lbl {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.cell ? `${root.cell.activity === "main" ? "MAIN" : root.cell.activity.toUpperCase()} · X-${root.p2(root.cell.x)} Y-${root.p2(root.cell.y)} · WS ${String(root.monitor?.activeWorkspace?.id ?? 0).padStart(3, "0")} · ${root.p2(desk.windows.length)} WIN` : ""
                }
            }
            Lbl {
                anchors.top: parent.bottom
                anchors.topMargin: 14
                text: `SCALE ${(root.cardW / root.width).toFixed(2)} · ${root.cardW}×${root.cardH}`
            }
            Lbl {
                anchors.top: parent.bottom
                anchors.topMargin: 14
                anchors.right: parent.right
                text: "CLICK · ESC — RETURN"
            }
            MouseArea {
                anchors.fill: parent
                onClicked: Launcher.hide()
            }
        }

        // ── north: the grid ──
        Item {
            x: root.cardX
            y: 48 - 60 * (1 - root.reveal)
            width: root.cardW
            height: root.cardY - 80
            opacity: root.reveal

            Row {
                spacing: 12

                Tag {
                    text: "DECK"
                }
                Txt {
                    y: 2
                    text: "總控"
                    color: Tokens.mute
                    font.family: Tokens.cjk
                    font.pixelSize: 11
                }
                Lbl {
                    y: 4
                    text: `${Sys.host.toUpperCase()} · ${root.screen.name}`
                }
            }
            Rectangle {
                y: 34
                width: parent.width
                height: 1
                color: Tokens.line3
            }
            Row {
                y: 50
                spacing: 8

                Repeater {
                    model: KGrid.activities

                    Rectangle {
                        required property var modelData
                        required property int index
                        readonly property bool cur: root.cell?.activity === modelData.id
                        readonly property int wins: Object.values(KGrid.occupancy(modelData.id)).reduce((a, b) => a + b, 0)

                        width: 96
                        height: 104
                        color: cur ? Tokens.inv : actHov.hovered ? Tokens.surface2 : Tokens.surface
                        border.width: cur ? 0 : 1
                        border.color: actHov.hovered ? Tokens.fg : Tokens.line2

                        Lbl {
                            x: 10
                            y: 8
                            text: root.p2(parent.index + 1)
                            color: parent.cur ? Tokens.invMute : Tokens.mute
                        }
                        Txt {
                            x: 10
                            y: 26
                            text: parent.modelData.id === "main" ? "M" : parent.modelData.id.charAt(0).toUpperCase()
                            color: parent.cur ? Tokens.invFg : Tokens.fg
                            font.family: Tokens.display
                            font.weight: Tokens.heavy
                            font.pixelSize: 40
                        }
                        Lbl {
                            x: 10
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 8
                            text: parent.wins ? `${root.p2(parent.wins)} WIN` : "—"
                            color: parent.cur ? Tokens.invMute : Tokens.mute
                            size: 9
                        }
                        Rectangle {
                            visible: parent.cur
                            width: 10
                            height: 10
                            color: Tokens.accent
                        }
                        HoverHandler {
                            id: actHov
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: KGrid.switchActivity(parent.modelData.id)
                        }
                    }
                }

                Item {
                    width: 16
                    height: 1
                }

                Grid {
                    y: 6
                    columns: KGrid.columns
                    spacing: 4

                    Repeater {
                        model: KGrid.columns * KGrid.rows

                        Rectangle {
                            required property int index
                            readonly property int gx: index % KGrid.columns + 1
                            readonly property int gy: Math.floor(index / KGrid.columns) + 1
                            readonly property bool cur: root.cell?.x === gx && root.cell?.y === gy
                            readonly property bool occ: (KGrid.occupancy(root.cell?.activity ?? "")[gx + "," + gy] ?? 0) > 0

                            width: 18
                            height: 18
                            color: cur ? Tokens.inv : "transparent"
                            border.width: cur ? 0 : 1
                            border.color: cellHov.hovered ? Tokens.fg : Tokens.line2

                            Rectangle {
                                visible: parent.occ
                                anchors.centerIn: parent
                                width: 4
                                height: 4
                                color: parent.cur ? Tokens.invFg : Tokens.fg2
                            }
                            Rectangle {
                                visible: parent.cur
                                width: 6
                                height: 6
                                color: Tokens.accent
                            }
                            HoverHandler {
                                id: cellHov
                            }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.cell && KGrid.switchTo(root.cell.activity, parent.gx, parent.gy)
                            }
                        }
                    }
                }
            }
        }

        // ── west: the system ──
        Panel {
            x: 48 - 80 * (1 - root.reveal)
            y: 48
            width: root.cardX - 80
            height: root.height - 96
            opacity: root.reveal
            tag: "SYSTEM"
            zh: "系統"

            DeckSystem {
                anchors.fill: parent
                anchors.topMargin: 44
            }
        }

        // ── east: quick settings ──
        Panel {
            x: root.cardX + root.cardW + 32 + 80 * (1 - root.reveal)
            y: 48
            width: root.width - root.cardX - root.cardW - 80
            height: root.height - 96
            opacity: root.reveal
            tag: "QUICK"
            zh: "快速設定"

            DeckQuick {
                anchors.fill: parent
                anchors.topMargin: 44
                screenName: root.screen.name
            }
        }

        // ── south: the shelf and what plays ──
        Item {
            x: root.cardX
            y: root.cardY + root.cardH + 40 + 60 * (1 - root.reveal)
            width: root.cardW
            height: root.height - root.cardY - root.cardH - 88
            opacity: root.reveal

            Shelf {
                width: parent.width - (playing.visible ? playing.width + 24 : 0)
                height: parent.height
            }
            DeckPlaying {
                id: playing

                visible: Players.active !== null
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                width: 316
                height: parent.height - 72
            }
        }
    }

    component Panel: Rectangle {
        property string tag
        property string zh

        color: Tokens.surface
        border.width: 1
        border.color: Tokens.line2

        Corners {}

        Row {
            x: 16
            y: 13
            spacing: 10

            Tag {
                text: parent.parent.tag
            }
            Txt {
                y: 2
                text: parent.parent.zh
                color: Tokens.mute
                font.family: Tokens.cjk
                font.pixelSize: 11
            }
        }
        Rectangle {
            x: 16
            y: 43
            width: parent.width - 32
            height: 1
            color: Tokens.line2

            Rectangle {
                width: 28
                height: 1
                color: Tokens.accent
            }
        }
    }
}
