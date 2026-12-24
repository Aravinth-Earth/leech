#!/bin/sh
# Builds the Linux release artifacts into dist/:
#   leech-<ver>-linux-x64.tar.gz   user install: tar xzf, ./install-local.sh
#   leech_<ver>_amd64.deb          system install: sudo apt install ./leech_<ver>_amd64.deb
#   SHA256SUMS.txt                 the in-app updater checks these
#
# Needs: blood (compiler), a C toolchain through $BLOOD_CC (with the ui headers/wgpu-native),
# and libwgpu_native.so in $WGPU_NATIVE/lib (default ~/.local/wgpu-native).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
ver="${1:-}"
if [ -z "$ver" ]; then echo "usage: packaging/build-release.sh VERSION" >&2; exit 2; fi
src_ver=$(sed -n 's/^pub const VERSION: str = "\(.*\)"$/\1/p' "$root/update.blood")
if [ "$ver" != "$src_ver" ]; then echo "VERSION in update.blood is '$src_ver', not '$ver'" >&2; exit 2; fi
wgpu="${WGPU_NATIVE:-$HOME/.local/wgpu-native}"
if [ ! -f "$wgpu/lib/libwgpu_native.so" ]; then echo "libwgpu_native.so not found in $wgpu/lib (set WGPU_NATIVE)" >&2; exit 2; fi
cd "$root"
dist="$root/dist"
rm -rf "$dist"
mkdir -p "$dist/_build"
blood build leech.main --release -o "$dist/_build/leech"

# ---- tarball (user prefix install) ----
w="$dist/_tar/leech-$ver-linux-x64"
mkdir -p "$w/bin" "$w/lib/leech" "$w/share/applications" "$w/share/icons/hicolor/scalable/apps" "$w/share/icons/hicolor/256x256/apps"
cp "$dist/_build/leech" "$w/lib/leech/leech"
chmod 755 "$w/lib/leech/leech"
cp "$wgpu/lib/libwgpu_native.so" "$w/lib/leech/libwgpu_native.so"
cat > "$w/bin/leech" <<'WRAP'
#!/bin/sh
bin="$(dirname "$(readlink -f "$0")")"
root="$(dirname "$bin")"
lib="$root/lib/leech"
LD_LIBRARY_PATH="$lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" exec "$lib/leech" "$@"
WRAP
chmod 755 "$w/bin/leech"
sed 's|@EXEC@|leech|g' packaging/leech.desktop > "$w/share/applications/leech.desktop.in"
sed -i 's|^Exec=leech @HOME@$|Exec=sh -c '"'"'leech "$HOME"'"'"'|' "$w/share/applications/leech.desktop.in"
cp packaging/leech.svg "$w/share/icons/hicolor/scalable/apps/leech.svg"
cp packaging/leech-256.png "$w/share/icons/hicolor/256x256/apps/leech.png"
cp packaging/install-local.sh "$w/install-local.sh"
chmod 755 "$w/install-local.sh"
cp README.md LICENSE "$w/"
( cd "$dist/_tar" && tar --owner=0 --group=0 -czf "../leech-$ver-linux-x64.tar.gz" "leech-$ver-linux-x64" )

# ---- deb (system install) ----
d="$dist/_deb/leech_${ver}_amd64"
mkdir -p "$d/DEBIAN" "$d/usr/lib/leech" "$d/usr/bin" "$d/usr/share/applications" \
         "$d/usr/share/icons/hicolor/scalable/apps" "$d/usr/share/icons/hicolor/256x256/apps" "$d/usr/share/doc/leech"
cp "$dist/_build/leech" "$d/usr/lib/leech/leech"
cp "$wgpu/lib/libwgpu_native.so" "$d/usr/lib/leech/libwgpu_native.so"
cat > "$d/usr/bin/leech" <<'WRAP'
#!/bin/sh
LD_LIBRARY_PATH="/usr/lib/leech${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" exec /usr/lib/leech/leech "$@"
WRAP
chmod 755 "$d/usr/bin/leech"
sed -e 's|@EXEC@|leech|g' -e 's|^Icon=.*|Icon=/usr/share/icons/hicolor/256x256/apps/leech.png|' packaging/leech.desktop > "$d/usr/share/applications/leech.desktop"
sed -i 's|^Exec=leech @HOME@$|Exec=sh -c '"'"'leech "$HOME"'"'"'|' "$d/usr/share/applications/leech.desktop"
cp packaging/leech.svg "$d/usr/share/icons/hicolor/scalable/apps/leech.svg"
cp packaging/leech-256.png "$d/usr/share/icons/hicolor/256x256/apps/leech.png"
cp README.md "$d/usr/share/doc/leech/README.md"
cp LICENSE "$d/usr/share/doc/leech/copyright"
cat > "$d/DEBIAN/control" <<CONTROL
Package: leech
Version: $ver
Section: utils
Priority: optional
Architecture: amd64
Depends: libc6 (>= 2.38), libwayland-client0, libxkbcommon0, libxcb1, libxcb-randr0, libfreetype6, libharfbuzz0b, libfontconfig1, libdbus-1-3
Maintainer: Aravinth <55803552+Aravinth-Earth@users.noreply.github.com>
Homepage: https://github.com/Aravinth-Earth/leech
Description: find large files, review worktrees and clear build caches
 A native disk explorer: a live liquid treemap drawn while scanning, 3D
 cutaway of a folder path, cleanup categories (node_modules, caches, AI
 models, build output), git worktree review, one-confirm Trash and a
 This Computer view across every mounted disk. Linux build of Leech.
CONTROL
dpkg-deb --root-owner-group --build "$d" "$dist/leech_${ver}_amd64.deb" >/dev/null

rm -rf "$dist/_build" "$dist/_tar" "$dist/_deb"
( cd "$dist" && sha256sum "leech-$ver-linux-x64.tar.gz" "leech_${ver}_amd64.deb" > SHA256SUMS.txt )
ls -l "$dist"
