#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
image=dist/Mac-Thermal-Monitor-universal.dmg
app="Mac Thermal Monitor.app"
work=$(mktemp -d)
mount="$work/volume"
trap 'if [[ -d "$mount" ]]; then hdiutil detach "$mount" || exit 1; fi; rm -rf "$work"' EXIT
python3 -m venv "$work/tools"
"$work/tools/bin/python" -m pip install --disable-pip-version-check dmgbuild==1.6.5
"$work/tools/bin/dmgbuild" -s Packaging/dmg.py "Mac Thermal Monitor" "$work/install.dmg"
hdiutil attach -readonly -nobrowse -mountpoint "$mount" "$work/install.dmg"
test "$(readlink "$mount/Applications")" = /Applications
test -s "$mount/.DS_Store"
codesign --verify --deep --strict --all-architectures "$mount/$app"
cmp "dist/$app/Contents/Info.plist" "$mount/$app/Contents/Info.plist"
hdiutil detach "$mount"
mv "$work/install.dmg" "$image"
