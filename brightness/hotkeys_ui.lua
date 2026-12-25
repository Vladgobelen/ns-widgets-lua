-- Блок настройки и подтверждения горячих клавиш для попапа brightness.

local storage = require("brightness.storage")

local M = {}

local HK_DEFS = {
    { action = "brightness_up", title = "Яркость (+5%)" },
    { action = "brightness_down", title = "Яркость (-5%)" },
    { action = "night_toggle", title = "Ночной свет" },
}

local function hotkey_label(state, action, title)
    if state.capturing_hotkey == action then
        return title .. ": [Ctrl/Alt/Super + кл.]"
    end
    if state.pending_hk_action == action and state.pending_hk_combo ~= nil then
        local disp = (state.pending_hk_combo == "") and "сброс" or state.pending_hk_combo
        return title .. ": -> " .. disp
    end
    local combo = (state.hotkeys and state.hotkeys[action]) or ""
    if combo == "" then
        combo = "не задано"
    end
    return title .. ": " .. combo
end

function M.append(state, kids, layout, colors, on_height_changed)
    local pad = layout.pad
    local inner_w = layout.inner_w
    local y = layout.y

    table.insert(kids, field {
        x = pad, y = y, w = inner_w, h = 18,
        bg = 0x00000000,
        text = "Горячие клавиши (ПКМ — очистить):",
        text_color = colors.fg,
        text_size = 11,
        text_anchor = "topleft",
        text_one_line = true,
    })
    y = y + 20

    local hk_btns = {}
    local confirm_y = y + #HK_DEFS * 28
    local status_compact_y = confirm_y + 2
    local status_confirm_y = confirm_y + 30

    local lbl_confirm, btn_apply, btn_cancel

    local function refresh()
        for _, item in ipairs(HK_DEFS) do
            local b = hk_btns[item.action]
            local active_cap = (state.capturing_hotkey == item.action)
            local active_pend = (state.pending_hk_action == item.action)
            b.bg = (active_cap or active_pend) and colors.accent or colors.btn_bg
            b.text_color = (active_cap or active_pend) and 0xFFFFFFFF or colors.fg
            b.text = hotkey_label(state, item.action, item.title)
        end

        local has_pending = (state.pending_hk_action ~= nil and state.pending_hk_combo ~= nil)
        lbl_confirm.visible = has_pending
        btn_apply.visible = has_pending
        btn_cancel.visible = has_pending
        if has_pending then
            local disp = (state.pending_hk_combo == "") and "сброс" or state.pending_hk_combo
            lbl_confirm.text = "Сохранить: " .. disp .. "?"
            on_height_changed(true, status_confirm_y)
        else
            on_height_changed(false, status_compact_y)
        end
    end

    for _, item in ipairs(HK_DEFS) do
        local act = item.action
        local b = field {
            x = pad, y = y, w = inner_w, h = 24,
            bg = colors.btn_bg, bg_hover = colors.btn_hover, bg_pressed = colors.btn_pressed,
            border = colors.border, border_width = 1, border_radius = 4,
            text = hotkey_label(state, act, item.title),
            text_color = colors.fg, text_size = 11, text_anchor = "center",
            text_one_line = true, closes_popup = false,
            on_click = function(st, _cx, _cy, btn)
                if btn == 1 then
                    st.pending_hk_action = nil
                    st.pending_hk_combo = nil
                    st.capturing_hotkey = (st.capturing_hotkey == act) and "" or act
                    refresh()
                elseif btn == 3 then
                    st.capturing_hotkey = ""
                    st.pending_hk_action = act
                    st.pending_hk_combo = ""
                    refresh()
                end
            end,
        }
        hk_btns[act] = b
        table.insert(kids, b)
        y = y + 28
    end

    lbl_confirm = field {
        x = pad, y = confirm_y, w = inner_w - 136, h = 24,
        bg = 0x00000000, text = "", text_color = colors.fg,
        text_size = 11, text_anchor = "topleft", text_one_line = true,
        visible = false,
    }
    table.insert(kids, lbl_confirm)

    btn_apply = field {
        x = pad + inner_w - 132, y = confirm_y, w = 70, h = 24,
        bg = colors.ok_col, bg_hover = colors.ok_col, bg_pressed = colors.ok_col, border_radius = 4,
        text = "Применить", text_color = 0xFFFFFFFF, text_size = 11,
        text_anchor = "center", text_one_line = true,
        closes_popup = false, visible = false,
        on_click = function(st, _cx, _cy, btn)
            if btn == 1 and st.pending_hk_action and st.pending_hk_combo ~= nil then
                if not st.hotkeys then st.hotkeys = {} end
                st.hotkeys[st.pending_hk_action] = st.pending_hk_combo
                st.pending_hk_action = nil
                st.pending_hk_combo = nil
                if hotkeys_ctrl then hotkeys_ctrl:rebind() end
                storage.save_prefs(st)
                refresh()
            end
        end,
    }
    table.insert(kids, btn_apply)

    btn_cancel = field {
        x = pad + inner_w - 58, y = confirm_y, w = 58, h = 24,
        bg = colors.btn_bg, bg_hover = colors.btn_hover, bg_pressed = colors.btn_pressed,
        border = colors.border, border_width = 1, border_radius = 4,
        text = "Отмена", text_color = colors.fg, text_size = 11,
        text_anchor = "center", text_one_line = true,
        closes_popup = false, visible = false,
        on_click = function(st, _cx, _cy, btn)
            if btn == 1 then
                st.pending_hk_action = nil
                st.pending_hk_combo = nil
                refresh()
            end
        end,
    }
    table.insert(kids, btn_cancel)

    return refresh, status_compact_y
end

return M
