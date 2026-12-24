local M = {}

M.size_mode = "fixed"
M.length = 28
M.margin = 1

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

local function file_exists(path)
    if not path or path == "" then return false end
    local f = io.open(path, "r")
    if f then
        f:close()
        return true
    end
    return false
end

local function resolve_icon_path(state)
    local dir = state.widget_dir
    local mode = state.icon_mode or "auto"
    local is_dark = state.is_dark_theme
    if is_dark == nil then
        local th = state.theme or {}
        local bg = th.panel_bg
        if type(bg) == "number" then
            local r = (bg >> 16) & 0xFF
            local g = (bg >> 8) & 0xFF
            local b = bg & 0xFF
            local luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
            is_dark = (luma < 128.0)
        else
            is_dark = true
        end
    end

    if dir and dir ~= "" then
        local use_dark = (mode == "dark") or (mode == "auto" and is_dark)
        local candidate = use_dark and (dir .. "/icon_dark.png") or (dir .. "/icon_light.png")
        if file_exists(candidate) then
            return candidate
        end
        local fallback = dir .. "/icon.png"
        if file_exists(fallback) then
            return fallback
        end
    end

    if state.widget_icon and state.widget_icon ~= "" then
        return state.widget_icon
    end
    return nil
end

local function load_widget_icon(state, sz)
    local path = resolve_icon_path(state)
    if not path or path == "" then
        return nil
    end
    if not state.icon_cache then
        state.icon_cache = {}
    end
    local key = path .. "@" .. tostring(sz)
    local cached = state.icon_cache[key]
    if cached ~= nil then
        return cached or nil
    end
    local pixels = img:load(path, sz)
    if pixels then
        state.icon_cache[key] = pixels
        return pixels
    end
    state.icon_cache[key] = false
    return nil
end

local function calc_popup_pos(state, pop_w, pop_h)
    local pos = state.panel_position or "top"
    local wx = state.screen_x or 0
    local wy = state.screen_y or 0
    local ww = state.screen_w or 28
    local wh = state.screen_h or 28
    local sw = state.screen_total_w or 1920
    local sh = state.screen_total_h or 1080

    local px, py
    if pos == "top" then
        px = wx + math.floor((ww - pop_w) / 2)
        py = wy + wh + 4
    elseif pos == "bottom" then
        px = wx + math.floor((ww - pop_w) / 2)
        py = wy - pop_h - 4
    elseif pos == "left" then
        px = wx + ww + 4
        py = wy + math.floor((wh - pop_h) / 2)
    else
        px = wx - pop_w - 4
        py = wy + math.floor((wh - pop_h) / 2)
    end

    if px + pop_w > sw then px = math.max(0, sw - pop_w) end
    if py + pop_h > sh then py = math.max(0, sh - pop_h) end
    if px < 0 then px = 0 end
    if py < 0 then py = 0 end
    return px, py
end

M.render = function(state, area)
    local th = state.theme or {}
    local icon_sz = math.max(16, math.min(area.w, area.h) - 6)
    local pixels = load_widget_icon(state, icon_sz)

    local icon
    if pixels then
        icon = field {
            x = 0, y = 0, w = area.w, h = area.h,
            image = { w = icon_sz, h = icon_sz, pixels = pixels },
            bg = th.button_bg or Color.rgb(0x30, 0x30, 0x30),
            bg_hover = th.button_hover or Color.rgb(0x60, 0x60, 0x60),
            bg_pressed = th.button_pressed or Color.rgb(0x40, 0x40, 0x40),
            border_radius = 3,
            layer = 2,
        }
    else
        icon = field {
            x = 0, y = 0, w = area.w, h = area.h,
            text = "🔊",
            text_anchor = "center",
            text_one_line = true,
            text_size = 16.0,
            text_color = th.panel_fg or 0xFFFFFFFF,
            bg = th.button_bg or Color.rgb(0x30, 0x30, 0x30),
            bg_hover = th.button_hover or Color.rgb(0x60, 0x60, 0x60),
            bg_pressed = th.button_pressed or Color.rgb(0x40, 0x40, 0x40),
            border_radius = 3,
            layer = 2,
        }
    end

    return field {
        bg = 0x00000000,
        layer = 2,
        children = { icon },
    }
end

local function open_popup(state)
    state.volume, state.muted = get_volume()
    local th = state.theme or {}
    local px, py = calc_popup_pos(state, POPUP_W, POPUP_H)
    local slider_desc = slider {
        x = 10, y = 12,
        w = POPUP_W - 20, h = 40,
        min = 0, max = 100,
        value = state.volume,
        step = 5,
        orientation = "horizontal",
        fill = th.accent or Color.rgb(0x80, 0x80, 0x80),
        on_change = function(v)
            state.volume = set_volume(v)
            state.muted = false
            return true
        end,
    }

    return field {
        window_type = "popup",
        x = px,
        y = py,
        w = POPUP_W,
        h = POPUP_H,
        clamp_to_screen = true,
        children = { slider_desc },
    }
end

M.left_click = function(state, _x, _y)
    return open_popup(state)
end

M.on_scroll = function(state, _x, _y, direction)
    set_volume_delta(direction * 5)
    state.volume, state.muted = get_volume()
    return true
end

M.tooltip = function(state)
    if state.volume == nil then
        state.volume, state.muted = get_volume()
    end
    return { "Громкость: " .. (state.volume or 0) .. "%" }
end

return M
