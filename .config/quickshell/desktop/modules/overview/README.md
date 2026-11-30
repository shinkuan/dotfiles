# modules/overview

One activity's KGrid cell grid with every window drawn as a tile, the
deck's north station. `services/Overview.qml` holds the state (open, shown
activity, selected cell, the cell it was opened on) and the `overview` IPC
target; `show()` / `toggle()` (SUPER+Tab, the rail, IPC) open it through the
deck, so the desktop always flies into its cell. `OverviewBody.qml` is the
overview itself; the deck hosts it and routes keys to `key()`, and the body
asks back through `done` (close the deck) and `toDeck` (Shift+Down).

The selection is not a preview of where you *could* go — it is the current
workspace. `begin()` puts it on the cell the overview was opened from, every
`moveSelection` / `setActivity` calls `follow()`, which switches the compositor
to the selected cell unless it is already there, and the body's
`onCurrentCellChanged` syncs the selection back when the workspace changes for
any other reason. So Enter (`keep()`) only has to close, and Esc (`back()`)
returns to `Overview.origin`. A drag preview assigns `Overview.activity`
directly instead of going through `setActivity`, so hovering an activity chip
mid-drag shows that activity without moving the desktop.

## How it is put together

- `WorkspaceCell` is one flat cell of the grid: a click selects it and goes
  there, its `DropArea` makes it a drop target while a preview is dragged
  (`overview.dropCell`). Nothing reacts to plain hovering — the pointer only
  clicks and drags.
- `WindowPreview` is one window as a tile (block + app icon, no capture), drawn in a layer over the *whole* grid, not
  inside a cell. Its position comes from bindings on the toplevel's
  `lastIpcObject` (`at` / `size`, relative to the window's own monitor,
  scaled by `previewScale` and clamped into its cell), so a window that moves
  glides to its new place. The preview is its own drag source
  (`drag.target`); on release it asks KGrid to move the window, remembers it
  as `overview.moved` so it stays in the model until the next refresh, pulls
  the new geometry straight away, and restores the position bindings 150 ms
  later.
- Drag feel, kept as the old standalone overview had it: x, y, width and
  height share one motion (`Theme.dragDuration` / `dragCurve`, an emphasized
  decelerate with no overshoot) and it stays *on* during the drag, so the
  preview trails the pointer and then coasts into its slot on the same curve
  rather than sticking to the cursor and springing off it. A preview is
  raised above the others until it is back on its bound position
  (`atInit`), not just while the button is down.
- The window list is a `ScriptModel` (`overview.shown`), rebuilt on toplevel
  changes, activity changes and a 700 ms poll while open. `ScriptModel`
  keeps delegates for values that stay in the list, which is what lets a
  drag survive an activity switch: the dragged toplevel is always kept, and
  hovering an activity chip (a `DropArea`) switches the shown activity.
- Captures are plain `ScreencopyView`s with a 1 px `MultiEffect` blur on
  top; no opaque backing, so a translucent window shows the cell colour
  through. The app icon sits centred on every preview.
- Stacking: pinned above floating above tiled, most recently focused on top.
