#!/bin/sh
# Exercise the read-only menu worker without opening a window or scanning real data.
set -eu
exe=${1:-./leech}
test "$(uname -s)" = Darwin
HOME=$(mktemp -d "${TMPDIR:-/tmp}/leech-menu.XXXXXXXX")
export HOME
trap 'rm -rf "$HOME"' EXIT
state="$HOME/Library/Application Support/com.github.cyriltovena.leech"
mkdir -p "$state" "$HOME/.Trash" "$HOME/Downloads" "$HOME/shop/node_modules"
echo '{}' > "$HOME/shop/package.json"
for file in .Trash/old Downloads/manual shop/node_modules/cache; do
    dd if=/dev/urandom of="$HOME/$file" bs=1048576 count=2 2>/dev/null
done
"$exe" --menu-scan
summary="$state/summary.plist"
plutil -lint "$summary"
test "$(plutil -extract cleanup raw "$summary")" = 2097152
test "$(plutil -extract trash raw "$summary")" = 2097152
test "$(plutil -extract free raw "$summary")" -gt 0
test -f "$HOME/Downloads/manual"
mkdir "$HOME/shop/node_modules/.git"
"$exe" --menu-scan
test "$(plutil -extract cleanup raw "$summary")" = 0
test "$(plutil -extract trash raw "$summary")" = 2097152
