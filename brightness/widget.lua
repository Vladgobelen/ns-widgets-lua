-- Виджет «Экран и Ночной свет»: рендер иконки, события мыши, хоткеи и тултип.

local popup = require("brightness.popup")
local powerd = require("brightness.powerd")
local storage = require("brightness.storage")

local M = {}

M.size_mode = "fixed"
M.length = 28
M.margin = 1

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
    storage.load_prefs(state)
    local th = state.theme or {}
    local icon_sz = math.max(16, math.min(area.w, area.h) - 6)
    local pixels = load_widget_icon(state, icon_sz)

    local btn
    if pixels then
        btn = field {
            x = 0, y = 0, w = area.w, h = area.h,
            bg = th.button_bg or Color.rgb(0x30, 0x30, 0x30),
            bg_hover = th.button_hover or Color.rgb(0x60, 0x60, 0x60),
            bg_pressed = th.button_pressed or Color.rgb(0x40, 0x40, 0x40),
            border_radius = 4,
            image = { w = icon_sz, h = icon_sz, pixels = pixels },
            layer = 2,
        }
    else
        btn = field {
            x = 0, y = 0, w = area.w, h = area.h,
            bg = th.button_bg or Color.rgb(0x30, 0x30, 0x30),
            bg_hover = th.button_hover or Color.rgb(0x60, 0x60, 0x60),
            bg_pressed = th.button_pressed or Color.rgb(0x40, 0x40, 0x40),
            border_radius = 4,
            text = tostring(powerd.cur_pct) .. "%",
            text_size = 11,
            text_color = th.panel_fg or 0xFFFFFFFF,
            text_anchor = "center",
            text_one_line = true,
            layer = 2,
        }
    end

    return field {
        bg = 0x00000000,
        layer = 2,
        children = { btn },
    }
end

M.left_click = function(state, _x, _y)
    storage.load_prefs(state)
    return popup.build(state)
end

M.right_click = function(state, _x, _y)
    local mode = state.icon_mode or "auto"
    local m_auto = (mode == "auto") and "✓ " or "   "
    local m_dark = (mode == "dark") and "✓ " or "   "
    local m_light = (mode == "light") and "✓ " or "   "
    local wid = state.widget_id or "brightness"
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
        storage.save_icon_mode(state, mode)
        return true
    end
    return false
end

M.middle_click = function(state, _x, _y)
    storage.load_prefs(state)
    powerd.night_on = not powerd.night_on
    powerd.apply_gamma()
    storage.save_prefs(state)
    return nil
end

M.on_scroll = function(state, _x, _y, dir)
    storage.load_prefs(state)
    local step = (dir > 0) and 5 or -5
    if not powerd.call({ cmd = "step_brightness", delta = step }) then
        powerd.cur_pct = powerd.snap5(powerd.cur_pct + step)
    end
    return true
end

M.on_hotkey = function(state, name)
    storage.load_prefs(state)
    if name == "brightness_up" then
        if not powerd.call({ cmd = "step_brightness", delta = 5 }) then
            powerd.cur_pct = powerd.snap5(powerd.cur_pct + 5)
        end
        return true
    elseif name == "brightness_down" then
        if not powerd.call({ cmd = "step_brightness", delta = -5 }) then
            powerd.cur_pct = powerd.snap5(powerd.cur_pct - 5)
        end
        return true
    elseif name == "night_toggle" then
        powerd.night_on = not powerd.night_on
        powerd.apply_gamma()
        storage.save_prefs(state)
        return true
    end
    return false
end

M.tooltip = function(state, _x, _y)
    storage.load_prefs(state)
    powerd.call({ cmd = "status" })
    local lines = {
        string.format("Яркость: %d%%", powerd.cur_pct),
        powerd.night_on and string.format("Ночной свет: %d K", powerd.night_temp) or "Ночной свет: выкл",
    }
    if powerd.daemon_pid then
        local info = string.format("ns_powerd: PID %d", powerd.daemon_pid)
        if powerd.cpu_freq_mhz and powerd.cpu_freq_mhz > 0 then
            info = info .. string.format(" • %d MHz", powerd.cpu_freq_mhz)
        end
        if powerd.cpu_temp_c then
            info = info .. string.format(" • CPU %d°C", powerd.cpu_temp_c)
        end
        table.insert(lines, info)
        if powerd.inhibit_on or powerd.mpv_on then
            table.insert(lines, "Сон заблокирован: " .. (powerd.mpv_on and "mpv" or "ручной режим"))
        end
    else
        table.insert(lines, "ns_powerd: не запущен")
    end
    table.insert(lines, "Колесо: яркость • СКМ: ночной свет")
    return lines
end

return M
