import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../config"
import "../wall"

// The desktop as a picture the camera can move: the drawn wallpaper plus a
// live capture of every window on this monitor's workspace, at its place.
// Captures run only while `live`, i.e. while the deck is up.
Item {
    id: root

    required property ShellScreen screen
    required property HyprlandMonitor monitor
    property bool live: false
    readonly property int workspace: monitor?.activeWorkspace?.id ?? -1
    readonly property list<var> windows: Hyprland.toplevels.values.filter(t => (t.workspace?.id ?? t.lastIpcObject?.workspace?.id) === workspace && !(t.lastIpcObject?.hidden ?? false))

    width: screen.width
    height: screen.height
    clip: true

    WallContent {
        anchors.fill: parent
        screen: root.screen
    }

    Repeater {
        model: root.live ? root.windows : []

        Item {
            required property var modelData
            readonly property var ipc: modelData.lastIpcObject

            x: (ipc?.at?.[0] ?? 0) - (root.monitor?.x ?? 0)
            y: (ipc?.at?.[1] ?? 0) - (root.monitor?.y ?? 0)
            width: ipc?.size?.[0] ?? 0
            height: ipc?.size?.[1] ?? 0
            // most recently focused on top, floating above tiled
            z: (ipc?.floating ? 1000 : 0) - (ipc?.focusHistoryID ?? 0)

            ScreencopyView {
                anchors.fill: parent
                captureSource: parent.modelData.wayland
                live: root.live
                paintCursor: false
            }
            Rectangle {
                anchors.fill: parent
                color: "transparent"
                border.width: 1
                border.color: parent.modelData.activated ? Tokens.fg : Tokens.line2
            }
        }
    }
}
