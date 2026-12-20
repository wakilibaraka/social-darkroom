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

# Generate crisp darkroom AppIcon.icns using Pillow + iconutil
ICON_TMP="$(mktemp -d)"
trap 'rm -rf "$ICON_TMP"' EXIT
ICONSET="$ICON_TMP/AppIcon.iconset"
mkdir -p "$ICONSET"

if python3 -c "import PIL" 2>/dev/null; then
  python3 - "$ICONSET" <<'EOF'
import math, os, sys
from PIL import Image, ImageDraw

iconset = sys.argv[1]
size = 1024
img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
draw = ImageDraw.Draw(img)

# Rounded squircle darkroom tile
pad = 72
draw.rounded_rectangle([pad, pad, size - pad, size - pad], radius=210, fill=(19, 21, 26, 255), outline=(56, 62, 74, 255), width=8)

# Subtle radial amber ring + aperture blades
cx, cy = size // 2, size // 2
for r, col, w in [
    (315, (42, 46, 56, 255), 14),
    (260, (242, 184, 75, 255), 16),
]:
    draw.ellipse([cx - r, cy - r, cx + r, cy + r], outline=col, width=w)

# Color-cube trio dots representing RGB LUTs
dots = [
    (cx, cy - 115, 76, (238, 92, 82, 235)),
    (cx - 102, cy + 68, 76, (88, 208, 134, 235)),
    (cx + 102, cy + 68, 76, (88, 158, 245, 235)),
]
overlay = Image.new("RGBA", (size, size), (0, 0, 0, 0))
od = ImageDraw.Draw(overlay)
for dx, dy, dr, col in dots:
    od.ellipse([dx - dr, dy - dr, dx + dr, dy + dr], fill=col)
img = Image.alpha_composite(img, overlay)

# Center aperture diamond/hex highlight
d2 = ImageDraw.Draw(img)
d2.ellipse([cx - 38, cy - 38, cx + 38, cy + 38], fill=(19, 21, 26, 255), outline=(242, 184, 75, 255), width=10)

for px, name in [
    (16, "icon_16x16.png"), (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"), (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"), (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"), (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"), (1024, "icon_512x512@2x.png"),
]:
    img.resize((px, px), Image.Resampling.LANCZOS).save(os.path.join(iconset, name), "PNG")
EOF
  iconutil -c icns "$ICONSET" -o "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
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
  <string>1.0.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>15.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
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
