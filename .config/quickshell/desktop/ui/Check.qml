import QtQuick
import "../config"

// a labelled on/off row: a square that fills when on, the state spelled out
Item {
    id: chk

    property string title
    property string zh
    property string note
    property bool on: false
    signal toggled

    implicitHeight: 52
    opacity: enabled ? 1 : 0.4

    Rectangle {
        anchors.fill: parent
        color: hov.hovered ? Tokens.surface2 : "transparent"
    }
    Rectangle {
        x: 16
        anchors.verticalCenter: parent.verticalCenter
        width: 16
        height: 16
        color: chk.on ? Tokens.accent : "transparent"
        border.width: chk.on ? 0 : 1
        border.color: Tokens.fg
    }
    Column {
        x: 46
        anchors.verticalCenter: parent.verticalCenter
        spacing: 3

        Row {
            spacing: 10

            Lbl {
                strong: true
                text: chk.title
            }
            Txt {
                visible: Tokens.zh
                y: -1
                text: chk.zh
                color: Tokens.mute
                font.family: Tokens.cjk
                font.pixelSize: 11
            }
        }
        Lbl {
            visible: chk.note !== ""
            text: chk.note
            size: 9
        }
    }
    Lbl {
        anchors.right: parent.right
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        strong: chk.on
        text: chk.on ? "ON" : "OFF"
    }
    Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: 1
        color: Tokens.line
    }
    HoverHandler {
        id: hov
    }
    MouseArea {
        anchors.fill: parent
        onClicked: chk.toggled()
    }
}
