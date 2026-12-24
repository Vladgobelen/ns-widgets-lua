-- Работа с файлами конфигурации и состояния виджета window_list.

local M = {}

local PANEL_CFG_DIR = (os.getenv("HOME") or "") .. "/.config/nspanel"
local BASE_DIR = PANEL_CFG_DIR .. "/widgets/window_list"
local CFG_FILE = BASE_DIR .. "/config.lua"
local PIN_FILE = BASE_DIR .. "/pinned.json"
local ICONS_FILE = BASE_DIR .. "/custom_icons.json"

function M.load_group_setting()
    local f = io.open(CFG_FILE, "r")
    if not f then return false end
    local content = f:read("*a") or ""
    f:close()
    local val = content:match("group_windows%s*=%s*(%a+)")
    return val == "true"
end

function M.save_group_setting(enabled)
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

function M.load_custom_icons()
    local f = io.open(ICONS_FILE, "r")
    if not f then return {} end
    local content = f:read("*a") or ""
    f:close()
    local ok, data = pcall(json.decode, content)
    if ok and type(data) == "table" then return data end
    return {}
end

function M.save_custom_icons(tbl)
    local f = io.open(ICONS_FILE, "w")
    if not f then return false end
    f:write(json.encode(tbl))
    f:close()
    return true
end

function M.load_pinned()
    local f = io.open(PIN_FILE, "r")
    if not f then return {} end
    local content = f:read("*a") or ""
    f:close()
    local ok, data = pcall(json.decode, content)
    if ok and type(data) == "table" then return data end
    return {}
end

return M
