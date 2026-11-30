import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../config"
import "../../services"
import "../../components"
import "../../ui"

// Full-screen layer on the focused monitor: the table of one activity, its
// cells drawn as cards with live window previews over them and a frame that
// glides between cells. The deck flies its card into the current cell and
// hands over here; Shift+Down goes back to the deck.
// The selection is the live workspace: arrows walk the grid and the desktop
// walks with them, Enter/Space keeps the cell and closes, Tab / letters change
// activity, Esc goes back to where the overview was opened. The pointer only
// clicks and drags — hovering never moves the selection.
PanelWindow {
    id: root

    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(root.screen)
    readonly property bool active: Overview.open && (monitor?.focused ?? false)
    readonly property var currentCell: KGrid.parse(monitor?.activeWorkspace?.name ?? "")
    // the overlay spans the monitor, so its own size is the logical screen size (transform included)
    readonly property real logicalW: root.width > 0 ? root.width : (monitor ? monitor.width / monitor.scale : 1920)
    readonly property real logicalH: root.height > 0 ? root.height : (monitor ? monitor.height / monitor.scale : 1080)
    readonly property var geo: Overview.geometry(logicalW, logicalH)
    readonly property int gap: geo.gap
    readonly property real cellW: geo.cellW
    readonly property real cellH: geo.cellH
    readonly property real previewScale: cellW / logicalW
    readonly property var shownLabel: KGrid.activities.find(a => a.id === Overview.activity)
    readonly property alias content: content

    // toplevels of the shown activity, bottom to top; the one being dragged
    // and the one just moved stay in the list so their previews survive an
    // activity switch and glide to their new cell
    property list<var> shown: []
    property var dragWin: null    // WindowPreview under the pointer
    property var dropCell: null   // { x, y } under it while dragging
    property var moved: null

    visible: active
    WlrLayershell.namespace: "desktop-overview"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    color: Tokens.bg

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    onActiveChanged: {
        dragWin = null;
        dropCell = null;
        moved = null;
        if (active) {
            rebuild();
            keys.forceActiveFocus();
        }
    }

    // a workspace change while open (compositor shortcut) is followed: show
    // that activity and put the selection frame on the new cell
    onCurrentCellChanged: {
        if (!active || !currentCell)
            return;
        if (currentCell.activity !== Overview.activity)
            Overview.activity = currentCell.activity;
        Overview.selX = currentCell.x;
        Overview.selY = currentCell.y;
    }

    Connections {
        target: Hyprland.toplevels

        function onValuesChanged(): void {
            if (root.active)
                root.rebuild();
        }
    }

    Connections {
        target: Overview

        function onActivityChanged(): void {
            if (root.active)
                root.rebuild();
        }
    }

    function p2(n: int): string {
        return String(n).padStart(2, "0");
    }

    function rebuild(): void {
        const keep = [dragWin?.modelData ?? null, moved];
        const out = Hyprland.toplevels.values.filter(t => {
            if (keep.includes(t))
                return true;
            const ipc = t.lastIpcObject;
            const cell = KGrid.parse(t.workspace?.name ?? ipc?.workspace?.name ?? "");
            return cell && cell.activity === Overview.activity && ipc && !ipc.hidden && ipc.mapped;
        });
        // stacking: pinned above floating above tiled, then most recently focused last (on top)
        out.sort((a, b) => {
            const ia = a.lastIpcObject ?? {}, ib = b.lastIpcObject ?? {};
            if (!!ia.pinned !== !!ib.pinned)
                return ia.pinned ? 1 : -1;
            if (!!ia.floating !== !!ib.floating)
                return ia.floating ? 1 : -1;
            return (ib.focusHistoryID ?? 0) - (ia.focusHistoryID ?? 0);
        });
        shown = out;
    }

    // the move is already dispatched, so pull the new geometry at once and
    // again once Hyprland has settled: the preview's bindings come back at
    // 150 ms and should find the window where it ended up, not where it was
    function refreshSoon(): void {
        Overview.refresh();
        refreshLater.restart();
        forgetMoved.restart();
    }

    function focusWindow(win): void {
        if (win.cell)
            KGrid.switchTo(win.cell.activity, win.cell.x, win.cell.y);
        Hyprland.dispatch(`hl.dsp.focus({ window = "address:${win.address}" })`);
        Overview.hide();
    }

    Timer {
        id: refreshLater

        interval: 150
        onTriggered: Overview.refresh()
    }

    Timer {
        id: forgetMoved

        interval: 1500
        onTriggered: root.moved = null
    }

    // window geometry / workspace changes do not signal; poll while open
    Timer {
        running: root.active
        interval: 700
        repeat: true
        onTriggered: {
            Overview.refresh();
            root.rebuild();
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: Overview.cancel()
    }

    Item {
        id: content

        anchors.fill: parent

        // the table, as in the deck
        Repeater {
            model: Math.max(0, Math.ceil(root.width / 160) + 1)

            Rectangle {
                required property int index

                x: index * 160
                width: 1
                height: root.height
                color: Tokens.line
            }
        }
        Repeater {
            model: Math.max(0, Math.ceil(root.height / 160) + 1)

            Rectangle {
                required property int index

                y: index * 160
                width: root.width
                height: 1
                color: Tokens.line
            }
        }

        // header: what this is, the activities, the keys
        Item {
            x: root.geo.x0
            y: root.geo.y0 - root.geo.headerH
            width: root.geo.gridW
            height: root.geo.headerH - 24

            Row {
                id: title

                anchors.bottom: parent.bottom
                spacing: 12

                Tag {
                    text: "OVERVIEW"
                }
                Txt {
                    y: 2
                    text: "總覽"
                    color: Tokens.mute
                    font.family: Tokens.cjk
                    font.pixelSize: 11
                }
                Lbl {
                    y: 4
                    strong: true
                    text: `${Overview.activity === "main" ? "MAIN" : (root.shownLabel?.label ?? Overview.activity).toUpperCase()} · ${KGrid.columns}×${KGrid.rows} · ${root.p2(root.shown.length)} WIN`
                }
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                spacing: 6

                Repeater {
                    model: KGrid.activities

                    Rectangle {
                        id: chip

                        required property var modelData
                        required property int index
                        readonly property bool shownHere: Overview.activity === modelData.id
                        readonly property bool here: root.currentCell?.activity === modelData.id

                        width: 52
                        height: 52
                        color: shownHere ? Tokens.inv : chipHov.hovered ? Tokens.surface2 : Tokens.surface
                        border.width: shownHere ? 0 : 1
                        border.color: Tokens.line2

                        Lbl {
                            x: 6
                            y: 5
                            text: root.p2(chip.index + 1)
                            size: 8
                            color: chip.shownHere ? Tokens.invMute : Tokens.mute
                        }
                        Txt {
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: 4
                            text: chip.modelData.id === "main" ? "M" : chip.modelData.id.charAt(0).toUpperCase()
                            color: chip.shownHere ? Tokens.invFg : Tokens.fg
                            font.family: Tokens.display
                            font.weight: Tokens.heavy
                            font.pixelSize: 24
                        }
                        Rectangle {
                            visible: chip.here
                            anchors.right: parent.right
                            width: 8
                            height: 8
                            color: Tokens.accent
                        }
                        HoverHandler {
                            id: chipHov
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: Overview.setActivity(chip.modelData.id)
                        }
                        DropArea {
                            anchors.fill: parent
                            onEntered: Overview.activity = chip.modelData.id
                        }
                    }
                }
            }

            Lbl {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 4
                text: "←→↑↓ MOVE · ⏎ KEEP · TAB ACTIVITY · DRAG WINDOWS · ⇧↓ DECK · ESC BACK"
            }
            Rectangle {
                anchors.top: parent.bottom
                anchors.topMargin: 10
                width: parent.width
                height: 1
                color: Tokens.line3
            }
        }

        Item {
            id: gridBox

            x: root.geo.x0
            y: root.geo.y0
            width: grid.width
            height: grid.height

            Grid {
                id: grid

                columns: KGrid.columns
                spacing: root.gap

                Repeater {
                    model: KGrid.columns * KGrid.rows

                    WorkspaceCell {
                        required property int index

                        cx: index % KGrid.columns + 1
                        cy: Math.floor(index / KGrid.columns) + 1
                        overview: root
                    }
                }
            }

            // keyboard selection, which is also the live workspace: one
            // frame that glides between cells
            Item {
                x: (Overview.selX - 1) * (root.cellW + root.gap)
                y: (Overview.selY - 1) * (root.cellH + root.gap)
                z: 2000
                width: root.cellW
                height: root.cellH

                Behavior on x {
                    enabled: root.active
                    NumberAnimation {
                        duration: Tokens.ms(260)
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Tokens.ease
                    }
                }
                Behavior on y {
                    enabled: root.active
                    NumberAnimation {
                        duration: Tokens.ms(260)
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Tokens.ease
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: "transparent"
                    border.width: 2
                    border.color: Tokens.fg
                }
                Corners {
                    inset: -9
                    len: 16
                }
            }

            // previews over the whole grid, so a drag can cross cells
            Item {
                anchors.fill: grid

                Repeater {
                    model: ScriptModel {
                        values: root.shown
                    }

                    delegate: WindowPreview {
                        overview: root
                    }
                }
            }
        }
    }

    Item {
        id: keys

        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Down && (event.modifiers & Qt.ShiftModifier)) {
                Overview.hide();
                Requests.deck("deck");
                event.accepted = true;
                return;
            }
            switch (event.key) {
            case Qt.Key_Escape:
                Overview.cancel();
                break;
            case Qt.Key_Left:
            case Qt.Key_H:
                Overview.moveSelection(-1, 0);
                break;
            case Qt.Key_Right:
            case Qt.Key_L:
                Overview.moveSelection(1, 0);
                break;
            case Qt.Key_Up:
            case Qt.Key_K:
                Overview.moveSelection(0, -1);
                break;
            case Qt.Key_Down:
            case Qt.Key_J:
                Overview.moveSelection(0, 1);
                break;
            case Qt.Key_Return:
            case Qt.Key_Enter:
            case Qt.Key_Space:
                Overview.go();
                break;
            case Qt.Key_Tab:
                Overview.nextActivity(1);
                break;
            case Qt.Key_Backtab:
                Overview.nextActivity(-1);
                break;
            default: {
                const id = KGrid.activities.find(a => a.id.toLowerCase() === event.text.toLowerCase() && event.text !== "");
                if (!id)
                    return;
                Overview.setActivity(id.id);
            }
            }
            event.accepted = true;
        }
    }
}
