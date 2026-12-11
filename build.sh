#!/bin/zsh
# Compila MemoryMonitor.app (binario universal arm64 + x86_64) y opcionalmente el zip de release.
set -e
cd "$(dirname "$0")"
VERSION="${VERSION:-1.2.0}"
APP="build/MemoryMonitor.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# Icono: Resources/icon-1024.png (regenerar con: swift Tools/make-icon.swift Resources/icon-1024.png)
ICONSET="build/AppIcon.iconset"
mkdir -p "$ICONSET"
for sz in 16 32 128 256 512; do
  sips -z $sz $sz Resources/icon-1024.png --out "$ICONSET/icon_${sz}x${sz}.png" >/dev/null
  sips -z $((sz*2)) $((sz*2)) Resources/icon-1024.png --out "$ICONSET/icon_${sz}x${sz}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET"
for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target "$arch-apple-macos13.0" \
    -o "build/MemoryMonitor-$arch" Sources/MemoryMonitor.swift
done
lipo -create build/MemoryMonitor-arm64 build/MemoryMonitor-x86_64 -output "$APP/Contents/MacOS/MemoryMonitor"
rm build/MemoryMonitor-arm64 build/MemoryMonitor-x86_64
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>MemoryMonitor</string>
  <key>CFBundleDisplayName</key><string>MemoryMonitor</string>
  <key>CFBundleIdentifier</key><string>io.github.johnlobo.memorymonitor</string>
  <key>CFBundleExecutable</key><string>MemoryMonitor</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSUIElement</key><true/>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>NSHumanReadableCopyright</key><string>johnlobo</string>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
if [[ "$1" == "--zip" ]]; then
  ditto -c -k --keepParent "$APP" "build/MemoryMonitor-$VERSION.zip"
  echo "OK: build/MemoryMonitor-$VERSION.zip"
fi
echo "OK: $APP"
