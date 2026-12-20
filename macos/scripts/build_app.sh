#!/usr/bin/env bash
set -euo pipefail

MACOS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "$MACOS_DIR/.." && pwd)"
APP_NAME="Social Darkroom"
BUILD_OUT="$MACOS_DIR/build"
APP_BUNDLE="$BUILD_OUT/$APP_NAME.app"
INSTALL_DIR="/Applications"
NO_INSTALL=0

for arg in "$@"; do
  case "$arg" in
    --no-install) NO_INSTALL=1 ;;
  esac
done

if [ -d "/Applications/Xcode.app/Contents/Developer" ]; then
  export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
fi

echo "Building $APP_NAME (Release) with Brightroom Metal engine..."
cd "$MACOS_DIR"
swift build -c release

BIN_DIR="$(swift build -c release --show-bin-path)"
BIN_PATH="$BIN_DIR/SocialDarkroom"
if [ ! -f "$BIN_PATH" ]; then
  echo "ERROR: release binary not found at $BIN_PATH" >&2
  exit 1
fi

echo "Assembling $APP_BUNDLE ..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources/luts"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/SocialDarkroom"
chmod +x "$APP_BUNDLE/Contents/MacOS/SocialDarkroom"

# Bundle open-source .cube LUTs
cp "$REPO_ROOT/resources/luts/"*.cube "$APP_BUNDLE/Contents/Resources/luts/"

# CRITICAL: Copy SwiftPM resource bundles (Brightroom Metal shader libraries) into both Resources and MacOS
for bundle in "$BIN_DIR"/*.bundle; do
  if [ -d "$bundle" ]; then
    echo "  Bundling $(basename "$bundle")"
    cp -R "$bundle" "$APP_BUNDLE/Contents/Resources/"
    cp -R "$bundle" "$APP_BUNDLE/Contents/MacOS/"
  fi
done

# Generate crisp darkroom AppIcon.icns from canonical generator script
ICON_TMP="$(mktemp -d)"
trap 'rm -rf "$ICON_TMP"' EXIT
ICONSET="$ICON_TMP/AppIcon.iconset"
mkdir -p "$ICONSET"

if python3 -c "import PIL" 2>/dev/null; then
  echo "Generating AppIcon.icns via generate_icon.py ..."
  python3 "$MACOS_DIR/scripts/generate_icon.py" --iconset "$ICONSET"
  iconutil -c icns "$ICONSET" -o "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
else
  echo "WARNING: Python Pillow not found; building without AppIcon.icns" >&2
fi

cat > "$APP_BUNDLE/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>SocialDarkroom</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIdentifier</key>
  <string>com.wakilibaraka.social-darkroom</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>Social Darkroom</string>
  <key>CFBundleDisplayName</key>
  <string>Social Darkroom</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>1.1.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSApplicationCategoryType</key>
  <string>public.app-category.photography</string>
  <key>LSMinimumSystemVersion</key>
  <string>15.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSHumanReadableCopyright</key>
  <string>Copyright © 2026 Baraka Wakili. MIT License.</string>
  <key>NSSupportsAutomaticGraphicsSwitching</key>
  <true/>
  <key>CFBundleDocumentTypes</key>
  <array>
    <dict>
      <key>CFBundleTypeName</key>
      <string>Photo Folder</string>
      <key>CFBundleTypeRole</key>
      <string>Viewer</string>
      <key>LSHandlerRank</key>
      <string>Alternate</string>
      <key>LSItemContentTypes</key>
      <array>
        <string>public.folder</string>
      </array>
    </dict>
    <dict>
      <key>CFBundleTypeName</key>
      <string>Photograph</string>
      <key>CFBundleTypeRole</key>
      <string>Editor</string>
      <key>LSHandlerRank</key>
      <string>Alternate</string>
      <key>LSItemContentTypes</key>
      <array>
        <string>public.image</string>
        <string>public.jpeg</string>
        <string>public.png</string>
        <string>public.heic</string>
        <string>public.camera-raw-image</string>
      </array>
    </dict>
    <dict>
      <key>CFBundleTypeName</key>
      <string>Social Darkroom Recipe</string>
      <key>CFBundleTypeRole</key>
      <string>Editor</string>
      <key>LSHandlerRank</key>
      <string>Alternate</string>
      <key>LSItemContentTypes</key>
      <array>
        <string>public.json</string>
      </array>
    </dict>
  </array>
  <key>CFBundleURLTypes</key>
  <array>
    <dict>
      <key>CFBundleURLName</key>
      <string>com.wakilibaraka.social-darkroom.url</string>
      <key>CFBundleURLSchemes</key>
      <array>
        <string>social-darkroom</string>
      </array>
    </dict>
  </array>
</dict>
</plist>
PLIST

echo "Ad-hoc signing $APP_BUNDLE ..."
codesign --force --deep --sign - "$APP_BUNDLE"

if [ "$NO_INSTALL" -eq 0 ]; then
  echo "Installing to $INSTALL_DIR/$APP_NAME.app ..."
  rm -rf "$INSTALL_DIR/$APP_NAME.app"
  cp -R "$APP_BUNDLE" "$INSTALL_DIR/$APP_NAME.app"
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$INSTALL_DIR/$APP_NAME.app" || true
  echo "Installed: $INSTALL_DIR/$APP_NAME.app"
else
  echo "Built: $APP_BUNDLE"
fi
