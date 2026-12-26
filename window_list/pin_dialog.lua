-- Диалог закрепления приложения на панели с выбором команды запуска и целевого окна.

local grouping = require("window_list.grouping")
local storage = require("window_list.storage")
local theme = require("lib.theme")

local M = {}

local function default_pin_values(state, item)
    local akey = grouping.item_app_key(item)
    local pin_idx = grouping.find_pinned_index(state.pinned, item)
    local existing = pin_idx and state.pinned[pin_idx] or nil

    if existing then
        return pin_idx,
            existing.cmd or "",
            existing.match_key or existing.key or akey,
            existing.label or item.label or ""
    end

    local default_cmd = item.cmd or ""
    local default_target = akey
    local default_label = item.label or ""

    if item.group and item.group.windows and #item.group.windows > 0 then
        local w = item.group.windows[1]
        if w.exe_path and w.exe_path ~= "" then
            default_cmd = w.exe_path
            default_target = w.exe_path
        elseif w.class and w.class ~= "" then
            default_cmd = w.class:lower()
            default_target = "class:" .. w.class
        end
        if w.class and w.class ~= "" then
            default_label = w.class:sub(1, 1):upper()
        end
    elseif akey:sub(1, 6) == "class:" then
        local cls = akey:sub(7)
        if default_cmd == "" then
            default_cmd = cls:lower()
        end
    elseif akey:sub(1, 1) == "/" and default_cmd == "" then
        default_cmd = akey
    end

    return nil, default_cmd, default_target, default_label
end

function M.open(state, item, on_applied)
    local pin_idx, cur_cmd, cur_target, cur_label = default_pin_values(state, item)
    local draft_cmd = cur_cmd
    local draft_target = cur_target
    local draft_label = cur_label

    local c = theme.palette(state)
    local pop_w = 380
    local pop_h = 256
    local px, py = popup_pos_near_widget(state, pop_w, pop_h, 0)

    local function apply_pin()
        local cmd = (draft_cmd or ""):match("^%s*(.-)%s*$")
        local target = (draft_target or ""):match("^%s*(.-)%s*$")
        local lbl = (draft_label or ""):match("^%s*(.-)%s*$")

        if target == "" and cmd ~= "" then
            target = cmd:match("^(%S+)") or cmd
        end
        if target == "" then
            return
        end
        if lbl == "" then
            local base = target:gsub("^class:", ""):match("([^/]+)$") or target
            lbl = base:sub(1, 1):upper()
        end

        if not state.pinned then
            state.pinned = {}
        end

        local entry = {
            key = target,
            match_key = target,
            cmd = cmd,
            label = lbl,
            icon_path = item and item.icon_path or nil,
        }

        if pin_idx and state.pinned[pin_idx] then
            state.pinned[pin_idx] = entry
        else
            table.insert(state.pinned, entry)
        end

        storage.save_pinned(state.pinned)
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
                text = pin_idx and "Настроить закрепление на панели" or "Закрепить приложение на панели",
                text_color = c.fg,
                text_size = 12.5,
                text_anchor = "topleft",
                text_one_line = true,
            },
            field {
                x = 12,
                y = 36,
                w = pop_w - 24,
                h = 18,
                bg = 0x00000000,
                text = "Команда запуска (когда закрыто):",
                text_color = c.fg,
                text_size = 11,
                text_anchor = "topleft",
                text_one_line = true,
            },
            input {
                x = 12,
                y = 56,
                w = pop_w - 24,
                h = 28,
                value = cur_cmd,
                placeholder = "/usr/bin/app или команда",
                on_change = function(txt)
                    draft_cmd = txt
                end,
                on_submit = function(txt)
                    draft_cmd = txt
                    apply_pin()
                end,
            },
            field {
                x = 12,
                y = 92,
                w = pop_w - 24,
                h = 18,
                bg = 0x00000000,
                text = "Окно в открытом виде (путь к exe или class:Имя):",
                text_color = c.fg,
                text_size = 11,
                text_anchor = "topleft",
                text_one_line = true,
            },
            input {
                x = 12,
                y = 112,
                w = pop_w - 24,
                h = 28,
                value = cur_target,
                placeholder = "/usr/bin/app или class:Firefox",
                on_change = function(txt)
                    draft_target = txt
                end,
                on_submit = function(txt)
                    draft_target = txt
                    apply_pin()
                end,
            },
            field {
                x = 12,
                y = 148,
                w = pop_w - 24,
                h = 18,
                bg = 0x00000000,
                text = "Подпись (если нет иконки):",
                text_color = c.fg,
                text_size = 11,
                text_anchor = "topleft",
                text_one_line = true,
            },
            input {
                x = 12,
                y = 168,
                w = pop_w - 24,
                h = 28,
                value = cur_label,
                placeholder = "Буква или короткое имя",
                on_change = function(txt)
                    draft_label = txt
                end,
                on_submit = function(txt)
                    draft_label = txt
                    apply_pin()
                end,
            },
            field {
                x = 12,
                y = 210,
                w = 172,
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
                        apply_pin()
                    end
                end,
            },
            field {
                x = 196,
                y = 210,
                w = 172,
                h = 32,
                bg = c.btn_bg,
                bg_hover = c.btn_hover,
                bg_pressed = c.btn_pressed,
                border_radius = 4,
                text = "Отмена",
                text_color = c.fg,
                text_size = 12,
                text_anchor = "center",
                text_one_line = true,
                closes_popup = true,
            },
        },
    }
end

return M
