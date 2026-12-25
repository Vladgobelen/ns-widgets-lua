-- Виджет-подложка панели (id = "0") и точка входа в «Настройки ДЕ».

local config_io = require("lib.config_io")
local de_settings = require("menu.de_settings")
local panel_menu = require("lib.panel_menu")

local M = {}

M.layer = 1
M.alpha = 0.01
M.size_mode = "stretch"
M.length = 0
M.margin = 0
M.position = "top"

local function current_position(state)
    local pos = state and state.panel_position or nil
    if pos == nil or pos == "" then
        pos = M.position
    end
    return pos
end

M.on_custom_action = function(state, msg)
    if msg == "open_de_settings" then
        return de_settings.open(state, socket)
    end
    return false
end

M.render = function(state, _area)
    if state.use_kde_theme == nil then
        state.use_kde_theme = config_io.load_use_kde_theme()
    end
    return field {
        bg = 0x00000000,
        alpha = 0.01,
        layer = 1,
        visible = true,
    }
end

M.right_click = function(state, _x, _y)
    local pos = current_position(state)
    return field {
        window_type = "popup_menu",
        window_radius = { tl = 0, tr = 0, br = 0, bl = 0 },
        item_radius = edge_radii(pos, 4),
        items = M.build_items(state),
    }
end

M.build_items = function(state)
    return panel_menu.append_panel_items(state, {}, state.widget_id or "0")
end

return M
