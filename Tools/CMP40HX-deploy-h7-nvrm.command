#!/bin/bash
# CMP40HX-deploy-h7-nvrm.command — H7 修复版 NullMoth NVRM.kext 部署/回滚
#
# 用法：
#   bash "/Volumes/系统/CMP40HX-deploy-h7-nvrm.command" status      # 查看 ESP 当前 NVRM.kext
#   bash "/Volumes/系统/CMP40HX-deploy-h7-nvrm.command" deploy      # 备份并部署 H7 版
#   bash "/Volumes/系统/CMP40HX-deploy-h7-nvrm.command" rollback    # 回滚到最近备份
#
# 部署只替换 ESP/EFI/OC/Kexts/NVRM.kext 目录，不改 config.plist 的 Kernel->Add 条目
# （BundlePath 仍为 NVRM.kext，OpenCore 按新 Info.plist 识别 com.nullmoth.NVRM）。

set -u
VOLROOT="/Volumes"
SRC_KEXT="/Volumes/系统/CMP40HX-NVRM-H7/NVRM.kext"
EXPECT_SHA="fa2f24fc41d6276bceb1f794c0b0012e42c9aa8bd33a4f9ee9ba054590afb60a"
BAKROOT="$HOME/Desktop"

find_esp() {
  local dev out name vol
  if [ -f "$VOLROOT/EFI/EFI/OC/config.plist" ]; then echo "$VOLROOT/EFI"; return 0; fi
  for dev in $(diskutil list | awk '/EFI/ {for(i=1;i<=NF;i++) if($i ~ /^disk[0-9]+s[0-9]+$/) print $i}'); do
    out="$(diskutil mount "$dev" 2>/dev/null || sudo diskutil mount "$dev" 2>/dev/null || true)"
    name="$(printf '%s\n' "$out" | sed -n 's/^Volume \(.*\) on .* mounted$/\1/p')"
    for vol in ${name:+"$VOLROOT/$name"} "$VOLROOT/EFI"; do
      if [ -f "$vol/EFI/OC/config.plist" ]; then echo "$vol"; return 0; fi
    done
  done
  return 1
}

ESP="$(find_esp)" || { echo "找不到带 OpenCore 的 ESP（需管理员密码挂载）"; exit 1; }
KEXTDIR="${ESP}/EFI/OC/Kexts"
CUR="${KEXTDIR}/NVRM.kext"
CFG="${ESP}/EFI/OC/config.plist"

show() {
  local k="$1"
  echo "--- ${k} ---"
  if [ -f "${k}/Contents/Info.plist" ]; then
    echo "  CFBundleIdentifier: $(plutil -extract CFBundleIdentifier raw "${k}/Contents/Info.plist" 2>/dev/null)"
    echo "  SHA256            : $(shasum -a 256 "${k}/Contents/MacOS/NVRM" 2>/dev/null | awk '{print $1}')"
    echo "  codesign          : $(codesign -dv "${k}" 2>&1 | grep -E '^Signature=' | head -1)"
    echo "  __kmod_info       : $(otool -l "${k}/Contents/MacOS/NVRM" 2>/dev/null | grep -c 'sectname __kmod_info') 段"
  else
    echo "  （不存在）"
  fi
}

ACTION="${1:-status}"
case "$ACTION" in
  status)
    show "$CUR"
    echo "--- 源包 ---"
    show "$SRC_KEXT"
    exit 0
    ;;
  deploy)
    [ -f "${SRC_KEXT}/Contents/MacOS/NVRM" ] || { echo "找不到 H7 源包: ${SRC_KEXT}"; exit 1; }
    ACTUAL="$(shasum -a 256 "${SRC_KEXT}/Contents/MacOS/NVRM" | awk '{print $1}')"
    [ "${ACTUAL}" = "${EXPECT_SHA}" ] || { echo "SHA 不匹配: ${ACTUAL} != ${EXPECT_SHA}"; exit 1; }
    [ "$(otool -l "${SRC_KEXT}/Contents/MacOS/NVRM" | grep -c 'sectname __kmod_info')" = "1" ] || { echo "缺 __kmod_info 段"; exit 1; }
    TS="$(date '+%Y%m%d-%H%M%S')"
    BAK="${BAKROOT}/CMP40HX-NVRM-backup-${TS}.kext"
    CFGBAK="${BAKROOT}/CMP40HX-config-before-h7-${TS}.plist"
    cp -R "$CUR" "$BAK" || { echo "备份 kext 失败"; exit 1; }
    cp -p "$CFG" "$CFGBAK" || { echo "备份 config.plist 失败"; exit 1; }
    echo "已备份: ${BAK}"
    echo "已备份: ${CFGBAK}"
    rm -rf "$CUR" || { echo "删除旧 kext 失败"; exit 1; }
    cp -R "$SRC_KEXT" "$CUR" || { cp -R "$BAK" "$CUR"; echo "复制失败，已回滚"; exit 1; }
    show "$CUR"
    echo ""
    echo "部署完成。重启（F8 → 120GB 盘 → MacOS）后验收："
    echo "  kmutil showloaded | grep -i nullmoth"
    echo "  log show --last boot --predicate 'eventMessage CONTAINS[c] \"NVRM-xnu\"' | grep -iE 'pmc:|rm_is_supported_device|go\\(2\\)'"
    echo "  bash \"/Volumes/系统/CMP40HX-7layer-audit.command\""
    echo "回滚：bash \"$0\" rollback"
    ;;
  rollback)
    BAK="$(ls -dt "${BAKROOT}"/CMP40HX-NVRM-backup-*.kext 2>/dev/null | head -1)"
    [ -n "${BAK}" ] && [ -d "${BAK}" ] || { echo "找不到备份目录"; exit 1; }
    rm -rf "$CUR"; cp -R "$BAK" "$CUR" || { echo "回滚复制失败"; exit 1; }
    echo "已回滚到: ${BAK}"
    show "$CUR"
    ;;
  *)
    echo "用法: bash \"$0\" {status|deploy|rollback}"
    exit 2
    ;;
esac
