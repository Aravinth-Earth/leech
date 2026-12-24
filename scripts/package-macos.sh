#!/bin/sh
# Build a standalone app for local use. Optionally wrap an existing release.
set -eu
if [ "$#" = 1 ]; then case "$1" in /*) ;; *) set -- "$PWD/$1" ;; esac; fi
cd "$(dirname "$0")/.."
if [ "$#" -gt 1 ]; then
    echo "Usage: $0 [release-binary]" >&2
    exit 2
fi
mkdir -p dist
stage=$(mktemp -d "$PWD/dist/.leech.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/Leech.app"
mkdir -p "$app/Contents/MacOS"
exe="$app/Contents/MacOS/Leech"
if [ "$#" = 1 ]; then
    install -m 755 "$1" "$exe"
else
    blood pkg fetch
    blood build leech.main --release -o "$exe"
fi
lipo "$exe" -verify_arch arm64
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>com.github.ni-zav.leech</string>
    <key>CFBundleName</key><string>Leech</string>
    <key>CFBundleDisplayName</key><string>Leech</string>
    <key>CFBundleExecutable</key><string>Leech</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
if [ -e dist/Leech.app ]; then
    mv dist/Leech.app "$stage/previous.app"
fi
mv "$app" dist/Leech.app
echo "Created $PWD/dist/Leech.app"
