-- Общие пункты контекстного меню панели (блокировка панели/виджетов и Настройки ДЕ).

local M = {}

function M.append_panel_items(state, items, settings_wid)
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
    local target_wid = settings_wid or "0"
    table.insert(items, { label = "Настройки ДЕ...", action = "custom:" .. target_wid .. ":open_de_settings" })
    return items
end

return M
