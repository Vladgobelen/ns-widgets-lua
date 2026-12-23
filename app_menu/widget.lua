-- Меню приложений: нативный PopupMenu с вложенными подменю разделов.

local M = {}

M.size_mode = "fixed"
M.length = 32
M.margin = 0

local DESKTOP_DIRS = {
    (os.getenv("HOME") or "") .. "/.local/share/applications",
    "/usr/share/applications",
    "/usr/local/share/applications",
}

local CATEGORY_ORDER = {
    "Интернет",
    "Разработка",
    "Игры",
    "Мультимедиа",
    "Графика",
    "Офис",
    "Система",
    "Утилиты",
    "Прочее",
}

local function clean_exec(cmd)
    cmd = cmd:gsub("%s+%%[fFuUdDnNickvm]", "")
    cmd = cmd:gsub("^%s+", ""):gsub("%s+$", "")
    return cmd
end

local function map_category(cats_str)
    if not cats_str or cats_str == "" then
        return "Прочее"
    end
    local c = ";" .. cats_str .. ";"
    if c:find(";Game;") then
        return "Игры"
    elseif c:find(";Network;") or c:find(";WebBrowser;") or c:find(";Email;") or c:find(";InstantMessaging;") then
        return "Интернет"
    elseif c:find(";Development;") or c:find(";IDE;") then
        return "Разработка"
    elseif c:find(";AudioVideo;") or c:find(";Audio;") or c:find(";Video;") or c:find(";Player;") then
        return "Мультимедиа"
    elseif c:find(";Graphics;") or c:find(";Photography;") then
        return "Графика"
    elseif c:find(";Office;") then
        return "Офис"
    elseif c:find(";System;") or c:find(";Settings;") then
        return "Система"
    elseif c:find(";Utility;") or c:find(";FileManager;") or c:find(";TerminalEmulator;") or c:find(";TextEditor;") then
        return "Утилиты"
    end
    return "Прочее"
end

local function parse_desktop_file(path)
    local f = io.open(path, "r")
    if not f then return nil end

    local in_main = false
    local entry_type = nil
    local name = nil
    local name_ru = nil
    local exec = nil
    local cats = nil
    local no_display = false
    local hidden = false

    for line in f:lines() do
        local trimmed = line:match("^%s*(.-)%s*$")
        if trimmed:match("^%[.+%]$") then
            in_main = (trimmed == "[Desktop Entry]")
        elseif in_main and trimmed ~= "" and not trimmed:match("^#") then
            local k, v = trimmed:match("^([^=]+)=(.*)$")
            if k and v then
                if k == "Type" then
                    entry_type = v
                elseif k == "Name" then
                    name = v
                elseif k == "Name[ru]" then
                    name_ru = v
                elseif k == "Exec" then
                    exec = clean_exec(v)
                elseif k == "Categories" then
                    cats = v
                elseif k == "NoDisplay" and v:lower() == "true" then
                    no_display = true
                elseif k == "Hidden" and v:lower() == "true" then
                    hidden = true
                end
            end
        end
    end
    f:close()

    if entry_type ~= "Application" or no_display or hidden then
        return nil
    end
    local title = name_ru or name
    if not title or title == "" or not exec or exec == "" then
        return nil
    end
    return {
        label = title,
        cmd = exec,
        category = map_category(cats),
    }
end

local function scan_applications()
    local grouped = {}
    for _, cat in ipairs(CATEGORY_ORDER) do
        grouped[cat] = {}
    end

    local seen = {}
    for _, dir in ipairs(DESKTOP_DIRS) do
        local p = io.popen('ls -1 "' .. dir .. '"/*.desktop 2>/dev/null')
        if p then
            for filepath in p:lines() do
                local fname = filepath:match("([^/]+)$") or filepath
                if not seen[fname] then
                    seen[fname] = true
                    local item = parse_desktop_file(filepath)
                    if item then
                        table.insert(grouped[item.category], item)
                    end
                end
            end
            p:close()
        end
    end

    local menu_items = {}
    for _, cat in ipairs(CATEGORY_ORDER) do
        local list = grouped[cat]
        if #list > 0 then
            table.sort(list, function(a, b)
                return a.label:lower() < b.label:lower()
            end)
            local sub = {}
            for _, app in ipairs(list) do
                table.insert(sub, {
                    label = app.label,
                    action = "run:" .. app.cmd,
                })
            end
            table.insert(menu_items, {
                label = cat,
                submenu = sub,
            })
        end
    end

    return menu_items
end

local function edge_radii(position, r)
    if position == "top" then
        return { tl = 0, tr = 0, br = r, bl = r }
    elseif position == "bottom" then
        return { tl = r, tr = r, br = 0, bl = 0 }
    elseif position == "left" then
        return { tl = 0, tr = r, br = r, bl = 0 }
    elseif position == "right" then
        return { tl = r, tr = 0, br = 0, bl = r }
    else
        return { tl = 0, tr = 0, br = 0, bl = 0 }
    end
end

M.render = function(_state, area)
    local btn = field {
        x = 0, y = 0, w = area.w, h = area.h,
        bg = Color.rgb(0x2E, 0x32, 0x40),
        bg_hover = Color.rgb(0x4A, 0x52, 0x68),
        bg_pressed = Color.rgb(0x3A, 0x40, 0x52),
        border_radius = 4,
        text = "NS",
        text_size = 13,
        text_color = 0xFFFFFFFF,
        text_anchor = "center",
        text_one_line = true,
        layer = 2,
    }

    return field {
        bg = 0x00000000,
        children = { btn },
    }
end

M.left_click = function(state, _x, _y)
    if not state.menu_items then
        state.menu_items = scan_applications()
    end

    local items = state.menu_items
    if #items == 0 then
        items = { { label = "Приложения не найдены", action = "" } }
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
    state.menu_items = scan_applications()
    return nil
end

M.tooltip = function(_state, _x, _y)
    return { "Меню приложений", "ЛКМ — открыть разделы, ПКМ — обновить список" }
end

return M
