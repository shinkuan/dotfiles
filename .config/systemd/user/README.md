# systemd user units

Linked one by one into `~/.config/systemd/user/` by `install.sh` (also
`install.sh --link`). They are started by the Hyprland autostart
(`hypr/hyprland/execs.lua`) after it imports the session environment into the
user manager; nothing is enabled at boot.

| Unit | Runs | Notes |
|---|---|---|
| `x-shell.service` | `qs -c x-shell` | the desktop shell (a symlink into the x-shell submodule); `Restart=on-failure`, logs in `journalctl --user -u x-shell` |
| `joystick-idle-watch.service` | `~/.local/bin/joystick-idle-watch` | keeps the session awake while a controller is used |
| `airdropd.service` | `~/.local/bin/airdropd` | AirDrop with iPhones (`tools/airdropd`); holds owly's radio while it runs, logs in `journalctl --user -u airdropd` |
| `hypridle.service` | packaged unit from `hypridle` | idle lock / DPMS; not shipped here |

Adding a unit: drop the file here, re-run `install.sh --link`, add it to the
`systemctl --user restart ...` line in `execs.lua` if it should start with
the session.
