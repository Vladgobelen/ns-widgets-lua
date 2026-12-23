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
            return true -- просим перерисовку
        end
    end
    return false
end

M.render = function(state, area, theme)
    local text = state.layout or "EN"
    -- Рисуем текущую раскладку по центру
    buf:text_centered(area, text, theme.fg, theme.font_size)
end

M.tooltip = function(state, x, y)
    return { "Раскладка: " .. (state.layout or "EN") }
end

M.on_click = function(state, x, y)
    -- По клику переключаем раскладку (опционально)
    -- Если хочешь это включить, раскомментируй и добавь обработку в NSkbd
    -- if socket then
    --     local msg = json.encode({ type = "switch", layout = state.layout == "EN" and "RU" or "EN" })
    --     socket:write(string.pack(">I4", #msg) .. msg)
    -- end
    return nil
end

return M