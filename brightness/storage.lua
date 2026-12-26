-- Чтение и сохранение настроек виджета brightness в prefs.json (без перезаписи config.lua).

local config_io = require("lib.config_io")
local powerd = require("brightness.powerd")

local M = {}

M.save_icon_mode = config_io.save_icon_mode

local function prefs_path(state)
    local dir = state and state.widget_dir
    if not dir or dir == "" then
        return nil
    end
    return dir .. "/prefs.json"
end

function M.save_prefs(state)
    local path = prefs_path(state)
    if not path then return end

    local hks = state.hotkeys or {}
    local ignored_list = {}
    for name, is_ignored in pairs(state.ignored_devices or {}) do
        if is_ignored then
            table.insert(ignored_list, name)
        end
    end
    table.sort(ignored_list)

    local payload = {
        night_enabled = powerd.night_on == true,
        night_temp = math.floor(powerd.night_temp or 4500),
        hotkeys = {
            brightness_up = hks.brightness_up or "",
            brightness_down = hks.brightness_down or "",
            night_toggle = hks.night_toggle or "",
        },
        ignored_devices = ignored_list,
    }

    config_io.write_file(path, json.encode(payload))
end

local function load_legacy_from_config(state, dir)
    local content = config_io.read_file(dir .. "/config.lua")
    if not content then return end

    local ne = content:match("night_enabled%s*=%s*(%a+)")
    powerd.night_on = (ne == "true")

    local nt = tonumber(content:match("night_temp%s*=%s*(%d+)") or "")
    if nt and nt >= 2500 and nt <= 6500 then
        powerd.night_temp = nt
    end

    if not state.hotkeys then
        state.hotkeys = {}
    end
    for act, val in content:gmatch("([%w_]+)%s*=%s*\"([^\"]*)\"") do
        if act == "brightness_up" or act == "brightness_down" or act == "night_toggle" then
            state.hotkeys[act] = val
        end
    end

    state.ignored_devices = {}
    local ign_body = content:match("ignored_devices%s*=%s*(%b{})")
    if ign_body then
        for dev_name in ign_body:gmatch("\"([^\"]+)\"") do
            state.ignored_devices[dev_name] = true
        end
    end
end

function M.load_prefs(state)
    if state._prefs_loaded then return end
    state._prefs_loaded = true

    local dir = state and state.widget_dir
    if not dir or dir == "" then return end

    local p_file = dir .. "/prefs.json"
    local raw = config_io.read_file(p_file)
    if raw and raw ~= "" then
        local ok, data = pcall(json.decode, raw)
        if ok and type(data) == "table" then
            if type(data.night_enabled) == "boolean" then
                powerd.night_on = data.night_enabled
            end
            if type(data.night_temp) == "number" and data.night_temp >= 2500 and data.night_temp <= 6500 then
                powerd.night_temp = math.floor(data.night_temp)
            end
            if not state.hotkeys then
                state.hotkeys = {}
            end
            if type(data.hotkeys) == "table" then
                for _, act in ipairs({ "brightness_up", "brightness_down", "night_toggle" }) do
                    if type(data.hotkeys[act]) == "string" then
                        state.hotkeys[act] = data.hotkeys[act]
                    end
                end
            end
            state.ignored_devices = {}
            if type(data.ignored_devices) == "table" then
                for _, dev_name in ipairs(data.ignored_devices) do
                    if type(dev_name) == "string" and dev_name ~= "" then
                        state.ignored_devices[dev_name] = true
                    end
                end
            end
            powerd.apply_gamma()
            return
        end
    end

    load_legacy_from_config(state, dir)
    M.save_prefs(state)
    powerd.apply_gamma()
end

function M.sync_ignored_to_daemon(state)
    if not state.ignored_devices then return end
    for name, is_ignored in pairs(state.ignored_devices) do
        if is_ignored then
            powerd.call({ cmd = "set_device", name = name, enabled = false })
        end
    end
end

return M
