-- Единая точка входа для всплывающих окон и меню виджета window_list.

local context_menu = require("window_list.context_menu")
local group_popup = require("window_list.group_popup")
local icon_dialog = require("window_list.icon_dialog")

local M = {}

M.build_group_popup = group_popup.build
M.open_icon_config_popup = icon_dialog.open
M.build_context_menu = context_menu.build

return M
