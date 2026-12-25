-- Всплывающий список окон сгруппированного приложения (по ЛКМ).

local grouping = require("window_list.grouping")
local icon_cache = require("window_list.icon_cache")

local M = {}

function M.calc_item_popup_pos(state, idx, pop_w, pop_h)
    local pos = state.panel_position or "top"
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

function M.build(state, item, idx, sock)
    local wins = item and item.group and item.group.windows or {}
    local pop_w = 270
    local row_h = 30
    local pad = 4
    local pop_h = pad * 2 + #wins * row_h
    local icon_sz = state.icon_size or grouping.ICON_SIZE
    local th = state.theme or {}

    local px, py = M.calc_item_popup_pos(state, idx, pop_w, pop_h)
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

return M
