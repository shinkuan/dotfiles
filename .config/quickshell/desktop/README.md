# desktop shell

Self-built quickshell desktop in the `lab` style — paper or ink, one accent,
right angles: a drawn wallpaper, a hidden text rail with hover popouts, the
deck (the launcher pulls the desktop back into a live card with stations
around it: dashboard, settings, player with synced lyrics, overview), OSDs,
notification daemon, session lock, region screenshot, polkit agent and idle
inhibitor. Run with `qs -c desktop` (normally via `desktop-shell.service`).

## Layout

- `shell.qml` — root; one `Variants` over `Quickshell.screens`, so every
  window lives under it and follows monitor hotplug. Singletons with side
  effects are touched once in `Component.onCompleted` so they instantiate.
- `config/Config.qml` — appearance constants plus `config.json`, hot-loaded
  through a `JsonAdapter` (any key may be omitted; defaults live on the
  adapter); `Config.setValue(section, key, value)` writes one key back.
  `config/Tokens.qml` is the lab design system: paper/ink colours, the
  accent presets, the three type presets, motion curves (`Tokens.ease`, no
  overshoot) and `Tokens.ms()` (scaled by `animation.scale`).
  `config/Theme.qml` turns `appearance.style` into the older component tokens;
  in `lab` they map onto `Tokens` (and `Colours.labRole()` maps the M3 roles),
  so popouts built on `components/Surface.qml` follow the same look.
- `ui/` — the lab parts: `Txt`, `Lbl` (mono uppercase label; set `size`),
  `Tag`, `Icon`, `Hairline`, `Corners`, `Hazard`, `Level` (segmented level),
  `Btn`, `Check`, `KV`, and the motion pieces `Wipe`, `Grow`, `Decode`,
  `Roll`, `Flash`, `WarningAct`.
- `components/` — shared widgets: `StyledText`, `MaterialIcon`, `Clickable`,
  `IconButton`, `Toggle`, `Slider`, `ListItem`, `SectionLabel`, `Meter`,
  `Chip`.
- `services/` — singletons: `Colours` (hot-loads
  `$XDG_STATE_HOME/scheme/colours.json`), `Wallpaper`, `ShellState`
  (persisted toggles: bar pin, DND, keep awake, desktop clock), `Audio`
  (Pipewire), `Net` (Quickshell.Networking), `Vpn` (nmcli), `Brightness`
  (brightnessctl + ddcutil), `Resources`, `Session`, `KGrid` (reads the
  per-instance `kgrid.json` written by `kgrid.lua`), `Idle` (inhibitor on
  its own invisible surface), `GameMode` (flag file read by
  `hypr/hyprland/gamemode.lua`; also holds back notification popups),
  `Notifs`, `Launcher`, `Picker`, `Overview` (also the grid geometry the
  deck aims at), `LabScheme` (runs `scheme set --name lab` when paper/ink or
  the accent changes, so terminals, GTK/Qt apps and Hyprland's borders
  follow; borders are set at once with `hyprctl eval`, and writing the hypr
  scheme file also makes Hyprland auto-reload), `Players` (Mpris), `Lyrics` (LRCLIB synced lyrics for the
  active player, cached per track; created on first use), `Sys` (host,
  kernel, uptime), `MonitorWorkspace` (a monitor's workspace, held over the
  null Quickshell reports right after a focus change across monitors — use
  it instead of `HyprlandMonitor.activeWorkspace`), `Polkit`, `Requests`
  (global shortcuts + IPC), `Hdr`
  (per-monitor HDR state from Hyprland's monitor list; the switch is
  `_G.HDR` in `hypr/hyprland/hdr.lua`, which emits the custom event `hdr`
  after each change — used by the quick settings tile and `>hdr`).
- `modules/wall/` — the drawn wallpaper (`WallContent`: plain field,
  decorative lines, the activity glyph, the desk clock) in a background
  layer per monitor; the deck reuses `WallContent` in its composite.
- `modules/frame/` — four 1×1 edge windows whose exclusive zones reserve
  the border ring (and the bar when pinned).
- `modules/shell/ShellSurface.qml` — full-screen top-layer window per
  monitor: bar, popouts, OSDs and notification popups. Its input mask is the
  left edge band plus whatever is expanded; everything else clicks through.
- `modules/rail/` — the text rail (left edge only; its rows are fixed in
  `Rail.qml`, `bar.entries` / `bar.position` are not read). Rows with a
  `popout` id are hover targets.
- `modules/popouts/` — `Popouts` container plus one file per popout.
  Tray icons get one popout each (`tray:<item id>`, `TrayMenuPopout`):
  hovering an icon shows the app's DBus menu, submenus drill down behind
  a back row; left click activates the app, right click pins the menu.
  The network popout connects to saved or open Wi-Fi itself; a secured
  network it does not know opens `nm-connection-editor` instead of prompting.
  VPN connections (nmcli) live in the same popout; past three, only the
  active one stays inline and the rest fold. An active VPN shows as a dot on
  the bar's network icon.
- `modules/deck/` — the deck overlay (`Deck.qml`): a `view` state
  (`deck`, `dashboard`, `settings`, `player`, `overview`) moves one camera —
  the desktop composite (`Desk.qml`: `WallContent` plus a `ScreencopyView`
  per window) — between card rects. The deck lays the grid, `DeckSystem`,
  `DeckQuick`, the launcher `Shelf` and `DeckPlaying` around the card; the
  stations (`Dashboard`, `Settings` with its pages in `settings/`, `Player`)
  sit behind `Loader`s that are active only while shown, so their scans and
  timers stop with them; `StationBackdrop` (edge rulers, registration marks,
  the station's name outlined along the bottom) stands in for the table's
  grid there. Shift+arrows move between views, Esc steps back.
  For `overview` the card flies into its cell (`Overview.cellRect`) and
  fades out over the overview itself (`modules/overview/OverviewBody`,
  hosted right in the deck, so there is no window hand-over); leaving it
  flies the selected cell back. Windows are drawn as tiles (`ui/AppTile`:
  a block at the window's real place and size with its app icon), on the
  card and in the overview alike.
- `modules/hud/` — KGrid map / activity band on a workspace switch.
- `modules/lock/` — session lock (`WlSessionLock`): grim captures each
  output, doors close over them, PAM (`lock.pam`) checks the key; a runtime
  marker lets a restarted shell take an existing lock back.
- `modules/clip/` — the clipboard panel (SUPER+V, `services/Clipboard.qml`
  over cliphist): the list on the left, the entry in full on the right (text
  numbered, a link's host, a colour swatch, an image on rulers). Enter copies,
  closes and sends the paste keys to the window that had focus (Ctrl+Shift+V
  for terminals, Ctrl+V elsewhere, through wtype); Shift+Enter only copies,
  Ctrl+Enter sends it with AirDrop when airdropd is running.
- `modules/osd/`, `modules/notifications/`, `modules/areapicker/`,
  `modules/overview/`, `modules/polkit/` (the WARNING act), `modules/summon/`
  — the remaining windows.

## Hover model (read before touching input)

All hover decisions are made in `ShellSurface` by one `HoverHandler` and
geometry (`Rail.popoutAt`). Do **not** put a hover-enabled `MouseArea` under
anything that has a `HoverHandler`: in Qt 6 the handler steals the hover
and the `MouseArea` reports `exited`. Use `HoverHandler` for hover state and
plain `MouseArea` (no `hoverEnabled`) for clicks everywhere in the surface.

## Naming gotchas

- Colour roles `on*` are exposed as `*Text` (`Colours.surfaceText`): a
  property named `onFoo` is resolved as a signal-handler lookup inside JS
  expressions and reads as black.
- Singleton names must not collide with QML types (`State`, `Network`,
  `Settings` are all taken) — hence `ShellState`, `Net`.
- IPC function names must not collide with `qs ipc` subcommands (`show`,
  `call`, ...); use `open`/`close`/`pin`.
- `ColumnLayout.implicitWidth` is owned by the layout engine; popout roots
  set `width` explicitly.

## Adding a rail row

Add the row to `modules/rail/Rail.qml` with a `popout` id; `collect()` picks
up every visible child that has one, so hover and anchoring work at once.

## Adding a settings page

Create `modules/deck/settings/FooPage.qml` (an `Item` filling the page
area; only one page exists at a time, so start scans in
`Component.onCompleted` and stop them in `Component.onDestruction`), list
it in that directory's `qmldir`, and add `["foo", icon, "FOO", "中文"]` to
`sections` in `Settings.qml` — the page file name is derived from the key.

## Adding a popout

Create `modules/popouts/FooPopout.qml` (a `ColumnLayout` with an explicit
`width`; set `readonly property bool needsKeyboard: true` while a text
field is focused), register it in `qmldir`, and add it to the `registry`
map plus a `Component` in `Popouts.qml`. Shortcut access: add a
`GlobalShortcut` in `services/Requests.qml` that emits `popout("foo")`.

## config.json

Hot-loaded; every key is optional. The file itself is gitignored (it holds the
CalDAV url and username); `config.example.json` is the tracked default and
`install.sh` copies it over when `config.json` is missing.

| Key | Meaning |
|---|---|
| `appearance.style` | `lab` (default) — the design the rail, deck, stations, OSD, lock and notifications are drawn in. The older values (`rim`, `ledger`, `capsule`, `signal`, `poster`, `frame`, `classic`) are still accepted but only change the parts built on `config/Theme.qml` (popouts, summon) |
| `appearance.mode`, `appearance.accent`, `appearance.type`, `appearance.glyph` | `paper` / `ink`; `lime`, `cyan`, `magenta`, `amber`, `violet`; `geometric` (Montserrat + JetBrains Mono), `industrial` (IBM Plex Sans Condensed + Plex Mono), `technical` (Chakra Petch + JetBrains Mono; falls back to Plex when not installed); the activity letter on the wallpaper. All four are on the settings station's APPEARANCE page and on `theme mode/accent/type` |
| `appearance.zh` | the Traditional Chinese annotations next to the labels (`DASHBOARD · 儀表板`); off by default, on the APPEARANCE page |
| `appearance.opacity` | panel alpha multiplier (default `1`) for the Theme-built panels (popouts, summon); below 1 the Hyprland blur shows through. The `desktop-*` layerrules in `hypr/hyprland/rules.lua` only blur pixels above alpha 0.5, so keep it above that |
| `animation.scale` | multiplier for all animation durations |
| `border.thickness` / `border.rounding` | hover ring width; corner rounding of the bar |
| `bar.width`, `bar.pinThreshold`, `bar.autoHide`, `bar.trayCompact`, `bar.showResources`, `bar.position`, `bar.entries` | bar thickness; drag distance that pins it (a drag on the bar pins it until dragged back or `bar unpin`); hide the bar until hovered (default `true`; `false` keeps it out); fold tray icons behind a chevron that unfolds while hovered or while one of their menus is out (default `true`); CPU/memory meters entry; `left`, `right` or `top`; entry order; available ids `kgrid`, `window`, `spacer`, `media`, `resources`, `tray`, `status`, `notifications`, `clock`, `power` (default: `kgrid`, `spacer`, `tray`, `status`, `clock`, `power`; media, usage and notifications live in the dashboard) |
| `popouts.showOnHover`, `popouts.width`, `popouts.listHeight` | hover reveal; popout width; max list height |
| `osd.hideDelay`, `kgrid.osd`, `kgrid.hideDelay` | OSD timings; KGrid overlay on/off |
| `notifications.timeout`, `criticalTimeout`, `maxHistory`, `width`, `position` | popup timeouts (0 = never), history size, popup width, corner (`top-right` … `bottom-left`). Every card has a copy button that puts summary and body (markup stripped) on the clipboard. In frame style the stack is a panel welded to the side band and the cards slide out from under it |
| `idle.inhibitWhenAudio`, `idle.joystickHold` | inhibit while audio plays; seconds to hold after controller input |
| `actionPrefix`, `calcPrefix`, `clipPrefix`, `emojiPrefix`, `emojiFile`, `fuzzy`, `showDangerous`, `actions` | launcher behaviour and the action list (`name`, `icon`, `description`, `command`, `dangerous`, `enabled`; `@mode` / `@accent` / `@type` (the look, as on the APPEARANCE page) / `@hdr` / `@settings` (the settings station) / `@config` (config.json) are built-in commands; `@hdr` (or typing `>hdr`) lists the HDR-capable monitors, focused one first, and Enter toggles one) |
| `lock.pam`, `lock.pamDir` | PAM service the lock authenticates against (default `login`) and the directory it is read from (empty = `/etc/pam.d`; nested tests point it at a `pam_permit` copy) |
| `player.lyrics` | synced lyrics in the player station (default `true`). The lookup sends the track's title, artist, album and length to `lrclib.net` |
| `screenshot.directory` | relative to `$HOME` |
| `resources.interval` | background poll interval in ms |
| `brightness.external`, `brightness.step` | use ddcutil for external displays; key step in percent |

## Calendar and tasks

Events and tasks shown in the dashboard station and the rail (and the calendar popout) come from
`services/Calendar.qml`, which runs the `desktop-calendar` helper for the
months around today and keeps a per-day index. Sources, all optional:

- A CalDAV server such as a self-hosted Radicale, set through `calendar.url`
  (root, principal or calendar-home URL — `https://cal.example.org/alice/`)
  and `calendar.username`. Every calendar collection found there is read:
  events (VEVENT) fill the month grid and agenda, tasks (VTODO) fill the
  task tile; an open task with a due date also shows in the grid and the
  agenda, marked with a hollow dot and a `Due HH:MM` time (task managers such
  as Planify write VTODO, so this is where their dated entries land). The
  collection's `calendar-color` colours both. Ticking a task
  writes `STATUS:COMPLETED` back; `todo add` (IPC or the helper) creates one in
  `calendar.todoList` (or the first collection that accepts tasks).
  `calendar.collections` limits the calendars shown by name. The last good
  answer is cached under `$XDG_STATE_HOME/desktop-shell/calendar/`, so an
  unreachable server keeps showing it with a sync-problem mark on the task
  tile (`qs -c desktop ipc call calendar status` tells why).
- `$XDG_DATA_HOME/desktop-shell/calendar/` (override with `calendar.dir` in
  `config.json`): one subdirectory per calendar holding one `.ics` file per
  event — the layout `vdirsyncer` writes. A `color` file (`#rrggbb`) in a
  subdirectory colours that calendar's dots and bars; `displayname` names it.
- `events.json` in that directory for quick hand-written entries:

  ```json
  [
    {"date": "2026-09-05", "title": "Mum's birthday", "colour": "#e5c08e"},
    {"date": "2026-09-19", "end": "2026-09-21", "title": "Trip"},
    {"start": "2026-09-04T10:00", "end": "2026-09-04T11:30", "title": "Thesis sync", "location": "Lab 402"}
  ]
  ```

- `$XDG_STATE_HOME/desktop-shell/calendar/` is read the same way as a
  scratch source (this is where nested test sessions keep their sample data).

### The server password

`config.json` never holds the password. The helper gets it from one of:

- `desktop-calendar set-password --url … --user …` (the default): prompts
  once and stores the password with `systemd-creds --user encrypt`, sealed to
  this machine's TPM and this user, in
  `$XDG_STATE_HOME/desktop-shell/radicale.cred` (mode 600). Nothing else is
  needed: no keyring daemon, no unlock prompt, and the file is useless on any
  other machine or account. Re-run it after changing the password.
- `calendar.passwordCommand`: any shell command that prints the password,
  for people who already keep secrets elsewhere — e.g.
  `secret-tool lookup service radicale` (libsecret; note that a gnome-keyring
  created with an empty password stores its items unencrypted) or
  `pass show radicale`. The command runs through `sh -c`, so the password
  never appears on a command line or in `ps`.

Also worth doing on the Radicale side: give the desktop its own user in
`rights` with access limited to the calendars it needs, so a leaked
credential cannot touch anything else.

The shell re-reads its sources every `calendar.refreshMinutes` (default 10),
whenever the dashboard opens, and on `qs -c desktop ipc call calendar sync`.
`calendar.upcomingDays` (default 7) is how far "up next" looks ahead;
`calendar.doneDays` (default 7) is how long completed tasks stay listed.
The helper works on its own: `desktop-calendar dump --from 2026-09-01
--to 2026-09-30 --dir DIR` or `… --url URL --user NAME` prints the events
overlapping the range and every task as JSON; `desktop-calendar todo toggle
UID` and `todo add "text" --due 2026-09-06` change tasks on the server. It
expands DAILY/WEEKLY/MONTHLY/YEARLY rules with INTERVAL/COUNT/UNTIL and
weekly BYDAY, honours EXDATE and RECURRENCE-ID overrides, and converts
TZID/UTC times to local time.

## IPC targets

`deck` (open/toggle `deck`|`dashboard`|`settings`|`player`, close),
`clipboard` (toggle/open/close), `lock`
(lock/isLocked), `osd` (display <label> <icon> <value> — for scripts with
values of their own), `bar` (toggle/pin/unpin/isPinned — the rail),
`desktopClock`, `audio`, `brightness`,
`idle` (toggle/enable/disable/isEnabled/isInhibited/activity), `gameMode`
(toggle/enable/disable/isEnabled), `notifs`
(clear/toggleDnd/dnd), `launcher` (toggle/open/close/search/clipboard),
`overview` (toggle/open/close), `popout` (open <id>/close), `screenshot`
(region/regionCopy/cancel/capture), `session` (lock/suspend/logout),
`media` (playPause/next/previous/stop), `wallpaper` (set/get), `calendar` (sync/refresh/status/count/setDir <path>/getDir), `todo` (items/count/toggle <uid>/add <text>), `theme`
(set <style>/get/cycle/mode <paper|ink>/accent <name>/type <preset> — rewrites config.json through the adapter, so keys it does not know are dropped),
`dashboard` (toggle/open/close — the dashboard station; also SUPER+G), `summon` (toggle/open/center/hide — a deck with clock, workspaces, volume,
brightness, media and a search shortcut that scales out of the pointer
position, or the screen centre; bound to SUPER+D / SUPER+SHIFT+D).
Call with `qs -c desktop ipc call <target> <function> [args]`.
