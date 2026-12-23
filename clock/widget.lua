local M = {}

M.size_mode = "fixed"
M.length = 32
M.margin = 1

M.interval = 60000

M.update = function(state)
    state.last = os.date("%H:%M")
end

M.render = function(state, area)
    if not state.last then
        state.last = os.date("%H:%M")
    end
    return field {
        bg = Color.rgb(0x30, 0x30, 0x30),
        text = state.last,
        text_one_line = true,
        text_color = 0xFFFFFFFF,
        text_anchor = "center",
        border = 0xFF505050,
        border_width = 1,
        border_radius = 4,
    }
end

M.menu_items = function(state, x, y)
    return {
        { label = "Настройки часов", action = { type = "log", msg = "clock: settings" } },
        { label = "Скрыть часы",     action = { type = "log", msg = "clock: hide" } },
    }
end

return M