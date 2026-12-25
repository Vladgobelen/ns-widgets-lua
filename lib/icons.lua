-- Общий хелпер загрузки и кэширования иконок виджетов с поддержкой тёмной/светлой темы.

local M = {}

function M.resolve_path(state)
    local dir = state.widget_dir
    local mode = state.icon_mode or "auto"
    local is_dark = (state.is_dark_theme ~= false)

    if dir and dir ~= "" then
        local use_dark = (mode == "dark") or (mode == "auto" and is_dark)
        local candidate = use_dark and (dir .. "/icon_dark.png") or (dir .. "/icon_light.png")
        if fs.exists(candidate) then
            return candidate
        end
        local fallback = dir .. "/icon.png"
        if fs.exists(fallback) then
            return fallback
        end
    end

    if state.widget_icon and state.widget_icon ~= "" then
        return state.widget_icon
    end
    return nil
end

function M.load(state, sz)
    local path = M.resolve_path(state)
    if not path or path == "" then
        return nil
    end
    if not state.icon_cache then
        state.icon_cache = {}
    end
    local key = path .. "@" .. tostring(sz)
    local cached = state.icon_cache[key]
    if cached ~= nil then
        return cached or nil
    end
    local pixels = img:load(path, sz)
    if pixels then
        state.icon_cache[key] = pixels
        return pixels
    end
    state.icon_cache[key] = false
    return nil
end

function M.icon_mode_menu(state, default_id)
    local mode = state.icon_mode or "auto"
    local m_auto = (mode == "auto") and "✓ " or "   "
    local m_dark = (mode == "dark") and "✓ " or "   "
    local m_light = (mode == "light") and "✓ " or "   "
    local wid = state.widget_id or default_id
    return {
        { label = m_auto .. "Иконка: Авто", action = "custom:" .. wid .. ":icon_mode:auto" },
        { label = m_dark .. "Иконка: Тёмная тема", action = "custom:" .. wid .. ":icon_mode:dark" },
        { label = m_light .. "Иконка: Светлая тема", action = "custom:" .. wid .. ":icon_mode:light" },
    }
end

return M
