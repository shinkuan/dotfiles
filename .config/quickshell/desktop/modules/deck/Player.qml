import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import "../../config"
import "../../services"
import "../../ui"

// The south station: the active MPRIS player large, with synced lyrics.
// The current line fills left to right as it is sung; a click on a line
// seeks there. Space plays / pauses, ←→ seek five seconds.
Item {
    id: root

    required property var deck
    property real k: 0

    readonly property MprisPlayer player: Players.active
    property real pos: 0
    readonly property real len: player?.length ?? 0
    readonly property int line: Lyrics.indexAt(pos)
    readonly property real side: width - 48 - deck.thumbW - 48
    readonly property real art: Math.min(720, height - 560)

    function mmss(s: real): string {
        s = Math.max(0, Math.floor(s));
        return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`;
    }

    function seek(t: real): void {
        if (!player?.canSeek)
            return;
        player.position = Math.max(0, Math.min(len - 1, t));
        pos = player.position;
    }

    function key(e): bool {
        if (e.key === Qt.Key_Space) {
            player?.togglePlaying();
            return true;
        }
        if (e.key === Qt.Key_Right) {
            seek(pos + 5);
            return true;
        }
        if (e.key === Qt.Key_Left) {
            seek(pos - 5);
            return true;
        }
        return false;
    }

    opacity: k
    visible: k > 0

    // MPRIS reports the position only when asked
    Timer {
        interval: 250
        running: root.visible && (root.player?.isPlaying ?? false)
        repeat: true
        triggeredOnStart: true
        onTriggered: root.pos = root.player?.position ?? 0
    }
    Connections {
        target: root.player

        function onPostTrackChanged(): void {
            root.pos = 0;
        }
    }

    // ── header ──
    Item {
        x: 48
        y: 48 - 40 * (1 - root.k)
        width: root.side - 32
        height: 44

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 12

            Tag {
                text: "PLAYER"
            }
            Txt {
                visible: Tokens.zh
                y: 2
                text: "播放器"
                color: Tokens.mute
                font.family: Tokens.cjk
                font.pixelSize: 11
            }
            Lbl {
                y: 4
                text: root.player ? `${root.player.identity.toUpperCase()} · MPRIS` : "NO PLAYER"
            }
        }
        Lbl {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: "␣ PLAY · ←→ SEEK · DECK ⇧↑ · ESC"
        }
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: Tokens.line3

            Rectangle {
                y: -1
                width: 320
                height: 3
                color: Tokens.fg
            }
        }
    }

    // ── the record ──
    Column {
        x: 96
        y: 150 + 60 * (1 - root.k)
        width: root.art
        spacing: 0

        Item {
            width: root.art
            height: root.art

            Rectangle {
                anchors.fill: parent
                color: Tokens.inv
                clip: true

                // no cover: the title set large and cropped instead
                Txt {
                    visible: cover.status !== Image.Ready
                    x: 24
                    y: -root.art * 0.08
                    text: (root.player?.trackTitle ?? "").toUpperCase().split(/\s+/).join("\n")
                    color: Tokens.invFg
                    font.family: Tokens.display
                    font.weight: Tokens.heavy
                    font.pixelSize: root.art * 0.3
                    lineHeight: 0.82
                    elide: Text.ElideNone
                }
                Rectangle {
                    visible: cover.status !== Image.Ready
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 14
                    color: Tokens.accent
                }
                Image {
                    id: cover

                    anchors.fill: parent
                    source: root.player?.trackArtUrl ?? ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize: Qt.size(root.art * 2, root.art * 2)
                }
            }
            Corners {
                inset: -10
                len: 20
            }
            Lbl {
                y: -28
                text: Tokens.bi("COVER", "封面")
            }
        }

        Lbl {
            topPadding: 30
            text: `${(root.player?.trackAlbum ?? "").toUpperCase()}`
            width: parent.width
            elide: Text.ElideRight
        }
        Txt {
            topPadding: 10
            width: parent.width
            text: root.player?.trackTitle ?? "Nothing playing"
            font.family: Tokens.display
            font.weight: Tokens.heavy
            font.pixelSize: 56
            wrapMode: Text.Wrap
            maximumLineCount: 2
        }
        Txt {
            topPadding: 8
            width: parent.width
            text: root.player?.trackArtist ?? ""
            color: Tokens.fg2
            font.pixelSize: 22
        }

        // a ruler, then the position
        Item {
            width: parent.width
            height: 70

            Repeater {
                model: root.len > 0 ? Math.floor(root.len / 10) + 1 : 0

                Rectangle {
                    required property int index
                    readonly property bool major: index % 6 === 0

                    x: index * 10 / root.len * parent.width
                    y: 30 + (major ? 0 : 6)
                    width: 1
                    height: major ? 12 : 6
                    color: Tokens.line3

                    Lbl {
                        visible: parent.major
                        x: 4
                        y: -14
                        text: root.mmss(parent.index * 10)
                        size: 9
                    }
                }
            }
            Rectangle {
                id: bar

                y: 46
                width: parent.width
                height: 6
                color: Tokens.line2

                Rectangle {
                    width: parent.width * (root.len > 0 ? root.pos / root.len : 0)
                    height: parent.height
                    color: Tokens.fg
                }
                Rectangle {
                    x: parent.width * (root.len > 0 ? root.pos / root.len : 0) - 2
                    y: -7
                    width: 4
                    height: 20
                    color: Tokens.accent
                }
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -10
                    onClicked: m => root.seek((m.x + anchors.margins) / bar.width * root.len)
                }
            }
        }
        Item {
            width: parent.width
            height: 30

            Roll {
                value: root.mmss(root.pos).padStart(5, "0")
                family: Tokens.mono
                weight: Font.DemiBold
                pixelSize: 16
            }
            Lbl {
                anchors.centerIn: parent
                text: `${(root.player?.identity ?? "").toUpperCase()} · ${(Audio.sink?.description ?? "").toUpperCase()}`
                width: Math.min(implicitWidth, parent.width - 200)
                elide: Text.ElideRight
            }
            Roll {
                anchors.right: parent.right
                value: "-" + root.mmss(root.len - root.pos).padStart(5, "0")
                family: Tokens.mono
                weight: Font.DemiBold
                pixelSize: 16
            }
        }

        Row {
            topPadding: 20
            spacing: 10

            Ctl {
                icon: "shuffle"
                on: root.player?.shuffle ?? false
                enabled: root.player?.shuffleSupported ?? false
                onClicked: root.player.shuffle = !root.player.shuffle
            }
            Ctl {
                icon: "skip_previous"
                enabled: root.player?.canGoPrevious ?? false
                onClicked: root.player.previous()
            }
            Ctl {
                icon: root.player?.isPlaying ? "pause" : "play_arrow"
                big: true
                enabled: root.player?.canTogglePlaying ?? false
                onClicked: root.player.togglePlaying()
            }
            Ctl {
                icon: "skip_next"
                enabled: root.player?.canGoNext ?? false
                onClicked: root.player.next()
            }
            Ctl {
                icon: root.player?.loopState === MprisLoopState.Track ? "repeat_one" : "repeat"
                on: (root.player?.loopState ?? MprisLoopState.None) !== MprisLoopState.None
                enabled: root.player?.loopSupported ?? false
                onClicked: root.player.loopState = root.player.loopState === MprisLoopState.None ? MprisLoopState.Playlist : root.player.loopState === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None
            }
        }
    }

    // ── lyrics ──
    Item {
        id: lyr

        x: 96 + root.art + 90
        y: 150
        width: root.side + 48 - x
        height: root.height - y - 48
        opacity: root.k

        Item {
            width: parent.width
            height: 42

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                Lbl {
                    strong: true
                    text: "LYRICS"
                }
                Txt {
                    visible: Tokens.zh
                    y: -1
                    text: "歌詞"
                    color: Tokens.mute
                    font.family: Tokens.cjk
                    font.pixelSize: 11
                }
                Lbl {
                    text: ({ loading: "LRCLIB · SEARCHING", synced: `LRCLIB · SYNCED · ${Lyrics.lines.length} LINES`, plain: "LRCLIB · UNSYNCED", none: "LRCLIB · NOT FOUND", off: "LYRICS OFF · PLAYER.LYRICS", idle: "" })[Lyrics.state] ?? ""
                }
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: Tokens.line2
            }
        }

        Item {
            id: view

            y: 66
            width: parent.width
            height: parent.height - y
            clip: true

            Column {
                id: lines

                x: 40
                width: view.width - 80
                // count is read so the rows built after the lyrics arrive re-run this
                y: {
                    repeater.count;
                    const it = repeater.itemAt(Math.max(0, root.line));
                    return it ? view.height * 0.42 - it.y - it.height / 2 : 0;
                }

                Behavior on y {
                    NumberAnimation {
                        duration: Tokens.ms(460)
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Tokens.ease
                    }
                }

                Repeater {
                    id: repeater

                    model: Lyrics.state === "synced" ? Lyrics.lines : []

                    Item {
                        id: row

                        required property var modelData
                        required property int index
                        readonly property bool cur: index === root.line
                        readonly property real end: Lyrics.lines[index + 1]?.t ?? root.len
                        readonly property real fill: cur ? Math.max(0, Math.min(1, (root.pos - modelData.t) / Math.max(1, (end - modelData.t) * 0.86))) : (index < root.line ? 1 : 0)

                        width: lines.width
                        height: base.implicitHeight + 32
                        opacity: cur ? 1 : Math.max(0.14, 1 - Math.abs(index - root.line) * 0.17)
                        transformOrigin: Item.Left
                        scale: cur ? 1.32 : 1

                        Behavior on scale {
                            NumberAnimation {
                                duration: Tokens.ms(260)
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Tokens.ease
                            }
                        }

                        Rectangle {
                            visible: row.cur
                            x: -26
                            y: 22
                            width: 6
                            height: 26
                            color: Tokens.accent
                        }
                        // distance-field text: the current line is scaled up and
                        // must stay sharp, which native (bitmap) glyphs do not
                        Txt {
                            id: base

                            property var pending: []
                            property var spans: []   // the laid-out lines: { y, w, h }

                            y: 16
                            width: row.width / 1.32
                            text: row.modelData.text || "♪"
                            color: Tokens.mute
                            renderType: Text.QtRendering
                            font.family: Tokens.display
                            font.weight: Tokens.bold
                            font.pixelSize: 30
                            wrapMode: Text.Wrap
                            onLineLaidOut: line => {
                                if (line.number === 0)
                                    pending = [];
                                pending.push({ y: line.y, w: line.implicitWidth, h: line.height });
                                if (line.isLast)
                                    spans = pending;
                            }
                        }
                        // the sung part, one wrapped line after the other: each
                        // line's strip fills only once the line above is done
                        Repeater {
                            model: row.cur ? base.spans : []

                            Item {
                                id: strip

                                required property var modelData
                                required property int index
                                readonly property real before: base.spans.slice(0, index).reduce((a, s) => a + s.w, 0)
                                readonly property real total: base.spans.reduce((a, s) => a + s.w, 0)

                                x: base.x
                                y: base.y + modelData.y
                                width: Math.max(0, Math.min(modelData.w, row.fill * total - before))
                                height: modelData.h
                                clip: true

                                Txt {
                                    y: -strip.modelData.y
                                    width: base.width
                                    text: base.text
                                    color: Tokens.fg
                                    renderType: Text.QtRendering
                                    font: base.font
                                    wrapMode: Text.Wrap
                                }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.seek(row.modelData.t + 0.01)
                        }
                    }
                }
            }

            Txt {
                visible: Lyrics.state === "plain"
                x: 40
                width: view.width - 80
                text: Lyrics.plain
                color: Tokens.fg2
                font.pixelSize: 18
                wrapMode: Text.Wrap
                lineHeight: 1.4
            }

            Rectangle {
                visible: Lyrics.state === "none" || Lyrics.state === "off" || !root.player
                x: 40
                y: 40
                width: view.width - 80
                height: 300
                color: "transparent"
                border.width: 1
                border.color: Tokens.line2

                Column {
                    anchors.centerIn: parent
                    spacing: 12

                    Lbl {
                        anchors.horizontalCenter: parent.horizontalCenter
                        strong: true
                        text: Lyrics.state === "off" ? "LYRICS ARE OFF" : "NO SYNCED LYRICS"
                    }
                    // the switch to turn them back on is worth saying in any language
                    Txt {
                        readonly property bool off: Lyrics.state === "off"

                        visible: off || Tokens.zh
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: off ? "config.json · player.lyrics" : "LRCLIB 查無此曲的同步歌詞"
                        color: Tokens.mute
                        font.family: off ? Tokens.mono : Tokens.cjk
                        font.pixelSize: 12
                    }
                }
            }
        }
    }

    // ── under the desktop: other players and the signal path ──
    Column {
        x: root.width - 48 - root.deck.thumbW + 60 * (1 - root.k)
        y: 48 + root.deck.thumbH + 48
        width: root.deck.thumbW
        spacing: 0

        Item {
            width: parent.width
            height: 36

            Lbl {
                anchors.verticalCenter: parent.verticalCenter
                strong: true
                text: Tokens.bi("PLAYERS", "播放來源")
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: Tokens.line2
            }
        }
        Repeater {
            model: Players.players

            Rectangle {
                required property MprisPlayer modelData
                readonly property bool cur: modelData === root.player

                width: root.deck.thumbW
                height: 50
                color: cur ? Tokens.inv : "transparent"

                Column {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter

                    Txt {
                        text: parent.parent.modelData.identity
                        color: parent.parent.cur ? Tokens.invFg : Tokens.fg
                        font.family: Tokens.display
                        font.weight: Tokens.bold
                    }
                    Lbl {
                        text: parent.parent.modelData.trackTitle || "—"
                        color: parent.parent.cur ? Tokens.invMute : Tokens.mute
                    }
                }
                Lbl {
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: parent.modelData.isPlaying ? "PLAYING" : "PAUSED"
                    color: parent.cur ? Tokens.invFg : Tokens.mute
                }
            }
        }
        Item {
            width: parent.width
            height: 56

            Lbl {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 10
                strong: true
                text: Tokens.bi("SIGNAL PATH", "訊號路徑")
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: Tokens.line2
            }
        }
        Repeater {
            model: [[root.player?.identity ?? "—", "MPRIS"], ["PIPEWIRE", `${Audio.streams.length} STREAMS`], ["VOLUME", Audio.muted ? "MUTED" : `${Math.round(Audio.volume * 100)} %`], [Audio.sink?.description ?? "—", "OUTPUT"]]

            Item {
                required property var modelData
                required property int index

                width: root.deck.thumbW
                height: 56

                Rectangle {
                    x: 12
                    y: 18
                    width: 14
                    height: 14
                    color: parent.index === 0 ? Tokens.accent : Tokens.inv
                }
                Rectangle {
                    visible: parent.index < 3
                    x: 18
                    y: 34
                    width: 2
                    height: 40
                    color: Tokens.line3
                }
                Column {
                    x: 42
                    y: 14
                    width: parent.width - 54

                    Txt {
                        width: parent.width
                        text: parent.parent.modelData[0]
                        font.family: Tokens.display
                        font.weight: Tokens.bold
                        font.pixelSize: 15
                    }
                    Lbl {
                        text: parent.parent.modelData[1]
                    }
                }
            }
        }
    }

    component Ctl: Rectangle {
        id: ctl

        property string icon
        property bool on: false
        property bool big: false
        signal clicked

        width: big ? 88 : 56
        height: width
        opacity: enabled ? 1 : 0.35
        color: big ? (ctlHov.hovered ? Tokens.accent : Tokens.inv) : ctlHov.hovered ? Tokens.inv : "transparent"
        border.width: big ? 0 : 1
        border.color: on ? Tokens.fg : Tokens.line2

        Icon {
            anchors.centerIn: parent
            text: ctl.icon
            color: ctl.big ? (ctlHov.hovered ? Tokens.accentFg : Tokens.invFg) : ctlHov.hovered ? Tokens.invFg : Tokens.fg
            font.pixelSize: ctl.big ? 40 : 26
        }
        Rectangle {
            visible: ctl.on
            anchors.right: parent.right
            anchors.rightMargin: 6
            y: 6
            width: 6
            height: 6
            color: Tokens.accent
        }
        HoverHandler {
            id: ctlHov
        }
        MouseArea {
            anchors.fill: parent
            enabled: ctl.enabled
            onClicked: ctl.clicked()
        }
    }
}
