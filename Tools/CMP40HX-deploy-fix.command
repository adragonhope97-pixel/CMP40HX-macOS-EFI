#!/bin/bash
# =====================================================================
#  CMP 40HX 探针修复一键部署（macOS 用）
#
#  作用：把源码编译的 CMP40HXAccelerator.kext v0.4.3
#        （kmod_info.start/stop 指向真实的 cmp40hxKmodStart/Stop 函数，
#          由编译器自动生成两条 local relocation，使 OpenCore
#          注入时能把指针正确重定位成 加载基址+段内偏移）
#        写进 macOS 启动盘 ESP。
#        自动完成：定位 ESP -> 备份旧探针 -> 暂存区 ad-hoc 重签 ->
#                  覆盖写入 -> 逐项校验（版本 / start,stop 字段 / 重定位表）
#
#  用法：  bash CMP40HX-deploy-fix.command
#  前提：  同目录下有 CMP40HX-fix/CMP40HXAccelerator.kext
#  可选：  已手动挂载 ESP 时：CMP_DEPLOY_TARGET=/Volumes/EFI bash 本脚本
# =====================================================================
set -u

EXPECT_SHA="35e050c8136be8ce8302e93247e3503921560ba7508845638e6d627a91a38af0"
EXPECT_VER="0.4.3"
VOLROOT="${CMP_VOL_ROOT:-/Volumes}"
HERE="$(cd "$(dirname "$0")" && pwd)"
SRC="$HERE/CMP40HX-fix/CMP40HXAccelerator.kext"
TMPD=""

say() { printf '%s\n' "$*"; }
die() { say "✗ $*"; exit 1; }
trap '[ -n "$TMPD" ] && rm -rf "$TMPD" 2>/dev/null; true' EXIT

plist_ver() {
  # $1 = Info.plist 路径
  [ -f "$1" ] || { echo "?"; return; }
  awk '/<key>CFBundleVersion<\/key>/{getline; gsub(/^[[:space:]]*<string>|<\/string>[[:space:]]*$/,""); print; exit}' "$1"
}

hexat() {
  # $1=文件 $2=起始偏移(十进制) $3=字节数 → 小写 hex 字符串（去掉空白）
  od -An -tx1 -j "$2" -N "$3" "$1" 2>/dev/null | tr -d ' \t\r\n'
}

asroot() {
  if [ "$(id -u)" = "0" ]; then "$@"; else sudo "$@"; fi
}

# ---------- 0. 源文件自检（哈希不符直接拒绝部署） ----------
say "===== CMP 40HX 探针修复部署 ====="
[ -d "$SRC" ] || die "找不到修复源: ${SRC}（确认 CMP40HX-fix 文件夹和本脚本在同一目录）"
BIN="$SRC/Contents/MacOS/CMP40HXAccelerator"
IPL="$SRC/Contents/Info.plist"
[ -f "$BIN" ] || die "找不到探针二进制: $BIN"
[ -f "$IPL" ] || die "找不到 Info.plist: $IPL"
SRC_SHA="$(shasum -a 256 "$BIN" | awk '{print $1}')"
SRC_VER="$(plist_ver "$IPL")"
say "源探针版本 : $SRC_VER"
say "源探针 SHA  : $(printf '%s' "$SRC_SHA" | cut -c1-16)…"
[ "$SRC_SHA" = "$EXPECT_SHA" ] || die "源二进制哈希不符，拒绝部署（期望 $(printf '%s' "$EXPECT_SHA" | cut -c1-16)…，实际 $(printf '%s' "$SRC_SHA" | cut -c1-16)…）"
[ "$SRC_VER" = "$EXPECT_VER" ] || die "源探针版本不符，拒绝部署（期望 ${EXPECT_VER}，实际 ${SRC_VER}）"
# 源文件内必须已含编译器生成的真实 start/stop 指针与 local relocation（再兜一道底）
[ "$(hexat "$BIN" 14916 8)" = "f008000000000000" ] || die "源二进制 start 字段不是 0x8f0，文件不对"
[ "$(hexat "$BIN" 14924 8)" = "1009000000000000" ] || die "源二进制 stop 字段不是 0x910，文件不对"
[ "$(hexat "$BIN" 16488 16)" = "4c3a000001000006443a000001000006" ] || die "源二进制缺 start/stop 的 local relocation，文件不对"

# ---------- 1. 定位 ESP ----------
TARGET="${CMP_DEPLOY_TARGET:-}"
if [ -z "$TARGET" ]; then
  say ""
  say "[1/4] 查找含 OpenCore 的 ESP 分区 ..."
  cands="$(diskutil list 2>/dev/null | awk '/^[[:space:]]*[0-9]+:[[:space:]]+EFI/{print $NF}')"
  [ -n "$cands" ] || die "diskutil list 没列出任何 EFI 分区"
  hit_kext=""
  hit_cfg=""
  for dev in $cands; do
    out="$(asroot diskutil mount "$dev" 2>/dev/null || true)"
    name="$(printf '%s\n' "$out" | sed -n 's/^Volume \(.*\) on .* mounted$/\1/p')"
    if [ -n "$name" ]; then vol="$VOLROOT/$name"; else vol="$VOLROOT/EFI"; fi
    if [ -d "$vol/EFI/OC/Kexts/CMP40HXAccelerator.kext" ]; then
      hit_kext="$vol"
      say "    -> $dev 挂载于 ${vol}（含现有探针）"
      break
    fi
    if [ -z "$hit_cfg" ] && [ -f "$vol/EFI/OC/config.plist" ]; then
      hit_cfg="$vol"
    fi
  done
  TARGET="${hit_kext:-$hit_cfg}"
  [ -n "$TARGET" ] || die "没找到带 OpenCore 的 ESP（可手动挂载后运行：CMP_DEPLOY_TARGET=/Volumes/EFI bash $0）"
  [ -n "$hit_kext" ] || say "    （注意：目标 ESP 里原本没有探针，按 config.plist 定位到 ${TARGET}）"
fi
KEXT_DIR="$TARGET/EFI/OC/Kexts"
DST="$KEXT_DIR/CMP40HXAccelerator.kext"
[ -d "$KEXT_DIR" ] || die "目标缺少 $KEXT_DIR"

# ---------- 2. 备份旧探针 ----------
say ""
say "[2/4] 备份旧探针到桌面 ..."
STAMP="$(date +%Y%m%d-%H%M%S)"
BAK="$HOME/Desktop/CMP40HX-backup-$STAMP"
if [ -d "$DST" ]; then
  mkdir -p "$BAK"
  asroot cp -R "$DST" "$BAK/" || die "备份失败"
  OLD_VER="$(plist_ver "$DST/Contents/Info.plist")"
  say "    旧探针版本: $OLD_VER"
  say "    已备份到  : $BAK/CMP40HXAccelerator.kext"
else
  say "    目标里没有旧探针（跳过备份）"
fi

# ---------- 3. 暂存区 ad-hoc 重签 ----------
say ""
say "[3/4] 暂存区重签（ad-hoc）..."
TMPD="$(mktemp -d /tmp/cmp40hx.XXXXXX)" || die "mktemp 失败"
cp -R "$SRC" "$TMPD/CMP40HXAccelerator.kext" || die "复制到暂存区失败"
xattr -cr "$TMPD/CMP40HXAccelerator.kext" 2>/dev/null || true
SIGNED=0
if command -v codesign >/dev/null 2>&1; then
  if codesign -f -s - --deep "$TMPD/CMP40HXAccelerator.kext" >/dev/null 2>&1; then
    SIGNED=1
    say "    ad-hoc 重签完成"
  else
    say "    (codesign 失败，跳过重签)"
  fi
else
  say "    (系统没有 codesign 命令，跳过重签)"
fi

# ---------- 4. 写入 ESP 并逐项校验 ----------
say ""
say "[4/4] 写入 ESP 并校验 ..."
asroot rm -rf "$DST" || die "删除旧探针失败"
asroot cp -R "$TMPD/CMP40HXAccelerator.kext" "$KEXT_DIR/" || die "复制到 ESP 失败"
NEW_IF="$DST/Contents/Info.plist"
NEW_BIN="$DST/Contents/MacOS/CMP40HXAccelerator"
[ -f "$NEW_BIN" ] || die "写入后找不到 $NEW_BIN"
NEW_VER="$(plist_ver "$NEW_IF")"
say "    ESP 探针版本 : $NEW_VER"
[ "$NEW_VER" = "$EXPECT_VER" ] || die "校验失败：ESP 版本不是 $EXPECT_VER"
# 关键字节校验（codesign 只改头部/追加签名，这些偏移不变）
[ "$(hexat "$NEW_BIN" 14916 8)" = "f008000000000000" ] || die "校验失败：ESP 里 start 字段不对"
[ "$(hexat "$NEW_BIN" 14924 8)" = "1009000000000000" ] || die "校验失败：ESP 里 stop 字段不对"
[ "$(hexat "$NEW_BIN" 16488 16)" = "4c3a000001000006443a000001000006" ] || die "校验失败：ESP 里重定位表不对"
if [ "$SIGNED" = "0" ]; then
  NEW_SHA="$(shasum -a 256 "$NEW_BIN" | awk '{print $1}')"
  [ "$NEW_SHA" = "$EXPECT_SHA" ] || die "校验失败：未重签但二进制哈希不符"
  say "    SHA256 校验通过（未重签）"
else
  say "    关键字节校验通过（start/stop 指针 + 重定位表）"
fi

say ""
say "====================== 部署完成 ======================"
say "  目标位置 : $DST"
say "  探针版本 : $NEW_VER"
say ""
say "  下一步：重启（F8 选 120GB 盘进 macOS），再跑审计脚本："
say "      bash \"/Volumes/系统/CMP40HX-7layer-audit.command\""
say "  期望看到："
say "      kmutil 里版本为 ($EXPECT_VER)"
say "      kmutil 里看到 'com.cmp40hx.skeleton.accelerator ($EXPECT_VER)'"
say "      探针 CMP40HXAccelerator : 已加载"
say "      CMP40HX,verdict         : GPU_ALIVE 或 GPU_NOT_RESPONDING"
say "====================================================="
