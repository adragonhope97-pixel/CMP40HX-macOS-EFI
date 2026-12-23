#!/bin/bash
# ============================================================================
# CMP40HX-macOS-EFI · 本机脱敏配置单导出 (2026-12-23)
# 作用：从本机 ESP 读取在用 config.plist，剥离 SMBIOS 身份与核显
#       DeviceProperties 具体值后，导出到 EFI-v1.2-LOCAL-VERIFIED/OC/config.plist。
# 用法：bash Tools/mac-03-export-local-config.command
# 注意：读取 ESP 需要管理员密码；本脚本不联网、不上传、不修改 ESP。
# ============================================================================
set -u

say() { printf '%s\n' "$*"; }
die() { say "✗ $*"; exit 1; }
asroot() { if [ "$(id -u)" = "0" ]; then "$@"; else sudo "$@"; fi; }

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"
OUT_DIR="$REPO/EFI-v1.2-LOCAL-VERIFIED/OC"
OUT="$OUT_DIR/config.plist"

say "===== 导出本机脱敏 config.plist ====="

# ---------- 1. 定位 ESP 上的 config.plist ----------
CFG=""
for v in /Volumes/*; do
  [ -d "$v/EFI/OC" ] || continue
  if [ -f "$v/EFI/OC/config.plist" ]; then CFG="$v/EFI/OC/config.plist"; break; fi
done

if [ -z "$CFG" ]; then
  say "当前没有已挂载的 OpenCore ESP，尝试挂载 ..."
  diskutil list | awk '/EFI System Partition/{print $NF}' | while read -r dev; do
    asroot diskutil mount "$dev" >/dev/null 2>&1 || true
  done
  for v in /Volumes/*; do
    [ -d "$v/EFI/OC" ] || continue
    if [ -f "$v/EFI/OC/config.plist" ]; then CFG="$v/EFI/OC/config.plist"; break; fi
  done
fi
[ -n "$CFG" ] || die "找不到 OpenCore ESP 的 config.plist"

say "源文件 : $CFG"

TMP="$(mktemp -t cmp40hx-cfg.XXXXXX)" || die "mktemp 失败"
trap 'rm -f "$TMP" 2>/dev/null || true' EXIT
asroot cp "$CFG" "$TMP" || die "读取 config.plist 失败（需要管理员权限）"
asroot chmod 644 "$TMP" 2>/dev/null || true

# ---------- 2. 脱敏 ----------
mkdir -p "$OUT_DIR" || die "创建输出目录失败"
python3 - "$TMP" "$OUT" <<'PY' || die "脱敏处理失败"
import plistlib, sys
src, dst = sys.argv[1], sys.argv[2]
with open(src, 'rb') as f:
    d = plistlib.load(f)

# 清空 SMBIOS 身份字段
gen = d.get('PlatformInfo', {}).get('Generic', {})
for k in ('SerialNumber', 'MLB', 'UUID', 'ROM'):
    if k in gen:
        gen[k] = ''

# 清空所有 DeviceProperties 节点的具体值；仅保留 CMP 40HX 的 model 注入（如存在）
dp = d.get('DeviceProperties', {})
for parent in ('Add', 'Remove'):
    if isinstance(dp.get(parent), dict):
        cleaned = {}
        for path, props in dp[parent].items():
            if isinstance(props, dict) and 'model' in props and b'CMP 40HX' in bytes(props['model']):
                cleaned[path] = {'model': props['model']}
        dp[parent] = cleaned

with open(dst, 'wb') as f:
    plistlib.dump(d, f, sort_keys=True)
PY

plutil -lint "$OUT" || die "导出文件 plist 语法校验失败"
say "已导出 : $OUT"
say "已清空 : PlatformInfo 身份字段(4 项)、DeviceProperties 非 CMP 节点"
say "说明   : 如需在本机核对完整在用配置，请直接在 ESP 上查看 $CFG"
