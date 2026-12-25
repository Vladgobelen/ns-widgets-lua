local config_io = require("lib.config_io")
local icons = require("lib.icons")

local M = {}

M.size_mode = "fixed"
M.length = 28
M.margin = 1

local POPUP_W = 240
local POPUP_H = 64

local function exec_read(cmd)
    local f = io.popen(cmd)
    if not f then return nil end
    local out = f:read("*a")
    f:close()
    return out
end

local function exec_bg(cmd)
    os.execute(cmd .. " >/dev/null 2>&1 &")
end

local function sync_volume(state)
    local out = exec_read("wpctl get-volume @DEFAULT_AUDIO_SINK@")
    if not out then
        state.volume = state.volume or 0
        state.muted = state.muted or false
        return
    end
    local vol = out:match("Volume:%s*([%d%.]+)")
    if vol then
        state.volume = math.floor(tonumber(vol) * 100 + 0.5)
        state.muted = out:find("MUTED") ~= nil
    end
end

local function set_volume(percent)
    percent = math.max(0, math.min(100, math.floor(percent + 0.5)))
    exec_bg(string.format("wpctl set-volume @DEFAULT_AUDIO_SINK@ %d%%", percent))
    return percent
end

M.render = function(state, area)
    if state.volume == nil then
        sync_volume(state)
    end
    local th = state.theme or {}
    local icon_sz = math.max(16, math.min(area.w, area.h) - 6)
    local pixels = icons.load(state, icon_sz)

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
    sync_volume(state)
    local th = state.theme or {}
    local px, py = popup_pos_near_widget(state, POPUP_W, POPUP_H)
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

M.right_click = function(state, _x, _y)
    return field {
        window_type = "popup_menu",
        items = icons.icon_mode_menu(state, "volume"),
    }
end

M.on_custom_action = function(state, msg)
    local mode = msg:match("^icon_mode:(%a+)$")
    if mode then
        config_io.save_icon_mode(state, mode)
        return true
    end
    return false
end

M.on_scroll = function(state, _x, _y, direction)
    if state.volume == nil then
        sync_volume(state)
    end
    local next_vol = math.max(0, math.min(100, (state.volume or 0) + direction * 5))
    state.volume = set_volume(next_vol)
    state.muted = false
    return true
end

M.tooltip = function(state)
    if state.volume == nil then
        sync_volume(state)
    end
    return { "Громкость: " .. (state.volume or 0) .. "%" }
end

return M
