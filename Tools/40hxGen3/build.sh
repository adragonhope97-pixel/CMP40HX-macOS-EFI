#!/bin/bash
# 构建 40hxGen3.app（无 Xcode 工程依赖，仅需 Command Line Tools）
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
APP="$HERE/dist/40hxGen3.app"
BUILD="$HERE/build"
mkdir -p "$BUILD" "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "[1/4] 编译内置提权 helper (x86_64)…"
xcrun clang -arch x86_64 -O2 -Wall -Wextra -o "$BUILD/cmp40hx-gen3-helper" "$HERE/Sources/cmp40hx-gen3-helper.c" \
  -framework IOKit -framework CoreFoundation
cp "$BUILD/cmp40hx-gen3-helper" "$APP/Contents/Resources/cmp40hx-gen3-helper"
chmod 755 "$APP/Contents/Resources/cmp40hx-gen3-helper"
cp "$HERE/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
for s in gen3check.sh gen3repair.sh gen3auto-install.sh; do
  cp "$HERE/Resources/$s" "$APP/Contents/Resources/$s"
  chmod 755 "$APP/Contents/Resources/$s"
done

echo "[2/4] 编译 SwiftUI 应用 (x86_64)…"
xcrun swiftc -O -parse-as-library -target x86_64-apple-macos15.0 \
  -o "$APP/Contents/MacOS/40hxGen3" \
  "$HERE/Sources/RMBridge.swift" "$HERE/Sources/Bandwidth.swift" \
  "$HERE/Sources/ThermalFan.swift" "$HERE/Sources/CrossGPURenderer.swift" \
  "$HERE/Sources/FanFeature.swift" "$HERE/Sources/FanRenderTabs.swift" \
  "$HERE/Sources/RUSDBridge.swift" "$HERE/Sources/GPUBurnEngine.swift" "$HERE/Sources/GlobalHotKeys.swift" \
  "$HERE/Sources/HUDWindow.swift" "$HERE/Sources/GPUControlFeature.swift" "$HERE/Sources/GPUControlViews.swift" \
  "$HERE/Sources/SignalOutput.swift" "$HERE/Sources/main.swift" \
  -framework SwiftUI -framework AppKit -framework IOKit -framework Metal -framework QuartzCore -framework IOSurface -framework UniformTypeIdentifiers -framework Carbon

echo "[3/4] 写入 Info.plist…"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
  <key>CFBundleDisplayName</key><string>40hxGen3</string>
  <key>CFBundleExecutable</key><string>40hxGen3</string>
  <key>CFBundleIdentifier</key><string>com.cmp40hx.gen3switch</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>40hxGen3</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.15Beta</string>
  <key>CFBundleVersion</key><string>15</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "[4/4] ad-hoc 签名…"
codesign --force --deep -s - "$APP" >/dev/null
codesign -dv "$APP" 2>&1 | grep -E "Identifier|Format|Signature" || true
echo "OK: $APP"
