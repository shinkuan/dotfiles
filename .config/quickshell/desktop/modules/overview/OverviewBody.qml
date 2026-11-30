import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import "../../config"
import "../../services"
import "../../components"
import "../../ui"

// One activity's table: its cells as cards, every window as a tile over them
// (block + app icon), and a frame that glides between cells. The selection is
// the live workspace: arrows walk the grid and the desktop walks with them,
// Enter/Space keeps the cell, Tab / letters change activity, Esc goes back to
// where it was opened. The pointer only clicks and drags. The deck hosts
// it as its north station (SUPER+Tab opens it there too); `done`
// asks the host to close, `toDeck` to go back to the deck.
Item {
    id: root

    required property HyprlandMonitor monitor
    property bool active: false
    property bool backdrop: true   // the table under the cells; the deck has its own
    signal done
    signal toDeck
    readonly property var currentCell: KGrid.parse(onScreen.name)
    // the body spans the monitor, so its own size is the logical screen size (transform included)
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

    onActiveChanged: {
        dragWin = null;
        dropCell = null;
        moved = null;
        if (active)
            rebuild();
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

    MonitorWorkspace {
        id: onScreen

        monitor: root.monitor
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
        root.done();
    }

    // stay on the selected cell
    function keep(): void {
        Overview.follow();
        root.done();
    }

    // back to the cell it was opened on
    function back(): void {
        Overview.revert();
        root.done();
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

    Rectangle {
        visible: root.backdrop
        anchors.fill: parent
        color: Tokens.bg
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.back()
    }

    Item {
        id: content

        anchors.fill: parent

        // the table, as in the deck
        Repeater {
            model: root.backdrop ? Math.max(0, Math.ceil(root.width / 160) + 1) : 0

            Rectangle {
                required property int index

                x: index * 160
                width: 1
                height: root.height
                color: Tokens.line
            }
        }
        Repeater {
            model: root.backdrop ? Math.max(0, Math.ceil(root.height / 160) + 1) : 0

            Rectangle {
                required property int index

                y: index * 160
                width: root.width
                height: 1
                color: Tokens.line
            }
        }

        // the activity's letter, outlined and cropped as on the wallpaper; it
        // changes with the activity
        Text {
            id: letter

            property real shift: 0
            readonly property string glyph: Overview.activity === "main" ? "M" : Overview.activity.charAt(0).toUpperCase()

            anchors.right: parent.right
            anchors.rightMargin: -60
            anchors.bottom: parent.bottom
            anchors.bottomMargin: -560 + shift
            text: ""
            color: "transparent"
            style: Text.Outline
            styleColor: Tokens.glyph
            font.family: Tokens.display
            font.weight: Tokens.heavy
            font.pixelSize: 1500
            renderType: Text.QtRendering
            Component.onCompleted: text = glyph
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
                    visible: Tokens.zh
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
                id: chips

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

            Rectangle {
                readonly property int at: Math.max(0, KGrid.activities.findIndex(a => a.id === Overview.activity))

                x: chips.x + at * 58
                y: chips.y + chips.height + 5
                width: 52
                height: 3
                color: Tokens.accent

                Behavior on x {
                    NumberAnimation {
                        duration: Tokens.ms(320)
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Tokens.ease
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
                // the brackets close in on every move, a lock-on
                Corners {
                    id: lock

                    inset: -9
                    len: 16
                }
            }

            // the plotter's scales: a label per column under the grid and per
            // row left of it, the selected ones marked and the marks gliding
            Repeater {
                model: KGrid.columns

                Lbl {
                    required property int index

                    x: index * (root.cellW + root.gap) + root.cellW / 2 - implicitWidth / 2
                    y: grid.height + 14
                    text: `X-${root.p2(index + 1)}`
                    strong: index + 1 === Overview.selX
                    size: 9
                }
            }
            Repeater {
                model: KGrid.rows

                Lbl {
                    required property int index

                    x: -implicitWidth - 22
                    y: index * (root.cellH + root.gap) + root.cellH / 2 - implicitHeight / 2
                    text: `Y-${root.p2(index + 1)}`
                    strong: index + 1 === Overview.selY
                    size: 9
                }
            }
            Rectangle {
                x: (Overview.selX - 1) * (root.cellW + root.gap)
                y: grid.height + 4
                width: root.cellW
                height: 3
                color: Tokens.accent

                Behavior on x {
                    NumberAnimation {
                        duration: Tokens.ms(260)
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Tokens.ease
                    }
                }
            }
            Rectangle {
                x: -10
                y: (Overview.selY - 1) * (root.cellH + root.gap)
                width: 3
                height: root.cellH
                color: Tokens.accent

                Behavior on y {
                    NumberAnimation {
                        duration: Tokens.ms(260)
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Tokens.ease
                    }
                }
            }

            // an activity change sweeps an ink band over the grid; the new
            // activity's windows come in behind it, column by column
            Item {
                anchors.fill: grid
                z: 3000
                clip: true

                Rectangle {
                    id: band

                    x: -width
                    width: 120
                    height: parent.height
                    color: Tokens.inv
                    visible: sweep.running

                    Rectangle {
                        anchors.right: parent.right
                        width: 6
                        height: parent.height
                        color: Tokens.accent
                    }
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

    NumberAnimation {
        id: sweep

        target: band
        property: "x"
        from: -band.width
        to: grid.width
        duration: Tokens.ms(480)
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Tokens.ease
    }

    NumberAnimation {
        id: lockOn

        target: lock
        property: "inset"
        from: -28
        to: -9
        duration: Tokens.ms(240)
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Tokens.ease
    }

    SequentialAnimation {
        id: swapLetter

        ParallelAnimation {
            NumberAnimation { target: letter; property: "opacity"; to: 0; duration: Tokens.ms(200); easing.type: Easing.BezierSpline; easing.bezierCurve: Tokens.easeIn }
            NumberAnimation { target: letter; property: "shift"; to: 60; duration: Tokens.ms(200); easing.type: Easing.BezierSpline; easing.bezierCurve: Tokens.easeIn }
        }
        ScriptAction { script: { letter.text = letter.glyph; letter.shift = -60; } }
        ParallelAnimation {
            NumberAnimation { target: letter; property: "opacity"; to: 1; duration: Tokens.ms(460); easing.type: Easing.BezierSpline; easing.bezierCurve: Tokens.ease }
            NumberAnimation { target: letter; property: "shift"; to: 0; duration: Tokens.ms(460); easing.type: Easing.BezierSpline; easing.bezierCurve: Tokens.ease }
        }
    }

    Connections {
        target: Overview
        enabled: root.active

        function onActivityChanged(): void {
            sweep.restart();
            swapLetter.restart();
        }

        function onSelXChanged(): void {
            lockOn.restart();
        }

        function onSelYChanged(): void {
            lockOn.restart();
        }
    }

    // the host routes key presses here; true when taken
    function key(event): bool {
        if (event.key === Qt.Key_Down && (event.modifiers & Qt.ShiftModifier)) {
            root.toDeck();
            return true;
        }
        switch (event.key) {
        case Qt.Key_Escape:
            root.back();
            return true;
        case Qt.Key_Left:
        case Qt.Key_H:
            Overview.moveSelection(-1, 0);
            return true;
        case Qt.Key_Right:
        case Qt.Key_L:
            Overview.moveSelection(1, 0);
            return true;
        case Qt.Key_Up:
        case Qt.Key_K:
            Overview.moveSelection(0, -1);
            return true;
        case Qt.Key_Down:
        case Qt.Key_J:
            Overview.moveSelection(0, 1);
            return true;
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space:
            root.keep();
            return true;
        case Qt.Key_Tab:
            Overview.nextActivity(1);
            return true;
        case Qt.Key_Backtab:
            Overview.nextActivity(-1);
            return true;
        }
        const id = KGrid.activities.find(a => a.id.toLowerCase() === event.text.toLowerCase() && event.text !== "");
        if (!id)
            return false;
        Overview.setActivity(id.id);
        return true;
    }
}
