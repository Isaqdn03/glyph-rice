-- local: tells the shell where the active window is, for its corner brackets (quickshell/glyph/focus/Focus.qml). Idle until the
-- shell calls glyph_focus(true) (prefs → WINDOWS → brackets). Goes out as a custom event: "glyph-focus <monitor> x y w h" or
-- "glyph-focus none". Events cover focus and layout; drags and resizes all hold Super here, so it follows while Super is down.
-- After NoesiphOS's focus.lua (github.com/noesiph/noesiphos, MIT, Copyright (c) 2026 noesiph)

local on, last, waiting, held = false, "", false, {}

local function where()
    local w = hl.get_active_window()
    if not w or not w.mapped or w.hidden or (w.fullscreen or 0) > 0 or not w.monitor then return "none" end
    local ws, here = w.workspace, hl.get_active_special_workspace() or hl.get_active_workspace()
    if not w.pinned and (not ws or not here or ws.name ~= here.name) then return "none" end
    local at, size = w.at, w.size
    return string.format("%s %d %d %d %d", w.monitor.name, at.x or at[1], at.y or at[2], size.x or size[1], size.y or size[2])
end

local function look()
    waiting = false
    if not on then return end
    local ok, msg = pcall(where)
    msg = ok and msg or "none"
    if msg == last then return end
    last = msg
    hl.dispatch(hl.dsp.event("glyph-focus " .. msg))
end

-- a tick later, so a batch of events is one look and the layout has settled
local function soon()
    if not on or waiting then return end
    waiting = true
    hl.timer(look, { timeout = 20, type = "oneshot" })
end

function glyph_focus(state)
    on, last = state, ""
    soon()
end

for _, e in ipairs({
    "window.active", "window.open", "window.close", "window.destroy", "window.fullscreen", "window.move_to_workspace", "window.pin",
    "workspace.active", "workspace.special_active", "workspace.move_to_monitor", "monitor.layout_changed", "config.props_refreshed",
}) do
    hl.on(e, soon)
end

local function follow()
    if not on or not next(held) then return end
    look()
    hl.timer(follow, { timeout = 30, type = "oneshot" })
end
hl.on("input.keyboard.key", function(code, _, state)
    if not on or (code ~= 125 and code ~= 126) or state == 2 then return end -- left and right Super
    local idle = not next(held)
    held[code] = state == 1 or nil
    if state == 1 and idle then follow() else soon() end
end)
