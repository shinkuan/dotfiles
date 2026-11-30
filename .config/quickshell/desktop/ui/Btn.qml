import QtQuick
import "../config"

// an outlined button; `primary` fills it with ink, hover inverts either
Rectangle {
    id: btn

    property string text
    property string icon
    property bool primary: false
    property bool picked: false
    signal clicked

    readonly property bool lit: hov.hovered || picked

    implicitWidth: row.implicitWidth + 26
    implicitHeight: 32
    opacity: enabled ? 1 : 0.4
    color: primary ? (hov.hovered ? Tokens.accent : Tokens.inv) : lit ? Tokens.inv : "transparent"
    border.width: primary || lit ? 0 : 1
    border.color: Tokens.line3

    Row {
        id: row

        anchors.centerIn: parent
        spacing: 8

        Icon {
            visible: btn.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: btn.icon
            font.pixelSize: 16
            color: label.color
        }
        Lbl {
            id: label

            anchors.verticalCenter: parent.verticalCenter
            text: btn.text
            font.weight: Font.DemiBold
            color: btn.primary && hov.hovered ? Tokens.accentFg : btn.primary || btn.lit ? Tokens.invFg : Tokens.fg
        }
    }
    HoverHandler {
        id: hov
    }
    MouseArea {
        anchors.fill: parent
        enabled: btn.enabled
        onClicked: btn.clicked()
    }
}
