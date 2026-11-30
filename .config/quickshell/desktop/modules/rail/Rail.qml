import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import "../../config"
import "../../services"
import "../../ui"

// The text-first bar: a 320 px menu that slides out of the left edge. Same
// contract as the old Bar (revealed, exposedWidth, popoutAt, anchorFor), so
// the surface's hover model and the popouts work unchanged.
Item {
    id: root

    required property HyprlandMonitor monitor
    property bool revealed: false
    property string activePopout: ""
    readonly property bool horizontal: false
    readonly property bool mirrored: false
    readonly property real exposedWidth: width + x
    readonly property var cell: KGrid.parse(onScreen.name)
    readonly property list<var> btConnected: Bluetooth.devices.values.filter(d => d.connected)
    readonly property var next: Calendar.upcoming(1)[0] ?? null
    property real cascade: 1

    signal dragged(real dx)
    signal itemClicked(string popout, real y)

    MonitorWorkspace {
        id: onScreen

        monitor: root.monitor
    }

    function p2(n: int): string {
        return String(n).padStart(2, "0");
    }

    function collect(item: Item, out): void {
        for (const c of item.children) {
            if (!c.visible)
                continue;
            if (c.popout !== undefined) {
                if (c.popout !== "")
                    out.push(c);
            } else {
                collect(c, out);
            }
        }
    }

    // entry under a rail-local y; the outermost entries own the corners beyond
    function popoutAt(pos: real): var {
        const items = [];
        collect(column, items);
        for (let i = 0; i < items.length; i++) {
            const it = items[i];
            const start = it.mapToItem(root, 0, 0).y;
            const from = i === 0 ? -Infinity : start;
            const to = i === items.length - 1 ? Infinity : start + it.height;
            if (pos >= from && pos < to)
                return { id: it.popout, y: start + it.height / 2 };
        }
        return null;
    }

    function anchorFor(id: string): real {
        const items = [];
        collect(column, items);
        const it = items.find(i => i.popout === id);
        return it ? it.mapToItem(root, 0, it.height / 2).y : height / 2;
    }

    function fade(order: int): real {
        return Math.max(0, Math.min(1, cascade * 14 - order));
    }

    width: Theme.barWidth
    height: parent.height
    x: revealed ? 0 : -width

    Behavior on x {
        NumberAnimation {
            duration: Tokens.ms(root.revealed ? 220 : 180)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.revealed ? Tokens.ease : Tokens.easeIn
        }
    }

    onRevealedChanged: {
        if (revealed) {
            rule.play(340);
            cascadeAnim.restart();
            Resources.watchers++;
        } else {
            Resources.watchers--;
        }
    }

    NumberAnimation {
        id: cascadeAnim

        target: root
        property: "cascade"
        from: 0
        to: 1
        duration: Tokens.ms(420)
    }

    Rectangle {
        anchors.fill: parent
        color: Tokens.surface
    }

    // the exposed edge: a rule with ruler ticks
    Grow {
        id: rule

        from: "top"
        x: parent.width - 1
        width: 1
        height: parent.height
        color: Tokens.line3
    }
    Repeater {
        model: Math.max(0, Math.ceil(root.height / 12))

        Rectangle {
            required property int index

            x: root.width - 5
            y: index * 12
            width: 4
            height: 1
            color: Tokens.line2
        }
    }

    Column {
        id: column

        width: parent.width - 1
        y: 22
        spacing: 0

        // clock
        Item {
            width: parent.width
            height: 104
            opacity: root.fade(0)

            SystemClock {
                id: clock

                precision: SystemClock.Minutes
            }

            Row {
                x: 22

                Roll {
                    value: root.p2(clock.hours)
                    family: Tokens.display
                    weight: Tokens.thin
                    pixelSize: 64
                }
                Txt {
                    text: ":"
                    color: Tokens.mute
                    font.family: Tokens.display
                    font.weight: Tokens.thin
                    font.pixelSize: 64
                }
                Roll {
                    value: root.p2(clock.minutes)
                    family: Tokens.display
                    weight: Tokens.thin
                    pixelSize: 64
                }
            }
            Lbl {
                x: 22
                y: 80
                strong: true
                text: {
                    const d = clock.date;
                    return `${["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"][d.getDay()]} · ${d.getFullYear()}.${root.p2(d.getMonth() + 1)}.${root.p2(d.getDate())}`;
                }
            }
        }

        // where this screen is in the grid
        RailRow {
            id: kgRow

            popout: "kgrid"
            height: 64
            opacity: root.fade(1)

            Rectangle {
                x: 22
                anchors.verticalCenter: parent.verticalCenter
                width: 40
                height: 40
                color: kgRow.lit ? Tokens.accent : Tokens.inv

                Txt {
                    anchors.centerIn: parent
                    text: root.cell ? (root.cell.activity === "main" ? "M" : root.cell.activity.charAt(0).toUpperCase()) : "·"
                    color: kgRow.lit ? Tokens.accentFg : Tokens.invFg
                    font.family: Tokens.display
                    font.weight: Tokens.heavy
                    font.pixelSize: 22
                }
            }
            Column {
                x: 76
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Txt {
                    text: root.cell ? (root.cell.activity === "main" ? "MAIN" : KGrid.labelFor(root.cell.activity).toUpperCase()) : "—"
                    color: kgRow.fg
                    font.family: Tokens.display
                    font.weight: Tokens.bold
                    font.pixelSize: 16
                    font.letterSpacing: 1.3
                }
                Lbl {
                    text: `X-${root.p2(root.cell?.x ?? 1)} Y-${root.p2(root.cell?.y ?? 1)} · WS ${String(Math.max(0, onScreen.id)).padStart(3, "0")}`
                    color: kgRow.fgDim
                }
            }
            Grid {
                anchors.right: parent.right
                anchors.rightMargin: 22
                anchors.verticalCenter: parent.verticalCenter
                columns: KGrid.columns
                spacing: 2

                Repeater {
                    model: KGrid.columns * KGrid.rows

                    Rectangle {
                        required property int index
                        readonly property var occ: KGrid.occupancy(root.cell?.activity ?? "")
                        readonly property int gx: index % KGrid.columns + 1
                        readonly property int gy: Math.floor(index / KGrid.columns) + 1
                        readonly property bool cur: gx === (root.cell?.x ?? 0) && gy === (root.cell?.y ?? 0)

                        width: 5
                        height: 5
                        color: cur ? Tokens.accent : occ[gx + "," + gy] ? (kgRow.lit ? Tokens.invFg : Tokens.fg2) : (kgRow.lit ? Tokens.alpha(Tokens.invFg, 0.25) : Tokens.line2)
                    }
                }
            }
        }

        Section {
            no: "01"
            title: Tokens.bi("STATUS", "狀態")
            opacity: root.fade(2)
        }

        RailRow {
            popout: "network"
            icon: Net.wiredConnected ? "lan" : Net.activeWifi ? "wifi" : "wifi_off"
            key: "NETWORK"
            zh: "網路"
            value: Net.wiredConnected ? "WIRED · ONLINE" : Net.activeWifi ? `${Net.activeWifi.name} · ${Math.round(Net.activeWifi.signalStrength * 100)}%` : "OFFLINE"
            opacity: root.fade(3)
        }
        RailRow {
            popout: "bluetooth"
            shown: Bluetooth.defaultAdapter !== null
            icon: root.btConnected.length ? "bluetooth_connected" : "bluetooth"
            key: "BLUETOOTH"
            zh: "藍牙"
            value: !(Bluetooth.defaultAdapter?.enabled ?? false) ? "OFF" : root.btConnected.length ? `${root.p2(root.btConnected.length)} CONNECTED` : "ON"
            opacity: root.fade(4)
        }
        RailRow {
            popout: "audio"
            icon: Audio.muted ? "volume_off" : "volume_up"
            key: "AUDIO"
            zh: "音訊"
            value: Audio.muted ? "MUTED" : String(Math.round(Audio.volume * 100)).padStart(3, "0")
            opacity: root.fade(5)
        }
        RailRow {
            popout: "airdrop"
            shown: AirDrop.available
            icon: "cell_tower"
            key: "AIRDROP"
            zh: "投送"
            value: !AirDrop.enabled ? "OFF" : AirDrop.pending.length ? `${AirDrop.pending.length} PENDING` : AirDrop.receiving ? "VISIBLE" : "HIDDEN"
            opacity: root.fade(6)
        }
        RailRow {
            popout: "notifications"
            icon: Notifs.dnd ? "notifications_off" : "notifications"
            key: "NOTIFY"
            zh: "通知"
            value: Notifs.dnd ? "DND" : Notifs.unread ? `${root.p2(Notifs.unread)} NEW` : "CLEAR"
            opacity: root.fade(7)
        }
        RailRow {
            popout: "calendar"
            icon: "event"
            key: "AGENDA"
            zh: "行程"
            value: root.next ? `${Qt.formatTime(root.next.s, "HH:mm")} ${root.next.title}` : "FREE"
            opacity: root.fade(8)
        }
        RailRow {
            popout: "media"
            shown: Players.active !== null
            icon: "graphic_eq"
            key: "PLAYER"
            zh: "播放"
            value: Players.active ? `${Players.active.isPlaying ? "▶" : "Ⅱ"} ${Players.active.trackTitle}` : ""
            opacity: root.fade(9)
        }

        Section {
            no: "02"
            title: Tokens.bi("SYSTEM", "系統")
            opacity: root.fade(10)
        }

        RailRow {
            id: resRow

            popout: "resources"
            height: 88
            opacity: root.fade(11)

            Column {
                x: 22
                width: parent.width - 44
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Repeater {
                    model: [["CPU", Resources.cpu], ["GPU", Resources.gpu?.util ?? 0], ["MEM", Resources.memRatio]]

                    Item {
                        required property var modelData

                        width: parent.width
                        height: 18

                        Lbl {
                            anchors.verticalCenter: parent.verticalCenter
                            text: parent.modelData[0]
                            color: resRow.fgDim
                        }
                        Row {
                            x: 44
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            Repeater {
                                model: 24

                                Rectangle {
                                    required property int index
                                    readonly property int k: Math.round(parent.parent.modelData[1] * 24)
                                    readonly property bool lit: resRow.lit

                                    width: 6
                                    height: 8
                                    color: index < k ? (index === k - 1 ? Tokens.accent : (lit ? Tokens.invFg : Tokens.fg)) : (lit ? Tokens.alpha(Tokens.invFg, 0.2) : Tokens.line2)
                                }
                            }
                        }
                        Lbl {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: `${Math.round(parent.modelData[1] * 100)}%`
                            color: resRow.fg
                        }
                    }
                }
            }
        }

        // tray: one row per item, text first; its menu is the popout
        Repeater {
            model: SystemTray.items

            RailRow {
                id: trayRow

                required property SystemTrayItem modelData

                popout: modelData.hasMenu ? "tray:" + modelData.id : ""
                pinOnClick: false
                height: 36
                indent: 28
                key: (modelData.tooltipTitle || modelData.title || modelData.id).toUpperCase()
                opacity: root.fade(12)
                onClicked: m => {
                    if (m.button === Qt.LeftButton)
                        modelData.activate();
                    else if (m.button === Qt.MiddleButton)
                        modelData.secondaryActivate();
                    else
                        trayRow.pin();
                }

                IconImage {
                    x: 22
                    anchors.verticalCenter: parent.verticalCenter
                    implicitSize: 16
                    source: trayRow.modelData.icon
                }
            }
        }
    }

    // a vertical identity line fills whatever height is left
    Lbl {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: foot.top
        anchors.bottomMargin: 24 + (implicitWidth - implicitHeight) / 2
        visible: foot.y - (column.y + column.height) > implicitWidth + 60
        rotation: -90
        transformOrigin: Item.Center
        text: `DISPLAY ${root.p2(Array.from(Quickshell.screens).findIndex(s => s.name === root.monitor?.name) + 1)} · ${root.monitor?.name ?? ""} · ${Sys.host.toUpperCase()}`
        opacity: root.fade(13)
    }

    Column {
        id: foot

        anchors.bottom: parent.bottom
        anchors.bottomMargin: 16
        width: parent.width - 1
        spacing: 6
        opacity: root.fade(13)

        Row {
            x: 16
            spacing: 6

            Repeater {
                model: [["dashboard_customize", "LAUNCH", () => Launcher.toggle()], ["grid_view", "OVERVIEW", () => Overview.toggle()]]

                Rectangle {
                    required property var modelData

                    width: (foot.width - 38) / 2
                    height: 56
                    color: tap.containsPress || hov.hovered ? Tokens.inv : "transparent"
                    border.width: 1
                    border.color: Tokens.line2

                    Column {
                        anchors.centerIn: parent
                        spacing: 4

                        Icon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: parent.parent.modelData[0]
                            color: hov.hovered ? Tokens.invFg : Tokens.fg
                        }
                        Lbl {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: parent.parent.modelData[1]
                            color: hov.hovered ? Tokens.invFg : Tokens.fg
                            size: 9
                        }
                    }

                    HoverHandler {
                        id: hov
                    }
                    MouseArea {
                        id: tap

                        anchors.fill: parent
                        onClicked: parent.modelData[2]()
                    }
                }
            }
        }

        RailRow {
            popout: "power"
            icon: "power_settings_new"
            key: "SESSION"
            zh: "工作階段"
            value: `UP ${Sys.uptime}`
        }
    }

    component Section: Item {
        property string no
        property string title

        width: parent?.width ?? 0
        height: 34

        Lbl {
            id: noLbl

            x: 22
            anchors.verticalCenter: parent.verticalCenter
            text: parent.no
            size: 9
        }
        Lbl {
            id: titleLbl

            anchors.left: noLbl.right
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: parent.title
        }
        Rectangle {
            anchors.left: titleLbl.right
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.rightMargin: 22
            anchors.verticalCenter: parent.verticalCenter
            height: 1
            color: Tokens.line2
        }
    }
}
