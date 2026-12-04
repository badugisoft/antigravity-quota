#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

echo "==> Building AntigravityQuota & WidgetExtension in Release mode..."
cd "$ROOT_DIR"
swift build -c release

APP_NAME="Antigravity Quota.app"
APP_VERSION="${APP_VERSION:-1.4.1}"
BASE_VERSION="${APP_VERSION%%-*}"
IFS='.' read -r MAJOR MINOR PATCH <<< "$BASE_VERSION"
BUILD_NUMBER=$((10#${MAJOR:-0} * 10000 + 10#${MINOR:-0} * 100 + 10#${PATCH:-0}))
BUILD_DIR="$ROOT_DIR/build"
APP_DIR="$BUILD_DIR/$APP_NAME"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
FRAMEWORKS_DIR="$CONTENTS_DIR/Frameworks"
PLUGINS_DIR="$CONTENTS_DIR/PlugIns"

echo "==> Creating macOS App Bundle at $APP_DIR..."
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR"
mkdir -p "$RESOURCES_DIR"
mkdir -p "$FRAMEWORKS_DIR"
mkdir -p "$PLUGINS_DIR"

BIN_PATH="$ROOT_DIR/.build/release/AntigravityQuota"
if [ ! -f "$BIN_PATH" ]; then
    BIN_PATH="$(find "$ROOT_DIR/.build" -type f -name "AntigravityQuota" -perm +111 | grep -E "release/AntigravityQuota$" | head -n 1)"
fi

if [ -z "$BIN_PATH" ] || [ ! -f "$BIN_PATH" ]; then
    echo "Error: Main binary not found!"
    exit 1
fi

echo "==> Copying main binary from $BIN_PATH..."
cp "$BIN_PATH" "$MACOS_DIR/AntigravityQuota"
chmod +x "$MACOS_DIR/AntigravityQuota"

echo "==> Embedding Sparkle.framework..."
SPARKLE_FRAMEWORK="$ROOT_DIR/.build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"
if [ ! -d "$SPARKLE_FRAMEWORK" ]; then
    echo "Error: Sparkle.framework not found at $SPARKLE_FRAMEWORK" >&2
    exit 1
fi
ditto "$SPARKLE_FRAMEWORK" "$FRAMEWORKS_DIR/Sparkle.framework"
if ! otool -l "$MACOS_DIR/AntigravityQuota" | grep -q "@executable_path/../Frameworks"; then
    install_name_tool -add_rpath "@executable_path/../Frameworks" "$MACOS_DIR/AntigravityQuota"
fi

echo "==> Copying AppIcon.icns..."
if [ -f "$ROOT_DIR/Sources/AntigravityQuota/Resources/AppIcon.icns" ]; then
    cp "$ROOT_DIR/Sources/AntigravityQuota/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
fi

echo "==> Generating App Info.plist..."
cat <<EOF > "$CONTENTS_DIR/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>en</string>
        <string>ko</string>
        <string>zh-Hans</string>
        <string>ja</string>
        <string>de</string>
        <string>fr</string>
        <string>es</string>
    </array>
    <key>CFBundleExecutable</key>
    <string>AntigravityQuota</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.badugisoft.AntigravityQuota</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Antigravity Quota</string>
    <key>CFBundleDisplayName</key>
    <string>Antigravity Quota</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${APP_VERSION}</string>
    <key>CFBundleSupportedPlatforms</key>
    <array>
        <string>MacOSX</string>
    </array>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSUserNotificationAlertStyle</key>
    <string>banner</string>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>SUFeedURL</key>
    <string>https://github.com/badugisoft/antigravity-quota/releases/latest/download/appcast.xml</string>
    <key>SUPublicEDKey</key>
    <string>FWFIgJNW92G/aiyMdki97ueIFKY1Ok4hd3E2zSJu7zM=</string>
    <key>SUEnableAutomaticChecks</key>
    <true/>
</dict>
</plist>
EOF

# Assembling WidgetKit Extension Bundle (.appex)
WIDGET_BIN_PATH="$ROOT_DIR/.build/release/AntigravityQuotaWidgetExtension"
if [ ! -f "$WIDGET_BIN_PATH" ]; then
    WIDGET_BIN_PATH="$(find "$ROOT_DIR/.build" -type f -name "AntigravityQuotaWidgetExtension" -perm +111 | grep -E "release/AntigravityQuotaWidgetExtension$" | head -n 1)"
fi

if [ -f "$WIDGET_BIN_PATH" ]; then
    echo "==> Packaging WidgetKit extension from $WIDGET_BIN_PATH..."
    WIDGET_APPEX_DIR="$PLUGINS_DIR/AntigravityQuotaWidget.appex"
    WIDGET_CONTENTS_DIR="$WIDGET_APPEX_DIR/Contents"
    WIDGET_MACOS_DIR="$WIDGET_CONTENTS_DIR/MacOS"
    
    mkdir -p "$WIDGET_MACOS_DIR"
    cp "$WIDGET_BIN_PATH" "$WIDGET_MACOS_DIR/AntigravityQuotaWidgetExtension"
    chmod +x "$WIDGET_MACOS_DIR/AntigravityQuotaWidgetExtension"
    
    cat <<EOF > "$WIDGET_CONTENTS_DIR/Info.plist"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>Antigravity Quota</string>
    <key>CFBundleExecutable</key>
    <string>AntigravityQuotaWidgetExtension</string>
    <key>CFBundleIdentifier</key>
    <string>com.badugisoft.AntigravityQuota.Widget</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>AntigravityQuotaWidgetExtension</string>
    <key>CFBundlePackageType</key>
    <string>XPC!</string>
    <key>CFBundleShortVersionString</key>
    <string>${APP_VERSION}</string>
    <key>CFBundleSupportedPlatforms</key>
    <array>
        <string>MacOSX</string>
    </array>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>LSApplicationCategoryType</key>
    <string>NSExtension</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSExtension</key>
    <dict>
        <key>NSExtensionPointIdentifier</key>
        <string>com.apple.widgetkit-extension</string>
    </dict>
</dict>
</plist>
EOF
fi

echo "==> Code signing setup..."
if [ -z "${SIGN_IDENTITY:-}" ]; then
    SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | grep "Developer ID Application:" | head -n 1 | sed -E 's/.*"([^"]+)".*/\1/' || true)"
fi

if [ -n "$SIGN_IDENTITY" ]; then
    echo "==> Using signing identity: $SIGN_IDENTITY (Hardened Runtime)"
    CODESIGN_ARGS=(--force --options runtime --timestamp --sign "$SIGN_IDENTITY")
else
    echo "==> No Developer ID certificate found; using ad-hoc signing (-)"
    CODESIGN_ARGS=(--force --sign -)
fi

echo "==> Code signing Sparkle.framework (inside-out)..."
SPARKLE_DIR="$FRAMEWORKS_DIR/Sparkle.framework"
codesign "${CODESIGN_ARGS[@]}" "$SPARKLE_DIR/Versions/B/XPCServices/Downloader.xpc"
codesign "${CODESIGN_ARGS[@]}" "$SPARKLE_DIR/Versions/B/XPCServices/Installer.xpc"
codesign "${CODESIGN_ARGS[@]}" "$SPARKLE_DIR/Versions/B/Autoupdate"
codesign "${CODESIGN_ARGS[@]}" "$SPARKLE_DIR/Versions/B/Updater.app"
codesign "${CODESIGN_ARGS[@]}" "$SPARKLE_DIR"

if [ -d "$PLUGINS_DIR/AntigravityQuotaWidget.appex" ]; then
    echo "==> Code signing widget extension with sandboxed entitlements..."
    codesign "${CODESIGN_ARGS[@]}" --entitlements "$ROOT_DIR/scripts/entitlements/widget.entitlements" "$PLUGINS_DIR/AntigravityQuotaWidget.appex"
fi

echo "==> Code signing main app bundle..."
codesign "${CODESIGN_ARGS[@]}" --entitlements "$ROOT_DIR/scripts/entitlements/app.entitlements" "$APP_DIR"
codesign --verify --deep --strict --verbose=2 "$APP_DIR"

echo "==> Done! App bundle created at: $APP_DIR"

if [ -n "$NO_INSTALL" ]; then
    echo "==> Skipping local installation (NO_INSTALL is set)."
    exit 0
fi

# Install locally to /Applications
echo "==> Installing to /Applications/$APP_NAME..."
pkill -f "AntigravityQuota" 2>/dev/null || true
sleep 1
rm -rf "/Applications/AntigravityQuota.app"
rm -rf "/Applications/$APP_NAME"
cp -R "$APP_DIR" "/Applications/$APP_NAME"

echo "==> Registering with LaunchServices & PluginKit..."
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f -R "/Applications/$APP_NAME"
pluginkit -a "/Applications/$APP_NAME/Contents/PlugIns/AntigravityQuotaWidget.appex" || true

echo "==> Refreshing WidgetKit daemon (chronod)..."
killall -9 chronod 2>/dev/null || true

echo "==> Launching installed app from /Applications/$APP_NAME..."
open "/Applications/$APP_NAME"

echo "==> Successfully installed and running!"
