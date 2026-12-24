-- Всплывающие окна и меню виджета window_list:
-- список окон группы (ЛКМ), настройка кастомной иконки и контекстное меню (ПКМ).

local grouping = require("window_list.grouping")
local icon_cache = require("window_list.icon_cache")
local storage = require("window_list.storage")

local M = {}

local function current_position(state)
    local pos = state and state.panel_position or nil
    if pos == nil or pos == "" then pos = "top" end
    return pos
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

local function calc_popup_pos(state, idx, pop_w, pop_h)
    local pos = current_position(state)
    local icon_sz = state.icon_size or grouping.ICON_SIZE
    local gap = state.icon_gap or grouping.ICON_GAP
    local offset_along = (idx - 1) * ((icon_sz + 4) + gap)

    local wx = state.screen_x or 0
    local wy = state.screen_y or 0
    local ww = state.screen_w or 32
    local wh = state.screen_h or 32
    local sw = state.screen_total_w or 1920
    local sh = state.screen_total_h or 1080

    local px, py
    if pos == "right" then
        px = wx - pop_w - 4
        py = wy + offset_along
    elseif pos == "left" then
        px = wx + ww + 4
        py = wy + offset_along
    elseif pos == "top" then
        px = wx + offset_along
        py = wy + wh + 4
    else
        px = wx + offset_along
        py = wy - pop_h - 4
    end

    if px + pop_w > sw then px = math.max(0, sw - pop_w) end
    if py + pop_h > sh then py = math.max(0, sh - pop_h) end
    if px < 0 then px = 0 end
    if py < 0 then py = 0 end
    return px, py
end

function M.build_group_popup(state, item, idx, sock)
    local wins = item and item.group and item.group.windows or {}
    local pop_w = 270
    local row_h = 30
    local pad = 4
    local pop_h = pad * 2 + #wins * row_h
    local icon_sz = state.icon_size or grouping.ICON_SIZE
    local th = state.theme or {}

    local px, py = calc_popup_pos(state, idx, pop_w, pop_h)
    local children = {}
    local akey = grouping.item_app_key(item)
    local icon_pixels = icon_cache.get_pixels(state, item, akey, sock)

    for i, w in ipairs(wins) do
        local ry = pad + (i - 1) * row_h
        local win_id = w.id
        local title = (w.title and w.title ~= "") and w.title or (w.class or "Окно")
        local row_bg = w.is_active and (th.accent or Color.rgb(0x3A, 0x48, 0x6A)) or 0x00000000

        local row_children = {}
        local text_x = 8
        if icon_pixels then
            table.insert(row_children, field {
                x = 6,
                y = math.floor((row_h - icon_sz) / 2),
                w = icon_sz,
                h = icon_sz,
                bg = 0x00000000,
                image = { w = icon_sz, h = icon_sz, pixels = icon_pixels },
            })
            text_x = icon_sz + 12
        end

        table.insert(row_children, field {
            x = text_x,
            y = 0,
            w = pop_w - pad * 2 - text_x - 4,
            h = row_h,
            bg = 0x00000000,
            text = title,
            text_color = th.panel_fg or 0xFFFFFFFF,
            text_size = 12,
            text_anchor = "topleft",
            text_one_line = true,
        })

        table.insert(children, field {
            x = pad,
            y = ry,
            w = pop_w - pad * 2,
            h = row_h,
            bg = row_bg,
            bg_hover = th.button_hover or Color.rgb(0x4A, 0x5A, 0x82),
            bg_pressed = th.button_pressed or Color.rgb(0x32, 0x3E, 0x5C),
            border_radius = 4,
            closes_popup = true,
            children = row_children,
            on_click = function(st, _cx, _cy, btn)
                if btn == 1 and sock then
                    local msg = json.encode({ type = "activate", id = win_id })
                    sock:write(string.pack(">I4", #msg) .. msg)
                    st.open_group_key = nil
                end
            end,
        })
    end

    return field {
        window_type = "popup",
        x = px,
        y = py,
        w = pop_w,
        h = pop_h,
        children = children,
    }
end

function M.open_icon_config_popup(state, app_key, on_applied)
    local cur_path = state.custom_icons[app_key] or ""
    local draft_path = cur_path
    local th = state.theme or {}

    local pop_w = 340
    local pop_h = 132
    local px, py = calc_popup_pos(state, 1, pop_w, pop_h)

    local function apply_new_icon(new_val)
        local trimmed = (new_val or ""):match("^%s*(.-)%s*$")
        state.icons = {}
        if trimmed == "" then
            state.custom_icons[app_key] = nil
        else
            state.custom_icons[app_key] = trimmed
        end
        storage.save_custom_icons(state.custom_icons)
        if on_applied then
            on_applied()
        end
    end

    return field {
        window_type = "popup",
        x = px,
        y = py,
        w = pop_w,
        h = pop_h,
        children = {
            field {
                x = 12,
                y = 10,
                w = pop_w - 24,
                h = 20,
                bg = 0x00000000,
                text = "Иконка для: " .. app_key,
                text_color = th.panel_fg or 0xFFE2E6F0,
                text_size = 12,
                text_anchor = "topleft",
                text_one_line = true,
            },
            input {
                x = 12,
                y = 38,
                w = pop_w - 24,
                h = 30,
                value = cur_path,
                placeholder = "/путь/к/иконке.png (пусто = авто)",
                on_change = function(txt)
                    draft_path = txt
                end,
                on_submit = function(txt)
                    apply_new_icon(txt)
                end,
            },
            field {
                x = 12,
                y = 82,
                w = 148,
                h = 32,
                bg = th.accent or Color.rgb(0x36, 0x58, 0x9A),
                bg_hover = th.button_hover or Color.rgb(0x46, 0x6E, 0xBD),
                bg_pressed = th.button_pressed or Color.rgb(0x2B, 0x46, 0x7A),
                border_radius = 4,
                text = "Сохранить",
                text_color = 0xFFFFFFFF,
                text_size = 12,
                text_anchor = "center",
                text_one_line = true,
                closes_popup = true,
                on_click = function(_st, _cx, _cy, btn)
                    if btn == 1 then
                        apply_new_icon(draft_path)
                    end
                end,
            },
            field {
                x = 172,
                y = 82,
                w = 156,
                h = 32,
                bg = th.button_bg or Color.rgb(0x3A, 0x3E, 0x4E),
                bg_hover = th.button_hover or Color.rgb(0x4E, 0x54, 0x68),
                bg_pressed = th.button_pressed or Color.rgb(0x2E, 0x32, 0x40),
                border_radius = 4,
                text = "Сбросить (авто)",
                text_color = th.panel_fg or 0xFFFFFFFF,
                text_size = 12,
                text_anchor = "center",
                text_one_line = true,
                closes_popup = true,
                on_click = function(_st, _cx, _cy, btn)
                    if btn == 1 then
                        apply_new_icon("")
                    end
                end,
            },
        },
    }
end

local function group_window_ids(group)
    local ids = {}
    if not group or not group.windows then return ids end
    for _, w in ipairs(group.windows) do
        table.insert(ids, w.id)
    end
    return ids
end

function M.build_context_menu(state, item)
    local pos = current_position(state)
    local items = {}

    if item then
        local akey = grouping.item_app_key(item)
        if akey ~= "" then
            table.insert(items, {
                label = "Настроить иконку...",
                action = "custom:window_list:edit_icon:" .. akey,
            })
        end

        if item.group ~= nil then
            local ids = group_window_ids(item.group)
            if #ids > 0 then
                local close_lbl = (#ids > 1) and ("Закрыть все (" .. #ids .. ")") or "Закрыть"
                table.insert(items, {
                    label = close_lbl,
                    action = "close_group:" .. json.encode(ids),
                })
            end
        end

        if #items > 0 then
            table.insert(items, { action = "separator" })
        end
    end

    local grp_mark = state.group_windows and "✓ " or "   "
    table.insert(items, {
        label = grp_mark .. "Группировать окна",
        action = "custom:window_list:toggle_group_windows",
    })

    table.insert(items, { action = "separator" })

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

    return field {
        window_type = "popup_menu",
        window_radius = { tl = 0, tr = 0, br = 0, bl = 0 },
        item_radius = edge_radii(pos, 4),
        items = items,
    }
end

return M
