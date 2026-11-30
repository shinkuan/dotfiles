import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../config"
import "../../services"
import "../../ui"
import "../overview"

// The deck: opening the launcher pulls the desktop back into a live card
// and lays the table around it — the grid above, the system to the left,
// quick settings to the right, the launcher shelf and what is playing below.
// The overlay first shows the composite exactly over the real desktop, then
// the camera moves; closing runs it back and drops the overlay.
PanelWindow {
    id: root

    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(screen)
    readonly property bool focused: monitor?.focused ?? false
    readonly property var cell: KGrid.parse(onScreen.name)
    property string view: ""     // "" closed | deck | dashboard | settings | player | overview
    property bool up: false
    property bool ready: false   // the overlay is mapped and may cover the desktop
    property bool arrived: false // the camera is far enough along for the next view to come in
    property real deskOp: 1      // the card fades out once it sits in its overview cell
    // the whole overlay: in over the real desktop as the card starts to move,
    // out again just before it is full size, so tiles and windows cross-fade
    property real veil: 0

    Behavior on veil { NumberAnimation { duration: Tokens.ms(130) } }
    // the desktop picture: 1 at rest, smaller as the camera pulls back
    property real deskX: 0
    property real deskY: 0
    property real deskS: 1
    // how far each view is in; regions and stations slide on these
    property real kDeck: view === "deck" && ready && arrived ? 1 : 0
    property real kDash: view === "dashboard" && ready && arrived ? 1 : 0
    property real kSet: view === "settings" && ready && arrived ? 1 : 0
    property real kPlay: view === "player" && ready && arrived ? 1 : 0
    property real kOv: view === "overview" && ready && arrived ? 1 : 0

    Behavior on kDeck { NumberAnimation { duration: Tokens.ms(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Tokens.ease } }
    Behavior on kDash { NumberAnimation { duration: Tokens.ms(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Tokens.ease } }
    Behavior on kSet { NumberAnimation { duration: Tokens.ms(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Tokens.ease } }
    Behavior on kPlay { NumberAnimation { duration: Tokens.ms(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Tokens.ease } }
    Behavior on kOv { NumberAnimation { duration: Tokens.ms(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Tokens.ease } }
    Behavior on deskOp { NumberAnimation { duration: Tokens.ms(220); easing.type: Easing.BezierSpline; easing.bezierCurve: Tokens.ease } }

    // where the card sits in the deck: a quarter in from the sides, a sixth from the top
    readonly property real cardX: Math.round(width / 4)
    readonly property real cardY: Math.round(height * 0.172)
    readonly property real cardW: Math.round(width / 2)
    readonly property real cardH: Math.round(height / 2)
    // in a station the desktop shrinks to a fifth, in the corner away from it
    readonly property real thumbS: 0.2
    readonly property real thumbW: Math.round(width * thumbS)
    readonly property real thumbH: Math.round(height * thumbS)

    readonly property var station: view === "dashboard" ? dashL.item : view === "settings" ? setL.item : view === "player" ? playL.item : view === "overview" ? ovL.item : null

    MonitorWorkspace {
        id: onScreen

        monitor: root.monitor
    }

    function p2(n: int): string {
        return String(n).padStart(2, "0");
    }

    function rectFor(v: string): var {
        switch (v) {
        case "deck":
            return [cardX, cardY, cardW / width];
        case "dashboard":
            return [width - 48 - thumbW, height - 48 - thumbH, thumbS];
        case "settings":
            return [48, height - 48 - thumbH, thumbS];
        case "player":
            return [width - 48 - thumbW, 48, thumbS];
        case "overview": {
            // the selected cell, which is also the workspace on screen
            const r = Overview.cellRect(width, height, Overview.selX, Overview.selY);
            return [r.x, r.y, r.w / width];
        }
        }
        return [0, 0, 1];
    }

    function aim(v: string, ms: int, curve): void {
        arrived = false;
        if (v !== "") {
            arrive.interval = Math.round(Tokens.ms(ms) * 0.55);
            arrive.restart();
        }
        const r = rectFor(v);
        camX.to = r[0];
        camY.to = r[1];
        camS.to = r[2];
        camX.duration = camY.duration = camS.duration = Tokens.ms(ms);
        camX.easing.bezierCurve = camY.easing.bezierCurve = camS.easing.bezierCurve = curve;
        cam.restart();
    }

    function go(v: string): void {
        if (v === view)
            return;
        const was = view;
        if (v === "overview")
            Overview.begin();
        if (was === "overview") {
            // the card comes back from the cell that is selected now, which
            // may not be the one it flew into
            const r = rectFor("overview");
            cam.stop();
            deskX = r[0];
            deskY = r[1];
            deskS = r[2];
            deskOp = 1;
        }
        view = v;
        Overview.open = v === "overview";
        if (v === "deck" && !Launcher.open)
            Launcher.show();
        if (v === "" && Launcher.open)
            Launcher.hide();
        unveil.stop();
        if (was === "") {
            cam.stop();
            Hyprland.refreshToplevels();
            deskX = 0;
            deskY = 0;
            deskS = 1;
            deskOp = 1;
            up = true;
            desk.live = true;
            settle.restart();
        } else if (v === "") {
            settle.stop();
            arrive.stop();
            aim("", 400, Tokens.ease);
            unveil.interval = Math.round(Tokens.ms(400) * 0.6);
            unveil.restart();
        } else {
            aim(v, 500, Tokens.ease);
        }
    }

    Connections {
        target: Launcher

        function onOpenChanged(): void {
            if (Launcher.open && root.focused && root.view === "")
                root.go("deck");
            else if (!Launcher.open && root.view === "deck")
                root.go("");
        }
    }

    Connections {
        target: Requests

        function onDeck(v: string): void {
            if (!root.focused && root.view === "")
                return;
            const toggle = v.startsWith("toggle:");
            const want = toggle ? v.slice(7) : v;
            root.go(toggle && want === root.view ? "" : want);
        }

        function onDashboard(action: string): void {
            if (!root.focused && root.view === "")
                return;
            if (action === "close" || (action === "toggle" && root.view === "dashboard"))
                root.go("");
            else
                root.go("dashboard");
        }
    }

    visible: up
    WlrLayershell.namespace: "desktop-deck"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: view !== "" ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    // one frame for the overlay to map before it stands in for the desktop
    Timer {
        id: settle

        interval: 40
        onTriggered: {
            root.ready = true;
            root.veil = 1;
            root.aim(root.view, 460, Tokens.ease);
        }
    }

    Timer {
        id: unveil

        onTriggered: root.veil = 0
    }

    // the next view's parts come in once the card has mostly cleared their place
    Timer {
        id: arrive

        onTriggered: root.arrived = true
    }

    ParallelAnimation {
        id: cam

        NumberAnimation {
            id: camX

            target: root
            property: "deskX"
            easing.type: Easing.BezierSpline
        }
        NumberAnimation {
            id: camY

            target: root
            property: "deskY"
            easing.type: Easing.BezierSpline
        }
        NumberAnimation {
            id: camS

            target: root
            property: "deskS"
            easing.type: Easing.BezierSpline
        }
        onFinished: {
            if (root.view === "") {
                root.up = false;
                root.ready = false;
                root.arrived = false;
                desk.live = false;
            } else if (root.view === "overview") {
                root.deskOp = 0;
            }
        }
    }

    Item {
        id: stage

        anchors.fill: parent
        focus: true
        opacity: root.ready ? root.veil : 0

        Keys.onPressed: e => {
            const k = e.key;
            const shift = (e.modifiers & Qt.ShiftModifier) !== 0;
            const arrow = { [Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Up]: "up", [Qt.Key_Down]: "down" }[k];
            e.accepted = true;
            if (root.view === "overview") {
                e.accepted = ovL.item?.key(e) ?? false;
                return;
            }
            if (shift && arrow) {
                const from = { deck: { left: "dashboard", right: "settings", down: "player" }, dashboard: { right: "deck" }, settings: { left: "deck" }, player: { up: "deck" } }[root.view] ?? {};
                if (root.view === "deck" && arrow === "up") {
                    root.go("overview");
                } else if (from[arrow]) {
                    root.go(from[arrow]);
                }
                return;
            }
            if (k === Qt.Key_Escape) {
                root.go(root.view === "deck" ? "" : "deck");
                return;
            }
            if (root.view !== "deck") {
                if (!(root.station?.key?.(e) ?? false))
                    e.accepted = false;
                return;
            }
            if (k === Qt.Key_Return || k === Qt.Key_Enter)
                Launcher.activate(Launcher.selected);
            else if (k === Qt.Key_Right || (k === Qt.Key_Tab && !shift) || k === Qt.Key_Down)
                Launcher.move(1);
            else if (k === Qt.Key_Left || k === Qt.Key_Backtab || k === Qt.Key_Up)
                Launcher.move(-1);
            else if (k === Qt.Key_Backspace)
                Launcher.query = (e.modifiers & Qt.ControlModifier) ? "" : Launcher.query.slice(0, -1);
            else if (e.text.length > 0 && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)))
                Launcher.query += e.text;
        }

        // the table under the card
        Rectangle {
            anchors.fill: parent
            color: Tokens.sunk

            // the grid stays out of the stations, where it would run through text
            Item {
                anchors.fill: parent
                opacity: 1 - Math.max(root.kDash, root.kSet, root.kPlay)
                visible: opacity > 0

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
            }
            StationBackdrop {
                readonly property var names: ({ dashboard: ["DASHBOARD", "W"], settings: ["SETTINGS", "E"], player: ["PLAYER", "S"] })

                anchors.fill: parent
                k: Math.max(root.kDash, root.kSet, root.kPlay)
                word: (names[root.view] ?? names[root.kDash > 0 ? "dashboard" : root.kSet > 0 ? "settings" : "player"])[0]
                code: (names[root.view] ?? ["", "—"])[1]
            }
            Lbl {
                anchors.right: parent.right
                anchors.rightMargin: 24
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 18
                visible: root.view === "deck"
                text: `TABLE · ${root.screen.name} · ${root.width}×${root.height}`
            }
        }

        // the north station: the overview itself, its cells coming up around
        // the card as it flies into its own
        Loader {
            id: ovL

            anchors.fill: parent
            active: root.view === "overview" || root.kOv > 0
            opacity: root.kOv
            sourceComponent: OverviewBody {
                monitor: root.monitor
                backdrop: false
                active: root.view === "overview" && root.arrived
                onDone: root.go("")
                onToDeck: root.go("deck")
            }
        }

        Desk {
            id: desk

            screen: root.screen
            monitor: root.monitor
            transformOrigin: Item.TopLeft
            x: root.deskX
            y: root.deskY
            z: 50
            scale: root.deskS
            opacity: root.deskOp
            visible: opacity > 0
        }

        // the frame around the card and a click to go back
        Item {
            x: root.deskX
            y: root.deskY
            width: root.width * root.deskS
            height: root.height * root.deskS
            z: 51
            opacity: root.ready && root.view !== "" && root.deskS < 0.98 ? root.deskOp : 0
            visible: opacity > 0

            Rectangle {
                anchors.fill: parent
                color: "transparent"
                border.width: 1
                border.color: Tokens.fg
            }
            Corners {
                inset: -10
                len: 18
            }
            Row {
                visible: root.view !== "overview"
                anchors.bottom: parent.top
                anchors.bottomMargin: 14
                spacing: 10

                Tag {
                    text: "LIVE"
                }
                Lbl {
                    anchors.verticalCenter: parent.verticalCenter
                    strong: true
                    text: root.screen.name
                }
                Lbl {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.view === "deck"
                    text: root.cell ? `${root.cell.activity === "main" ? "MAIN" : root.cell.activity.toUpperCase()} · X-${root.p2(root.cell.x)} Y-${root.p2(root.cell.y)} · WS ${String(Math.max(0, onScreen.id)).padStart(3, "0")} · ${root.p2(desk.windows.length)} WIN` : ""
                }
            }
            Lbl {
                anchors.top: parent.bottom
                anchors.topMargin: 14
                visible: root.view === "deck"
                text: `SCALE ${(root.cardW / root.width).toFixed(2)} · ${root.cardW}×${root.cardH}`
            }
            Lbl {
                anchors.top: parent.bottom
                anchors.topMargin: 14
                anchors.right: parent.right
                visible: root.view !== "overview"
                text: root.view === "deck" ? "CLICK · ESC — RETURN" : "CLICK — RETURN"
            }
            MouseArea {
                anchors.fill: parent
                onClicked: root.go("")
            }
        }

        // ── north: the grid ──
        Item {
            x: root.cardX
            y: 48 - 60 * (1 - root.kDeck)
            width: root.cardW
            height: root.cardY - 80
            opacity: root.kDeck
            visible: opacity > 0

            Row {
                spacing: 12

                Tag {
                    text: "DECK"
                }
                Txt {
                    visible: Tokens.zh
                    y: 2
                    text: "總控"
                    color: Tokens.mute
                    font.family: Tokens.cjk
                    font.pixelSize: 11
                }
                Lbl {
                    y: 4
                    text: `${Sys.host.toUpperCase()} · ${root.screen.name}`
                }
            }
            Rectangle {
                y: 34
                width: parent.width
                height: 1
                color: Tokens.line3
            }
            Row {
                y: 50
                spacing: 8

                Repeater {
                    model: KGrid.activities

                    Rectangle {
                        required property var modelData
                        required property int index
                        readonly property bool cur: root.cell?.activity === modelData.id
                        readonly property int wins: Object.values(KGrid.occupancy(modelData.id)).reduce((a, b) => a + b, 0)

                        width: 96
                        height: 104
                        color: cur ? Tokens.inv : actHov.hovered ? Tokens.surface2 : Tokens.surface
                        border.width: cur ? 0 : 1
                        border.color: actHov.hovered ? Tokens.fg : Tokens.line2

                        Lbl {
                            x: 10
                            y: 8
                            text: root.p2(parent.index + 1)
                            color: parent.cur ? Tokens.invMute : Tokens.mute
                        }
                        Txt {
                            x: 10
                            y: 26
                            text: parent.modelData.id === "main" ? "M" : parent.modelData.id.charAt(0).toUpperCase()
                            color: parent.cur ? Tokens.invFg : Tokens.fg
                            font.family: Tokens.display
                            font.weight: Tokens.heavy
                            font.pixelSize: 40
                        }
                        Lbl {
                            x: 10
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 8
                            text: parent.wins ? `${root.p2(parent.wins)} WIN` : "—"
                            color: parent.cur ? Tokens.invMute : Tokens.mute
                            size: 9
                        }
                        Rectangle {
                            visible: parent.cur
                            width: 10
                            height: 10
                            color: Tokens.accent
                        }
                        HoverHandler {
                            id: actHov
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: KGrid.switchActivity(parent.modelData.id)
                        }
                    }
                }

                Item {
                    width: 16
                    height: 1
                }

                Grid {
                    y: 6
                    columns: KGrid.columns
                    spacing: 4

                    Repeater {
                        model: KGrid.columns * KGrid.rows

                        Rectangle {
                            required property int index
                            readonly property int gx: index % KGrid.columns + 1
                            readonly property int gy: Math.floor(index / KGrid.columns) + 1
                            readonly property bool cur: root.cell?.x === gx && root.cell?.y === gy
                            readonly property bool occ: (KGrid.occupancy(root.cell?.activity ?? "")[gx + "," + gy] ?? 0) > 0

                            width: 18
                            height: 18
                            color: cur ? Tokens.inv : "transparent"
                            border.width: cur ? 0 : 1
                            border.color: cellHov.hovered ? Tokens.fg : Tokens.line2

                            Rectangle {
                                visible: parent.occ
                                anchors.centerIn: parent
                                width: 4
                                height: 4
                                color: parent.cur ? Tokens.invFg : Tokens.fg2
                            }
                            Rectangle {
                                visible: parent.cur
                                width: 6
                                height: 6
                                color: Tokens.accent
                            }
                            HoverHandler {
                                id: cellHov
                            }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.cell && KGrid.switchTo(root.cell.activity, parent.gx, parent.gy)
                            }
                        }
                    }
                }
            }
        }

        // ── west: the system ──
        Panel {
            x: 48 - 80 * (1 - root.kDeck)
            y: 48
            width: root.cardX - 80
            height: root.height - 96
            opacity: root.kDeck
            visible: opacity > 0
            tag: "SYSTEM"
            zh: "系統"

            DeckSystem {
                anchors.fill: parent
                anchors.topMargin: 44
                anchors.bottomMargin: 76
            }
            NavButton {
                anchors.bottom: parent.bottom
                text: Tokens.bi("DASHBOARD", "儀表板")
                hint: "⇧←"
                onClicked: root.go("dashboard")
            }
        }

        // ── east: quick settings ──
        Panel {
            x: root.cardX + root.cardW + 32 + 80 * (1 - root.kDeck)
            y: 48
            width: root.width - root.cardX - root.cardW - 80
            height: root.height - 96
            opacity: root.kDeck
            visible: opacity > 0
            tag: "QUICK"
            zh: "快速設定"

            DeckQuick {
                anchors.fill: parent
                anchors.topMargin: 44
                anchors.bottomMargin: 76
                screenName: root.screen.name
            }
            NavButton {
                anchors.bottom: parent.bottom
                text: Tokens.bi("SETTINGS", "設定")
                hint: "⇧→"
                onClicked: root.go("settings")
            }
        }

        // ── south: the shelf and what plays ──
        Item {
            x: root.cardX
            y: root.cardY + root.cardH + 40 + 60 * (1 - root.kDeck)
            width: root.cardW
            height: root.height - root.cardY - root.cardH - 88
            opacity: root.kDeck
            visible: opacity > 0

            Shelf {
                width: parent.width - (playing.visible ? playing.width + 24 : 0)
                height: parent.height
            }
            DeckPlaying {
                id: playing

                visible: Players.active !== null
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                width: 316
                height: parent.height - 72
                onOpened: root.go("player")
            }
        }

        // ── the stations, loaded only while they are on screen ──
        Loader {
            id: dashL

            anchors.fill: parent
            active: root.view === "dashboard" || root.kDash > 0
            sourceComponent: Dashboard {
                deck: root
                k: root.kDash
            }
        }
        Loader {
            id: setL

            anchors.fill: parent
            active: root.view === "settings" || root.kSet > 0
            sourceComponent: Settings {
                deck: root
                k: root.kSet
            }
        }
        Loader {
            id: playL

            anchors.fill: parent
            active: root.view === "player" || root.kPlay > 0
            sourceComponent: Player {
                deck: root
                k: root.kPlay
            }
        }
    }

    component NavButton: Rectangle {
        id: nav

        property string text
        property string hint
        signal clicked

        x: 16
        width: parent ? parent.width - 32 : 0
        height: 52
        anchors.bottomMargin: 16
        color: navHov.hovered ? Tokens.inv : "transparent"
        border.width: navHov.hovered ? 0 : 1
        border.color: Tokens.line3

        Rectangle {
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            width: hintLbl.implicitWidth + 12
            height: 20
            color: navHov.hovered ? Tokens.accent : Tokens.inv

            Lbl {
                id: hintLbl

                anchors.centerIn: parent
                text: nav.hint
                color: navHov.hovered ? Tokens.accentFg : Tokens.invFg
                font.weight: Font.DemiBold
            }
        }
        Lbl {
            x: 60
            anchors.verticalCenter: parent.verticalCenter
            text: nav.text
            color: navHov.hovered ? Tokens.invFg : Tokens.fg
            font.weight: Font.DemiBold
            size: 12
        }
        HoverHandler {
            id: navHov
        }
        MouseArea {
            anchors.fill: parent
            onClicked: nav.clicked()
        }
    }

    component Panel: Rectangle {
        property string tag
        property string zh

        color: Tokens.surface
        border.width: 1
        border.color: Tokens.line2

        Corners {}

        Row {
            x: 16
            y: 13
            spacing: 10

            Tag {
                text: parent.parent.tag
            }
            Txt {
                visible: Tokens.zh
                y: 2
                text: parent.parent.zh
                color: Tokens.mute
                font.family: Tokens.cjk
                font.pixelSize: 11
            }
        }
        Rectangle {
            x: 16
            y: 43
            width: parent.width - 32
            height: 1
            color: Tokens.line2

            Rectangle {
                width: 28
                height: 1
                color: Tokens.accent
            }
        }
    }
}
