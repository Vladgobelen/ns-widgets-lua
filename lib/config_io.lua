-- Общие утилиты чтения и построчной перезаписи config.lua виджета + настроек темы NSDE.

local M = {}

local THEME_CFG_DIR = (nsde_paths and nsde_paths.config_dir)
    or ((os.getenv("HOME") or "") .. "/.config/nsde")
local THEME_CFG_FILE = THEME_CFG_DIR .. "/theme.json"

function M.read_file(path)
    local f = io.open(path, "r")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end

function M.write_file(path, text)
    local tmp = path .. ".tmp"
    local f = io.open(tmp, "w")
    if not f then return false end
    local ok_write = f:write(text)
    f:flush()
    f:close()
    if not ok_write then
        os.remove(tmp)
        return false
    end
    local ok_ren = os.rename(tmp, path)
    if not ok_ren then
        os.remove(tmp)
        return false
    end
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
    if not content or content == "" then return end
    content = M.upsert_key(content, "icon_mode", '"' .. mode .. '"')
    M.write_file(cfg_path, content)
end

function M.load_use_kde_theme()
    local content = M.read_file(THEME_CFG_FILE)
    if not content then
        return false
    end
    local ok, data = pcall(json.decode, content)
    return (ok and type(data) == "table" and data.use_kde_theme == true)
end

function M.save_use_kde_theme(enabled)
    fs.mkdir(THEME_CFG_DIR)
    return M.write_file(THEME_CFG_FILE, json.encode({ use_kde_theme = enabled == true }))
end

return M
