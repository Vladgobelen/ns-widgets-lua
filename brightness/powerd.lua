-- Взаимодействие с демоном /run/ns_powerd.sock и нативной гаммой RandR.

local M = {}

local SOCK_PATH = "/run/ns_powerd.sock"

M.cur_pct = 60
M.night_on = false
M.night_temp = 4500
M.inhibit_on = false
M.mpv_on = false
M.daemon_pid = nil
M.cpu_temp_c = nil
M.cpu_freq_mhz = nil
M.devices = {}

function M.clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

function M.snap5(v)
    return M.clamp(math.floor((v + 2.5) / 5) * 5, 5, 100)
end

function M.call(tbl)
    if not ipc_request then return false end
    local resp = ipc_request(SOCK_PATH, json.encode(tbl))
    if not resp or resp == "" then
        M.daemon_pid = nil
        return false
    end
    local ok, data = pcall(json.decode, resp)
    if not ok or type(data) ~= "table" then
        M.daemon_pid = nil
        return false
    end
    if type(data.brightness) == "number" then M.cur_pct = M.snap5(data.brightness) end
    if type(data.inhibit) == "boolean" then M.inhibit_on = data.inhibit end
    if type(data.mpv) == "boolean" then M.mpv_on = data.mpv end
    if type(data.devices) == "table" then M.devices = data.devices end
    M.cpu_temp_c = (type(data.temp_c) == "number") and data.temp_c or nil
    M.cpu_freq_mhz = (type(data.freq_mhz) == "number") and data.freq_mhz or nil
    M.daemon_pid = (type(data.pid) == "number") and data.pid or nil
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

return M
