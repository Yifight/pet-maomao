#!/bin/bash
# 构建 毛毛.app（需要 macOS 14+，已安装 Xcode Command Line Tools）
set -e
cd "$(dirname "$0")"
APP="毛毛.app"
swiftc -swift-version 5 -O Sources/App/main.swift -o build/Maomao -framework AppKit -framework QuartzCore
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp build/Maomao "$APP/Contents/MacOS/Maomao"
cp Info.plist "$APP/Contents/Info.plist"
cp build/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp build/Resources/menu_icon.png "$APP/Contents/Resources/menu_icon.png"
cp -R build/Resources/frames "$APP/Contents/Resources/frames"
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true
echo "built $APP"
