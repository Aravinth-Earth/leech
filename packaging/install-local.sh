#!/bin/sh
# Installs Leech from an unpacked release tarball into a user prefix (default ~/.local):
#   ./install-local.sh            installs to ~/.local
#   PREFIX=/opt/leech ./install-local.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
prefix="${PREFIX:-$HOME/.local}"
icons="$prefix/share/icons/hicolor"
mkdir -p "$prefix/bin" "$prefix/lib/leech" "$prefix/share/applications" "$icons/scalable/apps" "$icons/256x256/apps"
install -m 755 "$here/lib/leech/leech" "$prefix/lib/leech/leech"
install -m 644 "$here/lib/leech/libwgpu_native.so" "$prefix/lib/leech/libwgpu_native.so"
install -m 755 "$here/bin/leech" "$prefix/bin/leech"
sed -e "s|@EXEC@|$prefix/bin/leech|g" -e "s|@HOME@|$HOME|g" "$here/share/applications/leech.desktop.in" > "$prefix/share/applications/leech.desktop"
install -m 644 "$here/share/icons/hicolor/scalable/apps/leech.svg" "$icons/scalable/apps/leech.svg"
install -m 644 "$here/share/icons/hicolor/256x256/apps/leech.png" "$icons/256x256/apps/leech.png"
# An absolute icon path: the desktop finds the icon even before any theme cache is rebuilt.
sed -i "s|^Icon=.*|Icon=$icons/256x256/apps/leech.png|" "$prefix/share/applications/leech.desktop"
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$prefix/share/applications" >/dev/null 2>&1 || true
command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -q -f -t "$icons" >/dev/null 2>&1 || true
echo "installed leech $("$prefix/bin/leech" --version 2>/dev/null | awk '{print $2}') to $prefix/bin/leech"
echo "make sure $prefix/bin is on your PATH"
