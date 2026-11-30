import QtQuick
import "../../config"
import "../../services"
import "../../ui"

// The east station: sections on the left above the desktop, the page on the
// right. Only the open page exists, so a page's scans and timers stop as
// soon as another one is picked.
Item {
    id: root

    required property var deck
    property real k: 0
    property int sel: 0

    readonly property var sections: [
        ["display", "monitor", "DISPLAY", "顯示"],
        ["audio", "graphic_eq", "AUDIO", "音訊"],
        ["network", "lan", "NETWORK", "網路"],
        ["bluetooth", "bluetooth", "BLUETOOTH", "藍牙"],
        ["appearance", "palette", "APPEARANCE", "外觀"],
        ["notifications", "notifications", "NOTIFICATIONS", "通知"],
        ["kgrid", "grid_view", "KGRID", "工作區"],
        ["power", "bolt", "POWER", "電源"],
        ["system", "memory", "SYSTEM", "系統"]
    ]
    readonly property real px: 48 + deck.thumbW + 48
    readonly property real pw: width - px - 48

    function p2(n: int): string {
        return String(n).padStart(2, "0");
    }

    function key(e): bool {
        if (e.key === Qt.Key_Down || (e.key === Qt.Key_Tab && !(e.modifiers & Qt.ShiftModifier))) {
            sel = (sel + 1) % sections.length;
            return true;
        }
        if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) {
            sel = (sel + sections.length - 1) % sections.length;
            return true;
        }
        if (e.key >= Qt.Key_1 && e.key <= Qt.Key_9) {
            sel = e.key - Qt.Key_1;
            return true;
        }
        return false;
    }

    opacity: k
    visible: k > 0
    onSelChanged: secTitle.play()

    // ── the sections ──
    Column {
        x: 48 - 60 * (1 - root.k)
        y: 48
        width: root.deck.thumbW

        Item {
            width: parent.width
            height: 44

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12

                Tag {
                    text: "SETTINGS"
                }
                Txt {
                    visible: Tokens.zh
                    y: 2
                    text: "設定"
                    color: Tokens.mute
                    font.family: Tokens.cjk
                    font.pixelSize: 11
                }
                Lbl {
                    y: 4
                    text: `${root.p2(root.sections.length)} SECTIONS`
                }
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: Tokens.line3

                Rectangle {
                    y: -1
                    width: 160
                    height: 3
                    color: Tokens.fg
                }
            }
        }
        Item {
            width: 1
            height: 28
        }

        Repeater {
            model: root.sections

            Rectangle {
                id: row

                required property var modelData
                required property int index
                readonly property bool cur: index === root.sel

                width: root.deck.thumbW
                height: 64
                color: cur ? Tokens.inv : rowHov.hovered ? Tokens.surface2 : "transparent"

                Rectangle {
                    visible: row.cur
                    width: 6
                    height: parent.height
                    color: Tokens.accent
                }
                Lbl {
                    x: 22
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.p2(row.index + 1)
                    color: row.cur ? Tokens.invMute : Tokens.mute
                }
                Icon {
                    x: 62
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData[1]
                    color: row.cur ? Tokens.invFg : Tokens.fg
                    font.pixelSize: 22
                }
                Txt {
                    x: 104
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData[2]
                    color: row.cur ? Tokens.invFg : Tokens.fg
                    font.family: Tokens.display
                    font.weight: Tokens.bold
                    font.pixelSize: 19
                    font.letterSpacing: 1.5
                }
                Txt {
                    visible: Tokens.zh
                    anchors.right: parent.right
                    anchors.rightMargin: 50
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData[3]
                    color: row.cur ? Tokens.invMute : Tokens.mute
                    font.family: Tokens.cjk
                    font.pixelSize: 12
                }
                Icon {
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: "chevron_right"
                    color: row.cur ? Tokens.accent : Tokens.line3
                    font.pixelSize: 20
                }
                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 1
                    color: Tokens.line
                }
                HoverHandler {
                    id: rowHov
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.sel = row.index
                }
            }
        }

        Item {
            width: 1
            height: 30
        }
        Lbl {
            text: "↑↓ SECTION · 1–9 JUMP · DECK ⇧← · ESC"
        }
        Lbl {
            topPadding: 8
            text: "CONFIG.JSON · WRITTEN ON CHANGE"
        }
    }

    // ── the page ──
    Item {
        id: page

        x: root.px + 60 * (1 - root.k)
        y: 48
        width: root.pw
        height: root.height - 96

        Item {
            width: parent.width
            height: 44

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 14

                Lbl {
                    y: 4
                    text: root.p2(root.sel + 1)
                }
                Decode {
                    id: secTitle

                    target: root.sections[root.sel][2]
                    font.family: Tokens.display
                    font.weight: Tokens.heavy
                    font.pixelSize: 30
                    font.letterSpacing: 2
                }
                Txt {
                    visible: Tokens.zh
                    y: 10
                    text: root.sections[root.sel][3]
                    color: Tokens.mute
                    font.family: Tokens.cjk
                    font.pixelSize: 13
                }
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: Tokens.line3
            }
        }

        Loader {
            id: body

            y: 76
            width: parent.width
            height: parent.height - y
            source: `settings/${root.sections[root.sel][0].replace(/^./, c => c.toUpperCase())}Page.qml`
            onLoaded: wipe.restart()
        }

        // a page arrives behind a short wipe
        Rectangle {
            id: cover

            y: 76
            width: parent.width
            height: 0
            color: Tokens.inv

            SequentialAnimation {
                id: wipe

                PropertyAction {
                    target: cover
                    property: "height"
                    value: page.height - 76
                }
                PropertyAction {
                    target: cover
                    property: "y"
                    value: 76
                }
                ParallelAnimation {
                    NumberAnimation {
                        target: cover
                        property: "y"
                        to: page.height
                        duration: Tokens.ms(240)
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Tokens.ease
                    }
                    NumberAnimation {
                        target: cover
                        property: "height"
                        to: 0
                        duration: Tokens.ms(240)
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Tokens.ease
                    }
                }
            }
        }
    }
}
