#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="ProxySwitch"
BUILD_DIR="build"
APP="$BUILD_DIR/$APP_NAME.app"
INSTALL_DIR="/Applications"
VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Info.plist)
ZIP="releases/${APP_NAME}-v${VERSION}-macOS-arm64.zip"

echo "[1/6] 生成图标资源..."
if [ ! -f icon_1024.png ] || [ make_icon.swift -nt icon_1024.png ]; then
  swift make_icon.swift icon_1024.png >/dev/null
fi
rm -rf "$BUILD_DIR/AppIcon.iconset"
mkdir -p "$BUILD_DIR/AppIcon.iconset"
for spec in "16:icon_16x16" "32:icon_16x16@2x" "32:icon_32x32" "64:icon_32x32@2x" "128:icon_128x128" "256:icon_128x128@2x" "256:icon_256x256" "512:icon_256x256@2x" "512:icon_512x512" "1024:icon_512x512@2x"; do
  px="${spec%%:*}"
  name="${spec##*:}"
  sips -z "$px" "$px" icon_1024.png --out "$BUILD_DIR/AppIcon.iconset/$name.png" >/dev/null
done
iconutil -c icns "$BUILD_DIR/AppIcon.iconset" -o "$BUILD_DIR/AppIcon.icns"

echo "[2/6] 编译..."
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -swift-version 5 -target arm64-apple-macos13.0 \
  ProxyCore.swift ProxyModel.swift ContentView.swift main.swift \
  -framework AppKit -framework SwiftUI -framework Combine \
  -o "$APP/Contents/MacOS/$APP_NAME"

echo "[3/6] 打包..."
cp Info.plist "$APP/Contents/Info.plist"
cp "$BUILD_DIR/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "[4/6] 签名（ad-hoc）..."
codesign --force --deep --sign - "$APP" >/dev/null

echo "[5/6] 生成发布包 $ZIP ..."
mkdir -p releases
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"

echo "[6/6] 安装到 $INSTALL_DIR/$APP_NAME.app ..."
pkill -x "$APP_NAME" 2>/dev/null || true
rm -rf "$INSTALL_DIR/$APP_NAME.app"
cp -R "$APP" "$INSTALL_DIR/$APP_NAME.app"
touch "$INSTALL_DIR/$APP_NAME.app"
shasum -a 256 "$ZIP"
echo "完成: $INSTALL_DIR/$APP_NAME.app"
echo "发布包: $(pwd)/$ZIP"
