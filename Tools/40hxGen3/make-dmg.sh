#!/bin/bash
# 打包 40hxGen3 DMG（版本 v0.1）
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
APP="$HERE/dist/40hxGen3.app"
OUT_DIR="$HERE/dist"
DMG="$OUT_DIR/40hxGen3-v0.1.dmg"

if [ ! -d "$APP" ]; then
  bash "$HERE/build.sh"
fi

STAGE="$(mktemp -d /tmp/40hxgen3-dmg-stage.XXXXXX)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/40hxGen3.app"
ln -s /Applications "$STAGE/Applications"

cat > "$STAGE/安装与使用说明.txt" <<'TXT'
40hxGen3 v0.1（CMP 40HX 多功能工具箱）
====================================

1. 安装
   将 40hxGen3.app 拖入右侧 Applications（应用程序）文件夹，再从启动台打开。

2. 首次打开提示“无法验证开发者”
   本应用为开源代码本地构建的 ad-hoc 签名（未使用付费 Apple Developer 证书公证）。
   请右键（或按住 Control 点击）应用图标 → 选择「打开」→ 在弹窗中再点「打开」；
   或在「系统设置 → 隐私与安全性」中点击「仍要打开」。

3. 使用前提（重要）
   - 硬件：NVIDIA CMP 40HX（PCI ID 10de:1f0b），Intel 核显负责内屏/显示器输出。
   - 系统：macOS 15 及以上（x86_64），已安装本仓库 EFI v3.5（或同等配置）与修复版 NVRM（com.cmp40hx.nvrm7）。
   - Gen3 解锁：熔丝 shadow 易失，每次完全冷启动须先在 OpenCore 选择器运行
     「CMP40HX Gen3 Unlock (EFI)」，再进入 macOS 使用本工具。
     「开机自动 Gen3」页签可安装 LaunchDaemon 在登录后自动下发调速（需管理员密码）。

4. 权限说明
   - 读取链路、温度、风扇转速、RUSD 实时遥测、带宽基准、烤机：无需管理员权限。
   - 切换 Gen2/Gen3、环境体检修复 ESP、开启手动/曲线风扇控制：需管理员授权。
   - 风扇手动/曲线仅在首次启动 root 守护时弹一次密码框，之后调速免密码；
     退出应用、温度达到保护阈值或租约超时都会自动恢复默认风扇曲线。

5. 源码与文档
   完整源码见仓库 Tools/40hxGen3/，构建命令：bash build.sh
   详细原理、Bug 复盘与思路见根目录 README.md 第二十四章（锚点 #toolbox-v0-1）。
TXT

rm -f "$DMG"
hdiutil create -volname "40hxGen3 v0.1" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
echo "DMG ready: $DMG"
