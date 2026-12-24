#!/bin/sh
# Installs the Leech desktop entry and icon for the current user.
# Usage: packaging/install-desktop.sh /path/to/leech
set -eu
exe="${1:-$HOME/.local/bin/leech}"
apps="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
icon="${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/scalable/apps"
here=$(cd "$(dirname "$0")" && pwd)
icons="${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor"
mkdir -p "$apps" "$icon" "$icons/256x256/apps"
sed -e "s|@EXEC@|$exe|g" -e "s|@HOME@|$HOME|g" "$here/leech.desktop" > "$apps/leech.desktop"
install -m 644 "$here/leech.svg" "$icon/leech.svg"
[ -f "$here/leech-256.png" ] && install -m 644 "$here/leech-256.png" "$icons/256x256/apps/leech.png"
sed -i "s|^Icon=.*|Icon=$icons/256x256/apps/leech.png|" "$apps/leech.desktop"
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$apps" >/dev/null 2>&1 || true
command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -q -f -t "$icons" >/dev/null 2>&1 || true
echo "installed $apps/leech.desktop"
