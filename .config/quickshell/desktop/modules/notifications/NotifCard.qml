import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Notifications
import "../../config"
import "../../services"
import "../../components"
import "../../ui"

// One notification. `compact` is the history rendering (no reply field,
// smaller image); popups allow swipe-right and middle-click to dismiss.
Surface {
    id: root

    required property var entry
    property bool compact: false
    readonly property bool live: entry.notif !== null && entry.notif !== undefined
    readonly property bool critical: entry.urgency === NotificationUrgency.Critical
    readonly property bool replying: replyField.activeFocus
    signal dismissed()
    signal swiped()

    // frame: popups sit on the panel that grows out of the band, so they are
    // raised tiles on it rather than free-floating cards
    readonly property bool inset: compact || Theme.frame

    implicitHeight: column.implicitHeight + 24
    radius: inset ? Theme.radiusTile : Math.max(Theme.radius - 4, Theme.radiusItem)
    shadow: !inset
    // critical mixes on an opaque base: translucent panels would wash it out;
    // in lab it is the WARNING palette, black and orange
    readonly property bool warning: critical && Theme.lab
    readonly property color ink: warning ? Tokens.warnFg : Colours.surfaceText
    readonly property color inkDim: warning ? Tokens.alpha(Tokens.warnFg, 0.6) : Colours.surfaceVariantText
    color: warning ? Tokens.warnBg : critical ? Colours.mix(Colours.surfaceContainerHigh, Colours.errorContainer, 0.35) : inset ? Theme.panelRaised : Theme.panel
    borderColor: warning ? Tokens.warn : critical ? Colours.alpha(Colours.error, 0.6) : Theme.borderColor
    borderWidth: critical ? 1 : Theme.borderWidth

    // hazard stripes along the top of a critical card
    Item {
        visible: root.warning
        width: parent.width
        height: 8
        clip: true

        Repeater {
            model: Math.max(0, Math.ceil(root.width / 16) + 2)

            Rectangle {
                required property int index

                x: index * 16 - 16
                y: -6
                width: 8
                height: 20
                color: Tokens.warn
                rotation: 45
            }
        }
    }

    function timeLabel(t: real): string {
        const d = new Date(t);
        const diff = (Date.now() - t) / 60000;
        if (diff < 1)
            return "now";
        if (diff < 60)
            return Math.floor(diff) + "m";
        if (new Date().toDateString() === d.toDateString())
            return Qt.formatTime(d, "HH:mm");
        return Qt.formatDate(d, "d MMM");
    }

    HoverHandler {
        enabled: !root.compact
        onHoveredChanged: Notifs.setHovered(root.entry.key, hovered)
    }

    MouseArea {
        property real pressX: -1

        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onPressed: m => pressX = m.x
        onPositionChanged: m => {
            if (pressX >= 0 && !root.compact)
                root.x = Math.max(0, m.x - pressX);
        }
        onReleased: m => {
            if (m.button === Qt.MiddleButton) {
                root.dismissed();
            } else if (!root.compact && root.x > 80) {
                root.swiped();
            } else {
                root.x = 0;
                if (m.button === Qt.LeftButton && root.live && root.entry.actions.some(a => a.id === "default"))
                    Notifs.invoke(root.entry.key, "default");
            }
            pressX = -1;
        }
    }

    Behavior on x {
        enabled: !root.compact
        NumberAnimation {
            duration: Config.animDurationFast
        }
    }

    ColumnLayout {
        id: column

        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                readonly property string src: Notifs.iconSource(root.entry)

                visible: src !== ""
                implicitWidth: 24
                implicitHeight: 24
                color: Theme.lab ? (root.warning ? Tokens.warn : Tokens.inv) : "transparent"

                IconImage {
                    anchors.centerIn: parent
                    implicitSize: Theme.lab ? 16 : 20
                    source: parent.src
                    asynchronous: true
                }
            }

            Lbl {
                visible: Theme.lab
                Layout.fillWidth: true
                text: root.entry.appName || "Notification"
                color: root.ink
                font.weight: Font.DemiBold
            }

            Tag {
                visible: root.warning
                text: "CRITICAL"
                accent: true
                color: Tokens.warn
            }

            StyledText {
                visible: !Theme.lab
                Layout.fillWidth: true
                text: root.entry.appName || "Notification"
                color: Colours.surfaceVariantText
                font.pixelSize: Config.fontSize - 1
                font.weight: Font.DemiBold
            }

            StyledText {
                text: root.timeLabel(root.entry.time)
                color: root.inkDim
                font.family: Theme.lab ? Tokens.mono : Config.fontFamily
                font.capitalization: Theme.lab ? Font.AllUppercase : Font.MixedCase
                font.pixelSize: Theme.lab ? 10 : Config.fontSize - 2
            }

            IconButton {
                icon: "content_copy"
                size: 24
                iconSize: Config.iconSize - 6
                onClicked: Notifs.copy(root.entry)
            }

            IconButton {
                icon: "close"
                size: 24
                iconSize: Config.iconSize - 6
                onClicked: root.dismissed()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            ClippingRectangle {
                id: imageBox

                readonly property string src: root.entry.image ?? ""

                visible: src !== ""
                Layout.alignment: Qt.AlignTop
                implicitWidth: root.compact ? 40 : 56
                implicitHeight: implicitWidth
                radius: Config.radius
                color: "transparent"

                Image {
                    anchors.fill: parent
                    source: imageBox.src.startsWith("/") ? "file://" + imageBox.src : imageBox.src
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    sourceSize: Qt.size(112, 112)
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                StyledText {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: root.entry.summary
                    color: root.ink
                    font.family: Theme.lab ? Tokens.display : Config.fontFamily
                    font.weight: Theme.lab ? Tokens.bold : Font.DemiBold
                    font.pixelSize: Theme.lab ? 17 : Config.fontSize
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: root.entry.body
                    textFormat: Text.StyledText
                    color: root.inkDim
                    wrapMode: Text.Wrap
                    maximumLineCount: root.compact ? 3 : 6
                    linkColor: Theme.accent
                    onLinkActivated: link => Launcher.run(["xdg-open", link])
                }
            }
        }

        Flow {
            Layout.fillWidth: true
            visible: root.live && root.entry.actions.filter(a => a.id !== "default").length > 0
            spacing: 6

            Repeater {
                model: root.entry.actions.filter(a => a.id !== "default")

                Chip {
                    required property var modelData

                    text: modelData.text
                    onClicked: Notifs.invoke(root.entry.key, modelData.id)
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: root.live && root.entry.hasInlineReply && !root.compact
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                height: 34
                radius: Config.radius
                color: Theme.containerHighest

                TextInput {

                    renderType: Text.NativeRendering
                    id: replyField

                    anchors.fill: parent
                    anchors.margins: 8
                    verticalAlignment: TextInput.AlignVCenter
                    color: Colours.surfaceText
                    font.family: Config.fontFamily
                    font.pixelSize: Config.fontSize
                    onAccepted: {
                        if (text)
                            Notifs.reply(root.entry.key, text);
                    }

                    StyledText {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        visible: !replyField.text
                        text: root.entry.replyPlaceholder || "Reply"
                        color: Colours.outline
                    }
                }
            }

            IconButton {
                icon: "send"
                checked: replyField.text !== ""
                onClicked: {
                    if (replyField.text)
                        Notifs.reply(root.entry.key, replyField.text);
                }
            }
        }
    }
}
