local M = {}

M.size_mode = "fixed"
M.length = 42
M.margin = 1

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

M.render = function(state, _area)
    if not state.last then
        state.last = os.date("%H:%M")
    end
    local th = state.theme or {}
    return field {
        bg = th.button_bg or Color.rgb(0x30, 0x30, 0x30),
        text = state.last,
        text_one_line = true,
        text_color = th.panel_fg or 0xFFFFFFFF,
        text_anchor = "center",
        border = th.border or 0xFF505050,
        border_width = 1,
        border_radius = 4,
    }
end

return M
