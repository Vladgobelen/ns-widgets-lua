-- Группировка плоского списка окон от nsbridge, объединение с закреплёнными и расчёт геометрии.

local M = {}

M.ICON_SIZE = 24
M.ICON_GAP = 4
M.MIN_LENGTH = 32

function M.app_group_key(win)
    if win.app_key and win.app_key ~= "" then
        return win.app_key
    elseif win.exe_path and win.exe_path ~= "" then
        return win.exe_path
    elseif win.class and win.class ~= "" then
        return "class:" .. win.class
    else
        return "id:" .. tostring(win.id)
    end
end

function M.item_app_key(item)
    if item and item.app_key and item.app_key ~= "" then
        return item.app_key
    end
    if item and item.group and item.group.windows and #item.group.windows > 0 then
        return M.app_group_key(item.group.windows[1])
    end
    return item and item.key or ""
end

local function win_label(w)
    if w.class and w.class ~= "" then
        return w.class:sub(1, 1):upper()
    elseif w.title and w.title ~= "" then
        return w.title:sub(1, 1):upper()
    end
    return "?"
end

local function is_window_hidden_from_taskbar(w, hidden_apps)
    if w.skip_taskbar == true then
        return true
    end
    local akey = M.app_group_key(w)
    if akey ~= "" and hidden_apps and hidden_apps[akey] == true then
        return true
    end
    return false
end

local function effective_groups(raw_windows, do_group, hidden_apps)
    if not do_group then
        local single_list = {}
        for _, w in ipairs(raw_windows or {}) do
            if not is_window_hidden_from_taskbar(w, hidden_apps) then
                local akey = M.app_group_key(w)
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

    for _, w in ipairs(raw_windows or {}) do
        if not is_window_hidden_from_taskbar(w, hidden_apps) then
            local akey = M.app_group_key(w)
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

function M.windows_equal(a, b)
    if a == nil or b == nil then return false end
    if #a ~= #b then return false end
    for i = 1, #a do
        local x, y = a[i], b[i]
        if x.id ~= y.id
            or x.app_key ~= y.app_key
            or x.title ~= y.title
            or x.class ~= y.class
            or x.exe_path ~= y.exe_path
            or x.is_active ~= y.is_active
            or x.is_hidden ~= y.is_hidden
            or x.skip_taskbar ~= y.skip_taskbar
            or x.icon_path ~= y.icon_path then
            return false
        end
    end
    return true
end

local function normalize_target(str)
    if not str or str == "" then return "" end
    local s = str:match("^%s*(.-)%s*$") or ""
    if s:sub(1, 6):lower() == "class:" then
        s = s:sub(7)
    end
    return s:lower()
end

local function group_matches_pinned(p, g)
    local target_raw = (p.match_key and p.match_key ~= "") and p.match_key or p.key
    if not target_raw or target_raw == "" then
        return false
    end

    local akey = g.app_key or g.key or ""
    if akey == target_raw then
        return true
    end

    local want = normalize_target(target_raw)
    if want == "" then
        return false
    end

    if normalize_target(akey) == want then
        return true
    end

    for _, w in ipairs(g.windows or {}) do
        if w.exe_path and w.exe_path ~= "" then
            if w.exe_path == target_raw or w.exe_path:lower() == want then
                return true
            end
            local base = w.exe_path:match("([^/]+)$") or ""
            if base:lower() == want then
                return true
            end
        end
        if w.class and w.class ~= "" and w.class:lower() == want then
            return true
        end
        if w.instance and w.instance ~= "" and w.instance:lower() == want then
            return true
        end
    end

    return false
end

local function match_pinned_groups(p, groups, used_keys)
    local matched = {}
    for _, g in ipairs(groups) do
        if not used_keys[g.key] and group_matches_pinned(p, g) then
            table.insert(matched, g)
        end
    end
    return matched
end

function M.find_pinned_index(pinned_list, item)
    if not pinned_list or not item then return nil end
    local akey = M.item_app_key(item)
    for i, p in ipairs(pinned_list) do
        if item.pinned_index == i then
            return i
        end
        if (p.key and p.key == akey) or (p.match_key and p.match_key == akey) then
            return i
        end
        if item.group and group_matches_pinned(p, item.group) then
            return i
        end
    end
    return nil
end

function M.build_items(state)
    local pinned = state.pinned or {}
    local hidden_apps = state.hidden_apps or {}
    local groups = effective_groups(state.raw_windows, state.group_windows, hidden_apps)
    local items = {}
    local seen = {}

    for p_idx, p in ipairs(pinned) do
        local target_key = (p.match_key and p.match_key ~= "") and p.match_key or p.key
        if target_key and not hidden_apps[target_key] then
            local live_list = match_pinned_groups(p, groups, seen)
            if #live_list == 0 then
                local lbl = p.label
                if not lbl or lbl == "" then
                    local base = target_key:gsub("^class:", ""):match("([^/]+)$") or target_key
                    lbl = base:sub(1, 1):upper()
                end
                table.insert(items, {
                    key = target_key,
                    app_key = target_key,
                    label = lbl,
                    group = nil,
                    cmd = p.cmd,
                    icon_path = p.icon_path,
                    pinned = true,
                    pinned_index = p_idx,
                })
            else
                for _, live in ipairs(live_list) do
                    table.insert(items, {
                        key = live.key,
                        app_key = live.app_key or target_key,
                        label = (p.label and p.label ~= "") and p.label or live.label or "?",
                        group = live,
                        cmd = p.cmd,
                        icon_path = p.icon_path,
                        pinned = true,
                        pinned_index = p_idx,
                    })
                    seen[live.key] = true
                end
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
                pinned = false,
            })
            seen[g.key] = true
        end
    end
    return items
end

function M.compute_length(state, items)
    local icon_sz = state.icon_size or M.ICON_SIZE
    local gap = state.icon_gap or M.ICON_GAP
    local min_len = state.min_length or M.MIN_LENGTH
    local n = #items
    if n == 0 then
        return min_len
    end
    local len = n * (icon_sz + 4) + (n - 1) * gap
    if len < min_len then len = min_len end
    return len
end

function M.index_at(state, vertical, x, y)
    if not state.items then return nil end
    local n = #state.items
    if n == 0 then return nil end
    if x < 0 or y < 0 then return nil end
    local icon_sz = state.icon_size or M.ICON_SIZE
    local gap = state.icon_gap or M.ICON_GAP
    local step = (icon_sz + 4) + gap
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

function M.first_visible_window(group)
    if not group or not group.windows then return nil end
    for _, w in ipairs(group.windows) do
        if not w.is_hidden then return w end
    end
    return nil
end

function M.first_window(group)
    if not group or not group.windows then return nil end
    if #group.windows > 0 then return group.windows[1] end
    return nil
end

return M
