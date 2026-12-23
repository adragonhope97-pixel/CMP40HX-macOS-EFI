#!/bin/bash
# build.sh —— CMP40HX-NVRM 自研 NVIDIA 内核驱动构建脚本（必须在 macOS + Xcode CLT 执行）
# 用法：./build.sh   → 产物 build/NVRM.kext
set -euo pipefail

SRC_DIR="$(cd "$(dirname "$0")" && pwd)"
KEXT_NAME="NVRM.kext"
BIN_REL="Contents/MacOS/NVRM"
BUILD="$SRC_DIR/build"
SDK="$(xcrun --show-sdk-path)"
KERNEL_HDR="$SDK/System/Library/Frameworks/Kernel.framework/Headers"

echo "== CMP40HX-NVRM build =="
echo "SDK: $SDK"
[ -d "$KERNEL_HDR" ] || { echo "ERROR: Kernel.framework headers 不存在，请安装 Xcode Command Line Tools（xcode-select --install）"; exit 1; }

rm -rf "$BUILD"
mkdir -p "$BUILD/$KEXT_NAME/Contents/MacOS"

echo "-- compile --"
clang++ -std=gnu++17 -arch x86_64 -mkernel \
  -fapple-kext -fno-rtti -fno-exceptions -fno-builtin -fno-common \
  -nostdinc++ -D KERNEL -D KERNEL_PRIVATE \
  -Wno-designated-init -Wno-c++20-designator \
  -I"$KERNEL_HDR" \
  -c "$SRC_DIR/src/NVRM.cpp" \
  -o "$BUILD/NVRM.o"

echo "-- link --"
# -sectcreate __TEXT __info_plist: 把 Info.plist 也嵌进二进制（标准 kext 行为）；
# OpenCore 注入时仍以磁盘上的 PlistPath 为准。
clang++ -arch x86_64 -mkernel -nostdlib -r -Wl,-kext \
  -Wl,-sectcreate,__TEXT,__info_plist,"$SRC_DIR/src/Info.plist" \
  "$BUILD/NVRM.o" \
  -o "$BUILD/$KEXT_NAME/$BIN_REL"

cp "$SRC_DIR/src/Info.plist" "$BUILD/$KEXT_NAME/Contents/Info.plist"

echo "-- ad-hoc sign --"
codesign -f -s - --deep "$BUILD/$KEXT_NAME" 2>/dev/null || \
  echo "WARN: codesign 失败（不影响 OpenCore 注入）"

BIN="$BUILD/$KEXT_NAME/$BIN_REL"
echo "-- verify: sections --"
otool -l "$BIN" 2>/dev/null | grep -E "segname|sectname" | paste - - | sed 's/[[:space:]]\+/ /g' || true
if otool -l "$BIN" 2>/dev/null | grep -q "__kmod_info"; then
  echo "OK: __kmod_info 段存在"
else
  echo "FAIL: 缺 __kmod_info 段（内核不会加载该 kext）"
  exit 4
fi
if nm "$BIN" 2>/dev/null | grep -qE '[[:space:]]_kmod_info$'; then
  echo "OK: _kmod_info 符号存在"
else
  echo "FAIL: 缺 _kmod_info 符号（OpenCore 会以 Invalid Parameter 拒绝注入）"
  exit 5
fi

echo "-- verify: start/stop 指针与重定位 --"
if command -v python3 >/dev/null 2>&1; then
python3 - "$BIN" <<'PY'
import struct, sys

p = sys.argv[1]
d = open(p, 'rb').read()
ncmds = struct.unpack_from('<I', d, 16)[0]

def walk():
    off = 32
    for _ in range(ncmds):
        cmd, cs = struct.unpack_from('<II', d, off)
        yield cmd, cs, off
        off += cs

kmod = None          # (addr, size, file_off_of_blob)
dys_off = None
for cmd, cs, off in walk():
    if cmd == 0x19:
        seg = d[off + 8:off + 24].rstrip(b'\0').decode()
        vm, vs, fo, fs = struct.unpack_from('<QQQQ', d, off + 24)
        ns = struct.unpack_from('<I', d, off + 64)[0]
        so = off + 72
        for _ in range(ns):
            sn = d[so:so + 16].rstrip(b'\0').decode()
            sg = d[so + 16:so + 32].rstrip(b'\0').decode()
            addr, size, offset = struct.unpack_from('<QQI', d, so + 32)
            if sg == '__DATA' and sn == '__kmod_info':
                kmod = (addr, size, fo + (addr - vm))
            so += 80
    if cmd == 0xb:
        dys_off = off

if kmod is None:
    print('FAIL: __kmod_info 段未找到'); sys.exit(6)
addr, size, foff = kmod
blob = d[foff:foff + size]
start = struct.unpack_from('<Q', blob, 180)[0]
stop = struct.unpack_from('<Q', blob, 188)[0]
print('kmod_info @0x%x  start=0x%x  stop=0x%x' % (addr, start, stop))
if start == 0 or stop == 0:
    print('FAIL: start/stop 为 0（XNU 会报 NULL module start pointer）'); sys.exit(7)

dys = struct.unpack_from('<18I', d, dys_off + 8)
extreloff, nextrel = dys[14], dys[15]
locreloff, nlocrel = dys[16], dys[17]
reladdrs = set()
for i in range(nlocrel):
    reladdrs.add(struct.unpack_from('<i', d, locreloff + i * 8)[0])
for i in range(nextrel):
    reladdrs.add(struct.unpack_from('<i', d, extreloff + i * 8)[0])
missing = [hex(a) for a in (addr + 180, addr + 188) if a not in reladdrs]
if missing:
    print('FAIL: kmod_info 字段缺重定位 %s（OpenCore 注入不会重定位它，XNU 会报 outside of kext range）' % missing)
    sys.exit(8)
print('OK: start/stop 非 0，且两字段都有重定位项')
PY
else
  echo "WARN: 没有 python3，跳过 start/stop/reloc 校验"
fi

echo
echo "构建完成: $BUILD/$KEXT_NAME"
echo "SHA256:"
shasum -a 256 "$BIN"
