import QtQuick
import Quickshell
import Quickshell.Widgets
import "../../config"
import "../../services"
import "../../ui"

// The launcher as an archive shelf: results stand as stacked cards showing
// only their spines; the selected one opens out and lifts. A fixed number of
// card slots slides over the results, so moving the selection animates
// instead of rebuilding.
Item {
    id: root

    readonly property int full: 236
    readonly property int step: 58
    readonly property int gap: 10
    readonly property int slots: Math.min(Launcher.results.length, Math.max(1, Math.floor((width - full - gap) / step) + 1))
    property int start: 0
    readonly property int sel: Launcher.selected - start
    readonly property bool actions: Launcher.mode !== "apps"
    // the prefix that put the launcher in its mode; shown as the lit symbol, not as text
    readonly property string prefix: {
        const p = Config.launcher;
        const q = Launcher.query;
        for (const x of [p.actionPrefix, p.calcPrefix, p.clipPrefix, p.emojiPrefix])
            if (x && q.startsWith(x) && Launcher.mode !== "apps")
                return x;
        return "";
    }
    readonly property string shown: Launcher.query.slice(prefix.length)

    function p2(n: int): string {
        return String(n).padStart(2, "0");
    }

    // keep the selection inside the window of slots, a couple in from its ends
    function follow(): void {
        const n = Launcher.results.length;
        const sel = Launcher.selected;
        const margin = Math.min(2, Math.floor((slots - 1) / 2));
        let s = start;
        if (sel < s + margin)
            s = sel - margin;
        if (sel > s + slots - 1 - margin)
            s = sel - slots + 1 + margin;
        start = Math.max(0, Math.min(s, sel, Math.max(0, n - slots)));
    }

    onSlotsChanged: follow()

    Connections {
        target: Launcher

        function onSelectedChanged(): void {
            root.follow();
        }

        function onResultsChanged(): void {
            root.start = 0;
            root.follow();
        }
    }

    // query line
    Item {
        id: line

        width: parent.width
        height: 56

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 14

            Tag {
                anchors.verticalCenter: parent.verticalCenter
                text: root.actions ? Launcher.mode.toUpperCase() : "LAUNCH"
                accent: root.actions
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 36
                height: 36
                color: root.prefix !== "" ? Tokens.accent : "transparent"

                Txt {
                    anchors.centerIn: parent
                    text: root.prefix || "›"
                    color: root.prefix !== "" ? Tokens.accentFg : Tokens.mute
                    font.family: Tokens.mono
                    font.weight: root.prefix !== "" ? Font.Bold : Font.Normal
                    font.pixelSize: 26
                }
            }
            Txt {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.shown !== ""
                text: root.shown
                font.family: Tokens.display
                font.weight: Tokens.bold
                font.pixelSize: 30
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 32
                color: Tokens.accent
            }
            Lbl {
                anchors.verticalCenter: parent.verticalCenter
                visible: Launcher.query === ""
                text: `type to search — ${Config.launcher.actionPrefix} actions · ${Config.launcher.calcPrefix} calc · ${Config.launcher.clipPrefix} clipboard`
                size: 13
            }
        }
        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 18

            Row {
                spacing: 8

                Roll {
                    value: String(Launcher.results.length).padStart(3, "0")
                    family: Tokens.mono
                    pixelSize: 11
                    color: Tokens.mute
                }
                Lbl {
                    text: "ENTRIES"
                }
            }
            Lbl {
                text: "←→ SELECT · ⏎ EXEC · ESC CLOSE"
            }
        }
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: Tokens.line3
        }
    }

    Item {
        id: cards

        y: line.height + 26
        width: parent.width
        height: parent.height - y
        clip: true

        Repeater {
            model: root.slots

            Item {
                id: card

                required property int index
                readonly property var entry: Launcher.results[root.start + index] ?? null
                readonly property bool selected: index === root.sel
                readonly property real at: index <= root.sel ? index * root.step : root.sel * root.step + root.full + root.gap + (index - root.sel - 1) * root.step

                x: at
                y: selected ? 8 : 26
                z: selected ? 500 : index
                width: root.full
                height: cards.height - 26

                Behavior on x {
                    NumberAnimation {
                        duration: Tokens.ms(260)
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Tokens.ease
                    }
                }
                Behavior on y {
                    NumberAnimation {
                        duration: Tokens.ms(260)
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Tokens.ease
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: card.selected ? Tokens.inv : Tokens.surface2
                    border.width: card.selected ? 0 : 1
                    border.color: Tokens.line2
                }
                Rectangle {
                    visible: card.selected
                    width: parent.width
                    height: 4
                    color: Tokens.accent
                }

                // the spine: what a stacked card shows
                Column {
                    width: root.step
                    topPadding: 12
                    spacing: 14

                    Lbl {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.p2(root.start + card.index + 1)
                        color: card.selected ? Tokens.invMute : Tokens.mute
                    }
                    Item {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 22
                        height: 22

                        IconImage {
                            anchors.fill: parent
                            visible: (card.entry?.iconSource ?? "") !== ""
                            source: card.entry?.iconSource ?? ""
                            asynchronous: true
                        }
                        Icon {
                            anchors.centerIn: parent
                            visible: (card.entry?.iconSource ?? "") === ""
                            text: card.entry?.icon ?? "terminal"
                            color: card.selected ? Tokens.invFg : Tokens.fg
                        }
                    }
                    Item {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 20
                        height: card.height - 120
                        clip: true

                        Txt {
                            anchors.centerIn: parent
                            rotation: 90
                            width: parent.height
                            text: (card.entry?.title ?? "").toUpperCase()
                            color: card.selected ? Tokens.invFg : Tokens.fg
                            font.family: Tokens.display
                            font.weight: Tokens.bold
                            font.pixelSize: 13
                            font.letterSpacing: 1.8
                        }
                    }
                }
                Rectangle {
                    x: root.step
                    width: 1
                    height: parent.height
                    color: card.selected ? Tokens.alpha(Tokens.invFg, 0.22) : Tokens.line
                }

                // the face, once the card is open
                Item {
                    x: root.step
                    width: parent.width - root.step
                    height: parent.height
                    opacity: card.selected ? 1 : 0
                    visible: opacity > 0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Tokens.ms(140)
                        }
                    }

                    Column {
                        x: 16
                        y: 18
                        width: parent.width - 32
                        spacing: 6

                        Item {
                            width: 44
                            height: 44

                            IconImage {
                                anchors.fill: parent
                                visible: (card.entry?.iconSource ?? "") !== ""
                                source: card.entry?.iconSource ?? ""
                                asynchronous: true
                            }
                            Icon {
                                anchors.centerIn: parent
                                visible: (card.entry?.iconSource ?? "") === ""
                                text: card.entry?.icon ?? "terminal"
                                color: Tokens.invFg
                                font.pixelSize: 40
                            }
                        }
                        Txt {
                            width: parent.width
                            topPadding: 10
                            text: card.entry?.title ?? ""
                            color: Tokens.invFg
                            font.family: Tokens.display
                            font.weight: Tokens.heavy
                            font.pixelSize: 22
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                        }
                        Txt {
                            width: parent.width
                            text: card.entry?.subtitle ?? ""
                            color: Tokens.invMute
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                            maximumLineCount: 3
                        }
                    }
                    Lbl {
                        x: 16
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 16
                        text: `⏎ ${root.actions ? "RUN" : "EXEC"}${card.entry?.hint ? " · " + card.entry.hint : ""}`
                        color: Tokens.invFg
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: Launcher.activate(root.start + card.index)
                }
            }
        }

        // the card under the pointer is selected, but only when the pointer
        // moves: cards sliding under a still pointer must not steal the
        // selection back from the keys or the wheel
        HoverHandler {
            property point last: Qt.point(-1, -1)

            onPointChanged: {
                const p = point.scenePosition;
                if (!hovered || (p.x === last.x && p.y === last.y))
                    return;
                last = p;
                const c = cards.childAt(point.position.x, point.position.y);
                if (c && c.index !== undefined)
                    Launcher.selected = root.start + c.index;
            }
        }

        Rectangle {
            visible: Launcher.results.length === 0
            anchors.fill: parent
            anchors.topMargin: 26
            color: "transparent"
            border.width: 1
            border.color: Tokens.line2

            Lbl {
                anchors.centerIn: parent
                text: Tokens.bi("NO MATCH", "查無結果")
            }
        }
    }

    // a wheel notch (or a touchpad's worth of travel) moves the selection
    // one card. Over the cards and without buttons: their MouseAreas
    // would take the wheel first, and this must not take clicks or hover.
    MouseArea {
        property real travel: 0

        anchors.fill: cards
        acceptedButtons: Qt.NoButton
        onWheel: e => {
            travel += e.angleDelta.y !== 0 ? e.angleDelta.y : e.angleDelta.x;
            while (travel >= 120) {
                Launcher.move(-1);
                travel -= 120;
            }
            while (travel <= -120) {
                Launcher.move(1);
                travel += 120;
            }
        }
    }
}
