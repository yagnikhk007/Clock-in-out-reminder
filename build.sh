#!/bin/zsh
# Builds a universal (Apple Silicon + Intel) ClockGuard.app into ./build and zips it for GitHub Releases.
set -e
cd "$(dirname "$0")"
VERSION="${1:-1.0}"
APP="build/ClockGuard.app"
TMP="$(mktemp -d)"

rm -rf build && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

for arch in arm64 x86_64; do
  swiftc -Osize -swift-version 5 -target "$arch-apple-macos13.0" ClockGuard.swift -o "$TMP/ClockGuard-$arch"
done
lipo -create "$TMP"/ClockGuard-arm64 "$TMP"/ClockGuard-x86_64 -output "$APP/Contents/MacOS/ClockGuard"
strip -x "$APP/Contents/MacOS/ClockGuard"

swift make_icon.swift "$TMP/AppIcon.iconset"
iconutil -c icns "$TMP/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>dev.local.clockguard</string>
  <key>CFBundleName</key><string>ClockGuard</string>
  <key>CFBundleExecutable</key><string>ClockGuard</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
</dict></plist>
PLIST

# Stable requirement (by bundle id) so Accessibility permission survives rebuilds/updates.
codesign --force --sign - -r='designated => identifier "dev.local.clockguard"' "$APP"

ditto -c -k --keepParent "$APP" "build/ClockGuard-$VERSION.zip"
rm -rf "$TMP"
echo "Built $APP ($(du -sh "$APP" | cut -f1)) and build/ClockGuard-$VERSION.zip ($(du -h "build/ClockGuard-$VERSION.zip" | cut -f1))"
