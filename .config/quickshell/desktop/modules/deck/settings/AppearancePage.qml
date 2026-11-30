import QtQuick
import "../../../config"
import "../../../services"
import "../../../ui"

// Mode, accent and type as specimens to pick, then the smaller switches.
// Every pick is written to config.json and the whole shell follows.
Item {
    id: root

    readonly property real third: (width - 2 * 24) / 3

    Column {
        width: parent.width
        spacing: 0

        Sub {
            width: parent.width
            en: "MODE"
            zh: "明暗"
            extra: Config.appearance.mode.toUpperCase()
        }
        Row {
            topPadding: 18
            bottomPadding: 30
            spacing: 24

            Repeater {
                model: [["paper", "#e4e2dd", "#111214", "PAPER", "紙"], ["ink", "#0c0d0f", "#ebe9e4", "INK", "墨"]]

                Rectangle {
                    id: mode

                    required property var modelData
                    readonly property bool cur: Config.appearance.mode === modelData[0]

                    width: (root.width - 24) / 2
                    height: 190
                    color: modelData[1]
                    border.width: cur ? 0 : 1
                    border.color: Tokens.line2

                    Corners {
                        visible: mode.cur
                        inset: -8
                        len: 18
                    }
                    Txt {
                        x: 24
                        y: 4
                        text: "Aa"
                        color: mode.modelData[2]
                        font.family: Tokens.display
                        font.weight: Tokens.heavy
                        font.pixelSize: 120
                    }
                    Column {
                        anchors.right: parent.right
                        anchors.rightMargin: 24
                        y: 26
                        spacing: 8

                        Repeater {
                            model: [1, 0.62, 0.24]

                            Rectangle {
                                required property real modelData

                                anchors.right: parent.right
                                width: 220 * modelData
                                height: 6
                                color: Tokens.alpha(mode.modelData[2], 0.2 + modelData * 0.8)
                            }
                        }
                    }
                    Rectangle {
                        anchors.right: parent.right
                        anchors.rightMargin: 24
                        y: 90
                        width: 60
                        height: 22
                        color: Tokens.accent
                    }
                    Row {
                        x: 26
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 20
                        spacing: 10

                        Txt {
                            text: mode.modelData[3]
                            color: mode.modelData[2]
                            font.family: Tokens.display
                            font.weight: Tokens.bold
                            font.pixelSize: 18
                            font.letterSpacing: 3
                        }
                        Txt {
                            visible: Tokens.zh
                            y: 3
                            text: mode.modelData[4]
                            color: Tokens.alpha(mode.modelData[2], 0.6)
                            font.family: Tokens.cjk
                            font.pixelSize: 13
                        }
                    }
                    Lbl {
                        anchors.right: parent.right
                        anchors.rightMargin: 24
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 22
                        text: mode.cur ? "● ACTIVE" : mode.modelData[1]
                        color: Tokens.alpha(mode.modelData[2], 0.7)
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: Config.setAppearance("mode", mode.modelData[0], ["paper", "ink"])
                    }
                }
            }
        }

        Sub {
            width: parent.width
            en: "ACCENT"
            zh: "重點色"
            extra: `${Config.appearance.accent.toUpperCase()} · ${String(Tokens.accent).toUpperCase()}`
        }
        Row {
            topPadding: 18
            bottomPadding: 30
            spacing: 12

            Repeater {
                model: Object.keys(Tokens.accents)

                Rectangle {
                    id: sw

                    required property string modelData
                    readonly property bool cur: Config.appearance.accent === modelData

                    width: (root.width - 4 * 12) / 5
                    height: 130
                    color: Tokens.accents[modelData]

                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: 40
                        color: sw.cur ? Tokens.inv : Tokens.surface

                        Lbl {
                            x: 14
                            anchors.verticalCenter: parent.verticalCenter
                            strong: true
                            text: sw.modelData
                            color: sw.cur ? Tokens.invFg : Tokens.fg
                        }
                        Lbl {
                            anchors.right: parent.right
                            anchors.rightMargin: 14
                            anchors.verticalCenter: parent.verticalCenter
                            text: Tokens.accents[sw.modelData]
                            color: sw.cur ? Tokens.invMute : Tokens.mute
                        }
                    }
                    Corners {
                        visible: sw.cur
                        inset: -8
                        len: 18
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: Config.setAppearance("accent", sw.modelData, Object.keys(Tokens.accents))
                    }
                }
            }
        }

        Sub {
            width: parent.width
            en: "TYPE"
            zh: "字型"
            extra: `${Tokens.display.toUpperCase()} · ${Tokens.mono.toUpperCase()}`
        }
        Row {
            topPadding: 18
            bottomPadding: 30
            spacing: 24

            Repeater {
                model: [["geometric", Tokens.pick(["Montserrat", "IBM Plex Sans"]), Font.ExtraBold, Tokens.pick(["JetBrains Mono", "JetBrainsMono Nerd Font", "IBM Plex Mono"])], ["industrial", Tokens.pick(["IBM Plex Sans Condensed", "IBM Plex Sans"]), Font.Bold, "IBM Plex Mono"], ["technical", Tokens.pick(["Chakra Petch", "IBM Plex Sans Condensed"]), Font.Bold, Tokens.pick(["JetBrains Mono", "JetBrainsMono Nerd Font", "IBM Plex Mono"])]]

                Rectangle {
                    id: ty

                    required property var modelData
                    readonly property bool cur: Config.appearance.type === modelData[0]

                    width: root.third
                    height: 200
                    color: cur ? Tokens.inv : tyHov.hovered ? Tokens.surface2 : "transparent"
                    border.width: cur ? 0 : 1
                    border.color: Tokens.line2

                    Lbl {
                        x: 20
                        y: 18
                        text: ty.modelData[0]
                        color: ty.cur ? Tokens.invMute : Tokens.mute
                    }
                    Txt {
                        x: 18
                        y: 36
                        text: "NIER 2B"
                        color: ty.cur ? Tokens.invFg : Tokens.fg
                        font.family: ty.modelData[1]
                        font.weight: ty.modelData[2]
                        font.pixelSize: 64
                    }
                    Txt {
                        x: 20
                        y: 118
                        text: "THE QUICK BROWN FOX · 0123456789"
                        color: ty.cur ? Tokens.invFg : Tokens.fg2
                        font.family: ty.modelData[1]
                        font.pixelSize: 15
                    }
                    Txt {
                        x: 20
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 18
                        text: `${ty.modelData[1]} / ${ty.modelData[3]}`.toUpperCase()
                        color: ty.cur ? Tokens.invMute : Tokens.mute
                        font.family: ty.modelData[3]
                        font.pixelSize: 10
                        font.letterSpacing: 1.5
                    }
                    HoverHandler {
                        id: tyHov
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: Config.setAppearance("type", ty.modelData[0], ["geometric", "industrial", "technical"])
                    }
                }
            }
        }

        Sub {
            width: parent.width
            en: "DETAIL"
            zh: "細節"
        }
        Row {
            width: parent.width
            spacing: 48

            Column {
                width: (parent.width - 48) / 2

                Check {
                    width: parent.width
                    title: "ACTIVITY GLYPH"
                    zh: "桌面字母"
                    note: "THE ACTIVITY LETTER ON THE WALLPAPER"
                    on: Config.appearance.glyph
                    onToggled: Config.setValue("appearance", "glyph", !Config.appearance.glyph)
                }
                Check {
                    width: parent.width
                    title: "CHINESE ANNOTATIONS"
                    zh: "中文註釋"
                    note: "THE TRADITIONAL CHINESE NEXT TO THE LABELS"
                    on: Config.appearance.zh
                    onToggled: Config.setValue("appearance", "zh", !Config.appearance.zh)
                }
                Check {
                    width: parent.width
                    title: "DESK CLOCK"
                    zh: "桌面時鐘"
                    note: "THE LARGE CLOCK ON THE WALLPAPER"
                    on: ShellState.desktopClock
                    onToggled: ShellState.toggle("desktopClock")
                }
            }
            Level {
                width: (parent.width - 48) / 2
                title: "MOTION · 0 = OFF"
                zh: "動畫速度"
                readout: Config.animSpeed.toFixed(1)
                segments: 20
                value: Config.animSpeed / 2
                onPicked: v => Config.setValue("animation", "scale", Math.round(v * 20) / 10)
            }
        }
    }
}
