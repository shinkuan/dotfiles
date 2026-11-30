import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../../config"
import "../../services"
import "../../ui"
import "../wall"

// The desktop as a picture the camera can move: the drawn wallpaper and every
// window on this monitor's workspace as a tile at its real place and size, so
// the gaps on the card are the gaps on the screen. Tiles exist only while
// `live`, i.e. while the deck is up.
Item {
    id: root

    required property ShellScreen screen
    required property HyprlandMonitor monitor
    property bool live: false
    property real hair: 2
    readonly property int workspace: onScreen.id
    readonly property list<var> windows: Hyprland.toplevels.values.filter(t => {
        const ipc = t.lastIpcObject;
        return (t.workspace?.id ?? ipc?.workspace?.id) === workspace && ipc?.size && !(ipc?.hidden ?? false);
    })

    MonitorWorkspace {
        id: onScreen

        monitor: root.monitor
    }

    width: screen.width
    height: screen.height
    clip: true

    WallContent {
        anchors.fill: parent
        screen: root.screen
    }

    // a layer of its own: the stacking below goes negative, and must not
    // sink a window under the wallpaper
    Item {
        anchors.fill: parent

        Repeater {
            model: root.live ? root.windows : []

            AppTile {
                required property var modelData
                readonly property var ipc: modelData.lastIpcObject

                x: (ipc?.at?.[0] ?? 0) - (root.monitor?.x ?? 0)
                y: (ipc?.at?.[1] ?? 0) - (root.monitor?.y ?? 0)
                width: ipc?.size?.[0] ?? 0
                height: ipc?.size?.[1] ?? 0
                // most recently focused on top, floating above tiled
                z: (ipc?.floating ? 1000 : 0) - (ipc?.focusHistoryID ?? 0)
                appClass: ipc?.class ?? ""
                active: modelData.activated
                hair: root.hair
                iconMax: 96 * root.hair
            }
        }
    }
}
