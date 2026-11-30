import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../services"

// The overview on its own (SUPER+Tab): a full-screen layer on the focused
// monitor around OverviewBody. From the deck the same body is a station
// inside the deck instead.
PanelWindow {
    id: root

    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(root.screen)
    readonly property bool active: Overview.open && (monitor?.focused ?? false)

    visible: active
    WlrLayershell.namespace: "desktop-overview"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    onActiveChanged: if (active) body.forceActiveFocus()

    OverviewBody {
        id: body

        anchors.fill: parent
        focus: true
        monitor: root.monitor
        active: root.active
        onDone: Overview.hide()
        onToDeck: {
            Overview.hide();
            Requests.deck("deck");
        }
        Keys.onPressed: e => e.accepted = body.key(e)
    }
}
