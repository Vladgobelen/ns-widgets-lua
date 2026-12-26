-- Контекстное меню (ПКМ) виджета window_list.

local grouping = require("window_list.grouping")
local panel_menu = require("lib.panel_menu")

local M = {}

local function group_window_ids(group)
    local ids = {}
    if not group or not group.windows then return ids end
    for _, w in ipairs(group.windows) do
        table.insert(ids, w.id)
    end
    return ids
end

local function short_app_label(akey)
    local base = akey:match("([^/]+)$") or akey
    base = base:gsub("^class:", "")
    return base
end

local function build_unhide_submenu(state)
    local hidden_apps = state.hidden_apps or {}
    local sub = {}
    for akey, is_hidden in pairs(hidden_apps) do
        if is_hidden and akey ~= "" then
            table.insert(sub, {
                label = "Показать: " .. short_app_label(akey),
                on_click = function()
                    if panel then panel:dispatch("window_list", "unhide_app:" .. akey) end
                end,
            })
        end
    end
    table.sort(sub, function(a, b) return a.label < b.label end)
    return sub
end

function M.build(state, item, idx)
    local pos = state.panel_position or "top"
    local items = {}

    if item then
        local akey = grouping.item_app_key(item)
        local pin_idx = grouping.find_pinned_index(state.pinned, item)

        if idx then
            table.insert(items, {
                label = pin_idx and "Настроить закрепление..." or "Закрепить на панели...",
                on_click = function()
                    if panel then panel:dispatch("window_list", "pin_dialog:" .. tostring(idx)) end
                end,
            })
            if pin_idx then
                table.insert(items, {
                    label = "Открепить от панели",
                    on_click = function()
                        if panel then panel:dispatch("window_list", "unpin_item:" .. tostring(idx)) end
                    end,
                })
            end
        end

        if akey ~= "" then
            table.insert(items, {
                label = "Настроить иконку...",
                on_click = function()
                    if panel then panel:dispatch("window_list", "edit_icon:" .. akey) end
                end,
            })
            if not akey:match("^id:") then
                table.insert(items, {
                    label = "Скрывать в панели задач",
                    on_click = function()
                        if panel then panel:dispatch("window_list", "hide_app:" .. akey) end
                    end,
                })
            end
        end

        if item.group ~= nil then
            local ids = group_window_ids(item.group)
            if #ids > 0 then
                local close_lbl = (#ids > 1) and ("Закрыть все (" .. #ids .. ")") or "Закрыть"
                table.insert(items, {
                    label = close_lbl,
                    on_click = function()
                        if panel then
                            panel:dispatch("window_list", "close_group:" .. json.encode(ids))
                        end
                    end,
                })
            end
        end

        if #items > 0 then
            table.insert(items, { separator = true })
        end
    end

    local grp_mark = state.group_windows and "✓ " or "   "
    table.insert(items, {
        label = grp_mark .. "Группировать окна",
        on_click = function()
            if panel then panel:dispatch("window_list", "toggle_group_windows") end
        end,
    })

    local hidden_sub = build_unhide_submenu(state)
    if #hidden_sub > 0 then
        table.insert(items, {
            label = "Скрытые в панели задач (" .. #hidden_sub .. ")",
            submenu = hidden_sub,
        })
    end

    table.insert(items, { separator = true })
    panel_menu.append_panel_items(state, items)

    return field {
        window_type = "popup_menu",
        window_radius = { tl = 0, tr = 0, br = 0, bl = 0 },
        item_radius = edge_radii(pos, 4),
        items = items,
    }
end

return M
