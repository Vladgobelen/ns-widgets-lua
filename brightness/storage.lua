-- Чтение и сохранение настроек виджета brightness в prefs.json.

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
    local payload = {
        night_enabled = powerd.night_on == true,
        night_temp = math.floor(powerd.night_temp or 4500),
        idle_timeout_sec = math.floor(powerd.idle_timeout_sec or 60),
        inhibit_on = powerd.inhibit_on == true,
        hotkeys = {
            brightness_up = hks.brightness_up or "",
            brightness_down = hks.brightness_down or "",
            night_toggle = hks.night_toggle or "",
        },
    }

    config_io.write_file(path, json.encode(payload))
    powerd.sync_idle_config()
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
            if type(data.idle_timeout_sec) == "number" and data.idle_timeout_sec >= 1 then
                powerd.idle_timeout_sec = math.floor(data.idle_timeout_sec)
            end
            if type(data.inhibit_on) == "boolean" then
                powerd.inhibit_on = data.inhibit_on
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
            powerd.apply_gamma()
            powerd.sync_idle_config()
            return
        end
    end

    M.save_prefs(state)
    powerd.apply_gamma()
end

return M
