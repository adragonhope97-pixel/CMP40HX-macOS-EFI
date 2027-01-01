#!/bin/bash
# 打包 40hxGen3 DMG（版本 v0.15Beta —— 实验性测试版，仅供技术人员二次完善）
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
APP="$HERE/dist/40hxGen3.app"
OUT_DIR="$HERE/dist"
DMG="$OUT_DIR/40hxGen3-v0.15Beta.dmg"

if [ ! -d "$APP" ]; then
  bash "$HERE/build.sh"
fi

STAGE="$(mktemp -d /tmp/40hxgen3-dmg-stage.XXXXXX)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/40hxGen3.app"
ln -s /Applications "$STAGE/Applications"

cat > "$STAGE/安装与使用说明.txt" <<'TXT'
40hxGen3 v0.15Beta（CMP 40HX 工具箱 · 实验性 Beta）
==================================================

【重要声明】
本版本（v0.15Beta）与 EFI v3.55Beta 同步发行，供技术人员二次完善或修改使用，
不建议普通用户使用。

v0.15Beta 更新内容：
1. 新增「信号输出切换」页签（第三排最右侧）：
   - 通过核显显示器 I2C/DDC/CI 通道遥控切换显示器物理输入源，不拔线、不按显示器按键；
   - 独立支持 40HX DVI（J5 DVI-D，默认 0x03）与 40HX DP（J1 DP，默认 0x0F）以及核显输入（默认 0x11），
     支持「记当前」自学习编号（本卡挡板无原生 HDMI 母座，已移除 HDMI 按钮）；
   - 安全试切默认 30 秒自动切回核显，可自由输入 3–600 秒（另有 10/30/60/120 秒快捷项）；
   - 支持在 macOS 识别双屏后将主桌面（菜单栏）切到指定屏幕。
2. 信号切换只是输入源/桌面切换辅助，不代表 40HX 的视频输出已经点亮。

关于「解锁视频输出」（未完成实验功能）：
- EFI v3.55Beta 中的视频输出解锁（40HXDISP.EFI --experimental-display）目前为未完成实验功能。
- 在 macOS 上关闭 GSP 无法启用 40HX 的 Metal 3D 加速（Metal 依赖 GSP）；显示解锁实验与 Metal 稳定性存在冲突。
- 若不想跑视频输出：开机时在 OpenCore 菜单选择「CMP40HX Gen3 Unlock (EFI)」，
  正常使用 Gen3 + Metal 加速，本软件的调速/风扇/监控/信号输入源切换均可正常使用。

安装与签名说明：
- 将 40hxGen3.app 拖入 Applications；首次打开如提示无法验证开发者，请右键「打开」。
- 本应用为 ad-hoc 签名（无 Apple 公证）。完整源码见仓库 Tools/40hxGen3/。
TXT

rm -f "$DMG" "$DMG.sha256"
hdiutil create -volname "40hxGen3 v0.15Beta" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
shasum -a 256 "$DMG" > "$DMG.sha256"
cat "$DMG.sha256"
echo "DMG ready: $DMG"
