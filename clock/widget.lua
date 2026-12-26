local M = {}

M.size_mode = "fixed"
M.length = 40
M.margin = 1

local function is_vertical(state)
    local pos = state and state.panel_position or "top"
    return pos == "left" or pos == "right"
end

local function format_clock(raw, vertical)
    local hh, mm = raw:match("^(%d%d):(%d%d)")
    if not hh or not mm then
        hh = os.date("%H")
        mm = os.date("%M")
    end
    if vertical then
        return hh .. "\n" .. mm
    end
    return hh .. ":" .. mm
end

local function desired_length(vertical, thickness)
    local thick = math.max(20, thickness or 30)
    if vertical then
        return math.max(28, math.floor(thick * 1.15))
    end
    return math.max(36, math.floor(thick * 1.35))
end

local function sync_length(state, vertical, thickness)
    local want = desired_length(vertical, thickness)
    if state.length ~= want then
        state.length = want
        if size and size.set_length then
            size:set_length(want)
        end
    end
end

M.on_socket_ready = function(state)
    if not socket then return end
    local frames = socket:read()
    for _, frame in ipairs(frames) do
        local ok, data = pcall(json.decode, frame)
        if ok and data and data.type == "time" and data.text then
            state.last = data.text
        end
    end
end

M.render = function(state, area)
    if not state.last then
        state.last = os.date("%H:%M")
    end

    local vertical = is_vertical(state)
    local thickness = vertical and (area and area.w or 30) or (area and area.h or 30)
    sync_length(state, vertical, thickness)

    local display_text = format_clock(state.last, vertical)
    local th = state.theme or {}

    return field {
        bg = th.button_bg or Color.rgb(0x30, 0x30, 0x30),
        text = display_text,
        text_one_line = not vertical,
        text_fit = vertical,
        text_fit_padding = 2,
        text_color = th.panel_fg or 0xFFFFFFFF,
        text_anchor = "center",
        border = th.border or 0xFF505050,
        border_width = 1,
        border_radius = 4,
    }
end

return M
