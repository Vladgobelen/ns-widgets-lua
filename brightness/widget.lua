-- Виджет «Экран и Ночной свет»: яркость подсветки (шаг 5%) через /run/ns_powerd.sock,
-- цветовая температура через нативный RandR CRTC Gamma (set_color_temp), статус ns_powerd и хоткеи.

local M = {}

M.size_mode = "fixed"
M.length = 28
M.margin = 1

local SOCK_PATH = "/run/ns_powerd.sock"
local POPUP_W = 300
local POPUP_H_COMPACT = 304
local POPUP_H_CONFIRM = 334

local cur_pct = 60
local night_on = false
local night_temp = 4500
local inhibit_on = false
local mpv_on = false
local daemon_pid = nil
local cpu_temp_c = nil
local cpu_freq_mhz = nil

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function snap5(v)
    return clamp(math.floor((v + 2.5) / 5) * 5, 5, 100)
end

local function read_file(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end

local function write_file(path, text)
    local f = io.open(path, "w")
    if not f then return false end
    f:write(text)
    f:close()
    return true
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

local function powerd_call(tbl)
    if not ipc_request then return false end
    local resp = ipc_request(SOCK_PATH, json.encode(tbl))
    if not resp or resp == "" then
        daemon_pid = nil
        return false
    end
    local ok, data = pcall(json.decode, resp)
    if not ok or type(data) ~= "table" then
        daemon_pid = nil
        return false
    end
    if type(data.brightness) == "number" then
        cur_pct = snap5(data.brightness)
    end
    if type(data.inhibit) == "boolean" then
        inhibit_on = data.inhibit
    end
    if type(data.mpv) == "boolean" then
        mpv_on = data.mpv
    end
    if type(data.temp_c) == "number" then
        cpu_temp_c = data.temp_c
    else
        cpu_temp_c = nil
    end
    if type(data.freq_mhz) == "number" then
        cpu_freq_mhz = data.freq_mhz
    else
        cpu_freq_mhz = nil
    end
    if type(data.pid) == "number" then
        daemon_pid = data.pid
    else
        daemon_pid = nil
    end
    return true
end

local function apply_gamma()
    if not set_color_temp then return end
    if night_on then
        set_color_temp(math.floor(night_temp))
    else
        set_color_temp(nil)
    end
end

local function save_widget_prefs(state)
    local dir = state.widget_dir
    if not dir or dir == "" then return end
    local cfg_path = dir .. "/config.lua"
    local content = read_file(cfg_path)
    if not content then return end

    local function upsert(src, key, val_str)
        local pat = "(" .. key .. "%s*=%s*)[^,\n}]+"
        if src:find(pat) then
            return (src:gsub(pat, "%1" .. val_str, 1))
        else
            return (src:gsub("}%s*$", "    " .. key .. " = " .. val_str .. ",\n}"))
        end
    end

    content = upsert(content, "night_enabled", night_on and "true" or "false")
    content = upsert(content, "night_temp", tostring(math.floor(night_temp)))

    local hks = state.hotkeys or {}
    local hk_block = string.format(
        "hotkeys = {\n        brightness_up = %q,\n        brightness_down = %q,\n        night_toggle = %q,\n    }",
        hks.brightness_up or "",
        hks.brightness_down or "",
        hks.night_toggle or ""
    )
    if content:find("hotkeys%s*=%s*%b{}") then
        content = content:gsub("hotkeys%s*=%s*%b{}", hk_block, 1)
    else
        content = content:gsub("}%s*$", "    " .. hk_block .. ",\n}")
    end

    write_file(cfg_path, content)
end

local function load_widget_prefs(state)
    if state._prefs_loaded then return end
    state._prefs_loaded = true
    local dir = state.widget_dir
    if not dir or dir == "" then return end
    local content = read_file(dir .. "/config.lua")
    if not content then return end
    local ne = content:match("night_enabled%s*=%s*(%a+)")
    night_on = (ne == "true")
    local nt = tonumber(content:match("night_temp%s*=%s*(%d+)") or "")
    if nt and nt >= 2500 and nt <= 6500 then
        night_temp = nt
    end
    if not state.hotkeys then
        state.hotkeys = {}
    end
    for act, val in content:gmatch("([%w_]+)%s*=%s*\"([^\"]*)\"") do
        if act == "brightness_up" or act == "brightness_down" or act == "night_toggle" then
            state.hotkeys[act] = val
        end
    end
    apply_gamma()
end

local function resolve_icon_path(state)
    local dir = state.widget_dir
    local mode = state.icon_mode or "auto"
    local is_dark = (state.is_dark_theme ~= false)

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

local function hotkey_label(state, action, title)
    if state.capturing_hotkey == action then
        return title .. ": [Ctrl/Alt/Super + кл.]"
    end
    if state.pending_hk_action == action and state.pending_hk_combo ~= nil then
        local disp = (state.pending_hk_combo == "") and "сброс" or state.pending_hk_combo
        return title .. ": -> " .. disp
    end
    local combo = (state.hotkeys and state.hotkeys[action]) or ""
    if combo == "" then
        combo = "не задано"
    end
    return title .. ": " .. combo
end

local function build_popup(state)
    powerd_call({ cmd = "status" })
    state.capturing_hotkey = ""
    state.pending_hk_action = nil
    state.pending_hk_combo = nil
    state._rebind_hotkeys = false

    local th = state.theme or {}
    local is_dark = (state.is_dark_theme ~= false)
    local fg = th.panel_fg or (is_dark and 0xFFF2F4F8 or 0xFF181A20)
    local accent = th.accent or 0xFF5E81AC
    local border = th.border or (is_dark and 0xFF3E4452 or 0xFFC5CBD6)
    local btn_bg = th.button_bg or (is_dark and 0xFF2E323C or 0xFFE3E7EF)
    local btn_hover = th.button_hover or (is_dark and 0xFF3B404E or 0xFFD4DAE6)
    local btn_pressed = th.button_pressed or accent
    local ok_col = 0xFF4CAF50
    local warn_col = 0xFFE57373

    local px, py = calc_popup_pos(state, POPUP_W, POPUP_H_COMPACT)
    local pad = 12
    local inner_w = POPUP_W - pad * 2
    local y = pad
    local kids = {}
    local popup_tbl

    -- 1. Яркость экрана
    local lbl_bright = field {
        x = pad,
        y = y,
        w = inner_w,
        h = 20,
        bg = 0x00000000,
        text = string.format("Яркость экрана: %d%%", cur_pct),
        text_color = fg,
        text_size = 12,
        text_anchor = "topleft",
        text_one_line = true,
    }
    table.insert(kids, lbl_bright)
    y = y + 22

    local sld_bright = slider {
        x = pad,
        y = y,
        w = inner_w,
        h = 24,
        min = 5,
        max = 100,
        value = cur_pct,
        step = 5,
        orientation = "horizontal",
        fill = accent,
        on_change = function(v)
            local pct = snap5(v)
            if pct ~= cur_pct then
                cur_pct = pct
                powerd_call({ cmd = "set_brightness", pct = pct })
                lbl_bright.text = string.format("Яркость экрана: %d%%", cur_pct)
            end
        end,
    }
    table.insert(kids, sld_bright)
    y = y + 30

    -- 2. Ночной свет (цветовая температура)
    local night_label = night_on
        and string.format("Ночной свет: ВКЛ (%d K)", night_temp)
        or string.format("Ночной свет: ВЫКЛ (%d K)", night_temp)

    local btn_night
    btn_night = field {
        x = pad,
        y = y,
        w = inner_w,
        h = 26,
        bg = night_on and accent or btn_bg,
        bg_hover = btn_hover,
        bg_pressed = btn_pressed,
        border = border,
        border_width = 1,
        border_radius = 5,
        text = night_label,
        text_color = night_on and 0xFFFFFFFF or fg,
        text_size = 12,
        text_anchor = "center",
        text_one_line = true,
        closes_popup = false,
        on_click = function(_st, _cx, _cy, btn)
            if btn == 1 then
                night_on = not night_on
                apply_gamma()
                save_widget_prefs(state)
                btn_night.bg = night_on and accent or btn_bg
                btn_night.text_color = night_on and 0xFFFFFFFF or fg
                btn_night.text = night_on
                    and string.format("Ночной свет: ВКЛ (%d K)", night_temp)
                    or string.format("Ночной свет: ВЫКЛ (%d K)", night_temp)
            end
        end,
    }
    table.insert(kids, btn_night)
    y = y + 30

    local sld_night = slider {
        x = pad,
        y = y,
        w = inner_w,
        h = 24,
        min = 2500,
        max = 6500,
        value = night_temp,
        step = 100,
        orientation = "horizontal",
        fill = accent,
        on_change = function(v)
            local new_k = clamp(math.floor(v / 100 + 0.5) * 100, 2500, 6500)
            if new_k ~= night_temp then
                night_temp = new_k
                if night_on then
                    apply_gamma()
                end
                btn_night.text = night_on
                    and string.format("Ночной свет: ВКЛ (%d K)", night_temp)
                    or string.format("Ночной свет: ВЫКЛ (%d K)", night_temp)
            end
        end,
        on_release = function()
            save_widget_prefs(state)
        end,
    }
    table.insert(kids, sld_night)
    y = y + 30

    -- 3. Режим «Не гасить экран»
    local btn_inhibit
    btn_inhibit = field {
        x = pad,
        y = y,
        w = inner_w,
        h = 26,
        bg = inhibit_on and accent or btn_bg,
        bg_hover = btn_hover,
        bg_pressed = btn_pressed,
        border = border,
        border_width = 1,
        border_radius = 5,
        text = inhibit_on and "Не гасить экран: ВКЛ" or "Не гасить экран: ВЫКЛ",
        text_color = inhibit_on and 0xFFFFFFFF or fg,
        text_size = 12,
        text_anchor = "center",
        text_one_line = true,
        closes_popup = false,
        on_click = function(_st, _cx, _cy, btn)
            if btn == 1 then
                local next_val = not inhibit_on
                powerd_call({ cmd = "set_inhibit", enabled = next_val })
                btn_inhibit.bg = inhibit_on and accent or btn_bg
                btn_inhibit.text_color = inhibit_on and 0xFFFFFFFF or fg
                btn_inhibit.text = inhibit_on and "Не гасить экран: ВКЛ" or "Не гасить экран: ВЫКЛ"
            end
        end,
    }
    table.insert(kids, btn_inhibit)
    y = y + 32

    -- 4. Настройка горячих клавиш
    table.insert(kids, field {
        x = pad,
        y = y,
        w = inner_w,
        h = 18,
        bg = 0x00000000,
        text = "Горячие клавиши (ПКМ — очистить):",
        text_color = fg,
        text_size = 11,
        text_anchor = "topleft",
        text_one_line = true,
    })
    y = y + 20

    local hk_btns = {}
    local hk_defs = {
        { action = "brightness_up", title = "Яркость (+5%)" },
        { action = "brightness_down", title = "Яркость (-5%)" },
        { action = "night_toggle", title = "Ночной свет" },
    }

    local confirm_y = y + #hk_defs * 28
    local status_compact_y = confirm_y + 2
    local status_confirm_y = confirm_y + 30

    local lbl_confirm
    local btn_apply
    local btn_cancel
    local lbl_status

    local function sync_dynamic_controls()
        eprintln(
            "[HK-DEBUG:LUA] sync_dynamic_controls cur_pct=" .. tostring(cur_pct)
            .. " old_sld=" .. tostring(sld_bright.value)
            .. " night_on=" .. tostring(night_on)
            .. " night_temp=" .. tostring(night_temp)
        )
        lbl_bright.text = string.format("Яркость экрана: %d%%", cur_pct)
        sld_bright.value = cur_pct

        btn_night.bg = night_on and accent or btn_bg
        btn_night.text_color = night_on and 0xFFFFFFFF or fg
        btn_night.text = night_on
            and string.format("Ночной свет: ВКЛ (%d K)", night_temp)
            or string.format("Ночной свет: ВЫКЛ (%d K)", night_temp)
        sld_night.value = night_temp
    end

    local function refresh_hk_buttons()
        for _, item in ipairs(hk_defs) do
            local b = hk_btns[item.action]
            local active_cap = (state.capturing_hotkey == item.action)
            local active_pend = (state.pending_hk_action == item.action)
            b.bg = (active_cap or active_pend) and accent or btn_bg
            b.text_color = (active_cap or active_pend) and 0xFFFFFFFF or fg
            b.text = hotkey_label(state, item.action, item.title)
        end

        local has_pending = (state.pending_hk_action ~= nil and state.pending_hk_combo ~= nil)
        lbl_confirm.visible = has_pending
        btn_apply.visible = has_pending
        btn_cancel.visible = has_pending
        if has_pending then
            local disp = (state.pending_hk_combo == "") and "сброс" or state.pending_hk_combo
            lbl_confirm.text = "Сохранить: " .. disp .. "?"
            lbl_status.y = status_confirm_y
            if popup_tbl then popup_tbl.h = POPUP_H_CONFIRM end
        else
            lbl_status.y = status_compact_y
            if popup_tbl then popup_tbl.h = POPUP_H_COMPACT end
        end
    end

    for _, item in ipairs(hk_defs) do
        local act = item.action
        local b = field {
            x = pad,
            y = y,
            w = inner_w,
            h = 24,
            bg = btn_bg,
            bg_hover = btn_hover,
            bg_pressed = btn_pressed,
            border = border,
            border_width = 1,
            border_radius = 4,
            text = hotkey_label(state, act, item.title),
            text_color = fg,
            text_size = 11,
            text_anchor = "center",
            text_one_line = true,
            closes_popup = false,
            on_click = function(st, _cx, _cy, btn)
                if btn == 1 then
                    st.pending_hk_action = nil
                    st.pending_hk_combo = nil
                    st.capturing_hotkey = (st.capturing_hotkey == act) and "" or act
                    refresh_hk_buttons()
                elseif btn == 3 then
                    st.capturing_hotkey = ""
                    st.pending_hk_action = act
                    st.pending_hk_combo = ""
                    refresh_hk_buttons()
                end
            end,
        }
        hk_btns[act] = b
        table.insert(kids, b)
        y = y + 28
    end

    lbl_confirm = field {
        x = pad,
        y = confirm_y,
        w = inner_w - 136,
        h = 24,
        bg = 0x00000000,
        text = "",
        text_color = fg,
        text_size = 11,
        text_anchor = "topleft",
        text_one_line = true,
        visible = false,
    }
    table.insert(kids, lbl_confirm)

    btn_apply = field {
        x = pad + inner_w - 132,
        y = confirm_y,
        w = 70,
        h = 24,
        bg = ok_col,
        bg_hover = ok_col,
        bg_pressed = ok_col,
        border_radius = 4,
        text = "Применить",
        text_color = 0xFFFFFFFF,
        text_size = 11,
        text_anchor = "center",
        text_one_line = true,
        closes_popup = false,
        visible = false,
        on_click = function(st, _cx, _cy, btn)
            if btn == 1 and st.pending_hk_action and st.pending_hk_combo ~= nil then
                if not st.hotkeys then st.hotkeys = {} end
                st.hotkeys[st.pending_hk_action] = st.pending_hk_combo
                st.pending_hk_action = nil
                st.pending_hk_combo = nil
                st._rebind_hotkeys = true
                save_widget_prefs(st)
                refresh_hk_buttons()
            end
        end,
    }
    table.insert(kids, btn_apply)

    btn_cancel = field {
        x = pad + inner_w - 58,
        y = confirm_y,
        w = 58,
        h = 24,
        bg = btn_bg,
        bg_hover = btn_hover,
        bg_pressed = btn_pressed,
        border = border,
        border_width = 1,
        border_radius = 4,
        text = "Отмена",
        text_color = fg,
        text_size = 11,
        text_anchor = "center",
        text_one_line = true,
        closes_popup = false,
        visible = false,
        on_click = function(st, _cx, _cy, btn)
            if btn == 1 then
                st.pending_hk_action = nil
                st.pending_hk_combo = nil
                refresh_hk_buttons()
            end
        end,
    }
    table.insert(kids, btn_cancel)

    -- 5. Статус демона ns_powerd
    local status_txt = daemon_pid
        and string.format("ns_powerd: PID %d", daemon_pid)
        or "ns_powerd: не запущен"
    if cpu_freq_mhz and cpu_freq_mhz > 0 then
        status_txt = status_txt .. string.format(" • %d MHz", cpu_freq_mhz)
    end
    if cpu_temp_c then
        status_txt = status_txt .. string.format(" • %d°C", cpu_temp_c)
    end

    lbl_status = field {
        x = pad,
        y = status_compact_y,
        w = inner_w,
        h = 18,
        bg = 0x00000000,
        text = status_txt,
        text_color = daemon_pid and ok_col or warn_col,
        text_size = 11,
        text_anchor = "topleft",
        text_one_line = true,
    }
    table.insert(kids, lbl_status)

    popup_tbl = field {
        window_type = "popup",
        x = px,
        y = py,
        w = POPUP_W,
        h = POPUP_H_COMPACT,
        clamp_to_screen = true,
        children = kids,
        on_hotkey_captured = function(st, act, combo)
            if combo ~= nil then
                st.pending_hk_action = act
                st.pending_hk_combo = combo
            end
            refresh_hk_buttons()
        end,
        on_sync = function()
            sync_dynamic_controls()
        end,
    }
    return popup_tbl
end

M.render = function(state, area)
    load_widget_prefs(state)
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
            text = tostring(cur_pct) .. "%",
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
    load_widget_prefs(state)
    return build_popup(state)
end

M.middle_click = function(state, _x, _y)
    load_widget_prefs(state)
    night_on = not night_on
    apply_gamma()
    save_widget_prefs(state)
    return nil
end

M.on_scroll = function(state, _x, _y, dir)
    load_widget_prefs(state)
    local step = (dir > 0) and 5 or -5
    if not powerd_call({ cmd = "step_brightness", delta = step }) then
        cur_pct = snap5(cur_pct + step)
    end
    return true
end

M.on_hotkey = function(state, name)
    eprintln("[HK-DEBUG:LUA] M.on_hotkey name=" .. tostring(name) .. " before cur_pct=" .. tostring(cur_pct))
    load_widget_prefs(state)
    if name == "brightness_up" then
        if not powerd_call({ cmd = "step_brightness", delta = 5 }) then
            cur_pct = snap5(cur_pct + 5)
        end
        eprintln("[HK-DEBUG:LUA] M.on_hotkey after up cur_pct=" .. tostring(cur_pct))
        return true
    elseif name == "brightness_down" then
        if not powerd_call({ cmd = "step_brightness", delta = -5 }) then
            cur_pct = snap5(cur_pct - 5)
        end
        eprintln("[HK-DEBUG:LUA] M.on_hotkey after down cur_pct=" .. tostring(cur_pct))
        return true
    elseif name == "night_toggle" then
        night_on = not night_on
        apply_gamma()
        save_widget_prefs(state)
        return true
    end
    return false
end

M.tooltip = function(state, _x, _y)
    load_widget_prefs(state)
    powerd_call({ cmd = "status" })
    local lines = {
        string.format("Яркость: %d%%", cur_pct),
        night_on and string.format("Ночной свет: %d K", night_temp) or "Ночной свет: выкл",
    }
    if daemon_pid then
        local info = string.format("ns_powerd: PID %d", daemon_pid)
        if cpu_freq_mhz and cpu_freq_mhz > 0 then
            info = info .. string.format(" • %d MHz", cpu_freq_mhz)
        end
        if cpu_temp_c then
            info = info .. string.format(" • CPU %d°C", cpu_temp_c)
        end
        table.insert(lines, info)
        if inhibit_on or mpv_on then
            table.insert(lines, "Сон заблокирован: " .. (mpv_on and "mpv" or "ручной режим"))
        end
    else
        table.insert(lines, "ns_powerd: не запущен")
    end
    table.insert(lines, "Колесо: яркость • СКМ: ночной свет")
    return lines
end

return M
