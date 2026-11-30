-- ================================ --
-- HDR toggle
-- ================================ --
-- Monitors stay in their configured colour mode (SDR); this moves one into
-- HDR for a video or a game until it is toggled back or the config reloads.
-- Entry points: SUPER+ALT+H (focused monitor), the shell's quick settings and
-- launcher (`>hdr`), or  hyprctl eval '_G.HDR.toggle("HDMI-A-1")'
-- Every change emits the custom event `hdr` so the shell re-reads monitors.

local M = {}

M.base = {}  -- cm each monitor had before HDR (a reload restores the config anyway)

local function find(name)
    if not name then return hl.get_active_monitor() end
    for _, m in ipairs(hl.get_monitors()) do
        if m.name == name then return m end
    end
end

local function is_hdr(m)
    return m.cm == "hdr" or m.cm == "hdredid"
end

-- A monitor without a rule of its own would get a fresh one with default mode
-- and scale, so the current geometry is restated alongside the colour mode.
local function apply(m, cm)
    hl.monitor({
        output    = m.name,
        mode      = string.format("%dx%d@%.3f", m.width, m.height, m.refresh_rate),
        position  = string.format("%dx%d", m.x, m.y),
        scale     = tostring(m.scale),
        transform = m.transform,
        cm        = cm,
    })
    hl.dispatch(hl.dsp.event("hdr"))
end

function M.set(name, on)
    local m = find(name)
    if not m then return end
    if not m.hardware_details.hdr then
        hl.exec_cmd(string.format("notify-send -a HDR 'HDR' '%s does not support HDR'", m.name))
        return
    end
    if is_hdr(m) == on then return end

    if on then
        M.base[m.name] = m.cm
        apply(m, "hdr")
    else
        apply(m, M.base[m.name] or "srgb")
        M.base[m.name] = nil
    end
end

function M.toggle(name)
    local m = find(name)
    if m then M.set(m.name, not is_hdr(m)) end
end

_G.HDR = M
