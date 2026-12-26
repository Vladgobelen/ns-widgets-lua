-- Виджет «Экран и Ночной свет»: рендер иконки, события мыши, хоткеи, тултип и отслеживание mpv.

local icons = require("lib.icons")
local popup = require("brightness.popup")
local powerd = require("brightness.powerd")
local storage = require("brightness.storage")

local M = {}

M.size_mode = "fixed"
M.length = 28
M.margin = 1

local function detect_mpv(windows)
    for _, w in ipairs(windows or {}) do
        if w.is_hidden ~= true then
            local cls = string.lower(tostring(w.class or ""))
            local inst = string.lower(tostring(w.instance or ""))
            local exe = string.lower(tostring(w.exe_path or ""))
            local akey = string.lower(tostring(w.app_key or ""))
            local title = string.lower(tostring(w.title or ""))
            if cls == "mpv"
                or inst == "mpv"
                or exe:match("/mpv$")
                or akey:match("/mpv$")
                or akey == "class:mpv"
                or title:match("%- mpv$") then
                return "mpv"
            end
        end
    end
    return nil
end

M.on_timer = function(state)
    storage.load_prefs(state)
    return powerd.on_timer_tick()
end

M.on_socket_ready = function(state)
    storage.load_prefs(state)
    if not socket then
        return
    end

    local frames = socket:read()
    for _, frame in ipairs(frames) do
        local ok, data = pcall(json.decode, frame)
        if ok and type(data) == "table" and data.type == "windows" then
            local wins = data.data or {}
            powerd.set_auto_inhibit(detect_mpv(wins))
        end
    end
end

M.render = function(state, area)
    storage.load_prefs(state)
    if not state._status_synced then
        state._status_synced = true
        powerd.call({ cmd = "status" })
        powerd.ensure_idle_daemon(timer)
    end

    local th = state.theme or {}
    local icon_sz = math.max(16, math.min(area.w, area.h) - 6)
    local pixels = icons.load(state, icon_sz)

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
    return field {
        window_type = "popup_menu",
        items = icons.icon_mode_menu(state, "brightness"),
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
    powerd.on_user_brightness_change()
    return true
end

M.on_hotkey = function(state, name)
    storage.load_prefs(state)
    if name == "brightness_up" then
        if not powerd.call({ cmd = "step_brightness", delta = 5 }) then
            powerd.cur_pct = powerd.snap5(powerd.cur_pct + 5)
        end
        powerd.on_user_brightness_change()
        return true
    elseif name == "brightness_down" then
        if not powerd.call({ cmd = "step_brightness", delta = -5 }) then
            powerd.cur_pct = powerd.snap5(powerd.cur_pct - 5)
        end
        powerd.on_user_brightness_change()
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
        if powerd.inhibit_on then
            table.insert(lines, "Сон заблокирован (ручной режим)")
        elseif powerd.auto_inhibit_reason then
            table.insert(lines, "Сон заблокирован (" .. tostring(powerd.auto_inhibit_reason) .. ")")
        end
    else
        table.insert(lines, "ns_powerd: не запущен")
    end
    table.insert(lines, "Колесо: яркость • СКМ: ночной свет")
    return lines
end

return M
