-- ================================ --
-- Autostart
-- ================================ --
-- See https://wiki.hypr.land/Configuring/Basics/Autostart/

hl.on("hyprland.start", function()
    -- Input method
    hl.exec_cmd("fcitx5")

    -- Secrets (the polkit agent is the shell's own; see polkit-fallback)
    hl.exec_cmd("gnome-keyring-daemon --start --components=secrets")

    -- Forward bluetooth media commands to MPRIS
    hl.exec_cmd("mpris-proxy")

    -- Clipboard history (text + images)
    hl.exec_cmd("wl-paste --type text --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch cliphist store")

    -- Shell, idle daemon and controller watcher run as user services so a
    -- crash only costs a restart. Skipped in nested test sessions, where the
    -- shell under test is started by hand and the session must not lock.
    -- Hyprland replaces WAYLAND_DISPLAY with its *own* socket before this
    -- runs, so nesting can only be told from a marker the launcher sets.
    -- The shell launches apps as user services, so they get this environment
    -- rather than Hyprland's: import every hl.env (env.lua, cursor.lua).
    if not os.getenv("DOTFILES_NESTED") then
        hl.exec_cmd("systemctl --user import-environment WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE"
            .. " XDG_CURRENT_DESKTOP XDG_SESSION_TYPE XDG_SESSION_DESKTOP XDG_CONFIG_HOME"
            .. " GDK_SCALE LIBVA_DRIVER_NAME __GLX_VENDOR_LIBRARY_NAME ELECTRON_OZONE_PLATFORM_HINT NVD_BACKEND"
            .. " QT_QPA_PLATFORMTHEME QSG_RENDER_LOOP QT_IM_MODULE XMODIFIERS"
            .. " XCURSOR_SIZE HYPRCURSOR_SIZE XCURSOR_THEME"
            .. " && systemctl --user restart desktop-shell.service hypridle.service joystick-idle-watch.service"
            .. ' && { [ ! -x "$HOME/.local/bin/airdropd" ] || systemctl --user restart airdropd.service; }')
        -- the shell comes up a moment after the session; hyprlock if it never does
        hl.exec_cmd("sh -c 'for i in $(seq 20); do qs -c desktop ipc call lock lock 2>/dev/null && exit 0; sleep 0.25; done; hyprlock'")
    end

    -- Tray applets
    hl.exec_cmd("blueman-applet")
    hl.exec_cmd("nm-applet")
    hl.exec_cmd("arch-update --tray")

    -- Machine-specific daemons (sunshine, lan-mouse, ...) live in local.lua.

    -- 2D workspace is now handled in-config by kgrid.lua — no hyprkool daemon.

    -- hyprpaper stays installed as a fallback; the shell paints the wallpaper.
end)
