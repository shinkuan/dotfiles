import QtQuick
import Quickshell.Services.Mpris
import "../../config"
import "../../services"
import "../../ui"

// the south-east card: the active player, with its controls
Rectangle {
    id: root

    readonly property MprisPlayer player: Players.active
    property real progress: 0
    signal opened

    color: Tokens.surface
    border.width: 1
    border.color: Tokens.line2

    Corners {}

    // the card itself opens the player; the controls sit above this
    MouseArea {
        anchors.fill: parent
        onClicked: root.opened()
    }

    // MPRIS reports the position only when asked; ask while on screen
    Timer {
        interval: 1000
        running: root.visible && (root.player?.isPlaying ?? false)
        repeat: true
        triggeredOnStart: true
        onTriggered: root.progress = root.player && root.player.length > 0 ? root.player.position / root.player.length : 0
    }

    Rectangle {
        id: art

        x: 16
        y: 16
        width: 96
        height: 96
        color: Tokens.inv

        Image {
            anchors.fill: parent
            source: root.player?.trackArtUrl ?? ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize: Qt.size(192, 192)
        }
    }
    Column {
        x: art.x + art.width + 14
        y: 18
        width: parent.width - x - 16
        spacing: 4

        Lbl {
            text: `NOW PLAYING · ⇧↓ · ${(root.player?.identity ?? "").toUpperCase()}`
        }
        Txt {
            width: parent.width
            text: root.player?.trackTitle ?? ""
            font.family: Tokens.display
            font.weight: Tokens.bold
            font.pixelSize: 18
            wrapMode: Text.Wrap
            maximumLineCount: 2
        }
        Lbl {
            width: parent.width
            elide: Text.ElideRight
            text: root.player?.trackArtist ?? ""
        }
    }
    Rectangle {
        x: 16
        anchors.bottom: controls.top
        anchors.bottomMargin: 14
        width: parent.width - 32
        height: 2
        color: Tokens.line2

        Rectangle {
            width: parent.width * root.progress
            height: 2
            color: Tokens.fg
        }
    }
    Row {
        id: controls

        x: 16
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 16
        spacing: 4

        Repeater {
            model: [["skip_previous", () => root.player?.previous()], [root.player?.isPlaying ? "pause" : "play_arrow", () => root.player?.togglePlaying()], ["skip_next", () => root.player?.next()]]

            Rectangle {
                required property var modelData
                required property int index

                width: 38
                height: 38
                color: index === 1 || ctlHov.hovered ? Tokens.inv : "transparent"
                border.width: index === 1 || ctlHov.hovered ? 0 : 1
                border.color: Tokens.line2

                Icon {
                    anchors.centerIn: parent
                    text: parent.modelData[0]
                    color: parent.index === 1 || ctlHov.hovered ? Tokens.invFg : Tokens.fg
                }
                HoverHandler {
                    id: ctlHov
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: parent.modelData[1]()
                }
            }
        }
    }
}
