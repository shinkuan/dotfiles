import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../../../config"
import "../../../services"
import "../../../ui"

// The arrangement drawn from Hyprland's own monitor list, so one, two or
// three screens lay out as they really are. Brightness and HDR act here;
// layout, modes and scale stay in hypr/local.lua.
Item {
    id: root

    readonly property list<var> mons: Hyprland.monitors.values.map(m => m.lastIpcObject).filter(o => o && o.name)
    property string pick: Hyprland.focusedMonitor?.name ?? ""
    readonly property var cur: mons.find(m => m.name === pick) ?? mons[0] ?? null

    function logical(m): var {
        const rot = m.transform % 2 === 1;
        const w = (rot ? m.height : m.width) / m.scale;
        const h = (rot ? m.width : m.height) / m.scale;
        return { x: m.x, y: m.y, w, h };
    }

    readonly property var box: {
        if (!mons.length)
            return { x: 0, y: 0, w: 1, h: 1 };
        const r = mons.map(logical);
        const x0 = Math.min(...r.map(a => a.x)), y0 = Math.min(...r.map(a => a.y));
        const x1 = Math.max(...r.map(a => a.x + a.w)), y1 = Math.max(...r.map(a => a.y + a.h));
        return { x: x0, y: y0, w: x1 - x0, h: y1 - y0 };
    }

    Component.onCompleted: Hyprland.refreshMonitors()

    // ── the arrangement ──
    Rectangle {
        id: stage

        width: parent.width
        height: 470
        color: "transparent"
        border.width: 1
        border.color: Tokens.line2

        // a measuring grid
        Repeater {
            model: Math.floor(stage.width / 80)

            Rectangle {
                required property int index

                x: index * 80
                width: 1
                height: stage.height
                color: Tokens.line
            }
        }
        Repeater {
            model: Math.floor(stage.height / 80)

            Rectangle {
                required property int index

                y: index * 80
                width: stage.width
                height: 1
                color: Tokens.line
            }
        }
        Lbl {
            x: 14
            y: 12
            text: `LAYOUT · ${root.mons.length} ${root.mons.length === 1 ? "OUTPUT" : "OUTPUTS"} · ${Math.round(root.box.w)}×${Math.round(root.box.h)} LOGICAL`
        }

        Item {
            id: fit

            readonly property real s: Math.min((stage.width - 160) / root.box.w, (stage.height - 120) / root.box.h)

            x: (stage.width - root.box.w * s) / 2
            y: 60 + (stage.height - 100 - root.box.h * s) / 2
            width: root.box.w * s
            height: root.box.h * s

            Repeater {
                model: root.mons

                Rectangle {
                    id: mon

                    required property var modelData
                    readonly property var r: root.logical(modelData)
                    readonly property bool sel: modelData.name === root.cur?.name

                    x: (r.x - root.box.x) * fit.s + 4
                    y: (r.y - root.box.y) * fit.s + 4
                    width: r.w * fit.s - 8
                    height: r.h * fit.s - 8
                    color: sel ? Tokens.inv : monHov.hovered ? Tokens.surface2 : Tokens.surface
                    border.width: sel ? 0 : 1
                    border.color: Tokens.line3

                    Corners {
                        visible: mon.sel
                        inset: -8
                        len: 16
                    }
                    Rectangle {
                        visible: mon.modelData.focused
                        width: 12
                        height: 12
                        color: Tokens.accent
                    }
                    Txt {
                        x: 18
                        y: 14
                        text: mon.modelData.name
                        color: mon.sel ? Tokens.invFg : Tokens.fg
                        font.family: Tokens.display
                        font.weight: Tokens.heavy
                        font.pixelSize: Math.min(44, mon.height / 5)
                    }
                    Lbl {
                        x: 20
                        y: 14 + Math.min(44, mon.height / 5) + 10
                        width: mon.width - 40
                        elide: Text.ElideRight
                        text: `${mon.modelData.make} ${mon.modelData.model}`
                        color: mon.sel ? Tokens.invMute : Tokens.mute
                    }
                    Lbl {
                        x: 20
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 14
                        text: `${mon.modelData.width}×${mon.modelData.height} @ ${mon.modelData.refreshRate.toFixed(0)} · ×${mon.modelData.scale}`
                        color: mon.sel ? Tokens.invFg : Tokens.fg
                    }
                    Lbl {
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 14
                        text: `${mon.modelData.x},${mon.modelData.y}`
                        color: mon.sel ? Tokens.invMute : Tokens.mute
                    }
                    Txt {
                        anchors.centerIn: parent
                        readonly property var c: KGrid.parse(mon.modelData.activeWorkspace?.name ?? "")

                        text: c ? (c.activity === "main" ? "M" : c.activity.charAt(0).toUpperCase()) : ""
                        color: mon.sel ? Tokens.alpha(Tokens.invFg, 0.14) : Tokens.glyph
                        font.family: Tokens.display
                        font.weight: Tokens.heavy
                        font.pixelSize: mon.height * 0.6
                    }
                    HoverHandler {
                        id: monHov
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.pick = mon.modelData.name
                    }
                }
            }
        }
        Lbl {
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 12
            text: "■ FOCUSED · CLICK TO INSPECT · ARRANGE IN HYPR/LOCAL.LUA"
        }
    }

    // ── the picked output ──
    Row {
        y: stage.height + 32
        width: parent.width
        spacing: 48

        Column {
            width: (parent.width - 48) * 0.46

            Sub {
                width: parent.width
                en: root.cur?.name ?? "—"
                zh: "輸出"
                extra: root.cur?.description ?? ""
            }
            Repeater {
                model: root.cur ? [
                    ["MODE", `${root.cur.width}×${root.cur.height} @ ${root.cur.refreshRate.toFixed(2)} HZ`],
                    ["SCALE", `×${root.cur.scale} · ${Math.round(root.logical(root.cur).w)}×${Math.round(root.logical(root.cur).h)} LOGICAL`],
                    ["POSITION", `${root.cur.x}, ${root.cur.y}`],
                    ["TRANSFORM", ["NORMAL", "90°", "180°", "270°", "FLIPPED", "FLIPPED 90°", "FLIPPED 180°", "FLIPPED 270°"][root.cur.transform] ?? String(root.cur.transform)],
                    ["PANEL", root.cur.physicalWidth ? `${root.cur.physicalWidth} × ${root.cur.physicalHeight} MM · ${(Math.hypot(root.cur.physicalWidth, root.cur.physicalHeight) / 25.4).toFixed(1)}″` : "—"],
                    ["FORMAT", root.cur.currentFormat ?? "—"],
                    ["COLOUR", `${(root.cur.colorManagementPreset ?? "srgb").toUpperCase()} · SDR ${root.cur.sdrBrightness ?? 1}× · SAT ${root.cur.sdrSaturation ?? 1}×`],
                    ["VRR", root.cur.vrr ? "ON" : "OFF"],
                    ["WORKSPACE", root.cur.activeWorkspace?.name ?? "—"]
                ] : []

                KV {
                    required property var modelData

                    width: parent.width
                    k: modelData[0]
                    v: modelData[1]
                }
            }
        }

        Column {
            width: (parent.width - 48) * 0.54
            spacing: 0

            Sub {
                width: parent.width
                en: "OUTPUT CONTROL"
                zh: "輸出控制"
                extra: "ACTS AT ONCE"
            }
            Level {
                visible: Brightness.valueFor(root.cur?.name ?? "") >= 0
                width: parent.width
                title: "BRIGHTNESS"
                zh: "亮度 · DDC/CI"
                value: Math.max(0, Brightness.valueFor(root.cur?.name ?? ""))
                onPicked: v => Brightness.set(root.cur.name, v)
            }
            Check {
                readonly property var h: Hdr.monitors.find(m => m.name === root.cur?.name) ?? null

                visible: h !== null
                width: parent.width
                title: "HDR"
                zh: "高動態範圍"
                note: "_G.HDR · SUPER+ALT+H"
                on: h?.on ?? false
                onToggled: Hdr.toggle(root.cur.name)
            }
            Item {
                width: 1
                height: 18
            }
            Sub {
                width: parent.width
                en: "MODES"
                zh: "可用模式"
                extra: `${root.cur?.availableModes?.length ?? 0} REPORTED`
            }
            Flow {
                width: parent.width
                topPadding: 12
                spacing: 6

                Repeater {
                    model: root.cur?.availableModes ?? []

                    Rectangle {
                        required property string modelData
                        readonly property bool on: {
                            const m = modelData.match(/(\d+)x(\d+)@([\d.]+)/);
                            return m && root.cur && +m[1] === root.cur.width && +m[2] === root.cur.height && Math.abs(+m[3] - root.cur.refreshRate) < 0.5;
                        }

                        width: ml.implicitWidth + 16
                        height: 26
                        color: on ? Tokens.inv : "transparent"
                        border.width: on ? 0 : 1
                        border.color: Tokens.line2

                        Lbl {
                            id: ml

                            anchors.centerIn: parent
                            text: parent.modelData.replace(/Hz$/, "")
                            color: parent.on ? Tokens.invFg : Tokens.fg2
                        }
                    }
                }
            }
        }
    }
}
