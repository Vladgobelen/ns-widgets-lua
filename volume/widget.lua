-- ns-widgets-lua/volume/widget.lua
--
-- Громкость. В панели — иконка (слой 2). ЛКМ/ПКМ открывает попап-окно
-- со слайдером. Попап клампится к экрану и открывается в точке курсора.

local M = {}

M.size_mode = "fixed"
M.length = 28
M.margin = 1

-- ЛКМ тоже открывает попап (не только ПКМ).
M.open_on_left_click = true

local POPUP_W = 240
local POPUP_H = 64

local function exec(cmd)
    local f = io.popen(cmd)
    if not f then return nil end
    local out = f:read("*a")
    f:close()
    return out
end

local function get_volume()
    local out = exec("wpctl get-volume @DEFAULT_AUDIO_SINK@")
    if not out then return 0, false end
    local vol = out:match("Volume:%s*([%d%.]+)")
    if vol then
        return math.floor(tonumber(vol) * 100 + 0.5), out:find("MUTED") ~= nil
    end
    return 0, false
end

local function set_volume(percent)
    percent = math.max(0, math.min(100, math.floor(percent + 0.5)))
    exec(string.format("wpctl set-volume @DEFAULT_AUDIO_SINK@ %d%%", percent))
    return percent
end

local function set_volume_delta(delta)
    local sign = delta > 0 and "+" or "-"
    exec(string.format("wpctl set-volume @DEFAULT_AUDIO_SINK@ %d%%%s",
        math.abs(delta), sign))
end

M.interval = 2000
M.update = function(state)
    state.volume, state.muted = get_volume()
end

-- Рабочий символ, который fontdue умеет рисовать (без .notdef)
local function icon_for(volume, muted)
    if muted or volume == 0 then return "🔊" end
    if volume > 50 then return "🔊" end
    return "🔊"
end

M.render = function(state, area)
    if state.volume == nil then
        state.volume, state.muted = get_volume()
    end

    local icon = field {
        x = 0, y = 0, w = area.w, h = area.h,
        text = icon_for(state.volume, state.muted),
        text_anchor = "center",
        text_one_line = true,
        text_size = 16.0,
        text_color = 0xFFFFFFFF,
        bg = Color.rgb(0x30, 0x30, 0x30),
        bg_hover = Color.rgb(0x60, 0x60, 0x60),
        bg_pressed = Color.rgb(0x40, 0x40, 0x40),
        border_radius = 3,
        layer = 2,
    }
    return field {
        bg = 0x00000000,
        layer = 2,
        children = { icon },
    }
end

-- Внутренний билдер попапа: одинаков для ЛКМ и ПКМ.
local function open_popup(state, x, y)
    if state.volume == nil then
        state.volume, state.muted = get_volume()
    end

    print(string.format("[volume] open_popup at x=%s y=%s (vol=%s)",
        tostring(x), tostring(y), tostring(state.volume)))

    local slider_desc = slider {
        x = 10, y = 12,
        w = POPUP_W - 20, h = 40,
        min = 0, max = 100,
        value = state.volume,
        step = 5,
        orientation = "horizontal",
        fill = Color.rgb(0x80, 0x80, 0x80),
        on_change = function(v)
            state.volume = set_volume(v)
            state.muted = false
            return true
        end,
    }

    return field {
        window_type = "popup",
        x = x,
        y = y,
        w = POPUP_W,
        h = POPUP_H,
        clamp_to_screen = true,
        children = { slider_desc },
    }
end

M.right_click = function(state, x, y)
    return open_popup(state, x, y)
end

M.left_click = function(state, x, y)
    return open_popup(state, x, y)
end

M.on_scroll = function(state, x, y, direction)
    set_volume_delta(direction * 5)
    state.volume, state.muted = get_volume()
    return true
end

M.tooltip = function(state)
    return { "Громкость: " .. (state.volume or 0) .. "%" }
end

return M