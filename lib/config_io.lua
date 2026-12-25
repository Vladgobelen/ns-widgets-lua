-- Общие утилиты чтения и построчной перезаписи config.lua виджета (с игнорированием комментариев).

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
    local lines = {}
    local replaced = false
    for line in (src .. "\n"):gmatch("(.-)\n") do
        local code, comment = line:match("^(.-)(%-%-.*)$")
        if not code then
            code = line
            comment = ""
        end
        if not replaced and code:match("^[%s]*" .. key .. "%s*=") then
            local new_code = code:gsub("^([%s]*" .. key .. "%s*=%s*)[^,}]+", "%1" .. val_str, 1)
            table.insert(lines, new_code .. comment)
            replaced = true
        else
            table.insert(lines, line)
        end
    end
    if #lines > 0 and lines[#lines] == "" then
        table.remove(lines, #lines)
    end
    local out = table.concat(lines, "\n")
    if src:sub(-1) == "\n" then
        out = out .. "\n"
    end
    if not replaced then
        out = out:gsub("}%s*$", "    " .. key .. " = " .. val_str .. ",\n}")
    end
    return out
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
