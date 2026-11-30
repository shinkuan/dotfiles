import QtQuick
import "../../../config"
import "../../../services"
import "../../../ui"

// How long cards stay, where they land, and the archive of what came in.
Item {
    id: root

    readonly property var byApp: {
        const m = {};
        for (const n of Notifs.list)
            m[n.appName || "—"] = (m[n.appName || "—"] ?? 0) + 1;
        return Object.entries(m).sort((a, b) => b[1] - a[1]).slice(0, 8);
    }

    component Choice: Row {
        id: ch

        property list<var> options   // [[value, label]]
        property var value
        signal chose(var v)

        spacing: 6

        Repeater {
            model: ch.options

            Btn {
                required property var modelData

                text: modelData[1]
                picked: ch.value === modelData[0]
                onClicked: ch.chose(modelData[0])
            }
        }
    }

    Row {
        width: parent.width
        spacing: 48

        Column {
            width: (parent.width - 48) * 0.5

            Check {
                width: parent.width
                title: "DO NOT DISTURB"
                zh: "勿擾"
                note: "CARDS ARE KEPT, NOT SHOWN · GAME MODE DOES THE SAME"
                on: ShellState.dnd
                onToggled: ShellState.toggle("dnd")
            }
            Item {
                width: 1
                height: 18
            }
            Sub {
                width: parent.width
                en: "DURATION"
                zh: "停留時間"
                extra: "CONFIG · NOTIFICATIONS"
            }
            Lbl {
                topPadding: 16
                bottomPadding: 10
                text: Tokens.bi("NORMAL", "一般")
            }
            Choice {
                options: [[3000, "3 S"], [5000, "5 S"], [8000, "8 S"], [12000, "12 S"], [0, "STAY"]]
                value: Config.notifications.timeout
                onChose: v => Config.setValue("notifications", "timeout", v)
            }
            Lbl {
                topPadding: 22
                bottomPadding: 10
                text: Tokens.bi("CRITICAL", "緊急")
            }
            Choice {
                options: [[0, "STAY"], [10000, "10 S"], [30000, "30 S"]]
                value: Config.notifications.criticalTimeout
                onChose: v => Config.setValue("notifications", "criticalTimeout", v)
            }

            Item {
                width: 1
                height: 30
            }
            Sub {
                width: parent.width
                en: "POSITION"
                zh: "位置"
                extra: Config.notifications.position.toUpperCase()
            }
            // a screen with its four corners to pick from
            Rectangle {
                y: 0
                width: 480
                height: 270
                color: "transparent"
                border.width: 1
                border.color: Tokens.line3

                Repeater {
                    model: ["top-left", "top-right", "bottom-left", "bottom-right"]

                    Rectangle {
                        id: corner

                        required property string modelData
                        readonly property bool cur: Config.notifications.position === modelData

                        x: modelData.endsWith("left") ? 16 : parent.width - width - 16
                        y: modelData.startsWith("top") ? 16 : parent.height - height - 16
                        width: 150
                        height: 84
                        color: cur ? Tokens.inv : cHov.hovered ? Tokens.surface2 : "transparent"
                        border.width: cur ? 0 : 1
                        border.color: Tokens.line2

                        Column {
                            x: 10
                            y: 12
                            spacing: 6

                            Repeater {
                                model: [110, 80, 50]

                                Rectangle {
                                    required property int modelData

                                    width: modelData
                                    height: 6
                                    color: corner.cur ? Tokens.invFg : Tokens.line3
                                }
                            }
                        }
                        Lbl {
                            x: 10
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 8
                            text: corner.modelData
                            color: corner.cur ? Tokens.accent : Tokens.mute
                            size: 9
                        }
                        HoverHandler {
                            id: cHov
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: Config.setValue("notifications", "position", corner.modelData)
                        }
                    }
                }
            }
        }

        Column {
            width: (parent.width - 48) * 0.5

            Sub {
                width: parent.width
                en: "ARCHIVE"
                zh: "紀錄"
                extra: `${Notifs.list.length} / ${Config.notifications.maxHistory} KEPT · ${Notifs.unread} UNREAD`
            }
            Row {
                topPadding: 16
                bottomPadding: 16
                spacing: 8

                Btn {
                    text: "MARK ALL READ"
                    enabled: Notifs.unread > 0
                    onClicked: Notifs.markAllRead()
                }
                Btn {
                    text: "CLEAR ALL"
                    icon: "delete_sweep"
                    enabled: Notifs.list.length > 0
                    onClicked: Notifs.clearAll()
                }
            }
            Lbl {
                bottomPadding: 10
                text: Tokens.bi("BY APPLICATION", "依來源")
            }
            Repeater {
                model: root.byApp

                Item {
                    required property var modelData

                    width: (root.width - 48) * 0.5
                    height: 34

                    Txt {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 200
                        text: parent.modelData[0]
                        font.family: Tokens.display
                        font.weight: Tokens.bold
                    }
                    Rectangle {
                        x: 210
                        anchors.verticalCenter: parent.verticalCenter
                        width: (parent.width - 290) * parent.modelData[1] / Math.max(1, root.byApp[0][1])
                        height: 14
                        color: Tokens.fg
                    }
                    Lbl {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        strong: true
                        text: String(parent.modelData[1]).padStart(3, "0")
                    }
                }
            }
            Item {
                width: 1
                height: 22
            }
            Lbl {
                bottomPadding: 6
                text: Tokens.bi("LATEST", "最近")
            }
            Repeater {
                model: Notifs.list.slice(0, 8)

                Item {
                    required property var modelData

                    width: (root.width - 48) * 0.5
                    height: 38

                    Rectangle {
                        visible: !parent.modelData.read
                        y: 15
                        width: 6
                        height: 6
                        color: Tokens.accent
                    }
                    Lbl {
                        x: 16
                        anchors.verticalCenter: parent.verticalCenter
                        text: Qt.formatDateTime(new Date(parent.modelData.time), "MM.dd HH:mm")
                    }
                    Lbl {
                        x: 130
                        anchors.verticalCenter: parent.verticalCenter
                        width: 130
                        elide: Text.ElideRight
                        strong: true
                        text: parent.modelData.appName || "—"
                    }
                    Txt {
                        x: 270
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 270
                        text: parent.modelData.summary
                        font.pixelSize: 13
                    }
                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: 1
                        color: Tokens.line
                    }
                }
            }
        }
    }
}
