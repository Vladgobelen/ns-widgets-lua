-- Всплывающее окно «Настройки ДЕ» (переключение темы KDE).

local config_io = require("lib.config_io")
local theme = require("lib.theme")

local M = {}

local function notify_bridge_reload_theme(state, sock_ref)
    local sock = sock_ref or (state and state.socket) or socket
    if sock then
        local msg = json.encode({ type = "reload_theme" })
        sock:write(string.pack(">I4", #msg) .. msg)
    end
end

function M.open(state, sock_ref)
    state.use_kde_theme = config_io.load_use_kde_theme()
    local c = theme.palette(state)

    local pop_w = 340
    local pop_h = 138
    local sw = state.screen_total_w or 1920
    local sh = state.screen_total_h or 1080
    local px = math.floor((sw - pop_w) / 2)
    local py = math.floor((sh - pop_h) / 2)

    local checked = state.use_kde_theme == true

    local title_lbl = field {
        x = 14, y = 10, w = pop_w - 28, h = 22,
        bg = 0x00000000,
        text = "Настройки ДЕ",
        text_color = c.fg,
        text_size = 13,
        text_anchor = "topleft",
        text_one_line = true,
    }

    local chk_box = field {
        x = 10, y = 8, w = 20, h = 20,
        bg = checked and c.accent or c.btn_bg,
        border = c.border,
        border_width = 1,
        border_radius = 3,
        text = checked and "✓" or "",
        text_color = 0xFFFFFFFF,
        text_size = 12,
        text_anchor = "center",
        text_one_line = true,
    }

    local chk_lbl = field {
        x = 38, y = 0, w = pop_w - 72, h = 36,
        bg = 0x00000000,
        text = "Подхватить текущую тему KDE",
        text_color = c.fg,
        text_size = 12,
        text_anchor = "topleft",
        text_one_line = true,
    }

    local row_btn = field {
        x = 14, y = 42, w = pop_w - 28, h = 36,
        bg = c.btn_bg,
        bg_hover = c.btn_hover,
        bg_pressed = c.btn_pressed,
        border = c.border,
        border_width = 1,
        border_radius = 4,
        closes_popup = false,
        on_click = function(st, _cx, _cy, btn)
            if btn == 1 then
                st.use_kde_theme = not (st.use_kde_theme == true)
                config_io.save_use_kde_theme(st.use_kde_theme)
                notify_bridge_reload_theme(st, sock_ref)
            end
        end,
        children = { chk_box, chk_lbl },
    }

    local close_btn = field {
        x = pop_w - 114, y = 90, w = 100, h = 32,
        bg = c.btn_bg,
        bg_hover = c.btn_hover,
        bg_pressed = c.btn_pressed,
        border = c.border,
        border_width = 1,
        border_radius = 4,
        text = "Закрыть",
        text_color = c.fg,
        text_size = 12,
        text_anchor = "center",
        text_one_line = true,
        closes_popup = true,
    }

    return field {
        window_type = "popup",
        x = px,
        y = py,
        w = pop_w,
        h = pop_h,
        children = { title_lbl, row_btn, close_btn },
        on_theme_changed = function(st)
            local nc = theme.palette(st)
            local is_on = st.use_kde_theme == true

            title_lbl.text_color = nc.fg
            chk_lbl.text_color = nc.fg
            chk_box.text = is_on and "✓" or ""
            chk_box.bg = is_on and nc.accent or nc.btn_bg
            chk_box.border = nc.border

            row_btn.bg = nc.btn_bg
            row_btn.bg_hover = nc.btn_hover
            row_btn.bg_pressed = nc.btn_pressed
            row_btn.border = nc.border

            close_btn.bg = nc.btn_bg
            close_btn.bg_hover = nc.btn_hover
            close_btn.bg_pressed = nc.btn_pressed
            close_btn.border = nc.border
            close_btn.text_color = nc.fg
        end,
    }
end

return M
