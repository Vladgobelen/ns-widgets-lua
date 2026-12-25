-- Всплывающее окно управления яркостью, ночным светом, блокировкой сна и устройствами ввода.

local hotkeys_ui = require("brightness.hotkeys_ui")
local powerd = require("brightness.powerd")
local storage = require("brightness.storage")
local theme = require("lib.theme")

local M = {}

local POPUP_W = 300

local function kind_ru(kind)
    if kind == "keyboard" then return "клавиатура"
    elseif kind == "mouse" then return "мышь"
    elseif kind == "touchpad" then return "тачпад"
    end
    return kind or ""
end

function M.build(state)
    powerd.call({ cmd = "status" })
    state.capturing_hotkey = ""
    state.pending_hk_action = nil
    state.pending_hk_combo = nil
    if not state.ignored_devices then state.ignored_devices = {} end

    local colors = theme.palette(state)

    local pad = 12
    local inner_w = POPUP_W - pad * 2
    local y = pad
    local kids = {}
    local popup_tbl
    local lbl_status

    local lbl_bright = field {
        x = pad, y = y, w = inner_w, h = 20,
        bg = 0x00000000,
        text = string.format("Яркость экрана: %d%%", powerd.cur_pct),
        text_color = colors.fg,
        text_size = 12,
        text_anchor = "topleft",
        text_one_line = true,
    }
    table.insert(kids, lbl_bright)
    y = y + 22

    local sld_bright = slider {
        x = pad, y = y, w = inner_w, h = 24,
        min = 5, max = 100, value = powerd.cur_pct, step = 5,
        orientation = "horizontal",
        fill = colors.accent,
        on_change = function(v)
            local pct = powerd.snap5(v)
            if pct ~= powerd.cur_pct then
                powerd.cur_pct = pct
                powerd.call({ cmd = "set_brightness", pct = pct })
                lbl_bright.text = string.format("Яркость экрана: %d%%", powerd.cur_pct)
            end
        end,
    }
    table.insert(kids, sld_bright)
    y = y + 30

    local night_label = powerd.night_on
        and string.format("Ночной свет: ВКЛ (%d K)", powerd.night_temp)
        or string.format("Ночной свет: ВЫКЛ (%d K)", powerd.night_temp)

    local btn_night
    btn_night = field {
        x = pad, y = y, w = inner_w, h = 26,
        bg = powerd.night_on and colors.accent or colors.btn_bg,
        bg_hover = colors.btn_hover,
        bg_pressed = colors.btn_pressed,
        border = colors.border,
        border_width = 1,
        border_radius = 5,
        text = night_label,
        text_color = powerd.night_on and 0xFFFFFFFF or colors.fg,
        text_size = 12,
        text_anchor = "center",
        text_one_line = true,
        closes_popup = false,
        on_click = function(_st, _cx, _cy, btn)
            if btn == 1 then
                powerd.night_on = not powerd.night_on
                powerd.apply_gamma()
                storage.save_prefs(state)
                btn_night.bg = powerd.night_on and colors.accent or colors.btn_bg
                btn_night.text_color = powerd.night_on and 0xFFFFFFFF or colors.fg
                btn_night.text = powerd.night_on
                    and string.format("Ночной свет: ВКЛ (%d K)", powerd.night_temp)
                    or string.format("Ночной свет: ВЫКЛ (%d K)", powerd.night_temp)
            end
        end,
    }
    table.insert(kids, btn_night)
    y = y + 30

    local sld_night = slider {
        x = pad, y = y, w = inner_w, h = 24,
        min = 2500, max = 6500, value = powerd.night_temp, step = 100,
        orientation = "horizontal",
        fill = colors.accent,
        on_change = function(v)
            local new_k = powerd.clamp(math.floor(v / 100 + 0.5) * 100, 2500, 6500)
            if new_k ~= powerd.night_temp then
                powerd.night_temp = new_k
                if powerd.night_on then
                    powerd.apply_gamma()
                end
                btn_night.text = powerd.night_on
                    and string.format("Ночной свет: ВКЛ (%d K)", powerd.night_temp)
                    or string.format("Ночной свет: ВЫКЛ (%d K)", powerd.night_temp)
            end
        end,
        on_release = function()
            storage.save_prefs(state)
        end,
    }
    table.insert(kids, sld_night)
    y = y + 30

    local btn_inhibit
    btn_inhibit = field {
        x = pad, y = y, w = inner_w, h = 26,
        bg = powerd.inhibit_on and colors.accent or colors.btn_bg,
        bg_hover = colors.btn_hover,
        bg_pressed = colors.btn_pressed,
        border = colors.border,
        border_width = 1,
        border_radius = 5,
        text = powerd.inhibit_on and "Не гасить экран: ВКЛ" or "Не гасить экран: ВЫКЛ",
        text_color = powerd.inhibit_on and 0xFFFFFFFF or colors.fg,
        text_size = 12,
        text_anchor = "center",
        text_one_line = true,
        closes_popup = false,
        on_click = function(_st, _cx, _cy, btn)
            if btn == 1 then
                local next_val = not powerd.inhibit_on
                powerd.call({ cmd = "set_inhibit", enabled = next_val })
                btn_inhibit.bg = powerd.inhibit_on and colors.accent or colors.btn_bg
                btn_inhibit.text_color = powerd.inhibit_on and 0xFFFFFFFF or colors.fg
                btn_inhibit.text = powerd.inhibit_on and "Не гасить экран: ВКЛ" or "Не гасить экран: ВЫКЛ"
            end
        end,
    }
    table.insert(kids, btn_inhibit)
    y = y + 32

    local devs = powerd.devices or {}
    if #devs > 0 then
        table.insert(kids, field {
            x = pad, y = y, w = inner_w, h = 18,
            bg = 0x00000000,
            text = "Будить экран от устройств:",
            text_color = colors.fg,
            text_size = 11,
            text_anchor = "topleft",
            text_one_line = true,
        })
        y = y + 20

        for _, dev in ipairs(devs) do
            local d_name = dev.name or ""
            local d_kind = kind_ru(dev.kind)
            local is_en = (dev.enabled ~= false) and not state.ignored_devices[d_name]

            local chk = field {
                x = 6, y = 4, w = 16, h = 16,
                bg = is_en and colors.accent or colors.btn_bg,
                border = colors.border,
                border_width = 1,
                border_radius = 3,
                text = is_en and "✓" or "",
                text_color = 0xFFFFFFFF,
                text_size = 11,
                text_anchor = "center",
                text_one_line = true,
            }

            local lbl_dev = field {
                x = 28, y = 0, w = inner_w - 34, h = 24,
                bg = 0x00000000,
                text = string.format("%s (%s)", d_name, d_kind),
                text_color = colors.fg,
                text_size = 11,
                text_anchor = "topleft",
                text_one_line = true,
            }

            local row_dev = field {
                x = pad, y = y, w = inner_w, h = 24,
                bg = colors.btn_bg,
                bg_hover = colors.btn_hover,
                bg_pressed = colors.btn_pressed,
                border = colors.border,
                border_width = 1,
                border_radius = 4,
                closes_popup = false,
                children = { chk, lbl_dev },
                on_click = function(st, _cx, _cy, btn)
                    if btn == 1 then
                        local next_en = not is_en
                        is_en = next_en
                        if not st.ignored_devices then st.ignored_devices = {} end
                        st.ignored_devices[d_name] = (not next_en) or nil
                        powerd.call({ cmd = "set_device", name = d_name, enabled = next_en })
                        storage.save_prefs(st)
                        chk.bg = next_en and colors.accent or colors.btn_bg
                        chk.text = next_en and "✓" or ""
                    end
                end,
            }
            table.insert(kids, row_dev)
            y = y + 26
        end
        y = y + 4
    end

    local refresh_hk_buttons, status_y = hotkeys_ui.append(
        state,
        kids,
        { pad = pad, inner_w = inner_w, y = y },
        colors,
        function(is_confirm, next_status_y)
            if lbl_status then lbl_status.y = next_status_y end
            if popup_tbl then
                popup_tbl.h = next_status_y + 26
            end
        end
    )

    local pop_h_compact = status_y + 26
    local px, py = popup_pos_near_widget(state, POPUP_W, pop_h_compact)

    local status_txt = powerd.daemon_pid
        and string.format("ns_powerd: PID %d", powerd.daemon_pid)
        or "ns_powerd: не запущен"
    if powerd.cpu_freq_mhz and powerd.cpu_freq_mhz > 0 then
        status_txt = status_txt .. string.format(" • %d MHz", powerd.cpu_freq_mhz)
    end
    if powerd.cpu_temp_c then
        status_txt = status_txt .. string.format(" • %d°C", powerd.cpu_temp_c)
    end

    lbl_status = field {
        x = pad, y = status_y, w = inner_w, h = 18,
        bg = 0x00000000, text = status_txt,
        text_color = powerd.daemon_pid and colors.ok_col or colors.warn_col,
        text_size = 11, text_anchor = "topleft", text_one_line = true,
    }
    table.insert(kids, lbl_status)

    popup_tbl = field {
        window_type = "popup",
        x = px, y = py, w = POPUP_W, h = pop_h_compact,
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
            lbl_bright.text = string.format("Яркость экрана: %d%%", powerd.cur_pct)
            sld_bright.value = powerd.cur_pct
            btn_night.bg = powerd.night_on and colors.accent or colors.btn_bg
            btn_night.text_color = powerd.night_on and 0xFFFFFFFF or colors.fg
            btn_night.text = powerd.night_on
                and string.format("Ночной свет: ВКЛ (%d K)", powerd.night_temp)
                or string.format("Ночной свет: ВЫКЛ (%d K)", powerd.night_temp)
            sld_night.value = powerd.night_temp
        end,
    }
    return popup_tbl
end

return M
