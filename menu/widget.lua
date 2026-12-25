-- Виджет «Меню» (id = "0") + окно «Настройки ДЕ» (Подхватить текущую тему KDE).

local M = {}

M.layer = 1
M.alpha = 0.01
M.size_mode = "stretch"
M.length = 0
M.margin = 0
M.position = "top"

local THEME_CFG_DIR = (os.getenv("HOME") or "") .. "/.config/nsde"
local THEME_CFG_FILE = THEME_CFG_DIR .. "/theme.json"

local function load_use_kde_theme()
    local f = io.open(THEME_CFG_FILE, "r")
    if not f then
        return false
    end
    local content = f:read("*a") or ""
    f:close()
    local ok, data = pcall(json.decode, content)
    return (ok and type(data) == "table" and data.use_kde_theme == true)
end

local function save_use_kde_theme(enabled)
    fs.mkdir(THEME_CFG_DIR)
    local f = io.open(THEME_CFG_FILE, "w")
    if not f then
        return false
    end
    f:write(json.encode({ use_kde_theme = enabled == true }))
    f:close()
    return true
end

local function notify_bridge_reload_theme()
    if socket then
        local msg = json.encode({ type = "reload_theme" })
        socket:write(string.pack(">I4", #msg) .. msg)
    end
end

local function edge_radii(position, r)
    if position == "top" then
        return { tl = 0, tr = 0, br = r, bl = r }
    elseif position == "bottom" then
        return { tl = r, tr = r, br = 0, bl = 0 }
    elseif position == "left" then
        return { tl = 0, tr = r, br = r, bl = 0 }
    elseif position == "right" then
        return { tl = r, tr = 0, br = 0, bl = r }
    else
        return { tl = 0, tr = 0, br = 0, bl = 0 }
    end
end

local function current_position(state)
    local pos = state and state.panel_position or nil
    if pos == nil or pos == "" then
        pos = M.position
    end
    return pos
end

local function open_de_settings_popup(state)
    state.use_kde_theme = load_use_kde_theme()

    local th = state.theme or {}
    local fg = th.panel_fg or 0xFFFFFFFF
    local btn_bg = th.button_bg or Color.rgb(0x30, 0x34, 0x42)
    local btn_hover = th.button_hover or Color.rgb(0x46, 0x52, 0x6E)
    local btn_pressed = th.button_pressed or Color.rgb(0x28, 0x2C, 0x38)
    local accent = th.accent or Color.rgb(0x2A, 0x6A, 0xD0)
    local border = th.border or 0xFF555A72

    local pop_w = 340
    local pop_h = 138
    local sw = state.screen_total_w or 1920
    local sh = state.screen_total_h or 1080
    local px = math.floor((sw - pop_w) / 2)
    local py = math.floor((sh - pop_h) / 2)

    local checked = state.use_kde_theme == true
    local mark = checked and "✓" or ""
    local box_bg = checked and accent or btn_bg

    local title_lbl = field {
        x = 14, y = 10, w = pop_w - 28, h = 22,
        bg = 0x00000000,
        text = "Настройки ДЕ",
        text_color = fg,
        text_size = 13,
        text_anchor = "topleft",
        text_one_line = true,
    }

    local chk_box = field {
        x = 10, y = 8, w = 20, h = 20,
        bg = box_bg,
        border = border,
        border_width = 1,
        border_radius = 3,
        text = mark,
        text_color = 0xFFFFFFFF,
        text_size = 12,
        text_anchor = "center",
        text_one_line = true,
    }

    local chk_lbl = field {
        x = 38, y = 0, w = pop_w - 72, h = 36,
        bg = 0x00000000,
        text = "Подхватить текущую тему KDE",
        text_color = fg,
        text_size = 12,
        text_anchor = "topleft",
        text_one_line = true,
    }

    local row_btn = field {
        x = 14, y = 42, w = pop_w - 28, h = 36,
        bg = btn_bg,
        bg_hover = btn_hover,
        bg_pressed = btn_pressed,
        border = border,
        border_width = 1,
        border_radius = 4,
        closes_popup = false,
        on_click = function(st, _cx, _cy, btn)
            if btn == 1 then
                st.use_kde_theme = not (st.use_kde_theme == true)
                save_use_kde_theme(st.use_kde_theme)
                notify_bridge_reload_theme()
            end
        end,
        children = { chk_box, chk_lbl },
    }

    local close_btn = field {
        x = pop_w - 114, y = 90, w = 100, h = 32,
        bg = btn_bg,
        bg_hover = btn_hover,
        bg_pressed = btn_pressed,
        border = border,
        border_width = 1,
        border_radius = 4,
        text = "Закрыть",
        text_color = fg,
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
            local t = st.theme or {}
            local nfg = t.panel_fg or 0xFFFFFFFF
            local nbtn = t.button_bg or Color.rgb(0x30, 0x34, 0x42)
            local nhov = t.button_hover or Color.rgb(0x46, 0x52, 0x6E)
            local nprs = t.button_pressed or Color.rgb(0x28, 0x2C, 0x38)
            local nacc = t.accent or Color.rgb(0x2A, 0x6A, 0xD0)
            local nbrd = t.border or 0xFF555A72
            local is_on = st.use_kde_theme == true

            title_lbl.text_color = nfg
            chk_lbl.text_color = nfg
            chk_box.text = is_on and "✓" or ""
            chk_box.bg = is_on and nacc or nbtn
            chk_box.border = nbrd

            row_btn.bg = nbtn
            row_btn.bg_hover = nhov
            row_btn.bg_pressed = nprs
            row_btn.border = nbrd

            close_btn.bg = nbtn
            close_btn.bg_hover = nhov
            close_btn.bg_pressed = nprs
            close_btn.border = nbrd
            close_btn.text_color = nfg
        end,
    }
end

M.on_custom_action = function(state, msg)
    if msg == "open_de_settings" then
        return open_de_settings_popup(state)
    end
    return false
end

M.render = function(state, _area)
    if state.use_kde_theme == nil then
        state.use_kde_theme = load_use_kde_theme()
    end
    return field {
        bg = 0x00000000,
        alpha = 0.01,
        layer = 1,
        visible = true,
    }
end

M.right_click = function(state, _x, _y)
    local pos = current_position(state)
    return field {
        window_type = "popup_menu",
        window_radius = { tl = 0, tr = 0, br = 0, bl = 0 },
        item_radius = edge_radii(pos, 4),
        items = M.build_items(state),
    }
end

M.build_items = function(state)
    local items = {}
    if state.panel_locked then
        table.insert(items, { label = "Разблокировать панель", action = "toggle_panel_lock" })
    else
        table.insert(items, { label = "Заблокировать панель", action = "toggle_panel_lock" })
    end
    if state.widgets_locked then
        table.insert(items, { label = "Разблокировать виджеты", action = "toggle_widgets_lock" })
    else
        table.insert(items, { label = "Заблокировать виджеты", action = "toggle_widgets_lock" })
    end
    table.insert(items, { action = "separator" })
    table.insert(items, { label = "Настройки ДЕ...", action = "custom:0:open_de_settings" })
    return items
end

return M
