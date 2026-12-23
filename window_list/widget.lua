-- Таскбар: иконки окон из nsbridge, пользовательские иконки и опциональная группировка.

local M = {}

M.size_mode = "fixed"
M.length = 32
M.margin = 0

local ICON_SIZE = 28
local ICON_GAP = 4
local MIN_LENGTH = 32
local RETRY_MS = 2000

local BASE_DIR = (os.getenv("HOME") or "") .. "/.config/nspanel/widgets/window_list"
local CFG_FILE = BASE_DIR .. "/config.lua"
local PIN_FILE = BASE_DIR .. "/pinned.json"
local ICONS_FILE = BASE_DIR .. "/custom_icons.json"

local function load_group_setting()
    local f = io.open(CFG_FILE, "r")
    if not f then return false end
    local content = f:read("*a") or ""
    f:close()
    local val = content:match("group_windows%s*=%s*(%a+)")
    return val == "true"
end

local function save_group_setting(enabled)
    local f = io.open(CFG_FILE, "r")
    if not f then return end
    local content = f:read("*a") or ""
    f:close()
    local str = enabled and "true" or "false"
    if content:find("group_windows%s*=") then
        content = content:gsub("(group_windows%s*=%s*)%a+", "%1" .. str)
    else
        content = content:gsub("}%s*$", "    group_windows = " .. str .. ",\n}\n")
    end
    local out = io.open(CFG_FILE, "w")
    if out then
        out:write(content)
        out:close()
    end
end

local function load_custom_icons()
    local f = io.open(ICONS_FILE, "r")
    if not f then return {} end
    local content = f:read("*a") or ""
    f:close()
    local ok, data = pcall(json.decode, content)
    if ok and type(data) == "table" then return data end
    return {}
end

local function save_custom_icons(tbl)
    local f = io.open(ICONS_FILE, "w")
    if not f then return false end
    f:write(json.encode(tbl))
    f:close()
    return true
end

local function load_pinned()
    local f = io.open(PIN_FILE, "r")
    if not f then return {} end
    local content = f:read("*a")
    f:close()
    local ok, data = pcall(json.decode, content)
    if ok and type(data) == "table" then return data end
    return {}
end

local function app_group_key(win)
    if win.exe_path and win.exe_path ~= "" then
        return win.exe_path
    elseif win.class and win.class ~= "" then
        return "class:" .. win.class
    else
        return "id:" .. tostring(win.id)
    end
end

local function item_app_key(item)
    if item and item.app_key and item.app_key ~= "" then
        return item.app_key
    end
    if item and item.group and item.group.windows and #item.group.windows > 0 then
        return app_group_key(item.group.windows[1])
    end
    return item and item.key or ""
end

local function item_icon_path(state, item)
    local custom = state and state.custom_icons or {}
    local akey = item_app_key(item)
    if akey ~= "" and custom[akey] and custom[akey] ~= "" then
        return custom[akey]
    end
    if item and item.key and custom[item.key] and custom[item.key] ~= "" then
        return custom[item.key]
    end

    if item and item.group and item.group.windows then
        for _, w in ipairs(item.group.windows) do
            if w.icon_path and w.icon_path ~= "" then
                return w.icon_path
            end
        end
    end
    if item and item.icon_path and item.icon_path ~= "" then
        return item.icon_path
    end
    return nil
end

local function ensure_icon(state, item)
    local cache_key = item_app_key(item)
    if cache_key == "" then cache_key = item.key end
    local cached = state.icons[cache_key]
    if cached ~= nil then
        return cached
    end
    local path = item_icon_path(state, item)
    if not path then
        state.icons[cache_key] = false
        return false
    end
    local pixels = img:load(path, state.icon_size or ICON_SIZE)
    if pixels then
        state.icons[cache_key] = pixels
        return pixels
    end
    state.icons[cache_key] = false
    return false
end

local function win_label(w)
    if w.class and w.class ~= "" then
        return w.class:sub(1, 1):upper()
    elseif w.title and w.title ~= "" then
        return w.title:sub(1, 1):upper()
    end
    return "?"
end

-- Когда do_group == true: объединяем окна по app_group_key.
-- Когда do_group == false: разворачиваем каждое окно в отдельную группу из 1 окна.
local function effective_groups(raw_groups, do_group)
    if not do_group then
        local single_list = {}
        for _, g in ipairs(raw_groups or {}) do
            for _, w in ipairs(g.windows or {}) do
                local akey = app_group_key(w)
                table.insert(single_list, {
                    key = "win:" .. tostring(w.id),
                    app_key = akey,
                    label = win_label(w),
                    windows = { w },
                    has_active = w.is_active == true,
                    all_hidden = w.is_hidden == true,
                })
            end
        end
        table.sort(single_list, function(a, b)
            return (a.windows[1].id or 0) < (b.windows[1].id or 0)
        end)
        return single_list
    end

    local by_app = {}
    local order = {}

    for _, g in ipairs(raw_groups or {}) do
        for _, w in ipairs(g.windows or {}) do
            local akey = app_group_key(w)
            local grp = by_app[akey]
            if not grp then
                grp = {
                    key = akey,
                    app_key = akey,
                    label = win_label(w),
                    windows = {},
                    has_active = false,
                    all_hidden = true,
                }
                by_app[akey] = grp
                table.insert(order, grp)
            end
            if w.is_active then grp.has_active = true end
            if not w.is_hidden then grp.all_hidden = false end
            table.insert(grp.windows, w)
        end
    end

    return order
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
        local wx = x.windows or {}
        local wy = y.windows or {}
        if #wx ~= #wy then return false end
        for j = 1, #wx do
            if wx[j].id ~= wy[j].id
                or wx[j].title ~= wy[j].title
                or wx[j].is_active ~= wy[j].is_active
                or wx[j].is_hidden ~= wy[j].is_hidden
                or wx[j].icon_path ~= wy[j].icon_path then
                return false
            end
        end
    end
    return true
end

local function match_pinned_groups(p, groups, used_keys)
    local matched = {}
    for _, g in ipairs(groups) do
        if not used_keys[g.key] then
            local akey = g.app_key or g.key
            if akey == p.key then
                table.insert(matched, g)
            elseif p.key and p.key:sub(1, 6) == "class:" then
                local want_cls = p.key:sub(7):lower()
                for _, w in ipairs(g.windows or {}) do
                    if w.class and w.class:lower() == want_cls then
                        table.insert(matched, g)
                        break
                    end
                end
            end
        end
    end
    return matched
end

local function build_items(state)
    local pinned = state.pinned or {}
    local groups = effective_groups(state.raw_groups, state.group_windows)
    local items = {}
    local seen = {}

    for _, p in ipairs(pinned) do
        local live_list = match_pinned_groups(p, groups, seen)
        if #live_list == 0 then
            table.insert(items, {
                key = p.key,
                app_key = p.key,
                label = p.label or "?",
                group = nil,
                cmd = p.cmd,
                icon_path = p.icon_path,
            })
        else
            for _, live in ipairs(live_list) do
                table.insert(items, {
                    key = live.key,
                    app_key = live.app_key or p.key,
                    label = p.label or live.label or "?",
                    group = live,
                    cmd = p.cmd,
                    icon_path = p.icon_path,
                })
                seen[live.key] = true
            end
        end
    end

    for _, g in ipairs(groups) do
        if not seen[g.key] then
            table.insert(items, {
                key = g.key,
                app_key = g.app_key or g.key,
                label = g.label or "?",
                group = g,
                cmd = nil,
                icon_path = nil,
            })
            seen[g.key] = true
        end
    end
    return items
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

local function index_at(state, vertical, x, y)
    if not state.items then return nil end
    local n = #state.items
    if n == 0 then return nil end
    if x < 0 or y < 0 then return nil end
    local size = state.icon_size or ICON_SIZE
    local gap = state.icon_gap or ICON_GAP
    local step = size + gap
    local index
    if vertical then
        if y >= n * step then return nil end
        index = math.floor(y / step) + 1
    else
        if x >= n * step then return nil end
        index = math.floor(x / step) + 1
    end
    if index > n or index < 1 then return nil end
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

local function rebuild_state_items(state)
    state.icons = {}
    local items = build_items(state)
    state.items = items
    apply_length(state, items)
end

local function ensure_state_init(state)
    if state.group_windows == nil then state.group_windows = load_group_setting() end
    if not state.custom_icons then state.custom_icons = load_custom_icons() end
    if not state.pinned then state.pinned = load_pinned() end
    if not state.icons then state.icons = {} end
end

local function calc_popup_pos(state, idx, pop_w, pop_h)
    local pos = current_position(state)
    local size = state.icon_size or ICON_SIZE
    local gap = state.icon_gap or ICON_GAP
    local offset_along = (idx - 1) * (size + gap)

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

local function build_group_popup(state, item, idx)
    local wins = item and item.group and item.group.windows or {}
    local pop_w = 270
    local row_h = 30
    local pad = 4
    local pop_h = pad * 2 + #wins * row_h
    local size = state.icon_size or ICON_SIZE

    local px, py = calc_popup_pos(state, idx, pop_w, pop_h)
    local children = {}
    local icon_pixels = ensure_icon(state, item)

    for i, w in ipairs(wins) do
        local ry = pad + (i - 1) * row_h
        local win_id = w.id
        local title = (w.title and w.title ~= "") and w.title or (w.class or "Окно")
        local row_bg = w.is_active and Color.rgb(0x3A, 0x48, 0x6A) or 0x00000000

        local row_children = {}
        local text_x = 8
        if icon_pixels then
            table.insert(row_children, field {
                x = 6,
                y = math.floor((row_h - 20) / 2),
                w = 20,
                h = 20,
                bg = 0x00000000,
                image = { w = size, h = size, pixels = icon_pixels },
            })
            text_x = 32
        end

        table.insert(row_children, field {
            x = text_x,
            y = 0,
            w = pop_w - pad * 2 - text_x - 4,
            h = row_h,
            bg = 0x00000000,
            text = title,
            text_color = 0xFFFFFFFF,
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
            bg_hover = Color.rgb(0x4A, 0x5A, 0x82),
            bg_pressed = Color.rgb(0x32, 0x3E, 0x5C),
            border_radius = 4,
            children = row_children,
            on_click = function(st, _cx, _cy, btn)
                if btn == 1 and socket then
                    local msg = json.encode({ type = "activate", id = win_id })
                    socket:write(string.pack(">I4", #msg) .. msg)
                    st.open_group_key = nil
                end
            end,
        })
    end

    return field {
        window_type = "popup",
        grab_pointer = false,
        x = px,
        y = py,
        w = pop_w,
        h = pop_h,
        children = children,
    }
end

M.on_socket_ready = function(state)
    ensure_state_init(state)
    if not socket then return end

    local frames = socket:read()
    for _, frame in ipairs(frames) do
        local ok, data = pcall(json.decode, frame)
        if ok and data and data.type == "groups" then
            local new_groups = data.data or {}
            if not groups_equal(state.raw_groups, new_groups) then
                state.raw_groups = new_groups
                rebuild_state_items(state)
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

-- ЛКМ по виджету: если сгруппировано и в группе > 1 окна — открыть/закрыть попап выбора
M.left_click = function(state, x, y)
    ensure_state_init(state)
    local pos = current_position(state)
    local vertical = (pos == "left" or pos == "right")
    local idx = index_at(state, vertical, x, y)
    if not idx then return nil end

    local item = state.items and state.items[idx] or nil
    if not item then return nil end

    local wins = item.group and item.group.windows or nil
    if state.group_windows and wins and #wins > 1 then
        if state.open_group_key == item.key then
            state.open_group_key = nil
            return field { window_type = "close_popup" }
        end
        state.open_group_key = item.key
        return build_group_popup(state, item, idx)
    end

    state.open_group_key = nil
    return nil
end

local function make_click_handler(item_ref)
    return function(_state, _x, _y, button)
        if button ~= 1 or not item_ref then
            return true
        end

        if item_ref.group == nil then
            if item_ref.cmd and item_ref.cmd ~= "" then
                os.execute(item_ref.cmd .. " &")
            end
            return true
        end

        local target = first_visible_window(item_ref.group) or first_window(item_ref.group)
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
    ensure_state_init(state)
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
        local main_rel = (i - 1) * (size + gap)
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
        local win_count = (item.group and item.group.windows) and #item.group.windows or 0

        local btn_children = {}
        if state.group_windows and win_count > 1 then
            table.insert(btn_children, field {
                x = cell_w - 13,
                y = cell_h - 13,
                w = 12,
                h = 12,
                bg = Color.rgb(0x2A, 0x6A, 0xD0),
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
                border_radius = 3,
                image = { w = size, h = size, pixels = icon },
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
                border_radius = 3,
                text = item.label or "?",
                text_color = 0xFFFFFFFF,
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

M.tooltip = function(state, x, y)
    if state.group_windows then
        local vertical = state.vertical or false
        local idx = index_at(state, vertical, x, y)
        local item = idx and state.items[idx] or nil
        if item and item.group and item.group.windows and #item.group.windows > 1 then
            return nil
        end
    end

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

local function open_icon_config_popup(state, app_key)
    ensure_state_init(state)
    local cur_path = state.custom_icons[app_key] or ""
    local draft_path = cur_path

    local pop_w = 340
    local pop_h = 132
    local px, py = calc_popup_pos(state, 1, pop_w, pop_h)

    local function apply_new_icon(new_val)
        local trimmed = (new_val or ""):match("^%s*(.-)%s*$")
        if trimmed == "" then
            state.custom_icons[app_key] = nil
        else
            state.custom_icons[app_key] = trimmed
        end
        save_custom_icons(state.custom_icons)
        rebuild_state_items(state)
    end

    return field {
        window_type = "popup",
        grab_pointer = false,
        x = px,
        y = py,
        w = pop_w,
        h = pop_h,
        children = {
            field {
                x = 12,
                y = 10,
                w = pop_w - 24,
                h = 20,
                bg = 0x00000000,
                text = "Иконка для: " .. app_key,
                text_color = 0xFFE2E6F0,
                text_size = 12,
                text_anchor = "topleft",
                text_one_line = true,
            },
            input {
                x = 12,
                y = 38,
                w = pop_w - 24,
                h = 30,
                value = cur_path,
                placeholder = "/путь/к/иконке.png (пусто = авто)",
                on_change = function(txt)
                    draft_path = txt
                end,
                on_submit = function(txt)
                    apply_new_icon(txt)
                end,
            },
            field {
                x = 12,
                y = 82,
                w = 148,
                h = 32,
                bg = Color.rgb(0x36, 0x58, 0x9A),
                bg_hover = Color.rgb(0x46, 0x6E, 0xBD),
                bg_pressed = Color.rgb(0x2B, 0x46, 0x7A),
                border_radius = 4,
                text = "Сохранить",
                text_color = 0xFFFFFFFF,
                text_size = 12,
                text_anchor = "center",
                text_one_line = true,
                on_click = function(_st, _cx, _cy, btn)
                    if btn == 1 then
                        apply_new_icon(draft_path)
                    end
                end,
            },
            field {
                x = 172,
                y = 82,
                w = 156,
                h = 32,
                bg = Color.rgb(0x3A, 0x3E, 0x4E),
                bg_hover = Color.rgb(0x4E, 0x54, 0x68),
                bg_pressed = Color.rgb(0x2E, 0x32, 0x40),
                border_radius = 4,
                text = "Сбросить (авто)",
                text_color = 0xFFFFFFFF,
                text_size = 12,
                text_anchor = "center",
                text_one_line = true,
                on_click = function(_st, _cx, _cy, btn)
                    if btn == 1 then
                        apply_new_icon("")
                    end
                end,
            },
        },
    }
end

M.on_custom_action = function(state, msg)
    if msg == "toggle_group_windows" then
        state.group_windows = not state.group_windows
        state.open_group_key = nil
        save_group_setting(state.group_windows)
        rebuild_state_items(state)
        return true
    end
    local app_key = msg:match("^edit_icon:(.+)$")
    if app_key then
        return open_icon_config_popup(state, app_key)
    end
    return false
end

M.right_click = function(state, x, y)
    ensure_state_init(state)
    local vertical = state.vertical or false
    if not state.items then return nil end
    local index = index_at(state, vertical, x, y)
    local item = index and state.items[index] or nil

    local pos = current_position(state)
    local items = {}

    if item then
        local akey = item_app_key(item)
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
                    action = "close_group:" .. json.encode(ids),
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

    return field {
        window_type = "popup_menu",
        window_radius = { tl = 0, tr = 0, br = 0, bl = 0 },
        item_radius = edge_radii(pos, 4),
        items = items,
    }
end

return M
