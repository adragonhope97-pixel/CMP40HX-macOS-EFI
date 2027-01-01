#!/bin/bash
# 构建 CMP40HX-ControlPanel.app（macOS 原生控制面板，复用 40hxGen3 全部硬件模块）
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
APP="$HERE/dist/CMP40HX-ControlPanel.app"
BUILD="$HERE/build"
mkdir -p "$BUILD" "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "[1/5] 编译内置提权 helper (x86_64)…"
xcrun clang -arch x86_64 -O2 -Wall -Wextra -o "$BUILD/cmp40hx-gen3-helper" "$HERE/Sources/cmp40hx-gen3-helper.c" \
  -framework IOKit -framework CoreFoundation
cp "$BUILD/cmp40hx-gen3-helper" "$APP/Contents/Resources/cmp40hx-gen3-helper"
chmod 755 "$APP/Contents/Resources/cmp40hx-gen3-helper"

echo "[1b/5] 编译 3D 设置驱动探针与电源升频辅助…"
xcrun clang -arch x86_64 -O2 -Wall -o "$APP/Contents/Resources/cmp40hx-driver-probe" \
  "$HERE/Sources/cmp40hx-driver-probe.m" \
  -framework Foundation -framework AppKit -framework Metal -framework QuartzCore
xcrun clang -arch x86_64 -O2 -Wall -I"$HERE/Sources" -o "$APP/Contents/Resources/cmp40hx-power-helper" \
  "$HERE/Sources/cmp40hx-power-helper.c" -framework IOKit -framework CoreFoundation
chmod 755 "$APP/Contents/Resources/cmp40hx-driver-probe" "$APP/Contents/Resources/cmp40hx-power-helper"
# 系统体检「扩展驱动补全」内置源（NVAccel = IOGLBundleName 修复版）
if [ -d /Library/NullMoth/l6-aux-repo ]; then
  mkdir -p "$APP/Contents/Resources/KextRepo"
  for k in NVAccel NVRMFB NVRMAGDC; do
    [ -d "/Library/NullMoth/l6-aux-repo/$k.kext" ] && rm -rf "$APP/Contents/Resources/KextRepo/$k.kext" && cp -R "/Library/NullMoth/l6-aux-repo/$k.kext" "$APP/Contents/Resources/KextRepo/"
  done
fi
# Metal 全局覆盖层（DYLD 注入库，由「应用」安装到 /Library/NullMoth/libcmp40hx3d.dylib）
xcrun clang -arch x86_64 -O2 -fobjc-arc -dynamiclib -install_name /Library/NullMoth/libcmp40hx3d.dylib \
  -o "$APP/Contents/Resources/libcmp40hx3d.dylib" "$HERE/Sources/cmp40hx-3dshim.m" \
  -framework Foundation -framework Metal -framework QuartzCore -framework IOKit -undefined dynamic_lookup
chmod 755 "$APP/Contents/Resources/libcmp40hx3d.dylib"
cp "$HERE/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
rm -f "$APP/Contents/Resources/WelcomeBanner.jpg"
cp "$HERE/Resources/WelcomeBanner.png" "$APP/Contents/Resources/WelcomeBanner.png"
for s in gen3check.sh gen3repair.sh gen3auto-install.sh; do
  cp "$HERE/Resources/$s" "$APP/Contents/Resources/$s"
  chmod 755 "$APP/Contents/Resources/$s"
done

echo "[2/5] 生成去掉 @main 的 main.swift 副本…"
/usr/bin/python3 - "$HERE/Sources/main.swift" "$BUILD/main_for_panel.swift" <<'PY'
import sys
s = open(sys.argv[1], encoding='utf-8').read()
marker = '@main\nstruct Gen3SwitchApp'
i = s.find(marker)
assert i > 0, 'no @main marker found'
open(sys.argv[2], 'w', encoding='utf-8').write(s[:i])
PY

echo "[3/5] 编译 SwiftUI 控制面板 (x86_64)…"
xcrun swiftc -O -parse-as-library -target x86_64-apple-macos15.0 \
  -o "$APP/Contents/MacOS/CMP40HX-ControlPanel" \
  "$HERE/Sources/RMBridge.swift" "$HERE/Sources/Bandwidth.swift" \
  "$HERE/Sources/ThermalFan.swift" "$HERE/Sources/CrossGPURenderer.swift" \
  "$HERE/Sources/FanFeature.swift" "$HERE/Sources/FanRenderTabs.swift" \
  "$HERE/Sources/RUSDBridge.swift" "$HERE/Sources/GPUBurnEngine.swift" "$HERE/Sources/GlobalHotKeys.swift" \
  "$HERE/Sources/HUDWindow.swift" "$HERE/Sources/GPUControlFeature.swift" "$HERE/Sources/GPUControlViews.swift" \
  "$HERE/Sources/ROCmProbe.swift" \
  "$HERE/Sources/SignalOutput.swift" "$HERE/Sources/ThreeDSettingsModel.swift" \
  "$HERE/Sources/ThreeDPreviewMetal.swift" "$HERE/Sources/ThreeDSettingsViews.swift" \
  "$HERE/Sources/MetalFXEngine.swift" "$HERE/Sources/MetalFXViews.swift" \
  "$HERE/Sources/FSREngine.swift" "$HERE/Sources/FSRViews.swift" \
  "$HERE/Sources/AppSettings.swift" "$HERE/Sources/SpecTextTranslations.swift" \
  "$HERE/Sources/ControlPanelSettingsViews.swift" "$HERE/Sources/WelcomePromoView.swift" \
  "$BUILD/main_for_panel.swift" "$HERE/Sources/ControlPanelMain.swift" \
  -framework SwiftUI -framework AppKit -framework IOKit -framework Metal -framework MetalFX -framework MetalKit -framework QuartzCore -framework IOSurface -framework UniformTypeIdentifiers -framework Carbon

echo "[4/5] 写入 Info.plist…"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
  <key>CFBundleDisplayName</key><string>CMP40HX 控制面板</string>
  <key>CFBundleExecutable</key><string>CMP40HX-ControlPanel</string>
  <key>CFBundleIdentifier</key><string>com.cmp40hx.controlpanel</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>CMP40HX-ControlPanel</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.05</string>
  <key>CFBundleVersion</key><string>11</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "[5/5] ad-hoc 签名并打包 DMG…"
codesign --force --deep -s - "$APP" >/dev/null
codesign -dv "$APP" 2>&1 | grep -E "Identifier|Format|Signature" || true
rm -f "$HERE/dist/CMP40HX-ControlPanel-1.05.dmg" "$HERE/dist/CMP40HX-ControlPanel-1.0.dmg" "$HERE/dist/CMP40HX-ControlPanel-1.1.dmg" "$HERE/dist/CMP40HX-ControlPanel-1.2.dmg"
hdiutil create -volname "CMP40HX 控制面板" -srcfolder "$APP" -ov -format UDZO "$HERE/dist/CMP40HX-ControlPanel-1.05.dmg" >/dev/null
echo "OK: $APP"
echo "OK: $HERE/dist/CMP40HX-ControlPanel-1.05.dmg"
