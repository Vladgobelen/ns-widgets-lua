local M = {}

M.size_mode = "fixed"
M.length = 32
M.margin = 1

M.on_socket_ready = function(state)
    if not socket then return end
    local frames = socket:read()
    for _, frame in ipairs(frames) do
        local ok, data = pcall(json.decode, frame)
        if ok and data and data.type == "kbd" then
            state.layout = data.layout or "EN"
        end
    end
end

M.render = function(state, _area)
    local text = state.layout or "EN"
    local th = state.theme or {}
    return field {
        bg = th.button_bg or Color.rgb(0x30, 0x30, 0x30),
        bg_hover = th.button_hover or Color.rgb(0x50, 0x50, 0x50),
        border = th.border or 0xFF505050,
        border_width = 1,
        border_radius = 4,
        text = text,
        text_color = th.panel_fg or 0xFFFFFFFF,
        text_anchor = "center",
        text_one_line = true,
    }
end

M.tooltip = function(state)
    return { "Раскладка: " .. (state.layout or "EN") }
end

return M
