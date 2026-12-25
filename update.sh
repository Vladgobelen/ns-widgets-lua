#!/bin/bash
# update.sh — обновление Lua-виджетов.
# Если виджета нет — копирует его целиком.
# Если виджет уже есть — обновляет все .lua-файлы (кроме config.lua) и ассеты (иконки),
# сохраняя пользовательский config.lua и .json-файлы состояния.

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TARGET="${XDG_CONFIG_HOME:-$HOME/.config}/nspanel/widgets"

mkdir -p "$TARGET"

for widget_dir in "$SCRIPT_DIR"/*/; do
    [ -d "$widget_dir" ] || continue
    name="$(basename "$widget_dir")"
    [ "$name" = "." ] && continue

    if [ ! -d "$TARGET/$name" ]; then
        echo "Installing '$name' (new)..."
        mkdir -p "$TARGET/$name"
        cp -rv "$widget_dir"* "$TARGET/$name/"
    else
        echo "Updating '$name'..."
        find "$widget_dir" -type f ! -name "config.lua" ! -name "*.json" | while read -r src; do
            rel="${src#$widget_dir}"
            dst="$TARGET/$name/$rel"
            mkdir -p "$(dirname "$dst")"
            cp -v "$src" "$dst"
        done
    fi
done

echo "Done. All widget Lua modules updated (user configs and JSON state untouched)."
echo "Restart nspanel to apply."
