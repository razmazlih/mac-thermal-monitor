#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
configuration="${1:-release}"
case "$configuration" in
    release)
        destination="$PWD/dist/Mac Thermal Monitor.app"
        identifier=com.razmaz.MacThermalMonitor
        ;;
    debug)
        destination="$PWD/dist/debug/Mac Thermal Monitor.app"
        identifier=com.razmaz.MacThermalMonitor.Debug
        ;;
    *)
        printf 'Usage: %s [release|debug]\n' "$0" >&2
        exit 2
        ;;
esac

swift build --arch arm64 --configuration "$configuration"
binary_directory="$(swift build --arch arm64 --configuration "$configuration" --show-bin-path)"
temporary_directory="$(mktemp -d)"
trap 'rm -rf "$temporary_directory"' EXIT
app="$temporary_directory/Mac Thermal Monitor.app"

mkdir -p "$app/Contents/MacOS"
install -m 755 "$binary_directory/MacThermalMonitor" "$app/Contents/MacOS/MacThermalMonitor"
install -m 644 Packaging/Info.plist "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $identifier" "$app/Contents/Info.plist"
codesign --force --sign - --identifier "$identifier" "$app"
codesign --verify --strict "$app"

mkdir -p "$(dirname "$destination")"
rm -rf "$destination"
mv "$app" "$destination"
printf '%s\n' "$destination"
