import QtQuick
import "../../../config"
import "../../../ui"

// a page's sub-heading on a hairline
Item {
    property string en
    property string zh
    property string extra

    implicitHeight: 40

    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10

        Rectangle {
            y: 2
            width: 6
            height: 6
            color: Tokens.fg
        }
        Lbl {
            strong: true
            text: parent.parent.en
        }
        Txt {
            visible: Tokens.zh
            y: -1
            text: parent.parent.zh
            color: Tokens.mute
            font.family: Tokens.cjk
            font.pixelSize: 11
        }
    }
    Lbl {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: parent.extra
    }
    Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: 1
        color: Tokens.line2
    }
}
