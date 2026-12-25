-- Чтение и сохранение настроек виджета brightness в config.lua.

local config_io = require("lib.config_io")
local powerd = require("brightness.powerd")

local M = {}

M.save_icon_mode = config_io.save_icon_mode

function M.save_prefs(state)
    local dir = state.widget_dir
    if not dir or dir == "" then return end
    local cfg_path = dir .. "/config.lua"
    local content = config_io.read_file(cfg_path)
    if not content then return end

    content = config_io.upsert_key(content, "night_enabled", powerd.night_on and "true" or "false")
    content = config_io.upsert_key(content, "night_temp", tostring(math.floor(powerd.night_temp)))

    local hks = state.hotkeys or {}
    local hk_block = string.format(
        "hotkeys = {\n        brightness_up = %q,\n        brightness_down = %q,\n        night_toggle = %q,\n    }",
        hks.brightness_up or "",
        hks.brightness_down or "",
        hks.night_toggle or ""
    )
    if content:find("hotkeys%s*=%s*%b{}") then
        content = content:gsub("hotkeys%s*=%s*%b{}", hk_block, 1)
    else
        content = content:gsub("}%s*$", "    " .. hk_block .. ",\n}")
    end

    local ignored_lines = {}
    for name, is_ignored in pairs(state.ignored_devices or {}) do
        if is_ignored then
            table.insert(ignored_lines, string.format("        %q,", name))
        end
    end
    table.sort(ignored_lines)
    local ign_block = "ignored_devices = {\n"
        .. (#ignored_lines > 0 and (table.concat(ignored_lines, "\n") .. "\n") or "")
        .. "    }"
    if content:find("ignored_devices%s*=%s*%b{}") then
        content = content:gsub("ignored_devices%s*=%s*%b{}", ign_block, 1)
    else
        content = content:gsub("}%s*$", "    " .. ign_block .. ",\n}")
    end

    config_io.write_file(cfg_path, content)
end

function M.load_prefs(state)
    if state._prefs_loaded then return end
    state._prefs_loaded = true
    local dir = state.widget_dir
    if not dir or dir == "" then return end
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
