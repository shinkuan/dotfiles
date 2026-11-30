# .local/bin

User-level executables, copied to `~/.local/bin` by `install.sh`.
Every script here must derive paths from the XDG base dirs
(`XDG_CONFIG_HOME` / `XDG_STATE_HOME` / `XDG_CACHE_HOME`, each with its spec
fallback) — never hardwire `$HOME/.config` or an absolute home path.

## scheme

`scheme` and `x-shell-calendar` live in the x-shell submodule
(`.config/quickshell/x-shell/bin/`); the entries here are symlinks to them, so
`install.sh` copies the submodule's current version.

Colour scheme generator (Material You via `materialyoucolor` +
`python-pillow`). Generates the full palette (M3 roles, `term0`–`term15`,
catppuccin-style aliases, KDE semantic colours, overlays, success roles) and
renders every consumer template:

| Output | Consumer |
|---|---|
| `$XDG_STATE_HOME/scheme/colours.json` | desktop shell (FileView hot reload) |
| `$XDG_CONFIG_HOME/hypr/scheme/current.lua` | hypr Lua config (border colours) |
| `$XDG_CONFIG_HOME/hypr/scheme/current.conf` | hyprlock |
| `$XDG_CONFIG_HOME/qt6ct/colors/scheme.colors` | Qt apps via qt6ct |
| `$XDG_CONFIG_HOME/gtk-4.0/gtk.css` | GTK4 / libadwaita apps: both modes behind `@media (prefers-color-scheme)`, so running apps flip with the mode; new colours need a relaunch |
| `$XDG_DATA_HOME/themes/scheme-{light,dark}/gtk-3.0/gtk.css` | GTK3 apps: adw-gtk3 + the colours; `gtk-theme` switches between them so running apps reload on a mode change (`gtk-3.0/gtk.css` is left empty) |
| `$XDG_CACHE_HOME/scheme/foot.ini`, `sequences.txt` | terminals (see below) |
| gsettings `org.gnome.desktop.interface` `color-scheme`, `gtk-theme` | desktop portal (`org.freedesktop.appearance color-scheme` → browsers, Electron, GTK4, Qt), GTK3 theme (scheme-dark / scheme-light, or Adwaita when adw-gtk3 is missing); `SCHEME_NO_GSETTINGS=1` skips |

Usage: `scheme set [--name N] [--flavour F] [--mode dark|light]
[--variant V] [--random]`, `scheme sync`, `scheme get`, `scheme list`.
Defaults: `dynamic / default / dark / content`.

**`lab`** is the desktop shell's own look rather than a Material palette:
`scheme set --name lab --flavour <lime|cyan|magenta|amber|violet> --mode
dark|light` writes the paper (light) / ink (dark) surfaces and the accent —
the same values as the shell's `config/Tokens.qml` —
into every consumer, plus `border` / `borderInactive` for Hyprland and
square corners for GTK. The terminal is always the ink lab palette
(`LAB_TERM`: paper text on ink, the accent presets as ANSI hues, the
current accent on the cursor, selection, links and search box) in whichever
mode, written as foot's `[colors-dark]`. It always renders the terminal itself (the
`terminal.source` switch below does not apply, and `wallpaper` skips hellwal
while it is active). The shell's `services/LabScheme.qml` calls it whenever
paper/ink or the accent changes.

The terminal palette source is a switch in
`$XDG_CONFIG_HOME/scheme/config.json` (`{"terminal": {"source": ...}}`):
`hellwal` (default — `wallpaper` invokes hellwal, which overwrites the two
cache files above) or `m3` (rendered by `scheme` from `term0`–`term15`).

**Adding a preset scheme**: extend `PRESETS` in the script with palette
values taken from the scheme's upstream project (a seed `source` colour per
flavour, plus optional literal `terms` / `aliases` lists).

**Regression test**: `dev/verify-scheme.sh` must PASS (120/120 colours
identical to `dev/fixtures/scheme-baseline.json`) after any change to the
generation pipeline.

## wallpaper

Wallpaper switcher + theming pipeline: records
`$XDG_STATE_HOME/wallpaper/{path.txt,current,thumbnail.jpg}`, runs
`scheme sync`, generates the terminal palette (hellwal by default), reloads
Hyprland, and notifies the desktop shell (which also watches `path.txt`).
`wallpaper -f <image>`, `wallpaper -r [dir]` (random), `wallpaper -g`
(print current).

Note: hellwal is invoked here on purpose — nothing else regenerates
terminal colours, and without this call they silently stop following the
wallpaper.

## joystick-idle-watch

Runs as `joystick-idle-watch.service` (user unit, started by the Hyprland
autostart). Watches `/dev/input/by-id/*-event-joystick` (hotplug-aware) and
pings the shell (`qs -c x-shell ipc call idle activity`) while a controller
is being used, because controller input never resets the compositor's idle
timer. Unreadable device nodes are reported with a notification and on
stderr instead of failing silently; `install.sh` installs the udev
`uaccess` rule that normally makes them readable.

## polkit-fallback

polkit allows one authentication agent per session and the desktop shell
registers its own. If the shell is down, run this to start polkit-gnome
manually; it refuses to start while the shell is running.

## hdmi-frl-reset

Recovers the HDMI 2.1 FRL link when the 4K@240 monitor (MSI MPG 322U X24 on
`HDMI-A-1`) drops to 60 Hz after an input-source switch or a DPMS off/on:
nvidia-open's nvkms only re-assesses FRL link caps on an EDID change or a
real hotplug, so the script disables the output in Hyprland, fakes a
replug through `/sys/class/drm/card*-HDMI-A-1/status` (`off`, then
`detect`; needs sudo) and re-enables the output with the mode from
`hypr/hyprland/local.lua`. `hdmi-frl-reset -h` for options.

## Others

- `clone_private` — clone a public repo into a new private one via `gh`.
- `compress_video` — ffmpeg wrapper for quick video compression.
