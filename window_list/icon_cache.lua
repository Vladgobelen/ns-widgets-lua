-- Локальный дисковый кэш иконок в ~/.config/nspanel/icons_cache и триггерный запрос у моста.

local M = {}

local PANEL_CFG_DIR = (os.getenv("HOME") or "") .. "/.config/nspanel"
local ICON_CACHE_DIR = PANEL_CFG_DIR .. "/icons_cache"
local ICON_MAP_FILE = ICON_CACHE_DIR .. "/index.json"

local function ensure_cache_dir()
    os.execute('mkdir -p "' .. ICON_CACHE_DIR .. '"')
end

local function file_exists(path)
    if not path or path == "" then return false end
    local f = io.open(path, "r")
    if f then
        f:close()
        return true
    end
    return false
end

local function sanitize_key(key)
    return (key:gsub("[^%w%-%._]", "_"))
end

function M.load_index()
    local f = io.open(ICON_MAP_FILE, "r")
    if not f then return {} end
    local content = f:read("*a") or ""
    f:close()
    local ok, data = pcall(json.decode, content)
    if ok and type(data) == "table" then return data end
    return {}
end

local function save_index(tbl)
    ensure_cache_dir()
    local f = io.open(ICON_MAP_FILE, "w")
    if not f then return false end
    f:write(json.encode(tbl))
    f:close()
    return true
end

function M.store_icon(state, key, src_path)
    if not key or key == "" or not src_path or src_path == "" then
        return nil
    end
    if not file_exists(src_path) then
        return nil
    end
    ensure_cache_dir()
    local dst = ICON_CACHE_DIR .. "/" .. sanitize_key(key) .. ".png"
    if src_path ~= dst then
        local inf = io.open(src_path, "rb")
        if inf then
            local data = inf:read("*a")
            inf:close()
            if data and #data > 0 then
                local outf = io.open(dst, "wb")
                if outf then
                    outf:write(data)
                    outf:close()
                end
            end
        end
    end
    if file_exists(dst) then
        if state.cached_icon_map[key] ~= dst then
            state.cached_icon_map[key] = dst
            save_index(state.cached_icon_map)
        end
        return dst
    end
    return src_path
end

function M.clear_disk_cache(state)
    state.cached_icon_map = {}
    state.requested_icons = {}
    state.icons = {}
    os.execute('rm -rf "' .. ICON_CACHE_DIR .. '"')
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

    -- 1. Пользовательская иконка
    if akey ~= "" and custom[akey] and custom[akey] ~= "" then
        return custom[akey]
    end
    if item and item.key and custom[item.key] and custom[item.key] ~= "" then
        return custom[item.key]
    end

    -- 2. Локальный кэш в ~/.config/nspanel/icons_cache
    local local_map = state.cached_icon_map or {}
    if akey ~= "" and local_map[akey] and file_exists(local_map[akey]) then
        return local_map[akey]
    end

    -- 3. Иконка открытого окна (сохраняем в ~/.config/nspanel/icons_cache при первом появлении)
    if item and item.group and item.group.windows then
        for _, w in ipairs(item.group.windows) do
            if w.icon_path and w.icon_path ~= "" and file_exists(w.icon_path) then
                if akey ~= "" then
                    return M.store_icon(state, akey, w.icon_path)
                end
                return w.icon_path
            end
        end
    end

    if item and item.icon_path and item.icon_path ~= "" and file_exists(item.icon_path) then
        if akey ~= "" then
            return M.store_icon(state, akey, item.icon_path)
        end
        return item.icon_path
    end

    -- 4. Триггер: запрашиваем у моста только при необходимости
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
