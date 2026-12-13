#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tools=(.build/arm64/artifacts/*/Sparkle/bin/sign_update)
sign() {
    if [[ -n "${SPARKLE_PRIVATE_KEY:-}" ]]; then
        printf '%s\n' "$SPARKLE_PRIVATE_KEY" | "${tools[0]}" --ed-key-file - "$@"
    else
        "${tools[0]}" --account com.razmaz.MacThermalMonitor.Updates "$@"
    fi
}
cd dist
app="Mac Thermal Monitor.app"
tools[0]="../${tools[0]}"
archive=Mac-Thermal-Monitor-universal.zip
plist="$app/Contents/Info.plist"
test "$(plutil -extract SUVerifyUpdateBeforeExtraction raw "$plist")" = true
test "$(plutil -extract SURequireSignedFeed raw "$plist")" = true
version=$(plutil -extract CFBundleShortVersionString raw "$plist")
build=$(plutil -extract CFBundleVersion raw "$plist")
minimum=$(plutil -extract LSMinimumSystemVersion raw "$plist")
codesign --verify --deep --strict --all-architectures "$app"
ditto -c -k --keepParent --norsrc "$app" "$archive"
signature=$(sign -p "$archive")
url="https://github.com/razmazlih/mac-thermal-monitor/releases/download/v$version/$archive"
cat > appcast.xml <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
<channel>
<title>Mac Thermal Monitor</title>
<item>
<title>Mac Thermal Monitor $version</title>
<sparkle:version>$build</sparkle:version>
<sparkle:shortVersionString>$version</sparkle:shortVersionString>
<sparkle:minimumSystemVersion>$minimum</sparkle:minimumSystemVersion>
<enclosure url="$url" length="$(stat -f %z "$archive")" type="application/octet-stream" sparkle:edSignature="$signature"/>
</item>
</channel>
</rss>
XML
sign appcast.xml
sign --verify appcast.xml
swift ../scripts/verify-update.swift "$plist" appcast.xml "$archive"
shasum -a 256 "$archive" > "$archive.sha256"
