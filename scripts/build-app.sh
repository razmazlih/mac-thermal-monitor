#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
configuration="${1:-release}"
case "$configuration" in
    release)
        destination="$PWD/dist/Mac Thermal Monitor.app"
        identifier=com.razmaz.MacThermalMonitor
        architectures=(arm64 x86_64)
        ;;
    debug)
        destination="$PWD/dist/debug/Mac Thermal Monitor.app"
        identifier=com.razmaz.MacThermalMonitor.Debug
        architectures=("$(uname -m)")
        ;;
    *)
        printf 'Usage: %s [release|debug]\n' "$0" >&2
        exit 2
        ;;
esac

executables=()
for architecture in "${architectures[@]}"; do
    build_options=(--arch "$architecture" --configuration "$configuration" --scratch-path "$PWD/.build/$architecture")
    swift build "${build_options[@]}"
    binary_directory="$(swift build "${build_options[@]}" --show-bin-path)"
    executables+=("$binary_directory/MacThermalMonitor")
done

temporary_directory="$(mktemp -d)"
trap 'rm -rf "$temporary_directory"' EXIT
app="$temporary_directory/Mac Thermal Monitor.app"
executable="$app/Contents/MacOS/MacThermalMonitor"
iconset="$temporary_directory/AppIcon.iconset"

mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$iconset"
for size in 16 32 128 256 512; do
    double_size=$((size * 2))
    sips -z "$size" "$size" Packaging/AppIcon.png --out "$iconset/icon_${size}x${size}.png" >/dev/null
    sips -z "$double_size" "$double_size" Packaging/AppIcon.png --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns -o "$app/Contents/Resources/AppIcon.icns" "$iconset"

if [[ "$configuration" == release ]]; then
    xcrun lipo -create "${executables[@]}" -output "$executable"
    for architecture in "${architectures[@]}"; do
        xcrun lipo "$executable" -verify_arch "$architecture"
    done
else
    install -m 755 "${executables[0]}" "$executable"
fi
install -m 644 Packaging/Info.plist "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $identifier" "$app/Contents/Info.plist"
minimum_version="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$app/Contents/Info.plist")"
for architecture in "${architectures[@]}"; do
    binary_minimum="$(xcrun vtool -arch "$architecture" -show-build "$executable" | awk '$1 == "minos" { print $2 }')"
    if [[ "$binary_minimum" != "$minimum_version" ]]; then
        printf 'macOS minimum for %s is %s, expected %s\n' "$architecture" "$binary_minimum" "$minimum_version" >&2
        exit 1
    fi
done
# Keep the signed Sparkle framework and its nested installer services intact.
framework=(".build/$architecture/artifacts/"*/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework)
mkdir -p "$app/Contents/Frameworks"
ditto "${framework[0]}" "$app/Contents/Frameworks/Sparkle.framework"
install_name_tool -add_rpath @executable_path/../Frameworks "$executable"
codesign --force --sign - --identifier "$identifier" "$app"
codesign --verify --strict --all-architectures "$app"

mkdir -p "$(dirname "$destination")"
rm -rf "$destination"
mv "$app" "$destination"
printf '%s\n' "$destination"
