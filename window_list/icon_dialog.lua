-- Диалог настройки пользовательской иконки приложения в window_list.

local storage = require("window_list.storage")
local theme = require("lib.theme")

local M = {}

function M.open(state, app_key, on_applied)
    local cur_path = state.custom_icons[app_key] or ""
    local draft_path = cur_path
    local c = theme.palette(state)

    local pop_w = 340
    local pop_h = 132
    local px, py = popup_pos_near_widget(state, pop_w, pop_h, 0)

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
                text_color = c.fg,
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
                bg = c.accent,
                bg_hover = c.btn_hover,
                bg_pressed = c.btn_pressed,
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
                bg = c.btn_bg,
                bg_hover = c.btn_hover,
                bg_pressed = c.btn_pressed,
                border_radius = 4,
                text = "Сбросить (авто)",
                text_color = c.fg,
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
