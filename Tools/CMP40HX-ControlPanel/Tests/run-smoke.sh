#!/bin/bash
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="$HERE/build/smoke"
# 冒烟测试必须隔离本机已注入的全局覆盖层环境变量（否则基线渲染/探针会被当前 /Library/NullMoth 配置影响）
unset DYLD_INSERT_LIBRARIES CMP40HX_3D_OVERRIDE_CONF CMP40HX_3D_SHIM_LOG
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
  "$HERE/Sources/ROCmProbe.swift" \
  "$HERE/Sources/SignalOutput.swift" "$HERE/Sources/ThreeDSettingsModel.swift" \
  "$HERE/Sources/ThreeDPreviewMetal.swift" "$HERE/Sources/ThreeDSettingsViews.swift" \
  "$HERE/Sources/MetalFXEngine.swift" "$HERE/Sources/MetalFXViews.swift" \
  "$HERE/Sources/FSREngine.swift" "$HERE/Sources/FSRViews.swift" \
  "$HERE/Sources/AppSettings.swift" "$HERE/Sources/SpecTextTranslations.swift" \
  "$HERE/Sources/ControlPanelSettingsViews.swift" "$HERE/Sources/WelcomePromoView.swift" \
  "$BUILD/main_for_panel.swift" "$BUILD/ControlPanelMain_noentry.swift" \
  "$HERE/Tests/SmokeMain.swift" \
  -framework SwiftUI -framework AppKit -framework IOKit -framework Metal -framework MetalFX -framework MetalKit -framework QuartzCore -framework IOSurface -framework UniformTypeIdentifiers -framework Carbon

DYLD_LIBRARY_PATH=/Library/GPUBundles/nvmtl "$BUILD/cp-smoke" "$HERE/Tests/output"

# ---- Metal 全局覆盖层（libcmp40hx3d.dylib）注入真机测试 ----
echo ""
echo "=== 7. Metal 全局覆盖层注入测试 ==="
xcrun clang -arch x86_64 -O2 -fobjc-arc -dynamiclib -install_name /Library/NullMoth/libcmp40hx3d.dylib \
  -o "$BUILD/libcmp40hx3d.dylib" "$HERE/Sources/cmp40hx-3dshim.m" \
  -framework Foundation -framework Metal -framework QuartzCore -framework IOKit -undefined dynamic_lookup
xcrun clang -arch x86_64 -O2 -w -o "$BUILD/glprobe" "$HERE/Tests/GLProbe.c" -framework OpenGL -framework CoreFoundation
xcrun clang -arch x86_64 -O2 -fobjc-arc -o "$BUILD/shimprobe" "$HERE/Tests/ShimProbe.m" \
  -framework Foundation -framework Metal -framework QuartzCore -framework AppKit
SHIM="$BUILD/libcmp40hx3d.dylib"
PROBE="$BUILD/shimprobe"
export DYLD_LIBRARY_PATH=/Library/GPUBundles/nvmtl
cat > "$BUILD/shim-on.plist" <<'PL'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>active</key><true/>
<key>global</key><dict><key>aniso</key><string>16</string><key>vsync</key><string>off</string><key>tripleBuffer</key><string>2</string></dict>
<key>programs</key><dict/>
</dict></plist>
PL
cat > "$BUILD/shim-prog.plist" <<'PL'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>active</key><true/>
<key>global</key><dict/>
<key>programs</key><dict><key>shimprobe</key><dict><key>aniso</key><string>16</string></dict></dict>
</dict></plist>
PL
cat > "$BUILD/shim-off.plist" <<'PL'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>active</key><false/>
<key>global</key><dict><key>aniso</key><string>16</string></dict>
<key>programs</key><dict/>
</dict></plist>
PL
BASE=$("$PROBE" render 2>/dev/null | grep RENDER || true)
echo "baseline: $BASE"
echo "$BASE" | grep -q "mean=0.2000" || { echo "FAIL: 基线渲染应为 0.2000"; exit 1; }
OFFOUT=$(CMP40HX_3D_OVERRIDE_CONF="$BUILD/shim-off.plist" DYLD_INSERT_LIBRARIES="$SHIM" "$PROBE" render 2>/dev/null | grep RENDER || true)
echo "injected(active=false): $OFFOUT"
echo "$OFFOUT" | grep -q "mean=0.2000" || { echo "FAIL: 关闭配置不应改变渲染"; exit 1; }
ONOUT=$(CMP40HX_3D_OVERRIDE_CONF="$BUILD/shim-on.plist" DYLD_INSERT_LIBRARIES="$SHIM" "$PROBE" render 2>/dev/null | grep RENDER || true)
echo "injected(aniso=16): $ONOUT"
echo "$ONOUT" | grep -q "mean=0.4980" || { echo "FAIL: aniso=16 注入未改变 40HX 采样结果"; exit 1; }
PROGOUT=$(CMP40HX_3D_OVERRIDE_CONF="$BUILD/shim-prog.plist" DYLD_INSERT_LIBRARIES="$SHIM" "$PROBE" render 2>/dev/null | grep RENDER || true)
echo "injected(program override shimprobe aniso=16): $PROGOUT"
echo "$PROGOUT" | grep -q "mean=0.4980" || { echo "FAIL: 程序档案覆盖未生效"; exit 1; }
LAYEROUT=$(CMP40HX_3D_OVERRIDE_CONF="$BUILD/shim-on.plist" DYLD_INSERT_LIBRARIES="$SHIM" "$PROBE" layer 2>/dev/null | grep LAYER || true)
echo "$LAYEROUT"
echo "$LAYEROUT" | grep -q "LAYER init maximumDrawableCount=2 displaySyncEnabled=0" || { echo "FAIL: 图层初始化未强制 tripleBuffer=2/vsync=off"; exit 1; }
echo "$LAYEROUT" | grep -q "LAYER afterSet maximumDrawableCount=2 displaySyncEnabled=0" || { echo "FAIL: 应用改写后未保持强制值"; exit 1; }
echo "$LAYEROUT" | grep -q "LAYER afterOff maximumDrawableCount=2 displaySyncEnabled=0" || { echo "FAIL: afterOff 未保持 vsync=off"; exit 1; }
# --- v2: MSAA 强制 / 后处理 / 采样器附加项 ---
mkplist() { # $1=path $2..=key=value
  local out="$1"; shift
  /usr/bin/python3 - "$out" "$@" <<'PY'
import sys, plistlib
out=sys.argv[1]; kv={}
for a in sys.argv[2:]:
    k,v=a.split('=',1); kv[k]=v
plistlib.dump({'active': True, 'global': kv, 'programs': {}}, open(out,'wb'))
PY
}
SH() { local pl="$1"; shift; CMP40HX_3D_OVERRIDE_CONF="$pl" DYLD_INSERT_LIBRARIES="$SHIM" "$PROBE" "$@" 2>/dev/null; }
mkplist "$BUILD/shim-msaa.plist" aaMode=replace aaSamples=4
mkplist "$BUILD/shim-trans.plist" aaTransparency=4
mkplist "$BUILD/shim-fxaa.plist" fxaa=1
mkplist "$BUILD/shim-fxaa-gamma.plist" fxaa=1 aaGamma=1
mkplist "$BUILD/shim-mfaa.plist" mfaa=1
mkplist "$BUILD/shim-opt.plist" aniso=16 texAnisoOpt=off
mkplist "$BUILD/shim-sharpen.plist" sharpen=1
mkplist "$BUILD/shim-ao.plist" ambientOcc=quality

# 强制 4x MSAA（颜色）
MS0=$("$PROBE" msaa 2>/dev/null | grep MSAA || true); echo "msaa baseline: $MS0"
echo "$MS0" | grep -q "intermediate=0 .*nonBlack=1326" || { echo "FAIL: MSAA 基线应无中间像素"; exit 1; }
MS1=$(SH "$BUILD/shim-msaa.plist" msaa | grep MSAA || true); echo "msaa injected: $MS1"
echo "$MS1" | grep -Eq "status=4 intermediate=[1-9][0-9]* nonBlack=" || { echo "FAIL: 强制 4x MSAA 未产生抗锯齿边缘"; exit 1; }
# 强制 4x MSAA（深度 resolve）
MD0=$("$PROBE" msaadepth 2>/dev/null | grep MSAA || true); echo "msaadepth baseline: $MD0"
MD1=$(SH "$BUILD/shim-msaa.plist" msaadepth | grep MSAA || true); echo "msaadepth injected: $MD1"
echo "$MD1" | grep -Eq "status=4 intermediate=[1-9][0-9]* .*depthWritten=[1-9]" || { echo "FAIL: 强制 MSAA 深度 resolve 失败"; exit 1; }
# 透明度 AA (alphaToCoverage，aaMode=应用控制时也强制 4x)
TR1=$(SH "$BUILD/shim-trans.plist" msaa | grep MSAA || true); echo "transparency 4x injected: $TR1"
echo "$TR1" | grep -Eq "intermediate=[1-9][0-9]*" || { echo "FAIL: 透明度 AA 未强制 MSAA/a2c"; exit 1; }
# 各向异性采样优化=关 抵消 aniso=16
OPT1=$(SH "$BUILD/shim-opt.plist" render | grep RENDER || true); echo "aniso16+optOff: $OPT1"
echo "$OPT1" | grep -q "mean=0.2000" || { echo "FAIL: texAnisoOpt=off 未强制 maxAnisotropy=1"; exit 1; }
# FXAA
P0=$("$PROBE" post 1 2>/dev/null | grep "POST frame=0" || true); echo "post baseline: $P0"
echo "$P0" | grep -q "intermediate=0 " || { echo "FAIL: 后处理基线硬边应无中间像素"; exit 1; }
PF=$(SH "$BUILD/shim-fxaa.plist" post 1 | grep "POST frame=0" || true); echo "post fxaa: $PF"
echo "$PF" | grep -Eq "status=4 intermediate=[1-9][0-9]*" || { echo "FAIL: FXAA 未产生边缘平滑"; exit 1; }
PFG=$(SH "$BUILD/shim-fxaa-gamma.plist" post 1 | grep "POST frame=0" || true); echo "post fxaa+gamma: $PFG"
echo "$PFG" | grep -Eq "status=4 intermediate=[1-9][0-9]*" || { echo "FAIL: FXAA+gamma 运行失败"; exit 1; }
PFSUM=$(echo "$PF" | sed -n 's/.*sumR=\([0-9]*\).*/\1/p'); PFGSUM=$(echo "$PFG" | sed -n 's/.*sumR=\([0-9]*\).*/\1/p')
[ "$PFSUM" != "$PFGSUM" ] || { echo "FAIL: aaGamma 开/关输出应不同"; exit 1; }
# MFAA（多帧采样）：两帧边缘过渡不同
PM=$(SH "$BUILD/shim-mfaa.plist" post 2 | grep "POST frame=" || true); echo "$PM"
echo "$PM" | grep -Eq "frame=0 status=4 intermediate=[1-9][0-9]*" || { echo "FAIL: MFAA 第 0 帧无亚像素采样效果"; exit 1; }
echo "$PM" | grep -Eq "frame=1 status=4 intermediate=[1-9][0-9]*" || { echo "FAIL: MFAA 第 1 帧无历史累积效果"; exit 1; }
MF0=$(echo "$PM" | sed -n 's/.*frame=0 .*intermediate=\([0-9]*\).*/\1/p'); MF1=$(echo "$PM" | sed -n 's/.*frame=1 .*intermediate=\([0-9]*\).*/\1/p')
[ "$MF0" != "$MF1" ] || { echo "FAIL: MFAA 两帧结果不应完全相同"; exit 1; }
# 锐化 / 环境光遮蔽（图案场景定量比较）
PA0=$("$PROBE" postpat 1 2>/dev/null | grep "POST frame=0" || true); echo "pattern baseline: $PA0"
PAS=$(SH "$BUILD/shim-sharpen.plist" postpat 1 | grep "POST frame=0" || true); echo "pattern sharpen: $PAS"
PAA=$(SH "$BUILD/shim-ao.plist" postpat 1 | grep "POST frame=0" || true); echo "pattern ao: $PAA"
/usr/bin/python3 - "$PA0" "$PAS" "$PAA" <<'PY'
import re, sys
def val(s, k):
    m = re.search(k + r"=([0-9.]+)", s)
    return float(m.group(1)) if m else None
b, sh, ao = sys.argv[1], sys.argv[2], sys.argv[3]
bv, sv, av = val(b, "var"), val(sh, "var"), val(ao, "var")
bm, am = val(b, "mean"), val(ao, "mean")
assert bv and sv and av and bm and am, (b, sh, ao)
assert sv > bv * 1.05, ("sharpen variance should rise", bv, sv)
assert am < bm - 0.5, ("AO mean should drop", bm, am)
print("pattern checks OK: var %.1f -> %.1f (sharpen), mean %.2f -> %.2f (AO)" % (bv, sv, bm, am))
PY

# 负 LOD 偏移（texLodBias）：采样器层 lodMinClamp 改写——allow 把 0 放宽到 -4；clamp 把显式 -2 钳到 0
mkplist "$BUILD/shim-lod-allow.plist" texLodBias=allow
mkplist "$BUILD/shim-lod-clamp.plist" texLodBias=clamp
rm -f "$BUILD/shim-lod-allow.log" "$BUILD/shim-lod-clamp.log"
LOD0=$("$PROBE" lod 2>/dev/null | grep "^LOD" || true); echo "lod baseline: $LOD0"
LODA=$(CMP40HX_3D_OVERRIDE_CONF="$BUILD/shim-lod-allow.plist" DYLD_INSERT_LIBRARIES="$SHIM" CMP40HX_3D_SHIM_LOG="$BUILD/shim-lod-allow.log" "$PROBE" lod 2>/dev/null | grep "^LOD" || true); echo "lod allow: $LODA"
LODC=$(CMP40HX_3D_OVERRIDE_CONF="$BUILD/shim-lod-clamp.plist" DYLD_INSERT_LIBRARIES="$SHIM" CMP40HX_3D_SHIM_LOG="$BUILD/shim-lod-clamp.log" "$PROBE" lod 2>/dev/null | grep "^LOD" || true); echo "lod clamp: $LODC"
echo "$LOD0" | grep -q "^LOD defaultMean=" || { echo "FAIL: lod 基线未输出"; exit 1; }
echo "$LODA" | grep -q "^LOD defaultMean=" || { echo "FAIL: lod allow 运行失败"; exit 1; }
echo "$LODC" | grep -q "^LOD defaultMean=" || { echo "FAIL: lod clamp 运行失败"; exit 1; }
grep -q "lodMin 0->-4" "$BUILD/shim-lod-allow.log" || { echo "FAIL: texLodBias=allow 未把 lodMinClamp 0 放宽到 -4"; exit 1; }
grep -q "lodMin -2->0" "$BUILD/shim-lod-clamp.log" || { echo "FAIL: texLodBias=clamp 未把显式 lodMinClamp -2 钳到 0"; exit 1; }
grep -q -- "->-4" "$BUILD/shim-lod-clamp.log" && { echo "FAIL: texLodBias=clamp 不应出现 -4"; exit 1; }
grep -q "lodMin -2->-2" "$BUILD/shim-lod-allow.log" || { echo "FAIL: texLodBias=allow 不应改动应用已设的负 lodMinClamp(-2)"; exit 1; }

# VR 可变速率超级取样（固定注视点后处理）：中心像素不变、四角边缘方差明显下降；auto 仅 ≥1080p 启用
mkplist "$BUILD/shim-vrs-on.plist" vrVrs=on
mkplist "$BUILD/shim-vrs-auto.plist" vrVrs=auto
mkplist "$BUILD/shim-vrs-off.plist" vrVrs=off
VR0=$("$PROBE" vrs 256 256 2>/dev/null | grep "^VRS" || true); echo "vrs baseline(256): $VR0"
VR1=$(SH "$BUILD/shim-vrs-on.plist" vrs 256 256 | grep "^VRS" || true); echo "vrs on(256): $VR1"
VR2=$(SH "$BUILD/shim-vrs-off.plist" vrs 256 256 | grep "^VRS" || true); echo "vrs off(256): $VR2"
VR3=$(SH "$BUILD/shim-vrs-auto.plist" vrs 256 256 | grep "^VRS" || true); echo "vrs auto(256): $VR3"
VR4=$(SH "$BUILD/shim-vrs-auto.plist" vrs 1920 1080 | grep "^VRS" || true); echo "vrs auto(1920x1080): $VR4"
/usr/bin/python3 - "$VR0" "$VR1" "$VR2" "$VR3" "$VR4" <<'PY'
import re, sys
def g(s, k):
    m = re.search(k + r"=([0-9.]+)", s)
    assert m, (k, s)
    return float(m.group(1))
b, on, off, asmall, abig = sys.argv[1:6]
for s in (b, on, off, asmall, abig):
    assert s.startswith("VRS "), s
assert g(b, "cornerVar") > 1000, ("baseline corner var should be high", b)
assert g(on, "centerSum") == g(b, "centerSum") and g(on, "centerVar") == g(b, "centerVar"), ("VRS on must keep center pixels identical", b, on)
assert g(on, "cornerVar") < g(b, "cornerVar") * 0.2, ("VRS on should 2x2-average corners", b, on)
assert g(off, "centerSum") == g(b, "centerSum") and g(off, "cornerVar") == g(b, "cornerVar"), ("VRS off must equal baseline", b, off)
assert g(asmall, "cornerVar") == g(b, "cornerVar"), ("VRS auto must not enable on 256x256", b, asmall)
assert g(abig, "cornerVar") < g(b, "cornerVar") * 0.2, ("VRS auto should enable at 1920x1080", b, abig)
assert g(abig, "centerSum") == g(b, "centerSum"), ("VRS auto keeps center identical", b, abig)
print("VRS checks OK: cornerVar %.1f -> %.1f (on), auto@1080p %.1f, center identical" % (g(b, "cornerVar"), g(on, "cornerVar"), g(abig, "cornerVar")))
PY

# OpenGL 渲染 GPU（openglGpu=nv → 拦截 SLSAcceleratorForDisplayAlias，让 CGL 列出 40HX 并用它建 GL 4.1 上下文）
cat > "$BUILD/shim-gl.plist" <<'PL'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>active</key><true/>
<key>global</key><dict><key>openglGpu</key><string>nv</string></dict>
<key>programs</key><dict/>
</dict></plist>
PL
GLP="$BUILD/glprobe"
G0=$("$GLP" 2>/dev/null | grep "^LIST" || true); echo "GL baseline: $G0"
echo "$G0" | grep -q "0x01027f00" && { echo "FAIL: 未拦截时不应出现 40HX 渲染器"; exit 1; }
G1=$(CMP40HX_3D_OVERRIDE_CONF="$BUILD/shim-gl.plist" DYLD_INSERT_LIBRARIES="$SHIM" "$GLP" 2>/dev/null | grep "^LIST" || true)
echo "GL openglGpu=nv: $G1"
echo "$G1" | grep -q "0x01027f00" || { echo "FAIL: openglGpu=nv 未让 CGL 列出 40HX 渲染器"; exit 1; }
G2=$(CMP40HX_3D_OVERRIDE_CONF="$BUILD/shim-gl.plist" DYLD_INSERT_LIBRARIES="$SHIM" "$GLP" ctx 2>/dev/null | grep "^CTX" || true)
echo "$G2"
echo "$G2" | grep -q "vendor=NVIDIA" || { echo "FAIL: GL 上下文未落在 NVIDIA"; exit 1; }
echo "$G2" | grep -q "renderer=NVIDIA CMP 40HX" || { echo "FAIL: GL 上下文渲染器不是 40HX"; exit 1; }
echo "$G2" | grep -q "fbo=1 center=64,127,191,255 err=0x0" || { echo "FAIL: 40HX 上 GL 离屏 FBO 渲染回读失败"; exit 1; }
echo "OPENGL_GPU_TEST_PASSED"
echo "SHIM_TESTS_PASSED"
