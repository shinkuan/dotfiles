import QtQuick
import Quickshell.Hyprland

// The workspace a monitor shows, held over the moment Quickshell drops it:
// after a focus change across monitors Hyprland's `focusedmon` names the
// workspace by its id, the lookup by name misses and `activeWorkspace` reads
// null until the monitors are refreshed (KGrid refreshes on every
// focusedmonv2). Read `workspace` / `name` / `id` from here, not from
// HyprlandMonitor.activeWorkspace.
QtObject {
    required property HyprlandMonitor monitor
    readonly property var live: monitor?.activeWorkspace ?? null
    property var workspace: live
    readonly property string name: workspace?.name ?? ""
    readonly property int id: workspace?.id ?? -1

    onLiveChanged: if (live) workspace = live
}
