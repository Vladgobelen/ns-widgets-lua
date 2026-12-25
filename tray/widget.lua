-- Трей: иконки системного трея из nsbridge (StatusNotifierItem).

local M = {}

M.size_mode = "fixed"
M.margin = 1

local ICON_SIZE = 22
local ICON_GAP = 2
local MIN_LENGTH = 32

local function items_equal(a, b)
    if a == nil or b == nil then return false end
    if #a ~= #b then return false end
    for i = 1, #a do
        local x, y = a[i], b[i]
        if x.dest ~= y.dest
            or x.path ~= y.path
            or x.title ~= y.title
            or x.icon_path ~= y.icon_path
            or x.needs_attention ~= y.needs_attention
            or x.status ~= y.status then
            return false
        end
    end
    return true
end

local function compute_length(state, items)
    local size = state.icon_size or ICON_SIZE
    local gap = state.icon_gap or ICON_GAP
    local min_len = state.min_length or MIN_LENGTH
    local len = #items * (size + gap)
    if len < min_len then len = min_len end
    return len
end

local function apply_length(state, items)
    local len = compute_length(state, items)
    if state.length ~= len then
        state.length = len
        size:set_length(len)
    end
end

local function ensure_icon(state, item)
    local key = item.icon_path
    if not key or key == "" then
        return nil
    end
    local cached = state.icons[key]
    if cached ~= nil then
        return cached or nil
    end
    local pixels = img:load(key, state.icon_size or ICON_SIZE)
    if pixels then
        state.icons[key] = pixels
        return pixels
    end
    state.icons[key] = false
    return nil
end

local function index_at(state, vertical, x, y)
    if not state.items then return nil end
    local n = #state.items
    if n == 0 or x < 0 or y < 0 then return nil end
    local size = state.icon_size or ICON_SIZE
    local gap = state.icon_gap or ICON_GAP
    local step = size + gap
    local limit = n * step
    local index
    if vertical then
        if y >= limit then return nil end
        index = math.floor(y / step) + 1
    else
        if x >= limit then return nil end
        index = math.floor(x / step) + 1
    end
    if index > n or index < 1 then return nil end
    return index
end

local function send_tray_click(item, btn, rx, ry)
    if not item or not socket then return end
    local msg = json.encode({
        type = "tray_click",
        dest = item.dest,
        path = item.path,
        button = btn,
        x = rx or 0,
        y = ry or 0,
    })
    socket:write(string.pack(">I4", #msg) .. msg)
end

M.on_socket_ready = function(state)
    if not state.icons then state.icons = {} end
    if not socket then return end

    local frames = socket:read()
    for _, frame in ipairs(frames) do
        local ok, data = pcall(json.decode, frame)
        if ok and data and data.type == "tray" then
            local new_items = data.data or {}
            if not items_equal(state.items, new_items) then
                local active_paths = {}
                for _, it in ipairs(new_items) do
                    if it.icon_path and it.icon_path ~= "" then
                        active_paths[it.icon_path] = true
                    end
                end
                for k in pairs(state.icons) do
                    if not active_paths[k] then
                        state.icons[k] = nil
                    end
                end
                state.items = new_items
                apply_length(state, new_items)
            end
        end
    end
end

local function make_click_handler(item_ref)
    return function(_state, _x, _y, button)
        if not item_ref then
            return true
        end
        if button == 1 or button == 2 then
            send_tray_click(item_ref, button, 0, 0)
        end
        return true
    end
end

M.render = function(state, area)
    if not state.icons then state.icons = {} end
    if not state.items then state.items = {} end

    if state.icon_size == nil then state.icon_size = ICON_SIZE end
    if state.icon_gap == nil then state.icon_gap = ICON_GAP end
    if state.min_length == nil then state.min_length = MIN_LENGTH end

    local vertical = area.h > area.w
    state.vertical = vertical
    state.area = area

    local size = state.icon_size
    local gap = state.icon_gap
    local items = state.items or {}
    local th = state.theme or {}

    local children = {}
    for i, item in ipairs(items) do
        local btn_x = vertical and math.floor((area.w - size) / 2) or (i - 1) * (size + gap)
        local btn_y = vertical and (i - 1) * (size + gap) or math.floor((area.h - size) / 2)
        if vertical then
            if btn_y + size > area.h then break end
        else
            if btn_x + size > area.w then break end
        end

        local bg
        if item.needs_attention then
            bg = th.accent or Color.rgb(0x80, 0x40, 0x20)
        elseif item.status == "Passive" then
            bg = th.panel_bg or Color.rgb(0x20, 0x20, 0x20)
        else
            bg = th.button_bg or Color.rgb(0x38, 0x38, 0x38)
        end

        local bg_hover = th.button_hover or Color.rgb(0x60, 0x60, 0x60)
        local bg_pressed = th.button_pressed or Color.rgb(0x40, 0x40, 0x40)

        local icon = ensure_icon(state, item)
        local click_cb = make_click_handler(item)

        local child
        if icon then
            child = field {
                x = btn_x, y = btn_y, w = size, h = size,
                bg = bg,
                bg_hover = bg_hover,
                bg_pressed = bg_pressed,
                border_radius = 3,
                image = { w = size, h = size, pixels = icon },
                layer = 2,
                on_click = click_cb,
            }
        else
            local label = "?"
            if item.title and item.title ~= "" then
                label = item.title:sub(1, 1)
            end
            child = field {
                x = btn_x, y = btn_y, w = size, h = size,
                bg = bg,
                bg_hover = bg_hover,
                bg_pressed = bg_pressed,
                border_radius = 3,
                text = label,
                text_color = th.panel_fg or 0xFFFFFFFF,
                text_anchor = "center",
                text_one_line = true,
                text_fit = true,
                text_fit_padding = 2,
                layer = 2,
                on_click = click_cb,
            }
        end
        table.insert(children, child)
    end

    return field {
        bg = 0x00000000,
        children = children,
    }
end

M.tooltip = function(state, x, y)
    local vertical = state.vertical or false
    local index = index_at(state, vertical, x, y)
    if not index then return nil end
    local item = state.items[index]
    if not item then return nil end

    local lines = {}
    if item.title and item.title ~= "" then
        lines[1] = item.title
    end
    if item.status and item.status ~= "" then
        lines[#lines + 1] = "status: " .. item.status
    end
    if #lines == 0 then
        return nil
    end
    return lines
end

M.right_click = function(state, x, y, root_x, root_y)
    local vertical = state.vertical or false
    local index = index_at(state, vertical, x, y)
    if not index then return nil end
    local item = state.items[index]
    if not item then return nil end

    local pos = state.panel_position or "top"
    local wid = state.widget_id or "tray"
    local rx = root_x or 0
    local ry = root_y or 0

    local items = {
        {
            label = "Открыть",
            action = string.format("custom:%s:activate:%d:%d:%d", wid, index, rx, ry),
        },
        {
            label = "Контекстное меню",
            action = string.format("custom:%s:context:%d:%d:%d", wid, index, rx, ry),
        },
    }

    return field {
        window_type = "popup_menu",
        window_radius = { tl = 0, tr = 0, br = 0, bl = 0 },
        item_radius = edge_radii(pos, 4),
        items = items,
    }
end

M.on_custom_action = function(state, msg)
    local act, idx_s, rx_s, ry_s = msg:match("^(%a+):(%d+):([%-]?%d+):([%-]?%d+)$")
    local idx = tonumber(idx_s)
    if not act or not idx or not state.items then
        return false
    end
    local item = state.items[idx]
    if not item then
        return false
    end
    local rx = tonumber(rx_s) or 0
    local ry = tonumber(ry_s) or 0
    if act == "activate" then
        send_tray_click(item, 1, rx, ry)
        return true
    elseif act == "context" then
        send_tray_click(item, 3, rx, ry)
        return true
    end
    return false
end

return M
