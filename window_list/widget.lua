-- Виджет списка окон: точка входа и диспетчеризация событий панели.

local grouping = require("window_list.grouping")
local icon_cache = require("window_list.icon_cache")
local popups = require("window_list.popups")
local storage = require("window_list.storage")

local M = {}

M.size_mode = "fixed"
M.length = 32
M.margin = 0

local function rebuild_state_items(state)
    local items = grouping.build_items(state)
    state.items = items
    local len = grouping.compute_length(state, items)
    if len <= 0 then len = grouping.MIN_LENGTH end
    if state.length ~= len then
        state.length = len
        size:set_length(len)
    end
end

local function ensure_state_init(state)
    if state.group_windows == nil then state.group_windows = storage.load_group_setting() end
    if not state.custom_icons then state.custom_icons = storage.load_custom_icons() end
    if not state.cached_icon_map then state.cached_icon_map = icon_cache.load_index() end
    if not state.requested_icons then state.requested_icons = {} end
    if not state.pinned then state.pinned = storage.load_pinned() end
    if not state.icons then state.icons = {} end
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

        local target = grouping.first_visible_window(item_ref.group)
            or grouping.first_window(item_ref.group)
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

M.on_socket_ready = function(state)
    ensure_state_init(state)
    if not socket then return end

    local frames = socket:read()
    for _, frame in ipairs(frames) do
        local ok, data = pcall(json.decode, frame)
        if ok and data then
            if data.type == "groups" then
                local new_groups = data.data or {}
                if not grouping.groups_equal(state.raw_groups, new_groups) then
                    state.raw_groups = new_groups
                    rebuild_state_items(state)
                end
            elseif data.type == "icon_resolved" then
                local key = data.key
                local path = data.icon_path
                if key and path and path ~= "" then
                    icon_cache.store_icon(state, key, path)
                    state.icons = {}
                    rebuild_state_items(state)
                end
            elseif data.type == "theme" then
                icon_cache.clear_disk_cache(state)
                rebuild_state_items(state)
            end
        end
    end
end

M.left_click = function(state, x, y)
    ensure_state_init(state)
    local pos = state.panel_position or "top"
    local vertical = (pos == "left" or pos == "right")
    local idx = grouping.index_at(state, vertical, x, y)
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
        return popups.build_group_popup(state, item, idx, socket)
    end

    state.open_group_key = nil
    return nil
end

M.right_click = function(state, x, y)
    ensure_state_init(state)
    local vertical = state.vertical or false
    if not state.items then return nil end
    local index = grouping.index_at(state, vertical, x, y)
    local item = index and state.items[index] or nil
    return popups.build_context_menu(state, item)
end

M.on_custom_action = function(state, msg)
    ensure_state_init(state)
    if msg == "toggle_group_windows" then
        state.group_windows = not state.group_windows
        state.open_group_key = nil
        storage.save_group_setting(state.group_windows)
        rebuild_state_items(state)
        return true
    end
    local ids_json = msg:match("^close_group:(.+)$")
    if ids_json and socket then
        local ok, ids = pcall(json.decode, ids_json)
        if ok and type(ids) == "table" then
            for _, id in ipairs(ids) do
                local payload = json.encode({ type = "close", id = id })
                socket:write(string.pack(">I4", #payload) .. payload)
            end
        end
        return true
    end
    local app_key = msg:match("^edit_icon:(.+)$")
    if app_key then
        return popups.open_icon_config_popup(state, app_key, function()
            rebuild_state_items(state)
        end)
    end
    return false
end

M.render = function(state, area)
    ensure_state_init(state)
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

        local bg
        if item.group == nil then
            bg = th.panel_bg or Color.rgb(0x18, 0x18, 0x18)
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
        local icon = icon_cache.get_pixels(state, item, akey, socket)
        local click_cb = make_click_handler(item)
        local win_count = (item.group and item.group.windows) and #item.group.windows or 0

        local btn_children = {}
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

M.tooltip = function(state, x, y)
    if state.group_windows then
        local vertical = state.vertical or false
        local idx = grouping.index_at(state, vertical, x, y)
        local item = idx and state.items[idx] or nil
        if item and item.group and item.group.windows and #item.group.windows > 1 then
            return nil
        end
    end

    local vertical = state.vertical or false
    if x < 0 or y < 0 then return nil end
    local index = grouping.index_at(state, vertical, x, y)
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

return M
