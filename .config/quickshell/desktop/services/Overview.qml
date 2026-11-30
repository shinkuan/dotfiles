pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// KGrid overview state; the overview itself is the deck's north station
// (modules/overview/OverviewBody). The selection *is* the current workspace:
// it starts on the cell the overview was opened from and every move switches
// there for real, so Enter only has to close. Esc goes back to where it began.
Singleton {
    id: root

    property bool open: false   // set by the deck while its overview is up
    property string activity: ""
    property int selX: 1
    property int selY: 1
    property var origin: null   // cell the overview was opened on, for Esc

    // where the grid sits on a w×h screen; the deck aims its card at a cell
    // of this same layout before handing over
    function geometry(w: real, h: real): var {
        const gap = 10, margin = 48, headerH = 96;
        const cols = KGrid.columns, rows = KGrid.rows;
        const byW = (w - margin * 2 - gap * (cols - 1)) / cols;
        const byH = ((h - margin * 2 - headerH - gap * (rows - 1)) / rows) * w / h;
        const cellW = Math.floor(Math.min(byW, byH, 460));
        const cellH = Math.round(cellW * h / w);
        const gridW = cols * cellW + (cols - 1) * gap;
        const gridH = rows * cellH + (rows - 1) * gap;
        return { gap, headerH, cellW, cellH, gridW, gridH, x0: Math.round((w - gridW) / 2), y0: Math.round((h - headerH - gridH) / 2) + headerH };
    }

    function cellRect(w: real, h: real, cx: int, cy: int): var {
        const g = geometry(w, h);
        return { x: g.x0 + (cx - 1) * (g.cellW + g.gap), y: g.y0 + (cy - 1) * (g.cellH + g.gap), w: g.cellW, h: g.cellH };
    }

    // selection on the current cell, remembered as the way back; the deck
    // calls this for its own overview without opening the window
    function begin(): void {
        const c = KGrid.current;
        activity = c?.activity ?? (KGrid.activities[0]?.id ?? "main");
        selX = c?.x ?? 1;
        selY = c?.y ?? 1;
        origin = c ? { activity: c.activity, x: c.x, y: c.y } : null;
        refresh();
    }

    // the overview is the deck's north station; these open it there, on
    // the focused monitor, with the desktop flying into its cell
    function show(): void {
        Requests.deck("overview");
    }

    function hide(): void {
        if (open)
            Requests.deck("");
    }

    function toggle(): void {
        Requests.deck("toggle:overview");
    }

    function refresh(): void {
        Hyprland.refreshWorkspaces();
        Hyprland.refreshToplevels();
    }

    function moveSelection(dx: int, dy: int): void {
        selX = Math.max(1, Math.min(KGrid.columns, selX + dx));
        selY = Math.max(1, Math.min(KGrid.rows, selY + dy));
        follow();
    }

    // shown activity, and the workspace along with it; a drag preview assigns
    // `activity` directly instead, so the desktop stays put mid-drag
    function setActivity(id: string): void {
        if (!id)
            return;
        activity = id;
        const c = KGrid.current;
        if (!c || c.activity !== id)
            KGrid.switchActivity(id);
    }

    function nextActivity(delta: int): void {
        const ids = KGrid.activities.map(a => a.id);
        if (ids.length === 0)
            return;
        const i = Math.max(0, ids.indexOf(activity));
        setActivity(ids[(i + delta + ids.length) % ids.length]);
    }

    // put the real workspace on the selected cell, unless it is already there
    function follow(): void {
        const c = KGrid.current;
        if (!c || c.activity !== activity || c.x !== selX || c.y !== selY)
            KGrid.switchTo(activity, selX, selY);
    }

    // back to the cell the overview was opened on
    function revert(): void {
        const o = origin;
        const c = KGrid.current;
        if (o && (!c || c.activity !== o.activity || c.x !== o.x || c.y !== o.y))
            KGrid.switchTo(o.activity, o.x, o.y);
    }

    IpcHandler {
        target: "overview"

        function toggle(): void {
            root.toggle();
        }

        function open(): void {
            root.show();
        }

        function close(): void {
            root.hide();
        }
    }
}
