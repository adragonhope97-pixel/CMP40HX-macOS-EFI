#!/bin/bash
# 从 U 盘 /Volumes/系统/EFI-stable 恢复 OpenCore EFI 到 ESP（disk1s1）
# 用法: bash "/Volumes/系统/CMP40HX-restore-efi-from-usb.command"
set -e
SRC="/Volumes/系统/EFI-stable"
ESP="/Volumes/EFI"
TS="$(date '+%Y%m%d-%H%M%S')"
BAK="${HOME}/Desktop/40hx_driver/ESP-OC-backup-${TS}"

[ -d "${SRC}/OC" ] || { echo "找不到 ${SRC}/OC"; exit 1; }
[ -f "${SRC}/OC/config.plist" ] || { echo "找不到 config.plist"; exit 1; }
plutil -lint "${SRC}/OC/config.plist" >/dev/null

if [ ! -d "${ESP}" ]; then
  echo "挂载 ESP (disk1s1)..."
  diskutil mount disk1s1 >/dev/null
fi
mkdir -p "${ESP}/EFI"
if [ -d "${ESP}/EFI/OC" ]; then
  mkdir -p "$(dirname "${BAK}")"
  cp -R "${ESP}/EFI/OC" "${BAK}" || true
  echo "已备份原 ESP/EFI/OC -> ${BAK}"
fi
rm -rf "${ESP}/EFI/BOOT" "${ESP}/EFI/OC"
cp -R "${SRC}/BOOT" "${ESP}/EFI/BOOT"
cp -R "${SRC}/OC" "${ESP}/EFI/OC"
find "${ESP}/EFI" -name '._*' -delete
xattr -cr "${ESP}/EFI" 2>/dev/null || true

echo "=== 恢复完成，三遍核查 ==="
echo "  OpenCore.efi: $(shasum -a 256 "${ESP}/EFI/OC/OpenCore.efi" | awk '{print $1}')"
echo "  NVRM.kext   : $(plutil -extract CFBundleIdentifier raw "${ESP}/EFI/OC/Kexts/NVRM.kext/Contents/Info.plist") $(shasum -a 256 "${ESP}/EFI/OC/Kexts/NVRM.kext/Contents/MacOS/NVRM" | awk '{print $1}')"
echo "  Target      : $(/usr/libexec/PlistBuddy -c 'Print :Misc:Debug:Target' "${ESP}/EFI/OC/config.plist")"
echo "  boot-args   : $(/usr/libexec/PlistBuddy -c 'Print :NVRAM:Add:7C436110-AB2A-4BBB-A880-FE41995C9F82:boot-args' "${ESP}/EFI/OC/config.plist")"
echo "  AppleDouble : $(find "${ESP}/EFI" -name '._*' | wc -l)"
echo ""
echo "下一步：重启（F8 → 120GB 盘 → MacOS），然后："
echo "  kmutil showloaded | grep -i cmp40hx"
echo "  bash \"/Volumes/系统/CMP40HX-7layer-audit.command\""
