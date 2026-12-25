#!/bin/bash
# Build NVAccel / NVRMFB / NVRMAGDC from NullMoth 87e524ab source with clang 21.
# Prebuilt v3.1 binaries fail OpenCore 26 prelink injection (Invalid Parameter);
# source-built kexts with explicit __DATA,__kmod_info match the working NVRM.kext.
set -e
UP="${UP:-/Users/macos_dragon/WorkBuddy/2026-12-23-18-49-57/.workbuddy/upstream}"
S="$UP/verify-chain-0005"
B="$UP/l6-src"
OGKM="$UP/rm620-nocet2/ogkm-620.70.06"

rm -rf "$B/src-all" "$B/build" "$B/out" 2>/dev/null || true
mkdir -p "$B/build" "$B/out"
cp -R "$S/kexts" "$B/src-all"
cp "$S/build"/{accel_build.sh,fb_build.sh,build_agdc.sh,warn_ceiling.sh} "$B/build/"

python3 - "$B/src-all" "$B/build" <<'PY'
import os, sys, plistlib
root, bdir = sys.argv[1], sys.argv[2]
KMOD = '''__attribute__((used, section("__DATA,__kmod_info")))
kmod_info_t kmod_info = {
    0, 1, 0, "%s", "0.1",
    0, 0, 0, 0, 0,
    _start, _stop,
};'''
subs = [
    ("NVRM/accel/nvrm-accel.cpp", [
        ('extern "C" { KMOD_EXPLICIT_DECL(com.nullmoth.NMXAccel, "0.1", _start, _stop) }',
         'extern "C" { ' + KMOD % 'com.cmp40hx.NMXAccel' + ' }'),
        ('extern "C" { KMOD_EXPLICIT_DECL(com.nullmoth.NVAccel, "0.1", _start, _stop) }',
         'extern "C" { ' + KMOD % 'com.cmp40hx.NVAccel' + ' }'),
    ]),
    ("NVRMFB/fb/nvrm-fb.cpp", [
        ('extern "C" { KMOD_EXPLICIT_DECL(com.nullmoth.NVRMFB, "0.1", _start, _stop) }',
         'extern "C" { ' + KMOD % 'com.cmp40hx.NVRMFB' + ' }'),
    ]),
    ("NVRMAGDC/nvrm-agdc.cpp", [
        ('extern "C" { KMOD_EXPLICIT_DECL(com.nullmoth.NVRMAGDC, "0.1", _start, _stop) }',
         'extern "C" { ' + KMOD % 'com.cmp40hx.NVRMAGDC' + ' }'),
    ]),
]
for rel, pairs in subs:
    p = os.path.join(root, rel); s = open(p).read()
    for a, b in pairs:
        assert a in s, f'{rel}: missing {a}'
        s = s.replace(a, b)
    open(p, 'w').write(s)
for rel, name in [('NVRM/accel/Info.plist', 'NVAccel'),
                  ('NVRMFB/fb/Info.plist', 'NVRMFB'),
                  ('NVRMAGDC/Info.plist', 'NVRMAGDC')]:
    p = os.path.join(root, rel); d = plistlib.load(open(p, 'rb'))
    nid = 'com.cmp40hx.' + name; d['CFBundleIdentifier'] = nid
    for v in d.get('IOKitPersonalities', {}).values():
        if 'CFBundleIdentifier' in v: v['CFBundleIdentifier'] = nid
        if 'MetalPluginName' in v: v['MetalPluginName'] = '/Library/NullMoth/GPUBundles/NVMTLDriver'
    with open(p, 'wb') as f: plistlib.dump(d, f)
for f in os.listdir(bdir):
    p = os.path.join(bdir, f); s = open(p).read()
    s = s.replace('CFLAGS=( ', 'CFLAGS=( -fcf-protection=none -mfunction-return=keep -mno-retpoline ')
    s = s.replace('xcrun clang++ -arch x86_64 -mmacosx-version-min=15.0 -fapple-kext',
                  'xcrun clang++ -arch x86_64 -mmacosx-version-min=15.0 -fcf-protection=none -mfunction-return=keep -mno-retpoline -fapple-kext')
    s = s.replace('xcrun clang++ -arch x86_64 -fapple-kext -nostdlib',
                  'xcrun clang++ -arch x86_64 -fcf-protection=none -mfunction-return=keep -mno-retpoline -fapple-kext -nostdlib')
    open(p, 'w').write(s)
PY

bash "$B/build/build_agdc.sh" "$B/src-all/NVRMAGDC" "$B/out/agdc"
OGKM="$OGKM" bash "$B/build/fb_build.sh" "$B/src-all" "$B/out/fb"
NM_TAHOE=1 OGKM="$OGKM" bash "$B/build/accel_build.sh" "$B/src-all/NVRM" "$B/out/accel"
for k in accel:NVAccel fb:NVRMFB agdc:NVRMAGDC; do
  d="$B/out/${k%%:*}/${k##*:}.kext"
  codesign -s - --force --deep "$d"
  echo "OK $d $(shasum -a 256 "$d/Contents/MacOS/${k##*:}" | awk '{print $1}')"
done
