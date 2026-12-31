-- local: tells the shell where the active window is, for its corner brackets (quickshell/glyph/focus/Focus.qml), and what a mouse
-- drag is doing to it, for the guides (Guides.qml, second half). Idle until the shell calls glyph_focus(brackets, guides, ring) (prefs → WINDOWS).
-- Goes out as a custom event: "glyph-focus <monitor> x y w h" or "glyph-focus none". Events cover focus and layout; drags and resizes all hold Super here, so it follows while Super is down.
-- After NoesiphOS's focus.lua (github.com/noesiph/noesiphos, MIT, Copyright (c) 2026 noesiph)

local on, last, waiting, held = false, "", false, {}
local grab -- a mouse drag under way

local function where()
    local w = hl.get_active_window()
    if not w or not w.mapped or w.hidden or (w.fullscreen or 0) > 0 or not w.monitor then return "none" end
    local ws, here = w.workspace, hl.get_active_special_workspace() or hl.get_active_workspace()
    if not w.pinned and (not ws or not here or ws.name ~= here.name) then return "none" end
    local at, size = w.at, w.size
    return string.format("%s %.0f %.0f %.0f %.0f", w.monitor.name, at.x or at[1], at.y or at[2], size.x or size[1], size.y or size[2])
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

-- Ring: while Super is down the pointer gives way to the shell's square: "glyph-ring x y" as it moves, "glyph-ring off". Not over a
-- fullscreen window. Should a release ever get lost, a pointer that rests for 4 s comes back by itself
local ringed, ring = false, nil
local function pointer(shown) hl.config({ cursor = { invisible = not shown } }) end
local function unring()
    if not ring then return end
    ring = nil
    pointer(true)
    hl.dispatch(hl.dsp.event("glyph-ring off"))
end
local function circle(mine)
    if ring ~= mine then return end
    local p = hl.get_cursor_pos()
    local msg = p and string.format("glyph-ring %.0f %.0f", p.x, p.y) or mine.msg
    if msg ~= mine.msg then
        mine.msg, mine.rest = msg, 0
        hl.dispatch(hl.dsp.event(msg))
    else
        mine.rest = mine.rest + 1
        if mine.rest > 800 then return unring() end
    end
    hl.timer(function() circle(mine) end, { timeout = 5, type = "oneshot" })
end
local function enring()
    local w = hl.get_active_window()
    if not ringed or ring or w and (w.fullscreen or 0) > 0 then return end
    ring = { rest = 0 }
    pointer(false)
    circle(ring)
end

local grabs -- below
function glyph_focus(state, guides, square)
    on, last, ringed = state, "", square or false
    soon()
    grabs(guides)
    if not ringed then unring() end
end

for _, e in ipairs({
    "window.active", "window.open", "window.close", "window.destroy", "window.fullscreen", "window.move_to_workspace", "window.pin",
    "workspace.active", "workspace.special_active", "workspace.move_to_monitor", "monitor.layout_changed", "config.props_refreshed",
}) do
    hl.on(e, soon)
end

local super = { [125] = true, [126] = true, [133] = true, [134] = true } -- left and right, evdev and xkb codes
local function follow()
    if not on or not next(held) then return end
    look()
    hl.timer(follow, { timeout = 30, type = "oneshot" })
end
hl.on("input.keyboard.key", function(code, _, state)
    if not super[code] or state == 2 then return end
    local idle = not next(held)
    held[code] = state == 1 or nil
    if state == 1 and idle then follow() else soon() end
    if state == 1 then enring() elseif not next(held) and not grab then unring() end
end)

-- Guides: "glyph-grab move|resize x y w h pointerX pointerY" every frame of a mouse drag, then "glyph-grab end". The buttons are
-- bound here on top of the real drag and resize binds, whichever button does which: the size changing makes it a resize. Bound
-- when the shell first asks, so after user.lua, which unbinds these keys
local guided, bound = false, false

local function rect(w)
    local at, size = w.at, w.size
    return { at.x or at[1], at.y or at[2], size.x or size[1], size.y or size[2] }
end

local function tick()
    if not grab then return end
    local w, p = hl.get_active_window(), hl.get_cursor_pos()
    if not w or not p or w.address ~= grab.id then return grab.stop() end
    if w.floating ~= grab.floating then grab.lifted = true end
    local r, a = rect(w), grab.from
    if r[3] ~= a[3] or r[4] ~= a[4] then grab.mode = "resize" -- a tiled window changes size once when a move lifts it
    elseif not grab.mode and (r[1] ~= a[1] or r[2] ~= a[2]) then grab.mode = "move" end
    if on then look() end -- the brackets come along
    if grab.mode then
        local msg = string.format("glyph-grab %s %.0f %.0f %.0f %.0f %.0f %.0f", grab.lifted and "move" or grab.mode, r[1], r[2], r[3], r[4], p.x, p.y)
        if msg ~= grab.last then
            grab.last = msg
            hl.dispatch(hl.dsp.event(msg))
        end
    end
    hl.timer(function() pcall(tick) end, { timeout = 16, type = "oneshot" })
end

local function press()
    local w = hl.get_active_window()
    if not guided or grab or not w or (w.fullscreen or 0) > 0 then return end
    grab = { id = w.address, from = rect(w), floating = w.floating }
    grab.stop = function()
        if grab and grab.last then hl.dispatch(hl.dsp.event("glyph-grab end")) end
        grab = nil
        if not next(held) then unring() end
    end
    tick()
end
local function release()
    if grab then grab.stop() end
end

grabs = function(state)
    guided = state or false
    if not guided then release() end
    if not guided or bound then return end
    bound = true
    for _, keys in ipairs({ "SUPER + mouse:272", "SUPER + mouse:273", "SUPER + SHIFT + mouse:272" }) do
        hl.bind(keys, press, { transparent = true, non_consuming = true })
    end
    for _, key in ipairs({ "mouse:272", "mouse:273" }) do
        hl.bind(key, release, { release = true, ignore_mods = true, non_consuming = true, transparent = true })
    end
end
