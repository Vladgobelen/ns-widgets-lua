-- Трей: иконки системного трея из nsbridge (StatusNotifierItem).
--
-- Группы приходят от моста в `{"type":"tray","data":[...]}`:
--   data[i] = {
--     dest = ":1.42",
--     path = "/org/kind/StatusNotifierItem",
--     title = "...",
--     icon_path = "..." | nil,
--     needs_attention = bool,
--     status = "Active" | "Passive" | "NeedsAttention",
--   }
--
-- Иконка: `icon_path` — готовый 64×64 PNG из кеша nsbridge.
-- `img:load(path, size)` (nstk::img) декодирует PNG, ресайзит до `size×size`,
-- кеширует по (path, size, mtime) и возвращает таблицу ARGB u32.
--
-- Рисование — декларативное: `field { image = { w, h, pixels }, x, y, w, h, bg }`.
-- Пиксели в буфер кладёт nstk (`Field::image` → `draw_argb_pixels`).
--
-- Клик: `on_click` на КАЖДОЙ иконке. `nstk::Field::handle_click` сам
-- находит Field под точкой (по слоям) и вызывает `on_click`.
--
-- Подсветка: `bg_hover` / `bg_pressed` на каждой иконке.
--
-- Ретрай: пока `items` пуст, виджет раз в 2с шлёт `{"type":"request"}`,
-- чтобы получить `tray` без переключения окна.

local M = {}

M.size_mode = "fixed"
M.margin = 1

local ICON_SIZE = 22
local ICON_GAP = 2
local MIN_LENGTH = 32
local RETRY_MS = 2000

local function log(fmt, ...)
    eprintln("[tray] " .. string.format(fmt, ...))
end

-- ---------- данные ----------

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

-- ---------- раскладка ----------

local function state_icon_size()
    local st = M._state
    return (st and st.icon_size) or ICON_SIZE
end

local function state_icon_gap()
    local st = M._state
    return (st and st.icon_gap) or ICON_GAP
end

local function icon_x(area, vertical, index)
    local size = state_icon_size()
    local gap = state_icon_gap()
    if vertical then
        return area.x + math.floor((area.w - size) / 2)
    end
    return area.x + (index - 1) * (size + gap)
end

local function icon_y(area, vertical, index)
    local size = state_icon_size()
    local gap = state_icon_gap()
    if vertical then
        return area.y + (index - 1) * (size + gap)
    end
    return area.y + math.floor((area.h - size) / 2)
end

local function index_at(state, vertical, x, y)
    if not state.items then return nil end
    local n = #state.items
    if n == 0 then return nil end
    local size = state.icon_size or ICON_SIZE
    local gap = state.icon_gap or ICON_GAP
    local step = size + gap
    local index
    if vertical then
        index = math.floor(y / step) + 1
    else
        index = math.floor(x / step) + 1
    end
    if index > n then index = n end
    if index < 1 then index = 1 end
    return index
end

-- ---------- socket ----------

M.on_socket_ready = function(state)
    if not state.icons then state.icons = {} end
    if not socket then return end

    local frames = socket:read()
    for _, frame in ipairs(frames) do
        local ok, data = pcall(json.decode, frame)
        if ok and data and data.type == "tray" then
            local new_items = data.data or {}
            if not items_equal(state.items, new_items) then
                state.items = new_items
                state.icons = {}
                apply_length(state, new_items)
            end
        end
    end
end

-- ---------- ретрай `request`, пока items пуст ----------

M.interval = RETRY_MS
M.update = function(state)
    if (not state.items or #state.items == 0) and socket then
        local msg = json.encode({ type = "request" })
        socket:write(string.pack(">I4", #msg) .. msg)
    end
end

-- ---------- click (на иконке) ----------

local function make_click_handler(item_ref)
    return function(_state, _x, _y, button)
        if not item_ref then
            return true
        end

        local btn = 1
        if button == 1 then
            btn = 1
        elseif button == 3 then
            btn = 3
        else
            return true
        end

        if socket then
            local msg = json.encode({
                type = "tray_click",
                dest = item_ref.dest,
                path = item_ref.path,
                button = btn,
                x = 0,
                y = 0,
            })
            socket:write(string.pack(">I4", #msg) .. msg)
        end
        return true
    end
end

-- ---------- render ----------

M.render = function(state, area)
    if not state.icons then state.icons = {} end
    if not state.items then state.items = {} end

    if state.icon_size == nil then state.icon_size = ICON_SIZE end
    if state.icon_gap == nil then state.icon_gap = ICON_GAP end
    if state.min_length == nil then state.min_length = MIN_LENGTH end

    local vertical = area.h > area.w
    state.vertical = vertical
    state.area = area
    M._state = state

    local size = state.icon_size
    local items = state.items or {}

    local children = {}
    for i, item in ipairs(items) do
        local btn_x = icon_x(area, vertical, i) - area.x
        local btn_y = icon_y(area, vertical, i) - area.y
        if vertical then
            if btn_y + size > area.h then break end
        else
            if btn_x + size > area.w then break end
        end

        local bg
        if item.needs_attention then
            bg = Color.rgb(0x80, 0x40, 0x20)
        elseif item.status == "Passive" then
            bg = Color.rgb(0x20, 0x20, 0x20)
        else
            bg = Color.rgb(0x38, 0x38, 0x38)
        end

        local bg_hover = Color.rgb(0x60, 0x60, 0x60)
        local bg_pressed = Color.rgb(0x40, 0x40, 0x40)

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
                text_color = 0xFFFFFFFF,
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

-- ---------- tooltip ----------

M.tooltip = function(state, x, y)
    local vertical = state.vertical or false
    if x < 0 or y < 0 then return nil end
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

-- ---------- right click (popup) ----------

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
    if pos == nil or pos == "" then pos = "top" end
    return pos
end

M.right_click = function(state, x, y)
    local vertical = state.vertical or false
    if not state.items then return nil end
    local index = index_at(state, vertical, x, y)
    if not index then return nil end
    local item = state.items[index]
    if not item then return nil end

    local pos = current_position(state)
    local items = {
        { label = "Контекстное меню", action = "context:" .. index },
        { label = "Закрыть", action = "close:" .. index },
    }

    return field {
        window_type = "popup_menu",
        window_radius = { tl = 0, tr = 0, br = 0, bl = 0 },
        item_radius = edge_radii(pos, 4),
        items = items,
    }
end

return M