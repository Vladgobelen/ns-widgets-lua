-- Виджет «Меню» (id = "0").
--
-- ПКМ → `right_click` возвращает `field { window_type = "popup_menu", items = {...} }`.
-- Пункты — по `state.panel_locked` / `state.widgets_locked` (Runtime обновляет).
-- Клик пункта → `menu_action.toggle_panel_lock` / `toggle_widgets_lock`.
--
-- Скругления: только у кнопок меню. Окно попапа и панель — квадратные.

local M = {}

M.layer = 1
M.alpha = 0.01
M.size_mode = "stretch"
M.length = 0
M.margin = 0

-- Fallback-позиция, если Rust не положил `state.panel_position`.
M.position = "top"

-- (tl, tr, br, bl) для стороны у края экрана.
-- top:    верх квадратный, низ круглый.
-- bottom: низ квадратный, верх круглый.
-- left:   левый край квадратный, правый круглый.
-- right:  правый край квадратный, левый круглый.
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

M.render = function(state, area)
    return field {
        bg = 0x00000000,
        alpha = 0.01,
        layer = 1,
        visible = true,
    }
end

M.right_click = function(state, x, y)
    local pos = current_position(state)
    eprintln("[menu] panel_position =", tostring(pos))
    return field {
        window_type = "popup_menu",
        -- УБРАЛИ СКРУГЛЕНИЯ ОКНА: передаем нули
        window_radius = { tl = 0, tr = 0, br = 0, bl = 0 },
        -- ОСТАВИЛИ СКРУГЛЕНИЯ КНОПОК:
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
    return items
end

return M