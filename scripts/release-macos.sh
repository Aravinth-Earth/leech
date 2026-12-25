#!/bin/sh
# Package the same executable as the app for the Homebrew formula.
set -eu
cd "$(dirname "$0")/.."
export COPYFILE_DISABLE=1
./scripts/package-macos.sh
app=dist/Leech.app/Contents
version=$(plutil -extract CFBundleShortVersionString raw "$app/Info.plist")
name="leech-$version-macos-universal"
compiler=${BLOOD_ROOT:-"$HOME/.blood/toolchains/v0.0.23"}
stage=$(mktemp -d "$PWD/dist/.release.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/$name/third-party"
cp "$app/MacOS/Leech" "$stage/$name/leech"
# The app signature seals Info.plist, which the standalone CLI does not ship.
codesign --force --sign - "$stage/$name/leech"
codesign --verify --strict --all-architectures "$stage/$name/leech"
cp LICENSE "$stage/$name/"
cp "$compiler/LICENSE" "$compiler/THIRD-PARTY-NOTICES.md" "$compiler/UNICODE-LICENSE.txt" "$stage/$name/third-party/"
cd dist
tar -czf "$name.tar.gz" --no-mac-metadata --no-xattrs --no-acls --no-fflags \
    --uid 0 --gid 0 --uname root --gname wheel -C "$stage" "$name"
shasum -a 256 "$name.tar.gz" > "$name.tar.gz.sha256"
