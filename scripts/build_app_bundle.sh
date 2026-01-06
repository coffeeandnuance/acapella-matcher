#!/usr/bin/env bash
set -euo pipefail

APP_NAME="AcapellaMatcher"
PRODUCT_NAME="acapella-matcher"
BUILD_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="$BUILD_ROOT/.build/release"
DIST_DIR="$BUILD_ROOT/dist"
APP_DIR="$DIST_DIR/${APP_NAME}.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "➡️  Building release binary…"
swift build -c release --product "$PRODUCT_NAME"

echo "➡️  Preparing app bundle structure…"
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

echo "➡️  Copying binary…"
cp "$BUILD_DIR/$PRODUCT_NAME" "$MACOS_DIR/$APP_NAME"
chmod +x "$MACOS_DIR/$APP_NAME"

echo "➡️  Writing Info.plist…"
cat > "$CONTENTS_DIR/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>AcapellaMatcher</string>
    <key>CFBundleIdentifier</key>
    <string>com.example.acapellamatcher</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>AcapellaMatcher</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

echo "✅  App bundle ready at $APP_DIR"
echo "   Share it by compressing the 'dist/AcapellaMatcher.app' folder:"
echo "   $ cd \"$DIST_DIR\" && zip -r AcapellaMatcher.zip ${APP_NAME}.app"
