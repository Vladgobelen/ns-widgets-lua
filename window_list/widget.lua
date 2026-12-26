-- Виджет списка окон: точка входа, IPC-события, закрепление, DnD-фокус и тултип.

local context_menu = require("window_list.context_menu")
local group_popup = require("window_list.group_popup")
local grouping = require("window_list.grouping")
local icon_cache = require("window_list.icon_cache")
local icon_dialog = require("window_list.icon_dialog")
local pin_dialog = require("window_list.pin_dialog")
local render = require("window_list.render")
local storage = require("window_list.storage")

local M = {}

M.size_mode = "fixed"
M.length = 32
M.margin = 0

local function send_skip_taskbar(win_id, skip)
    if not socket then return end
    local payload = json.encode({
        type = "set_skip_taskbar",
        id = win_id,
        skip = skip == true,
    })
    socket:write(string.pack(">I4", #payload) .. payload)
end

local function send_activate_window(win_id)
    if not socket or not win_id then return end
    local payload = json.encode({
        type = "activate",
        id = win_id,
    })
    socket:write(string.pack(">I4", #payload) .. payload)
end

local function sync_hidden_state_to_bridge(state)
    local hidden_apps = state.hidden_apps or {}
    for _, w in ipairs(state.raw_windows or {}) do
        local akey = grouping.app_group_key(w)
        if akey ~= "" and hidden_apps[akey] == true and w.skip_taskbar ~= true then
            send_skip_taskbar(w.id, true)
        end
    end
end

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
    if not state.hidden_apps then state.hidden_apps = storage.load_hidden_apps() end
    if not state.resolved_paths then state.resolved_paths = {} end
    if not state.requested_icons then state.requested_icons = {} end
    if not state.pinned then state.pinned = storage.load_pinned() end
    if not state.icons then state.icons = {} end
end

M.on_socket_ready = function(state)
    ensure_state_init(state)
    if not socket then return end

    local frames = socket:read()
    for _, frame in ipairs(frames) do
        local ok, data = pcall(json.decode, frame)
        if ok and data then
            if data.type == "windows" then
                local new_windows = data.data or {}
                if not grouping.windows_equal(state.raw_windows, new_windows) then
                    state.raw_windows = new_windows
                    sync_hidden_state_to_bridge(state)
                    rebuild_state_items(state)
                end
            elseif data.type == "icon_resolved" then
                local key = data.key
                local path = data.icon_path
                if key and path and path ~= "" then
                    state.resolved_paths[key] = path
                    state.icons = {}
                    rebuild_state_items(state)
                end
            elseif data.type == "theme" then
                icon_cache.clear_memory_cache(state)
                rebuild_state_items(state)
            end
        end
    end
end

M.on_overlay_closed = function(state)
    state.open_group_key = nil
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
        return group_popup.build(state, item, idx, socket)
    end

    state.open_group_key = nil
    return nil
end

M.right_click = function(state, x, y)
    ensure_state_init(state)
    local pos = state.panel_position or "top"
    local vertical = (pos == "left" or pos == "right")
    if not state.items then return nil end
    local index = grouping.index_at(state, vertical, x, y)
    local item = index and state.items[index] or nil
    return context_menu.build(state, item, index)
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

    if msg == "dnd_leave" then
        state.last_dnd_slot = nil
        return false
    end

    local dnd_x_s, dnd_y_s = msg:match("^dnd_hover:(%-?%d+):(%-?%d+)$")
    if dnd_x_s and dnd_y_s then
        local dx = tonumber(dnd_x_s) or -1
        local dy = tonumber(dnd_y_s) or -1
        local pos = state.panel_position or "top"
        local vertical = (pos == "left" or pos == "right")
        local idx = grouping.index_at(state, vertical, dx, dy)
        local item = idx and state.items and state.items[idx] or nil
        if item and item.group then
            local target = grouping.first_visible_window(item.group)
                or grouping.first_window(item.group)
            local target_id = target and target.id or nil
            local slot_key = tostring(idx) .. ":" .. tostring(target_id or "")
            if target_id and state.last_dnd_slot ~= slot_key then
                state.last_dnd_slot = slot_key
                send_activate_window(target_id)
            end
        else
            state.last_dnd_slot = nil
        end
        return false
    end

    local pin_idx_s = msg:match("^pin_dialog:(%d+)$")
    if pin_idx_s then
        local idx = tonumber(pin_idx_s)
        local item = idx and state.items and state.items[idx] or nil
        if item then
            return pin_dialog.open(state, item, function()
                rebuild_state_items(state)
            end)
        end
        return false
    end

    local unpin_idx_s = msg:match("^unpin_item:(%d+)$")
    if unpin_idx_s then
        local idx = tonumber(unpin_idx_s)
        local item = idx and state.items and state.items[idx] or nil
        if item then
            local p_idx = grouping.find_pinned_index(state.pinned, item)
            if p_idx then
                table.remove(state.pinned, p_idx)
                storage.save_pinned(state.pinned)
                rebuild_state_items(state)
                return true
            end
        end
        return false
    end

    local hide_key = msg:match("^hide_app:(.+)$")
    if hide_key then
        state.hidden_apps[hide_key] = true
        storage.save_hidden_apps(state.hidden_apps)
        for _, w in ipairs(state.raw_windows or {}) do
            if grouping.app_group_key(w) == hide_key then
                send_skip_taskbar(w.id, true)
            end
        end
        rebuild_state_items(state)
        return true
    end
    local unhide_key = msg:match("^unhide_app:(.+)$")
    if unhide_key then
        state.hidden_apps[unhide_key] = nil
        storage.save_hidden_apps(state.hidden_apps)
        for _, w in ipairs(state.raw_windows or {}) do
            if grouping.app_group_key(w) == unhide_key then
                send_skip_taskbar(w.id, false)
            end
        end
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
        return icon_dialog.open(state, app_key, function()
            rebuild_state_items(state)
        end)
    end
    return false
end

M.render = function(state, area)
    ensure_state_init(state)
    return render.build_field(state, area, socket)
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
        local lines = { item.label .. " (закреплено)" }
        if item.cmd and item.cmd ~= "" then
            lines[2] = item.cmd
        end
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
