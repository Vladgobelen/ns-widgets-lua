-- Контекстное меню (ПКМ) виджета window_list.

local grouping = require("window_list.grouping")

local M = {}

local function group_window_ids(group)
    local ids = {}
    if not group or not group.windows then return ids end
    for _, w in ipairs(group.windows) do
        table.insert(ids, w.id)
    end
    return ids
end

function M.build(state, item)
    local pos = state.panel_position or "top"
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
                    action = "custom:window_list:close_group:" .. json.encode(ids),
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
