-- Отрисовка кнопок приложений/окон, индикаторов состояния и счётчиков окон для window_list.

local grouping = require("window_list.grouping")
local icon_cache = require("window_list.icon_cache")

local M = {}

local function make_click_handler(item_ref, sock)
    return function(_state, _x, _y, button)
        if button ~= 1 or not item_ref then
            return true
        end

        if item_ref.group == nil then
            if item_ref.cmd and item_ref.cmd ~= "" then
                os.execute(item_ref.cmd .. " >/dev/null 2>&1 &")
            end
            return true
        end

        local target = grouping.first_visible_window(item_ref.group)
            or grouping.first_window(item_ref.group)
        if not target then
            return true
        end

        if sock then
            local msg = json.encode({ type = "toggle", id = target.id })
            sock:write(string.pack(">I4", #msg) .. msg)
        end
        return true
    end
end

function M.build_field(state, area, sock)
    if not state.items then state.items = grouping.build_items(state) end

    if state.icon_size == nil then state.icon_size = grouping.ICON_SIZE end
    if state.icon_gap == nil then state.icon_gap = grouping.ICON_GAP end
    if state.min_length == nil then state.min_length = grouping.MIN_LENGTH end

    local pos = state.panel_position or "top"
    local vertical = (pos == "left" or pos == "right")
    state.vertical = vertical
    state.area = area

    local icon_sz = state.icon_size
    local gap = state.icon_gap
    local btn_box = icon_sz + 4
    local items = state.items or {}
    local n = #items
    local th = state.theme or {}

    local children = {}
    for i, item in ipairs(items) do
        local main_rel = (i - 1) * (btn_box + gap)
        if vertical then
            if main_rel + btn_box > area.h then break end
        else
            if main_rel + btn_box > area.w then break end
        end

        local btn_x, btn_y, cell_w, cell_h
        if vertical then
            btn_x = 0
            btn_y = main_rel
            cell_w = area.w
            cell_h = btn_box + gap
            if i == n then
                cell_h = math.max(btn_box, area.h - btn_y)
            end
        else
            btn_x = main_rel
            btn_y = 0
            cell_w = btn_box + gap
            cell_h = area.h
            if i == n then
                cell_w = math.max(btn_box, area.w - btn_x)
            end
        end

        local is_closed = (item.group == nil)
        local bg
        if is_closed then
            bg = 0x00000000
        elseif item.group.has_active then
            bg = th.accent or Color.rgb(0x80, 0x80, 0x80)
        elseif item.group.all_hidden then
            bg = th.panel_bg or Color.rgb(0x20, 0x20, 0x20)
        else
            bg = th.button_bg or Color.rgb(0x38, 0x38, 0x38)
        end

        local bg_hover = th.button_hover or Color.rgb(0x60, 0x60, 0x60)
        local bg_pressed = th.button_pressed or Color.rgb(0x40, 0x40, 0x40)

        local akey = grouping.item_app_key(item)
        local icon = icon_cache.get_pixels(state, item, akey, sock)
        local click_cb = make_click_handler(item, sock)
        local win_count = (item.group and item.group.windows) and #item.group.windows or 0

        local btn_children = {}

        -- Индикатор запущенного приложения (отсутствует у закрытых)
        if not is_closed then
            local ind_col
            if item.group.has_active then
                ind_col = 0xFFFFFFFF
            elseif item.group.all_hidden then
                ind_col = th.border or 0xFF888888
            else
                ind_col = th.accent or 0xFF6888C0
            end

            local ind_w, ind_h, ind_x, ind_y
            if vertical then
                ind_w = 2
                ind_h = math.max(8, math.floor(cell_h * 0.45))
                ind_x = (pos == "left") and 1 or (cell_w - 3)
                ind_y = math.floor((cell_h - ind_h) / 2)
            else
                ind_w = math.max(8, math.floor(cell_w * 0.45))
                ind_h = 2
                ind_x = math.floor((cell_w - ind_w) / 2)
                ind_y = (pos == "top") and 1 or (cell_h - 3)
            end

            table.insert(btn_children, field {
                x = ind_x,
                y = ind_y,
                w = ind_w,
                h = ind_h,
                bg = ind_col,
                border_radius = 1,
                layer = 3,
            })
        end

        if state.group_windows and win_count > 1 then
            table.insert(btn_children, field {
                x = cell_w - 13,
                y = cell_h - 13,
                w = 12,
                h = 12,
                bg = th.accent or Color.rgb(0x2A, 0x6A, 0xD0),
                border_radius = 3,
                text = tostring(win_count),
                text_color = 0xFFFFFFFF,
                text_size = 9,
                text_anchor = "center",
                text_one_line = true,
                layer = 3,
            })
        end

        local child
        if icon then
            child = field {
                x = btn_x, y = btn_y, w = cell_w, h = cell_h,
                bg = bg,
                bg_hover = bg_hover,
                bg_pressed = bg_pressed,
                alpha = is_closed and 0.45 or 1.0,
                border_radius = 4,
                image = { w = icon_sz, h = icon_sz, pixels = icon },
                layer = 2,
                on_click = click_cb,
                children = btn_children,
            }
        else
            child = field {
                x = btn_x, y = btn_y, w = cell_w, h = cell_h,
                bg = bg,
                bg_hover = bg_hover,
                bg_pressed = bg_pressed,
                alpha = is_closed and 0.50 or 1.0,
                border_radius = 4,
                text = item.label or "?",
                text_color = th.panel_fg or 0xFFFFFFFF,
                text_anchor = "center",
                text_one_line = true,
                text_fit = true,
                text_fit_padding = 2,
                layer = 2,
                on_click = click_cb,
                children = btn_children,
            }
        end
        table.insert(children, child)
    end

    return field {
        bg = 0x00000000,
        children = children,
    }
end

return M
