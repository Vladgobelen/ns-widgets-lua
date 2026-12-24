-- Меню приложений: нативный PopupMenu с вложенными подменю разделов.

local M = {}

M.size_mode = "fixed"
M.length = 32
M.margin = 0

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

local function get_desktop_dirs()
    local dirs = {}
    local seen_dir = {}

    local function add_dir(d)
        if d and d ~= "" and not seen_dir[d] then
            seen_dir[d] = true
            table.insert(dirs, d)
        end
    end

    local home = os.getenv("HOME") or ""
    if home ~= "" then
        add_dir(home .. "/.local/share/applications")
    end

    local xdg_dirs = os.getenv("XDG_DATA_DIRS")
    if xdg_dirs and xdg_dirs ~= "" then
        for base in xdg_dirs:gmatch("([^:]+)") do
            add_dir(base:gsub("/+$", "") .. "/applications")
        end
    end

    add_dir("/usr/share/applications")
    add_dir("/usr/local/share/applications")
    return dirs
end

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
                k = k:match("^%s*(.-)%s*$")
                v = v:match("^%s*(.-)%s*$")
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
    local title = (name_ru and name_ru ~= "") and name_ru or name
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
    for _, dir in ipairs(get_desktop_dirs()) do
        local p = io.popen('find -L "' .. dir .. '" -maxdepth 3 -name "*.desktop" 2>/dev/null')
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

local function load_widget_icon(state, sz)
    local path = state.widget_icon
    if not path or path == "" then
        return nil
    end
    if not state.icon_cache then
        state.icon_cache = {}
    end
    local key = path .. "@" .. tostring(sz)
    local cached = state.icon_cache[key]
    if cached ~= nil then
        return cached or nil
    end
    local pixels = img:load(path, sz)
    if pixels then
        state.icon_cache[key] = pixels
        return pixels
    end
    state.icon_cache[key] = false
    return nil
end

M.render = function(state, area)
    local th = state.theme or {}
    local bg = th.button_bg or Color.rgb(0x2E, 0x32, 0x40)
    local bg_hover = th.button_hover or Color.rgb(0x4A, 0x52, 0x68)
    local bg_pressed = th.button_pressed or Color.rgb(0x3A, 0x40, 0x52)
    local fg = th.panel_fg or 0xFFFFFFFF

    local icon_sz = math.max(16, math.min(area.w, area.h) - 6)
    local pixels = load_widget_icon(state, icon_sz)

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
    if not state.menu_items or #state.menu_items == 0 then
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
