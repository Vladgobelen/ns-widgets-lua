-- Общие пункты контекстного меню панели поверх нативного API `panel`.

local M = {}

local WIDGET_LABELS = {
    app_menu = "Меню приложений",
    window_list = "Список окон",
    tray = "Системный трей",
    volume = "Громкость",
    keyboard_layout = "Раскладка клавиатуры",
    brightness = "Яркость и ночной свет",
    clock = "Часы",
}

local function widget_label(id)
    return WIDGET_LABELS[id] or id
end

local function create_panel_submenu()
    local sides = {
        { id = "top", label = "Сверху" },
        { id = "bottom", label = "Снизу" },
        { id = "left", label = "Слева" },
        { id = "right", label = "Справа" },
    }
    local sub = {}
    for _, s in ipairs(sides) do
        table.insert(sub, {
            label = s.label,
            submenu = {
                {
                    label = "На весь экран",
                    on_click = function()
                        if panel then panel:create(s.id, false) end
                    end,
                },
                {
                    label = "В центре",
                    on_click = function()
                        if panel then panel:create(s.id, true) end
                    end,
                },
            },
        })
    end
    return sub
end

local function add_widget_submenu()
    if not panel or not panel.list_templates then
        return { { label = "Нет доступных виджетов" } }
    end
    local active_set = {}
    for _, aid in ipairs(panel.active_widgets or {}) do
        active_set[aid] = true
    end

    local sub = {}
    for _, id in ipairs(panel:list_templates() or {}) do
        if id ~= "" and not active_set[id] then
            table.insert(sub, {
                label = widget_label(id),
                on_click = function()
                    panel:add_widget(id)
                end,
            })
        end
    end
    table.sort(sub, function(a, b) return a.label < b.label end)

    if #sub == 0 then
        return { { label = "Все виджеты добавлены" } }
    end
    return sub
end

local function remove_widget_submenu()
    if not panel then
        return { { label = "Нет виджетов" } }
    end
    local sub = {}
    for _, id in ipairs(panel.active_widgets or {}) do
        if id ~= "0" and id ~= "" then
            table.insert(sub, {
                label = widget_label(id),
                on_click = function()
                    panel:remove_widget(id)
                end,
            })
        end
    end
    table.sort(sub, function(a, b) return a.label < b.label end)

    if #sub == 0 then
        return { { label = "Нет виджетов для удаления" } }
    end
    return sub
end

function M.append_panel_items(state, items, settings_wid)
    local p_locked = (panel and panel.locked ~= nil) and panel.locked or state.panel_locked
    local w_locked = (panel and panel.widgets_locked ~= nil) and panel.widgets_locked or state.widgets_locked
    local p_centered = (panel and panel.centered ~= nil) and panel.centered or state.panel_centered
    local p_autohide = (panel and panel.auto_hide ~= nil) and panel.auto_hide or state.panel_auto_hide

    table.insert(items, {
        label = p_locked and "Разблокировать панель" or "Заблокировать панель",
        on_click = function()
            if panel then panel:set_locked(not p_locked) end
        end,
    })

    table.insert(items, {
        label = w_locked and "Разблокировать виджеты" or "Заблокировать виджеты",
        on_click = function()
            if panel then panel:set_widgets_locked(not w_locked) end
        end,
    })

    if not p_locked then
        table.insert(items, {
            label = p_centered and "На весь экран" or "В центре",
            on_click = function()
                if panel then panel:set_centered(not p_centered) end
            end,
        })

        local ah_mark = p_autohide and "✓ " or "   "
        table.insert(items, {
            label = ah_mark .. "Показывать при наведении",
            on_click = function()
                if panel then panel:set_auto_hide(not p_autohide) end
            end,
        })

        table.insert(items, {
            label = "Создать новую",
            submenu = create_panel_submenu(),
        })

        table.insert(items, {
            label = "Добавить виджет",
            submenu = add_widget_submenu(),
        })

        table.insert(items, {
            label = "Убрать виджет",
            submenu = remove_widget_submenu(),
        })

        table.insert(items, {
            label = "Закрыть панель",
            on_click = function()
                if panel then panel:close() end
            end,
        })
    end

    table.insert(items, { separator = true })
    local target_wid = settings_wid or "0"
    table.insert(items, {
        label = "Настройки ДЕ...",
        on_click = function()
            if panel then panel:dispatch(target_wid, "open_de_settings") end
        end,
    })

    return items
end

return M
