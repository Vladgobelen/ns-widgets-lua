-- Взаимодействие с демоном /run/ns_powerd.sock и гаммой RandR.

local M = {}

local SOCK_PATH = "/run/ns_powerd.sock"

M.cur_pct = 60
M.night_on = false
M.night_temp = 4500
M.inhibit_on = false
M.auto_inhibit_reason = nil
M.idle_timeout_sec = 60
M.daemon_pid = nil
M.cpu_temp_c = nil
M.cpu_freq_mhz = nil

local last_synced_pid = nil
local syncing_now = false

function M.bind_timer(_t)
end

function M.clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

function M.snap5(v)
    return M.clamp(math.floor((v + 2.5) / 5) * 5, 5, 100)
end

function M.is_inhibited()
    return M.inhibit_on or (M.auto_inhibit_reason ~= nil)
end

function M.sync_idle_config()
    if syncing_now then return end
    syncing_now = true
    local sec = math.max(1, math.floor(M.idle_timeout_sec or 60))
    local inh = M.is_inhibited()
    local ok = M.call({
        cmd = "set_idle_config",
        timeout_sec = sec,
        inhibit = inh,
    })
    if ok and M.daemon_pid then
        last_synced_pid = M.daemon_pid
    end
    syncing_now = false
end

function M.call(tbl)
    if not ipc_request then
        return false
    end
    local req = json.encode(tbl)
    local resp = ipc_request(SOCK_PATH, req)
    if not resp or resp == "" then
        M.daemon_pid = nil
        last_synced_pid = nil
        return false
    end
    local ok, data = pcall(json.decode, resp)
    if not ok or type(data) ~= "table" then
        M.daemon_pid = nil
        last_synced_pid = nil
        return false
    end
    if type(data.brightness) == "number" then
        M.cur_pct = M.snap5(data.brightness)
    end
    M.cpu_temp_c = (type(data.temp_c) == "number") and data.temp_c or nil
    M.cpu_freq_mhz = (type(data.freq_mhz) == "number") and data.freq_mhz or nil
    M.daemon_pid = (type(data.pid) == "number") and data.pid or nil

    if M.daemon_pid and last_synced_pid ~= M.daemon_pid and not syncing_now then
        M.sync_idle_config()
    end
    return true
end

function M.apply_gamma()
    if not set_color_temp then return end
    if M.night_on then
        set_color_temp(math.floor(M.night_temp))
    else
        set_color_temp(nil)
    end
end

function M.set_auto_inhibit(reason)
    if M.auto_inhibit_reason == reason then
        return
    end
    M.auto_inhibit_reason = reason
    M.sync_idle_config()
end

function M.notify_activity(_reason)
end

function M.on_user_brightness_change()
end

function M.on_timer_tick()
    return false
end

function M.ensure_idle_daemon(_t)
    M.sync_idle_config()
end

return M
