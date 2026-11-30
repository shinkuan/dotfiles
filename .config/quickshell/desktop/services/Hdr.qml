pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland

// HDR state of the HDR-capable monitors, read from Hyprland's monitor list.
// The switch itself is _G.HDR in hypr/hyprland/hdr.lua (also on SUPER+ALT+H);
// it emits the custom event `hdr` after every change, which triggers a re-read.
Singleton {
    id: root

    readonly property list<var> monitors: Hyprland.monitors.values.map(m => m.lastIpcObject).filter(o => o?.hardwareDetails?.hdr).map(o => ({
                name: o.name,
                description: o.description ?? "",
                on: o.colorManagementPreset === "hdr" || o.colorManagementPreset === "hdredid"
            }))
    readonly property string activeName: Hyprland.focusedMonitor?.name ?? ""
    readonly property var active: monitors.find(m => m.name === activeName) ?? null

    function toggle(name: string): void {
        Quickshell.execDetached(["hyprctl", "eval", `_G.HDR.toggle(${JSON.stringify(name)})`]);
    }

    Component.onCompleted: Hyprland.refreshMonitors()

    Connections {
        target: Hyprland

        function onRawEvent(event): void {
            if ((event.name === "custom" && event.data === "hdr") || event.name === "configreloaded")
                settle.restart();
        }
    }

    // the rule is applied on Hyprland's next loop iteration, after the event
    Timer {
        id: settle

        interval: 400
        onTriggered: Hyprland.refreshMonitors()
    }
}
