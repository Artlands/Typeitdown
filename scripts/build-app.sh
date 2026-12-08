#!/usr/bin/env bash
set -euo pipefail

export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-/tmp/clang-module-cache}"
export SWIFTPM_MODULECACHE_OVERRIDE="${SWIFTPM_MODULECACHE_OVERRIDE:-/tmp/swiftpm-module-cache}"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/Typeitdown.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

echo "1/4 Building WebEditor assets..."
if [ ! -d "$ROOT_DIR/WebEditor/node_modules" ]; then
  npm ci --prefix "$ROOT_DIR/WebEditor"
fi
npm run build --prefix "$ROOT_DIR/WebEditor"

echo "2/4 Building Swift macOS executable (release)..."
swift build -c release --disable-sandbox --package-path "$ROOT_DIR"

BIN_PATH="$(swift build -c release --disable-sandbox --show-bin-path --package-path "$ROOT_DIR")/Typeitdown"

echo "3/4 Packaging Typeitdown.app..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/Typeitdown"
cp -R "$ROOT_DIR/Sources/Typeitdown/Resources/WebEditor" "$RESOURCES_DIR/WebEditor"
cp "$ROOT_DIR/Sources/Typeitdown/Resources/SampleWelcome.md" "$RESOURCES_DIR/SampleWelcome.md"

# Copy SwiftPM resource bundle if generated alongside binary
SPM_BUNDLE="$(swift build -c release --disable-sandbox --show-bin-path --package-path "$ROOT_DIR")/Typeitdown_Typeitdown.bundle"
if [ -d "$SPM_BUNDLE" ]; then
  cp -R "$SPM_BUNDLE" "$RESOURCES_DIR/"
fi

# Generate AppIcon.icns directly
swift -module-cache-path "$SWIFTPM_MODULECACHE_OVERRIDE" "$ROOT_DIR/scripts/generate-icon.swift" "$RESOURCES_DIR/AppIcon.icns"

cat > "$CONTENTS_DIR/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>Typeitdown</string>
    <key>CFBundleExecutable</key>
    <string>Typeitdown</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.typeitdown.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Typeitdown</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.productivity</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
    <key>CFBundleDocumentTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeExtensions</key>
            <array>
                <string>md</string>
                <string>markdown</string>
                <string>mdown</string>
                <string>mkd</string>
                <string>txt</string>
            </array>
            <key>CFBundleTypeName</key>
            <string>Markdown Document</string>
            <key>CFBundleTypeRole</key>
            <string>Editor</string>
            <key>LSHandlerRank</key>
            <string>Alternate</string>
            <key>LSItemContentTypes</key>
            <array>
                <string>net.daringfireball.markdown</string>
                <string>public.plain-text</string>
            </array>
        </dict>
    </array>
</dict>
</plist>
EOF

echo "4/4 Ad-hoc signing Typeitdown.app..."
codesign --force --deep --sign - "$APP_BUNDLE"
touch "$APP_BUNDLE"

echo "Done! App bundle ready at: $APP_BUNDLE"
