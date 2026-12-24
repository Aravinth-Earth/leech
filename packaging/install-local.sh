#!/bin/sh
# Installs Leech from an unpacked release tarball into a user prefix (default ~/.local):
#   ./install-local.sh            installs to ~/.local
#   PREFIX=/opt/leech ./install-local.sh
set -eu
here=$(cd "$(dirname "$0")" && pwd)
prefix="${PREFIX:-$HOME/.local}"
mkdir -p "$prefix/bin" "$prefix/lib/leech" "$prefix/share/applications" "$prefix/share/icons/hicolor/scalable/apps"
install -m 755 "$here/lib/leech/leech" "$prefix/lib/leech/leech"
install -m 644 "$here/lib/leech/libwgpu_native.so" "$prefix/lib/leech/libwgpu_native.so"
install -m 755 "$here/bin/leech" "$prefix/bin/leech"
sed -e "s|@EXEC@|$prefix/bin/leech|g" -e "s|@HOME@|$HOME|g" "$here/share/applications/leech.desktop.in" > "$prefix/share/applications/leech.desktop"
install -m 644 "$here/share/icons/hicolor/scalable/apps/leech.svg" "$prefix/share/icons/hicolor/scalable/apps/leech.svg"
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$prefix/share/applications" >/dev/null 2>&1 || true
echo "installed leech $("$prefix/bin/leech" --version 2>/dev/null | awk '{print $2}') to $prefix/bin/leech"
echo "make sure $prefix/bin is on your PATH"
