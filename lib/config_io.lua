-- Общие утилиты чтения и точечной перезаписи config.lua виджета.

local M = {}

function M.read_file(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end

function M.write_file(path, text)
    local f = io.open(path, "w")
    if not f then return false end
    f:write(text)
    f:close()
    return true
end

function M.upsert_key(src, key, val_str)
    local pat = "(" .. key .. "%s*=%s*)[^,\n}]+"
    if src:find(pat) then
        return (src:gsub(pat, "%1" .. val_str, 1))
    end
    return (src:gsub("}%s*$", "    " .. key .. " = " .. val_str .. ",\n}"))
end

function M.save_icon_mode(state, mode)
    state.icon_mode = mode
    local dir = state.widget_dir
    if not dir or dir == "" then return end
    local cfg_path = dir .. "/config.lua"
    local content = M.read_file(cfg_path)
    if not content then return end
    content = M.upsert_key(content, "icon_mode", '"' .. mode .. '"')
    M.write_file(cfg_path, content)
end

return M
