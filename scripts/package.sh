#!/usr/bin/env bash
# Builds an ad-hoc signed Heicvert.app into ./dist.   Usage: scripts/package.sh [version]
set -euo pipefail

VERSION="${1:-1.0.1}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT/dist/Heicvert.app"

cd "$ROOT"
swift build -c release
BIN="$(swift build -c release --show-bin-path)"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp LICENSE Resources/AppIcon.icns "$APP_DIR/Contents/Resources/"
cp "$BIN/HEIC2PNGApp" "$APP_DIR/Contents/MacOS/Heicvert"
# The command line tool travels inside the app.
mkdir -p "$APP_DIR/Contents/Helpers"
cp "$BIN/heic2png" "$APP_DIR/Contents/Helpers/heic2png"
# Without the debug map, which names the files and folders of the machine that built it.
strip -S "$APP_DIR/Contents/MacOS/Heicvert" "$APP_DIR/Contents/Helpers/heic2png"

cat > "$APP_DIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Heicvert</string>
    <key>CFBundleIdentifier</key><string>io.github.4yvi.Heicvert</string>
    <key>CFBundleExecutable</key><string>Heicvert</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$VERSION</string>
    <key>LSMinimumSystemVersion</key><string>26.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.photography</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeName</key><string>HEIC image</string>
            <key>CFBundleTypeRole</key><string>Viewer</string>
            <key>LSHandlerRank</key><string>Alternate</string>
            <key>LSItemContentTypes</key>
            <array><string>public.heic</string><string>public.heif</string></array>
        </dict>
        <dict>
            <key>CFBundleTypeName</key><string>Folder</string>
            <key>CFBundleTypeRole</key><string>Viewer</string>
            <key>LSHandlerRank</key><string>None</string>
            <key>LSItemContentTypes</key>
            <array><string>public.folder</string></array>
        </dict>
    </array>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP_DIR/Contents/Helpers/heic2png"
codesign --force --sign - "$APP_DIR"
# The disk image and the archive for releases.
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP_DIR" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -ov -volname Heicvert -srcfolder "$STAGE" -format UDZO "$ROOT/dist/Heicvert-$VERSION.dmg"
ditto -c -k --keepParent "$APP_DIR" "$ROOT/dist/Heicvert-$VERSION.zip"

echo "Built: $APP_DIR"
