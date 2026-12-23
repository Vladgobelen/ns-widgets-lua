-- Таскбар: иконки сгруппированных окон из nsbridge.

local M = {}

M.size_mode = "fixed"
M.length = 32
M.margin = 0

local ICON_SIZE = 28
local ICON_GAP = 4
local MIN_LENGTH = 32
local RETRY_MS = 2000

local PIN_FILE = os.getenv("HOME") .. "/.config/nspanel/widgets/window_list/pinned.json"

local function load_pinned()
    local f = io.open(PIN_FILE, "r")
    if not f then return {} end
    local content = f:read("*a")
    f:close()
    local ok, data = pcall(json.decode, content)
    if ok and type(data) == "table" then return data end
    return {}
end

local function save_pinned(pinned)
    local f = io.open(PIN_FILE, "w")
    if not f then return false end
    f:write(json.encode(pinned))
    f:close()
    return true
end

local function find_pinned(pinned, key)
    for i, p in ipairs(pinned) do
        if p.key == key then return i, p end
    end
    return nil, nil
end

local function item_icon_path(item)
    if item.group and item.group.windows then
        for _, w in ipairs(item.group.windows) do
            if w.icon_path and w.icon_path ~= "" then
                return w.icon_path
            end
        end
    end
    if item.icon_path and item.icon_path ~= "" then
        return item.icon_path
    end
    return nil
end

local function ensure_icon(state, item)
    local key = item.key
    local cached = state.icons[key]
    if cached ~= nil then
        return cached
    end
    local path = item_icon_path(item)
    if not path then
        state.icons[key] = false
        return false
    end
    local pixels = img:load(path, state.icon_size or ICON_SIZE)
    if pixels then
        state.icons[key] = pixels
        return pixels
    end
    state.icons[key] = false
    return false
end

local function groups_equal(a, b)
    if a == nil or b == nil then return false end
    if #a ~= #b then return false end
    for i = 1, #a do
        local x, y = a[i], b[i]
        if x.key ~= y.key
            or x.has_active ~= y.has_active
            or x.all_hidden ~= y.all_hidden then
            return false
        end
        if item_icon_path({ group = x }) ~= item_icon_path({ group = y }) then
            return false
        end
    end
    return true
end

local function build_items(state)
    local pinned = state.pinned or {}
    local groups = state.groups or {}
    local items = {}
    local seen = {}

    for _, p in ipairs(pinned) do
        local live = nil
        for _, g in ipairs(groups) do
            if g.key == p.key then live = g; break end
        end
        table.insert(items, {
            key = p.key, label = p.label or "?", group = live,
            cmd = p.cmd, icon_path = p.icon_path,
        })
        seen[p.key] = true
    end

    for _, g in ipairs(groups) do
        if not seen[g.key] then
            table.insert(items, {
                key = g.key, label = g.label or "?", group = g,
                cmd = nil, icon_path = nil,
            })
            seen[g.key] = true
        end
    end
    return items
end

local function items_equal(a, b)
    if a == nil or b == nil then return false end
    if #a ~= #b then return false end
    for i = 1, #a do
        local x, y = a[i], b[i]
        if x.key ~= y.key or x.label ~= y.label then return false end
        if (x.group == nil) ~= (y.group == nil) then return false end
        if x.group and y.group then
            if x.group.has_active ~= y.group.has_active
                or x.group.all_hidden ~= y.group.all_hidden then
                return false
            end
        end
        if item_icon_path(x) ~= item_icon_path(y) then return false end
    end
    return true
end

local function compute_length(state, items)
    local size = state.icon_size or ICON_SIZE
    local gap = state.icon_gap or ICON_GAP
    local min_len = state.min_length or MIN_LENGTH
    local n = #items
    local len
    if n == 0 then
        len = min_len
    else
        len = n * size + (n - 1) * gap
        if len < min_len then len = min_len end
    end
    return len
end

local function apply_length(state, items)
    local len = compute_length(state, items)
    if len <= 0 then len = MIN_LENGTH end
    if state.length ~= len then
        state.length = len
        size:set_length(len)
    end
end

local function state_icon_size()
    local st = M._state
    return (st and st.icon_size) or ICON_SIZE
end

local function state_icon_gap()
    local st = M._state
    return (st and st.icon_gap) or ICON_GAP
end

local function icon_main(area, vertical, index)
    local size = state_icon_size()
    local gap = state_icon_gap()
    if vertical then
        return area.y + (index - 1) * (size + gap)
    end
    return area.x + (index - 1) * (size + gap)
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

local function first_visible_window(group)
    if not group or not group.windows then return nil end
    for _, w in ipairs(group.windows) do
        if not w.is_hidden then return w end
    end
    return nil
end

local function first_window(group)
    if not group or not group.windows then return nil end
    if #group.windows > 0 then return group.windows[1] end
    return nil
end

local function current_position(state)
    local pos = state and state.panel_position or nil
    if pos == nil or pos == "" then pos = "top" end
    return pos
end

M.on_socket_ready = function(state)
    if not state.pinned then state.pinned = load_pinned() end
    if not state.icons then state.icons = {} end
    if not socket then return end

    local frames = socket:read()
    for _, frame in ipairs(frames) do
        local ok, data = pcall(json.decode, frame)
        if ok and data and data.type == "groups" then
            local new_groups = data.data or {}
            if not groups_equal(state.groups, new_groups) then
                state.groups = new_groups
                state.icons = {}
                local items = build_items(state)
                if not state.items or not items_equal(state.items, items) then
                    state.items = items
                    apply_length(state, items)
                end
            end
        end
    end
end

M.interval = RETRY_MS
M.update = function(state)
    if (not state.items or #state.items == 0) and socket then
        local msg = json.encode({ type = "request" })
        socket:write(string.pack(">I4", #msg) .. msg)
    end
end

local function make_click_handler(item_ref)
    return function(_state, _x, _y, button)
        if button ~= 1 then
            return true
        end
        if not item_ref then
            return true
        end

        if item_ref.group == nil then
            if item_ref.cmd and item_ref.cmd ~= "" then
                os.execute(item_ref.cmd .. " &")
            end
            return true
        end

        local target = first_visible_window(item_ref.group)
            or first_window(item_ref.group)
        if not target then
            return true
        end

        if socket then
            local msg = json.encode({ type = "toggle", id = target.id })
            socket:write(string.pack(">I4", #msg) .. msg)
        end
        return true
    end
end

M.render = function(state, area)
    if not state.pinned then state.pinned = load_pinned() end
    if not state.icons then state.icons = {} end
    if not state.items then state.items = build_items(state) end

    if state.icon_size == nil then state.icon_size = ICON_SIZE end
    if state.icon_gap == nil then state.icon_gap = ICON_GAP end
    if state.min_length == nil then state.min_length = MIN_LENGTH end

    local pos = current_position(state)
    local vertical = (pos == "left" or pos == "right")
    state.vertical = vertical
    state.area = area
    M._state = state

    local size = state.icon_size
    local gap = state.icon_gap
    local items = state.items or {}
    local n = #items

    local children = {}
    for i, item in ipairs(items) do
        local main = icon_main(area, vertical, i)
        local main_rel = main - (vertical and area.y or area.x)
        if vertical then
            if main_rel + size > area.h then break end
        else
            if main_rel + size > area.w then break end
        end

        local btn_x, btn_y, cell_w, cell_h
        if vertical then
            btn_x = 0
            btn_y = main_rel
            cell_w = area.w
            cell_h = size + gap
            if i == n then
                cell_h = math.max(size, area.h - btn_y)
            end
        else
            btn_x = main_rel
            btn_y = 0
            cell_w = size + gap
            cell_h = area.h
            if i == n then
                cell_w = math.max(size, area.w - btn_x)
            end
        end

        local bg
        if item.group == nil then
            bg = Color.rgb(0x18, 0x18, 0x18)
        elseif item.group.has_active then
            bg = Color.rgb(0x80, 0x80, 0x80)
        elseif item.group.all_hidden then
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
                x = btn_x, y = btn_y, w = cell_w, h = cell_h,
                bg = bg,
                bg_hover = bg_hover,
                bg_pressed = bg_pressed,
                border_radius = 3,
                image = { w = size, h = size, pixels = icon },
                layer = 2,
                on_click = click_cb,
            }
        else
            child = field {
                x = btn_x, y = btn_y, w = cell_w, h = cell_h,
                bg = bg,
                bg_hover = bg_hover,
                bg_pressed = bg_pressed,
                border_radius = 3,
                text = item.label or "?",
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

M.tooltip = function(state, x, y)
    local vertical = state.vertical or false
    if x < 0 or y < 0 then return nil end
    local index = index_at(state, vertical, x, y)
    if not index then return nil end
    local item = state.items[index]
    if not item then return nil end

    if item.group == nil then
        local lines = { item.label .. " (закрыто)" }
        if item.cmd then lines[2] = item.cmd end
        return lines
    end

    local target = nil
    for _, w in ipairs(item.group.windows or {}) do
        if not w.is_hidden and w.is_active then target = w; break end
    end
    if not target then
        for _, w in ipairs(item.group.windows or {}) do
            if not w.is_hidden then target = w; break end
        end
    end
    if not target and item.group.windows and #item.group.windows > 0 then
        target = item.group.windows[1]
    end
    if not target then return nil end

    local title = target.title or ""
    if title == "" then title = target.class or "" end
    if title == "" then title = "?" end
    local exe = target.exe_path or ""

    local lines = { title }
    if exe ~= "" then lines[2] = exe end
    return lines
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

local function group_window_ids(group)
    local ids = {}
    if not group or not group.windows then return ids end
    for _, w in ipairs(group.windows) do
        table.insert(ids, w.id)
    end
    return ids
end

M.right_click = function(state, x, y)
    local vertical = state.vertical or false
    if not state.items then return nil end
    local index = index_at(state, vertical, x, y)
    if not index then return nil end
    local item = state.items[index]
    if not item then return nil end

    local pos = current_position(state)
    local items = {}

    if item.group ~= nil then
        local ids = group_window_ids(item.group)
        if #ids > 0 then
            table.insert(items, {
                label = "Закрыть",
                action = "close_group:" .. json.encode(ids),
            })
        end
    end

    if #items > 0 then
        table.insert(items, { action = "separator" })
    end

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

    return field {
        window_type = "popup_menu",
        window_radius = { tl = 0, tr = 0, br = 0, bl = 0 },
        item_radius = edge_radii(pos, 4),
        items = items,
    }
end

return M
