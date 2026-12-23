#!/bin/bash
# =====================================================================
#  CMP40HX-NVRM 驱动一键部署（macOS 用）
#
#  作用：把编译好的 NVRM.kext（自研 L3 驱动 v0.1.0）放进 ESP 的
#        EFI/OC/Kexts/ 并登记进 EFI/OC/config.plist 的 Kernel->Add。
#        自动完成：找产物 -> 校验 bundle -> 找 ESP -> 备份 config ->
#                  暂存区 ad-hoc 重签 -> 覆盖写入 -> plist 登记 + lint
#
#  用法：  bash CMP40HX-deploy-nvrm.command
#  前提：  已构建出 NVRM.kext（在下列任一位置即可）：
#            <脚本目录>/NVRM.kext
#            <脚本目录>/CMP40HX-NVRM/build/NVRM.kext
#            ~/Desktop/CMP40HX-NVRM/build/NVRM.kext
#            ~/Desktop/build/NVRM.kext 或 ~/Desktop/NVRM.kext
#  可选：  已手动挂载 ESP 时：CMP_DEPLOY_TARGET=/Volumes/EFI bash 本脚本
# =====================================================================
set -u

VOLROOT="${CMP_VOL_ROOT:-/Volumes}"
HERE="$(cd "$(dirname "$0")" && pwd)"
TMPD=""

say() { printf '%s\n' "$*"; }
die() { say "✗ $*"; exit 1; }
trap '[ -n "$TMPD" ] && rm -rf "$TMPD" 2>/dev/null; true' EXIT

asroot() {
  if [ "$(id -u)" = "0" ]; then "$@"; else sudo "$@"; fi
}

say "===== CMP40HX-NVRM 驱动部署 ====="

# ---------- 0. 找构建产物 ----------
SRC_KEXT=""
for c in "$HERE/NVRM.kext" \
         "$HERE/CMP40HX-NVRM/build/NVRM.kext" \
         "$HOME/Desktop/CMP40HX-NVRM/build/NVRM.kext" \
         "$HOME/Desktop/build/NVRM.kext" \
         "$HOME/Desktop/NVRM.kext"; do
  if [ -d "$c" ] && [ -f "$c/Contents/MacOS/NVRM" ] && [ -f "$c/Contents/Info.plist" ]; then
    SRC_KEXT="$c"
    break
  fi
done
[ -n "$SRC_KEXT" ] || die "没找到编译好的 NVRM.kext。请先在 macOS 上运行 CMP40HX-NVRM/build.sh（产物 build/NVRM.kext），或把 NVRM.kext 放到本脚本旁边。"
say "构建产物 : $SRC_KEXT"

grep -q "com.cmp40hx.nvrm" "$SRC_KEXT/Contents/Info.plist" || die "这个 NVRM.kext 的 Info.plist 里没有 com.cmp40hx.nvrm，不是本项目的驱动"
VER="$(awk '/<key>CFBundleVersion<\/key>/{getline; gsub(/^[[:space:]]*<string>|<\/string>[[:space:]]*$/,""); print; exit}' "$SRC_KEXT/Contents/Info.plist")"
say "驱动版本 : ${VER:-?}"
if [ "$VER" != "0.1.0" ]; then
  say "    (提示：版本不是 0.1.0，继续部署 $VER)"
fi

# ---------- 1. 定位 ESP ----------
TARGET="${CMP_DEPLOY_TARGET:-}"
if [ -z "$TARGET" ]; then
  say ""
  say "[1/5] 查找含 OpenCore 的 ESP 分区 ..."
  cands="$(diskutil list 2>/dev/null | awk '/^[[:space:]]*[0-9]+:[[:space:]]+EFI/{print $NF}')"
  [ -n "$cands" ] || die "diskutil list 没列出任何 EFI 分区"
  hit_kext=""
  hit_cfg=""
  for dev in $cands; do
    out="$(asroot diskutil mount "$dev" 2>/dev/null || true)"
    name="$(printf '%s\n' "$out" | sed -n 's/^Volume \(.*\) on .* mounted$/\1/p')"
    if [ -n "$name" ]; then vol="$VOLROOT/$name"; else vol="$VOLROOT/EFI"; fi
    if [ -d "$vol/EFI/OC/Kexts/CMP40HXAccelerator.kext" ]; then
      hit_kext="$vol"; say "    -> $dev 挂载于 ${vol}（含 OpenCore 的 Kexts）"; break
    fi
    if [ -z "$hit_cfg" ] && [ -f "$vol/EFI/OC/config.plist" ]; then
      hit_cfg="$vol"
    fi
  done
  TARGET="${hit_kext:-$hit_cfg}"
  [ -n "$TARGET" ] || die "没找到带 OpenCore 的 ESP（可手动挂载后运行：CMP_DEPLOY_TARGET=/Volumes/EFI bash $0）"
fi
KEXT_DIR="$TARGET/EFI/OC/Kexts"
CFG="$TARGET/EFI/OC/config.plist"
[ -d "$KEXT_DIR" ] || die "目标缺少 $KEXT_DIR"
[ -f "$CFG" ] || die "目标缺少 $CFG"
say "目标 ESP : $TARGET"

# ---------- 2. 备份 config.plist ----------
say ""
say "[2/5] 备份 config.plist 到桌面 ..."
STAMP="$(date +%Y%m%d-%H%M%S)"
BAK="$HOME/Desktop/CMP40HX-config-before-nvrm-$STAMP.plist"
asroot cp "$CFG" "$BAK" || die "备份 config.plist 失败"
# ESP 上的 config.plist 常为 root 0700，cp 会继承权限导致桌面备份当前用户读不了
asroot chown "$(stat -f '%u:%g' "$HOME")" "$BAK" 2>/dev/null || true
asroot chmod 600 "$BAK" 2>/dev/null || true
say "    已备份: $BAK"

# ---------- 3. 暂存区 ad-hoc 重签 ----------
say ""
say "[3/5] 暂存区重签（ad-hoc）..."
TMPD="$(mktemp -d /tmp/nvrmdep.XXXXXX)" || die "mktemp 失败"
cp -R "$SRC_KEXT" "$TMPD/NVRM.kext" || die "复制到暂存区失败"
xattr -cr "$TMPD/NVRM.kext" 2>/dev/null || true
if command -v codesign >/dev/null 2>&1; then
  if codesign -f -s - --deep "$TMPD/NVRM.kext" >/dev/null 2>&1; then
    say "    ad-hoc 重签完成"
  else
    say "    (codesign 失败，跳过重签)"
  fi
else
  say "    (系统没有 codesign 命令，跳过重签)"
fi

# ---------- 4. 写入 ESP ----------
say ""
say "[4/5] 写入 ESP/OC/Kexts ..."
asroot rm -rf "$KEXT_DIR/NVRM.kext" || die "删除旧 NVRM.kext 失败"
asroot cp -R "$TMPD/NVRM.kext" "$KEXT_DIR/" || die "复制 NVRM.kext 到 ESP 失败"
[ -f "$KEXT_DIR/NVRM.kext/Contents/MacOS/NVRM" ] || die "写入后找不到 NVRM.kext 的可执行文件"
say "    已写入: $KEXT_DIR/NVRM.kext"

# ---------- 5. 登记 config.plist（幂等） ----------
say ""
say "[5/5] 登记进 config.plist 的 Kernel->Add ..."
if grep -q "NVRM.kext" "$CFG"; then
  say "    config.plist 里已有 NVRM.kext 条目，跳过修改"
else
  command -v python3 >/dev/null 2>&1 || die "需要 python3 来安全地改 config.plist（安装 Xcode CLT：xcode-select --install）。config 备份在 $BAK"
  asroot python3 - "$CFG" <<'PY'
import sys, plistlib

path = sys.argv[1]
with open(path, 'rb') as f:
    d = plistlib.load(f)

kern = d.get('Kernel', {})
add = kern.get('Add')
if not isinstance(add, list):
    print('ERR: Kernel.Add missing/not list')
    sys.exit(2)

if any(isinstance(e, dict) and e.get('BundlePath') == 'NVRM.kext' for e in add):
    print('ALREADY')
    sys.exit(0)

add.append({
    'Arch': 'x86_64',
    'BundlePath': 'NVRM.kext',
    'Comment': 'CMP40HX NVRM stage1 driver',
    'Enabled': True,
    'ExecutablePath': 'Contents/MacOS/NVRM',
    'MaxKernel': '',
    'MinKernel': '',
    'PlistPath': 'Contents/Info.plist',
})
with open(path, 'wb') as f:
    plistlib.dump(d, f)
print('ADDED')
PY
  rc=$?
  if [ "$rc" -ne 0 ]; then
    say "    ✗ 改 config.plist 失败（rc=${rc}），正在还原备份 ..."
    asroot cp "$BAK" "$CFG" 2>/dev/null
    die "已还原 config.plist；NVRM.kext 文件仍在 Kexts 里但不会被加载（缺少 Kernel->Add 条目）"
  fi
  say "    已追加 Kernel->Add 条目"
fi

if ! asroot plutil -lint "$CFG" >/dev/null 2>&1; then
  say "    ✗ config.plist 语法检查失败，还原备份 ..."
  asroot cp "$BAK" "$CFG" 2>/dev/null
  die "config.plist 已还原；部署中止"
fi
say "    plutil -lint 通过"
if grep -q "NVRM.kext" "$CFG"; then
  say "    确认：config.plist 含 NVRM.kext 条目 ✓"
else
  die "确认失败：config.plist 里仍未见 NVRM.kext（已备份：${BAK}）"
fi

say ""
say "====================== 部署完成 ======================"
say "  NVRM 版本 : ${VER:-?}"
say "  目标位置  : $KEXT_DIR/NVRM.kext"
say "  config    : ${CFG}（已含 NVRM.kext；备份 ${BAK}）"
say ""
say "  下一步：重启（F8 选 120GB 盘）进 macOS，然后跑审计："
say "      bash \"/Volumes/系统/CMP40HX-7layer-audit.command\""
say "  期望："
say "      kmutil 出现 com.cmp40hx.nvrm (0.1.0)"
say "      审计表 L3 变为 PASS (1/4 已加载: NVRM)"
say "      ioreg 里出现 NVRM,verdict = PMC_ALIVE + NVRM,is-tu106 = true"
say "====================================================="
