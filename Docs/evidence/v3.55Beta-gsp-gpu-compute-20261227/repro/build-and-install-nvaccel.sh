#!/bin/bash
# 重编并安装补丁版 NVAccel（自动公开 MetalPluginName 供 headless Metal 计算）+ 开机自启守护。
# 环境：NullMoth L6 构建树 l6-src（含 build/accel_build.sh 与 src-all/NVRM/accel）、620.70.06 OGKM 树、macOS 26（NM_TAHOE=1）。
# 仅供技术人员二次完善或修改使用。执行前请备份 /Library/Extensions/NVAccel.kext 与 AuxKC。
set -euo pipefail
L6_SRC="${L6_SRC:-/path/to/l6-src}"
OGKM="${OGKM:-/path/to/rm620-nocet2/ogkm-620.70.06}"
HERE="$(cd "$(dirname "$0")" && pwd)"
S="$L6_SRC/src-all/NVRM"

# 应用补丁（若源码尚未打补丁）
patch -N -d "$S" -p2 < "$HERE/NVAccel-publish-headless-metal.patch" || echo "补丁可能已应用，继续编译"

OUT="$(mktemp -d /tmp/nvaccel-build.XXXXXX)"
NM_TAHOE=1 OGKM="$OGKM" bash "$L6_SRC/build/accel_build.sh" "$S" "$OUT"
# 使用正确的 Info.plist（与原版一致仅确保 MetalPluginName 路径正确）
cp "$S/accel/Info.plist" "$OUT/NVAccel.kext/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string "com.cmp40hx.NVAccel" "$OUT/NVAccel.kext/Contents/Info.plist"
plutil -replace IOKitPersonalities.NVAccel.CFBundleIdentifier -string "com.cmp40hx.NVAccel" "$OUT/NVAccel.kext/Contents/Info.plist"
plutil -replace MetalPluginName -string "../../../Library/GPUBundles/NVMTLDriver" "$OUT/NVAccel.kext/Contents/Info.plist" || \
  plutil -insert MetalPluginName -string "../../../Library/GPUBundles/NVMTLDriver" "$OUT/NVAccel.kext/Contents/Info.plist"
plutil -replace IOKitPersonalities.NVAccel.MetalPluginName -string "../../../Library/GPUBundles/NVMTLDriver" "$OUT/NVAccel.kext/Contents/Info.plist"
codesign -s - --force --deep "$OUT/NVAccel.kext"

EXT=/Library/Extensions
STAGE=/Library/NullMoth/l6-aux-repo
sudo rm -rf "$EXT/NVAccel.kext" "$STAGE/NVAccel.kext"
sudo ditto "$OUT/NVAccel.kext" "$EXT/NVAccel.kext"
sudo ditto "$OUT/NVAccel.kext" "$STAGE/NVAccel.kext"
sudo chown -R root:wheel "$EXT/NVAccel.kext" "$STAGE/NVAccel.kext"
sudo chmod -R go-w "$EXT/NVAccel.kext" "$STAGE/NVAccel.kext"

TMPKC=/tmp/l6-aux-rebuild.kc
sudo rm -f "$TMPKC"
sudo kmutil create -n aux --volume-root / --allow-missing-kdk \
  --kernel /System/Library/Kernels/kernel \
  -B /System/Library/KernelCollections/BootKernelExtensions.kc \
  -S /System/Library/KernelCollections/SystemKernelExtensions.kc \
  --repository "$EXT" -A "$TMPKC" -z
sudo mv -f "$TMPKC" /Library/KernelCollections/AuxiliaryKernelExtensions.kc
sudo chown root:wheel /Library/KernelCollections/AuxiliaryKernelExtensions.kc
sudo chmod 644 /Library/KernelCollections/AuxiliaryKernelExtensions.kc

sudo cp "$HERE/nvaccel-autoload.sh" /Library/NullMoth/nvaccel-autoload.sh
sudo chmod 755 /Library/NullMoth/nvaccel-autoload.sh
sudo cp "$HERE/com.cmp40hx.nvaccel-autoload.plist" /Library/LaunchDaemons/com.cmp40hx.nvaccel-autoload.plist
sudo chown root:wheel /Library/LaunchDaemons/com.cmp40hx.nvaccel-autoload.plist
sudo chmod 644 /Library/LaunchDaemons/com.cmp40hx.nvaccel-autoload.plist
echo "完成。请完全关机冷启动并选 CMP40HX Gen3 Unlock (EFI) 验证。"
