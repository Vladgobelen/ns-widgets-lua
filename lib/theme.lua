-- Единая палитра цветов NSDE для виджетов и всплывающих окон панели.

local M = {}

function M.palette(state)
    local th = (state and state.theme) or {}
    local is_dark = not (state and state.is_dark_theme == false)

    local accent = th.accent or Color.rgb(0x5E, 0x81, 0xAC)
    return {
        is_dark = is_dark,
        panel_bg = th.panel_bg or (is_dark and 0xFF202020 or 0xFFF2F4F8),
        fg = th.panel_fg or (is_dark and 0xFFF2F4F8 or 0xFF181A20),
        accent = accent,
        border = th.border or (is_dark and 0xFF4A4E5E or 0xFFC5CBD6),
        btn_bg = th.button_bg or (is_dark and 0xFF2E323C or 0xFFE3E7EF),
        btn_hover = th.button_hover or (is_dark and 0xFF3E4A68 or 0xFFD4DAE6),
        btn_pressed = th.button_pressed or accent,
        popup_bg = th.popup_bg or (is_dark and 0xFF282A34 or 0xFFFFFFFF),
        ok_col = 0xFF4CAF50,
        warn_col = 0xFFE57373,
    }
end

return M
