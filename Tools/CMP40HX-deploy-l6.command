#!/bin/bash
# L6 Metal support: deploy NullMoth v3.1 auxiliary kexts via OC + matching GPUBundles userland.
# Usage: bash "/Volumes/系统/CMP40HX-deploy-l6.command" {deploy|rollback|status}
set -e
L6="/Volumes/系统/CMP40HX-L6"
ESP="/Volumes/EFI"
GB="/Library/GPUBundles"
GBBAK="${L6}/GPUBundles-backup-20261225"
NAMES=(NVAccel NVRMFB NVRMAGDC)

mount_esp() {
  if [ ! -d "${ESP}/EFI/OC" ]; then diskutil mount disk1s1 >/dev/null; fi
}

cfg_add() {
  python3 - "$1" "${2:-status}" <<'PY'
import plistlib, sys, datetime
cfg, action = sys.argv[1], sys.argv[2]
p = plistlib.load(open(cfg, 'rb'))
add = p['Kernel']['Add']
names = ['NVAccel.kext', 'NVRMFB.kext', 'NVRMAGDC.kext']
if action == 'deploy':
    existing = {e.get('BundlePath') for e in add}
    for n in names:
        if n not in existing:
            add.append({'Arch': 'x86_64', 'BundlePath': n, 'Comment': 'CMP40HX L6 Metal (v3.1)',
                        'Enabled': True, 'ExecutablePath': 'Contents/MacOS/' + n[:-5],
                        'MaxKernel': '', 'MinKernel': '', 'PlistPath': 'Contents/Info.plist'})
        else:
            for e in add:
                if e.get('BundlePath') == n: e['Enabled'] = True
else:
    p['Kernel']['Add'] = [e for e in add if e.get('BundlePath') not in names]
plistlib.dump(p, open(cfg, 'wb'), fmt=plistlib.FMT_XML, sort_keys=False)
PY
}

case "${1:-status}" in
  deploy)
    mount_esp
    [ -d "${L6}/Kexts/NVAccel.kext" ] || { echo "找不到 ${L6}/Kexts"; exit 1; }
    TS=$(date '+%Y%m%d-%H%M%S')
    cp -p "${ESP}/EFI/OC/config.plist" "${L6}/config-before-l6-${TS}.plist"
    echo "已备份 config.plist -> ${L6}/config-before-l6-${TS}.plist"
    # /Library/GPUBundles is SIP-restricted: userland lives in /Library/NullMoth/GPUBundles
    [ -d "/Library/NullMoth/GPUBundles/NVMTLDriver.bundle" ] || { echo "缺少 3.1 用户态"; exit 1; }
    for n in "${NAMES[@]}"; do
      if [ -d "${ESP}/EFI/OC/Kexts/${n}.kext" ]; then
        mv "${ESP}/EFI/OC/Kexts/${n}.kext" "${L6}/${n}.kext.pre-l6-${TS}"
      fi
      cp -R "${L6}/Kexts/${n}.kext" "${ESP}/EFI/OC/Kexts/${n}.kext"
      find "${ESP}/EFI/OC/Kexts/${n}.kext" -name '._*' -delete
    done
    find "${GB}" -name '._*' -delete
    cfg_add "${ESP}/EFI/OC/config.plist" deploy
    echo "=== 部署完成，三遍核查 ==="
    ;;
  rollback)
    mount_esp
    TS=$(date '+%Y%m%d-%H%M%S')
    cp -p "${ESP}/EFI/OC/config.plist" "${L6}/config-before-l6-rollback-${TS}.plist"
    cfg_add "${ESP}/EFI/OC/config.plist" rollback
    for n in "${NAMES[@]}"; do
      [ -d "${ESP}/EFI/OC/Kexts/${n}.kext" ] && mv "${ESP}/EFI/OC/Kexts/${n}.kext" "${L6}/${n}.kext.rollback-${TS}"
    done
    echo "已回滚 Kernel->Add（重启生效）"
    ;;
esac

if [ -d "${ESP}/EFI/OC" ]; then
  plutil -lint "${ESP}/EFI/OC/config.plist"
  python3 - <<'PY'
import plistlib
p = plistlib.load(open('/Volumes/EFI/EFI/OC/config.plist', 'rb'))
for i, e in enumerate(p['Kernel']['Add']):
    print(f'  Kernel->Add[{i}]: {e.get("BundlePath")} enabled={e.get("Enabled")}')
PY
  for n in "${NAMES[@]}"; do
    K="${ESP}/EFI/OC/Kexts/${n}.kext"
    [ -d "${K}" ] && echo "  ${n}: $(plutil -extract CFBundleIdentifier raw "${K}/Contents/Info.plist") $(shasum -a 256 "${K}/Contents/MacOS/${n}" | awk '{print $1}') kmod=$(otool -l "${K}/Contents/MacOS/${n}" | grep -c 'sectname __kmod_info')"
  done
fi
echo "  GPUBundles(3.1): $(plutil -extract CFBundleShortVersionString raw "/Library/NullMoth/GPUBundles/NVMTLDriver.bundle/Contents/Info.plist" 2>/dev/null || echo '-') $(ls -lh "/Library/NullMoth/GPUBundles/NVMTLDriver.bundle/Contents/MacOS/NVMTLDriver" 2>/dev/null | awk '{print $5}')"
