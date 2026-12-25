-- Меню приложений: нативный PopupMenu с вложенными подменю разделов (данные от nsbridge).

local icons = require("lib.icons")

local M = {}

M.size_mode = "fixed"
M.length = 32
M.margin = 0

local function build_menu_from_apps(categories)
    local menu_items = {}
    for _, cat in ipairs(categories or {}) do
        local apps = cat.apps or {}
        if cat.label and #apps > 0 then
            local sub = {}
            for _, app in ipairs(apps) do
                if app.label and app.cmd and app.cmd ~= "" then
                    table.insert(sub, {
                        label = app.label,
                        action = "run:" .. app.cmd,
                    })
                end
            end
            if #sub > 0 then
                table.insert(menu_items, {
                    label = cat.label,
                    submenu = sub,
                })
            end
        end
    end
    return menu_items
end

local function send_refresh_apps(state)
    local sock = (state and state.socket) or socket
    if sock then
        local payload = json.encode({ type = "refresh_apps" })
        sock:write(string.pack(">I4", #payload) .. payload)
    end
end

M.on_socket_ready = function(state)
    local sock = (state and state.socket) or socket
    if not sock then return end

    local frames = sock:read()
    for _, frame in ipairs(frames) do
        local ok, data = pcall(json.decode, frame)
        if ok and data and data.type == "apps" then
            state.menu_items = build_menu_from_apps(data.data)
        end
    end
end

M.render = function(state, area)
    local th = state.theme or {}
    local bg = th.button_bg or Color.rgb(0x2E, 0x32, 0x40)
    local bg_hover = th.button_hover or Color.rgb(0x4A, 0x52, 0x68)
    local bg_pressed = th.button_pressed or Color.rgb(0x3A, 0x40, 0x52)
    local fg = th.panel_fg or 0xFFFFFFFF

    local icon_sz = math.max(16, math.min(area.w, area.h) - 6)
    local pixels = icons.load(state, icon_sz)

    local btn
    if pixels then
        btn = field {
            x = 0, y = 0, w = area.w, h = area.h,
            bg = bg,
            bg_hover = bg_hover,
            bg_pressed = bg_pressed,
            border_radius = 4,
            image = { w = icon_sz, h = icon_sz, pixels = pixels },
            layer = 2,
        }
    else
        btn = field {
            x = 0, y = 0, w = area.w, h = area.h,
            bg = bg,
            bg_hover = bg_hover,
            bg_pressed = bg_pressed,
            border_radius = 4,
            text = "NS",
            text_size = 13,
            text_color = fg,
            text_anchor = "center",
            text_one_line = true,
            layer = 2,
        }
    end

    return field {
        bg = 0x00000000,
        children = { btn },
    }
end

M.left_click = function(state, _x, _y)
    local items = state.menu_items
    if not items or #items == 0 then
        send_refresh_apps(state)
        items = { { label = "Загрузка списка...", action = "" } }
    end

    local pos = state.panel_position or "top"
    return field {
        window_type = "popup_menu",
        window_radius = { tl = 0, tr = 0, br = 0, bl = 0 },
        item_radius = edge_radii(pos, 4),
        items = items,
    }
end

M.right_click = function(state, _x, _y)
    send_refresh_apps(state)
    return nil
end

M.tooltip = function(_state, _x, _y)
    return { "Меню приложений", "ЛКМ — открыть разделы, ПКМ — обновить список" }
end

return M
