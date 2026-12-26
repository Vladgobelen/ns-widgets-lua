-- Работа с файлами конфигурации и состояния виджета window_list.

local config_io = require("lib.config_io")

local M = {}

local PANEL_CFG_DIR = (nsde_paths and nsde_paths.panel_config_dir)
    or ((os.getenv("HOME") or "") .. "/.config/nspanel")
local BASE_DIR = PANEL_CFG_DIR .. "/widgets/window_list"
local CFG_FILE = BASE_DIR .. "/config.lua"
local PIN_FILE = BASE_DIR .. "/pinned.json"
local ICONS_FILE = BASE_DIR .. "/custom_icons.json"
local HIDDEN_FILE = BASE_DIR .. "/hidden_apps.json"

function M.load_group_setting()
    local content = config_io.read_file(CFG_FILE)
    if not content then return false end
    local val = content:match("group_windows%s*=%s*(%a+)")
    return val == "true"
end

function M.save_group_setting(enabled)
    local content = config_io.read_file(CFG_FILE)
    if not content then return end
    content = config_io.upsert_key(content, "group_windows", enabled and "true" or "false")
    config_io.write_file(CFG_FILE, content)
end

function M.load_custom_icons()
    local content = config_io.read_file(ICONS_FILE)
    if not content then return {} end
    local ok, data = pcall(json.decode, content)
    if ok and type(data) == "table" then return data end
    return {}
end

function M.save_custom_icons(tbl)
    fs.mkdir(BASE_DIR)
    return config_io.write_file(ICONS_FILE, json.encode(tbl))
end

function M.load_pinned()
    local content = config_io.read_file(PIN_FILE)
    if not content then return {} end
    local ok, data = pcall(json.decode, content)
    if ok and type(data) == "table" then return data end
    return {}
end

function M.save_pinned(list)
    fs.mkdir(BASE_DIR)
    return config_io.write_file(PIN_FILE, json.encode(list or {}))
end

function M.load_hidden_apps()
    local content = config_io.read_file(HIDDEN_FILE)
    if not content then return {} end
    local ok, data = pcall(json.decode, content)
    if ok and type(data) == "table" then return data end
    return {}
end

function M.save_hidden_apps(tbl)
    fs.mkdir(BASE_DIR)
    return config_io.write_file(HIDDEN_FILE, json.encode(tbl))
end

return M
