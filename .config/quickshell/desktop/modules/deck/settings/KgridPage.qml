import QtQuick
import Quickshell.Hyprland
import "../../../config"
import "../../../services"
import "../../../ui"

// The activities and their grids: every activity a small map of its cells,
// filled where windows live. A click switches to that activity.
Item {
    id: root

    readonly property var cell: KGrid.current
    readonly property real tile: (width - 4 * 20) / 5

    Component.onCompleted: Hyprland.refreshWorkspaces()

    Column {
        width: parent.width

        Sub {
            width: parent.width
            en: "ACTIVITIES"
            zh: "活動"
            extra: `${KGrid.activities.length} × ${KGrid.columns}×${KGrid.rows} CELLS · FOCUSED ${root.cell ? KGrid.cellName(root.cell.activity, root.cell.x, root.cell.y).toUpperCase() : "—"}`
        }
        Flow {
            width: parent.width
            topPadding: 20
            bottomPadding: 30
            spacing: 20

            Repeater {
                model: KGrid.activities

                Rectangle {
                    id: act

                    required property var modelData
                    readonly property bool cur: root.cell?.activity === modelData.id
                    readonly property var occ: KGrid.occupancy(modelData.id)
                    readonly property int wins: Object.values(occ).reduce((a, b) => a + b, 0)

                    width: root.tile
                    height: 300
                    color: cur ? Tokens.inv : actHov.hovered ? Tokens.surface2 : "transparent"
                    border.width: cur ? 0 : 1
                    border.color: Tokens.line2

                    Txt {
                        x: 16
                        y: 6
                        text: act.modelData.id === "main" ? "M" : act.modelData.id.charAt(0).toUpperCase()
                        color: act.cur ? Tokens.invFg : Tokens.fg
                        font.family: Tokens.display
                        font.weight: Tokens.heavy
                        font.pixelSize: 64
                    }
                    Column {
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        y: 20
                        spacing: 4

                        Lbl {
                            anchors.right: parent.right
                            strong: true
                            text: (act.modelData.label || act.modelData.id).toUpperCase()
                            color: act.cur ? Tokens.invFg : Tokens.fg
                        }
                        Lbl {
                            anchors.right: parent.right
                            text: `${act.wins} WIN · ${Object.keys(act.occ).length} CELLS`
                            color: act.cur ? Tokens.invMute : Tokens.mute
                        }
                    }
                    Grid {
                        id: map

                        readonly property real c: Math.min((act.width - 32 - (KGrid.columns - 1) * 4) / KGrid.columns, (act.height - 112 - (KGrid.rows - 1) * 4) / KGrid.rows / 0.5625)

                        x: 16
                        y: 96
                        columns: KGrid.columns
                        spacing: 4

                        Repeater {
                            model: KGrid.columns * KGrid.rows

                            Rectangle {
                                required property int index
                                readonly property int cx: index % KGrid.columns + 1
                                readonly property int cy: Math.floor(index / KGrid.columns) + 1
                                readonly property int n: act.occ[cx + "," + cy] ?? 0
                                readonly property bool here: act.cur && root.cell?.x === cx && root.cell?.y === cy

                                width: map.c
                                height: map.c * 0.5625
                                color: here ? Tokens.accent : n > 0 ? (act.cur ? Tokens.invFg : Tokens.fg) : "transparent"
                                border.width: here || n > 0 ? 0 : 1
                                border.color: act.cur ? Tokens.alpha(Tokens.invFg, 0.25) : Tokens.line2
                            }
                        }
                    }
                    HoverHandler {
                        id: actHov
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: KGrid.switchActivity(act.modelData.id)
                    }
                }
            }
        }

        Row {
            width: parent.width
            spacing: 48

            Column {
                width: (parent.width - 48) / 2

                Sub {
                    width: parent.width
                    en: "HUD"
                    zh: "切換提示"
                }
                Check {
                    width: parent.width
                    title: "SHOW THE MAP ON SWITCH"
                    zh: "切換時顯示地圖"
                    note: "THE 5×5 HUD AND THE ACTIVITY BAND"
                    on: Config.kgrid.osd
                    onToggled: Config.setValue("kgrid", "osd", !Config.kgrid.osd)
                }
                Row {
                    topPadding: 16
                    spacing: 6

                    Lbl {
                        y: 10
                        width: 160
                        text: Tokens.bi("LINGER", "停留")
                    }
                    Repeater {
                        model: [[150, "150 MS"], [250, "250 MS"], [500, "500 MS"], [1000, "1 S"]]

                        Btn {
                            required property var modelData

                            text: modelData[1]
                            picked: Config.kgrid.hideDelay === modelData[0]
                            onClicked: Config.setValue("kgrid", "hideDelay", modelData[0])
                        }
                    }
                }
            }
            Column {
                width: (parent.width - 48) / 2

                Sub {
                    width: parent.width
                    en: "KEYS"
                    zh: "按鍵"
                    extra: "HYPR/HYPRLAND/KEYBINDS.LUA"
                }
                Repeater {
                    model: [["CTRL + SUPER + ARROWS", "MOVE ON THE GRID"], ["CTRL + SUPER + SPACE Z X C A S D Q W E", "SWITCH ACTIVITY"], ["… + SHIFT", "CARRY THE WINDOW"], ["SUPER + TAB", "OVERVIEW"]]

                    KV {
                        required property var modelData

                        width: (root.width - 48) / 2
                        k: modelData[1]
                        v: modelData[0]
                    }
                }
            }
        }
    }
}
