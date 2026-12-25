-- Всплывающий список окон сгруппированного приложения (по ЛКМ).

local grouping = require("window_list.grouping")
local icon_cache = require("window_list.icon_cache")
local theme = require("lib.theme")

local M = {}

function M.build(state, item, idx, sock)
    local wins = item and item.group and item.group.windows or {}
    local pop_w = 270
    local row_h = 30
    local pad = 4
    local pop_h = pad * 2 + #wins * row_h
    local icon_sz = state.icon_size or grouping.ICON_SIZE
    local gap = state.icon_gap or grouping.ICON_GAP
    local offset_along = (idx - 1) * ((icon_sz + 4) + gap)
    local c = theme.palette(state)

    local px, py = popup_pos_near_widget(state, pop_w, pop_h, offset_along)
    local children = {}
    local akey = grouping.item_app_key(item)
    local icon_pixels = icon_cache.get_pixels(state, item, akey, sock)

    for i, w in ipairs(wins) do
        local ry = pad + (i - 1) * row_h
        local win_id = w.id
        local title = (w.title and w.title ~= "") and w.title or (w.class or "Окно")
        local row_bg = w.is_active and c.accent or 0x00000000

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
            text_color = c.fg,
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
            bg_hover = c.btn_hover,
            bg_pressed = c.btn_pressed,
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

return M
