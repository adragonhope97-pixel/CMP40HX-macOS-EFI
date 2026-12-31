#!/bin/bash
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="$HERE/build/smoke"
mkdir -p "$BUILD"

python3 - "$HERE/Sources/main.swift" "$BUILD/main_for_panel.swift" "$HERE/Sources/ControlPanelMain.swift" "$BUILD/ControlPanelMain_noentry.swift" <<'PY'
import sys
s = open(sys.argv[1], encoding='utf-8').read()
i = s.find('@main\nstruct Gen3SwitchApp')
assert i > 0
open(sys.argv[2], 'w', encoding='utf-8').write(s[:i])
s2 = open(sys.argv[3], encoding='utf-8').read()
m = '@main\nstruct CMP40HXControlPanelApp'
j = s2.find(m)
assert j > 0
open(sys.argv[4], 'w', encoding='utf-8').write(s2[:j] + s2[j:].replace('@main\n', '', 1))
PY

xcrun swiftc -O -parse-as-library -target x86_64-apple-macos15.0 \
  -o "$BUILD/cp-smoke" \
  "$HERE/Sources/RMBridge.swift" "$HERE/Sources/Bandwidth.swift" \
  "$HERE/Sources/ThermalFan.swift" "$HERE/Sources/CrossGPURenderer.swift" \
  "$HERE/Sources/FanFeature.swift" "$HERE/Sources/FanRenderTabs.swift" \
  "$HERE/Sources/RUSDBridge.swift" "$HERE/Sources/GPUBurnEngine.swift" "$HERE/Sources/GlobalHotKeys.swift" \
  "$HERE/Sources/HUDWindow.swift" "$HERE/Sources/GPUControlFeature.swift" "$HERE/Sources/GPUControlViews.swift" \
  "$HERE/Sources/SignalOutput.swift" "$HERE/Sources/ThreeDSettingsModel.swift" \
  "$HERE/Sources/ThreeDPreviewMetal.swift" "$HERE/Sources/ThreeDSettingsViews.swift" \
  "$HERE/Sources/MetalFXEngine.swift" "$HERE/Sources/MetalFXViews.swift" \
  "$HERE/Sources/AppSettings.swift" "$HERE/Sources/SpecTextTranslations.swift" \
  "$HERE/Sources/ControlPanelSettingsViews.swift" "$HERE/Sources/WelcomePromoView.swift" \
  "$BUILD/main_for_panel.swift" "$BUILD/ControlPanelMain_noentry.swift" \
  "$HERE/Tests/SmokeMain.swift" \
  -framework SwiftUI -framework AppKit -framework IOKit -framework Metal -framework MetalFX -framework MetalKit -framework QuartzCore -framework IOSurface -framework UniformTypeIdentifiers -framework Carbon

DYLD_LIBRARY_PATH=/Library/GPUBundles/nvmtl "$BUILD/cp-smoke" "$HERE/Tests/output"
