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

local function get_volume()
    local out = exec_read("wpctl get-volume @DEFAULT_AUDIO_SINK@")
    if not out then return 0, false end
    local vol = out:match("Volume:%s*([%d%.]+)")
    if vol then
        return math.floor(tonumber(vol) * 100 + 0.5), out:find("MUTED") ~= nil
    end
    return 0, false
end

local function set_volume(percent)
    percent = math.max(0, math.min(100, math.floor(percent + 0.5)))
    exec_bg(string.format("wpctl set-volume @DEFAULT_AUDIO_SINK@ %d%%", percent))
    return percent
end

local function save_icon_mode(state, mode)
    state.icon_mode = mode
    local dir = state.widget_dir
    if not dir or dir == "" then return end
    local cfg_path = dir .. "/config.lua"
    local f = io.open(cfg_path, "r")
    if not f then return end
    local content = f:read("*a") or ""
    f:close()
    if content:find("icon_mode%s*=") then
        content = content:gsub('(icon_mode%s*=%s*)"[^"]*"', '%1"' .. mode .. '"', 1)
    else
        content = content:gsub("}%s*$", '    icon_mode = "' .. mode .. '",\n}')
    end
    local out = io.open(cfg_path, "w")
    if out then
        out:write(content)
        out:close()
    end
end

local function resolve_icon_path(state)
    local dir = state.widget_dir
    local mode = state.icon_mode or "auto"
    local is_dark = (state.is_dark_theme ~= false)

    if dir and dir ~= "" then
        local use_dark = (mode == "dark") or (mode == "auto" and is_dark)
        local candidate = use_dark and (dir .. "/icon_dark.png") or (dir .. "/icon_light.png")
        if fs.exists(candidate) then
            return candidate
        end
        local fallback = dir .. "/icon.png"
        if fs.exists(fallback) then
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
    local mode = state.icon_mode or "auto"
    local m_auto = (mode == "auto") and "✓ " or "   "
    local m_dark = (mode == "dark") and "✓ " or "   "
    local m_light = (mode == "light") and "✓ " or "   "
    local wid = state.widget_id or "volume"
    return field {
        window_type = "popup_menu",
        items = {
            { label = m_auto .. "Иконка: Авто", action = "custom:" .. wid .. ":icon_mode:auto" },
            { label = m_dark .. "Иконка: Тёмная тема", action = "custom:" .. wid .. ":icon_mode:dark" },
            { label = m_light .. "Иконка: Светлая тема", action = "custom:" .. wid .. ":icon_mode:light" },
        },
    }
end

M.on_custom_action = function(state, msg)
    local mode = msg:match("^icon_mode:(%a+)$")
    if mode then
        save_icon_mode(state, mode)
        return true
    end
    return false
end

M.on_scroll = function(state, _x, _y, direction)
    if state.volume == nil then
        state.volume, state.muted = get_volume()
    end
    local next_vol = math.max(0, math.min(100, (state.volume or 0) + direction * 5))
    state.volume = set_volume(next_vol)
    state.muted = false
    return true
end

M.tooltip = function(state)
    state.volume, state.muted = get_volume()
    return { "Громкость: " .. (state.volume or 0) .. "%" }
end

return M
