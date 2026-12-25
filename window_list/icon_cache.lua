-- Единый резолвер иконок window_list поверх кэша nsbridge и пользовательских иконок.

local M = {}

local function file_exists(path)
    if not path or path == "" then return false end
    return fs.exists(path)
end

local function sanitize_key(key)
    return (key:gsub("[^%w%-%._]", "_"))
end

local function bridge_cache_base()
    if nsde_paths and nsde_paths.icons_cache_dir and nsde_paths.icons_cache_dir ~= "" then
        return nsde_paths.icons_cache_dir
    end
    local xdg = os.getenv("XDG_CACHE_HOME")
    if xdg and xdg ~= "" then
        return xdg .. "/nsbridge/icons"
    end
    local home = os.getenv("HOME") or "/tmp"
    return home .. "/.cache/nsbridge/icons"
end

function M.bridge_icon_path(key)
    if not key or key == "" or key:sub(1, 3) == "id:" then
        return nil
    end
    local p = bridge_cache_base() .. "/" .. sanitize_key(key) .. "/icon.png"
    if file_exists(p) then
        return p
    end
    return nil
end

function M.clear_memory_cache(state)
    state.resolved_paths = {}
    state.requested_icons = {}
    state.icons = {}
end

local function request_resolve(state, sock, key)
    if not key or key == "" or key:sub(1, 3) == "id:" then
        return
    end
    if state.requested_icons[key] then
        return
    end
    state.requested_icons[key] = true
    if sock then
        local msg = json.encode({ type = "resolve_icon", key = key })
        sock:write(string.pack(">I4", #msg) .. msg)
    end
end

function M.resolve_item_path(state, item, akey, sock)
    local custom = state.custom_icons or {}

    if akey ~= "" and custom[akey] and custom[akey] ~= "" and file_exists(custom[akey]) then
        return custom[akey]
    end
    if item and item.key and custom[item.key] and custom[item.key] ~= "" and file_exists(custom[item.key]) then
        return custom[item.key]
    end

    if akey ~= "" and state.resolved_paths[akey] and file_exists(state.resolved_paths[akey]) then
        return state.resolved_paths[akey]
    end

    if item and item.group and item.group.windows then
        for _, w in ipairs(item.group.windows) do
            if w.icon_path and w.icon_path ~= "" and file_exists(w.icon_path) then
                if akey ~= "" then
                    state.resolved_paths[akey] = w.icon_path
                end
                return w.icon_path
            end
        end
    end

    if item and item.icon_path and item.icon_path ~= "" and file_exists(item.icon_path) then
        if akey ~= "" then
            state.resolved_paths[akey] = item.icon_path
        end
        return item.icon_path
    end

    local cached_in_bridge = M.bridge_icon_path(akey)
    if cached_in_bridge then
        state.resolved_paths[akey] = cached_in_bridge
        return cached_in_bridge
    end

    if akey ~= "" then
        request_resolve(state, sock, akey)
    end

    return nil
end

function M.get_pixels(state, item, akey, sock)
    local path = M.resolve_item_path(state, item, akey, sock)
    if not path or path == "" then
        return false
    end
    local sz = state.icon_size or 24
    local cache_key = path .. "@" .. tostring(sz)
    local cached = state.icons[cache_key]
    if cached ~= nil then
        return cached
    end
    local pixels = img:load(path, sz)
    if pixels then
        state.icons[cache_key] = pixels
        return pixels
    end
    state.icons[cache_key] = false
    return false
end

return M
