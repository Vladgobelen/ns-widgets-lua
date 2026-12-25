-- Диалог настройки пользовательской иконки приложения в window_list.

local group_popup = require("window_list.group_popup")
local storage = require("window_list.storage")

local M = {}

function M.open(state, app_key, on_applied)
    local cur_path = state.custom_icons[app_key] or ""
    local draft_path = cur_path
    local th = state.theme or {}

    local pop_w = 340
    local pop_h = 132
    local px, py = group_popup.calc_item_popup_pos(state, 1, pop_w, pop_h)

    local function apply_new_icon(new_val)
        local trimmed = (new_val or ""):match("^%s*(.-)%s*$")
        state.icons = {}
        if trimmed == "" then
            state.custom_icons[app_key] = nil
        else
            state.custom_icons[app_key] = trimmed
        end
        storage.save_custom_icons(state.custom_icons)
        if on_applied then
            on_applied()
        end
    end

    return field {
        window_type = "popup",
        x = px,
        y = py,
        w = pop_w,
        h = pop_h,
        children = {
            field {
                x = 12,
                y = 10,
                w = pop_w - 24,
                h = 20,
                bg = 0x00000000,
                text = "Иконка для: " .. app_key,
                text_color = th.panel_fg or 0xFFE2E6F0,
                text_size = 12,
                text_anchor = "topleft",
                text_one_line = true,
            },
            input {
                x = 12,
                y = 38,
                w = pop_w - 24,
                h = 30,
                value = cur_path,
                placeholder = "/путь/к/иконке.png (пусто = авто)",
                on_change = function(txt)
                    draft_path = txt
                end,
                on_submit = function(txt)
                    apply_new_icon(txt)
                end,
            },
            field {
                x = 12,
                y = 82,
                w = 148,
                h = 32,
                bg = th.accent or Color.rgb(0x36, 0x58, 0x9A),
                bg_hover = th.button_hover or Color.rgb(0x46, 0x6E, 0xBD),
                bg_pressed = th.button_pressed or Color.rgb(0x2B, 0x46, 0x7A),
                border_radius = 4,
                text = "Сохранить",
                text_color = 0xFFFFFFFF,
                text_size = 12,
                text_anchor = "center",
                text_one_line = true,
                closes_popup = true,
                on_click = function(_st, _cx, _cy, btn)
                    if btn == 1 then
                        apply_new_icon(draft_path)
                    end
                end,
            },
            field {
                x = 172,
                y = 82,
                w = 156,
                h = 32,
                bg = th.button_bg or Color.rgb(0x3A, 0x3E, 0x4E),
                bg_hover = th.button_hover or Color.rgb(0x4E, 0x54, 0x68),
                bg_pressed = th.button_pressed or Color.rgb(0x2E, 0x32, 0x40),
                border_radius = 4,
                text = "Сбросить (авто)",
                text_color = th.panel_fg or 0xFFFFFFFF,
                text_size = 12,
                text_anchor = "center",
                text_one_line = true,
                closes_popup = true,
                on_click = function(_st, _cx, _cy, btn)
                    if btn == 1 then
                        apply_new_icon("")
                    end
                end,
            },
        },
    }
end

return M
