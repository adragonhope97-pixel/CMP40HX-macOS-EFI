#!/bin/bash
# oc-debug-toggle.command — 临时切换官方 DEBUG OpenCore.efi 抓 OCAK: 注入日志
#
# 用法：
#   bash "/Volumes/系统/oc-debug-toggle.command" on      # 备份现版并换 DEBUG 版
#   bash "/Volumes/系统/oc-debug-toggle.command" off     # 还原最近备份
#   bash "/Volumes/系统/oc-debug-toggle.command" status  # 查看当前版本
#
# 注意：DEBUG OpenCore.efi 仅用于诊断，重启读完 EFI/OC/Logs 后务必 off 还原定制版。

set -u
VOLROOT="/Volumes"
DEBUG_EFI="/Volumes/系统/oc-debug/OpenCore.efi"
BAKROOT="$HOME/Desktop/40hx_driver"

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

ESP="$(find_esp)" || { echo "找不到 OpenCore ESP（需管理员密码挂载）"; exit 1; }
OC="${ESP}/EFI/OC"
CUR="${OC}/OpenCore.efi"

show() {
  [ -f "$CUR" ] && echo "  当前 OpenCore.efi: $(shasum -a 256 "$CUR" | awk '{print $1}') ($(stat -f%z "$CUR") B)"
  echo "  DEBUG 版: $(shasum -a 256 "$DEBUG_EFI" 2>/dev/null | awk '{print $1}')"
  echo "  备份目录: ${BAKROOT}"
  ls -t "${BAKROOT}"/OpenCore.efi.bak-* 2>/dev/null | head -3
}

ACTION="${1:-status}"
case "$ACTION" in
  status)
    show
    ;;
  on)
    [ -f "$DEBUG_EFI" ] || { echo "找不到 DEBUG 版: ${DEBUG_EFI}"; exit 1; }
    mkdir -p "${OC}/Logs" "${BAKROOT}" || { echo "创建目录失败（可能需要 sudo）"; exit 1; }
    TS="$(date '+%Y%m%d-%H%M%S')"
    BAK="${BAKROOT}/OpenCore.efi.bak-${TS}"
    cp -p "$CUR" "$BAK" || { echo "备份失败"; exit 1; }
    cp "$DEBUG_EFI" "$CUR" 2>/dev/null || sudo cp "$DEBUG_EFI" "$CUR" || { echo "写入失败"; exit 1; }
    echo "已备份: ${BAK}"
    show
    echo "下一步：重启，读 ${OC}/Logs/ 下最新日志中的 OCAK: 行；诊断完执行 off 还原。"
    ;;
  off)
    BAK="$(ls -t "${BAKROOT}"/OpenCore.efi.bak-* 2>/dev/null | head -1)"
    [ -n "${BAK}" ] && [ -f "${BAK}" ] || { echo "找不到备份"; exit 1; }
    cp "$BAK" "$CUR" 2>/dev/null || sudo cp "$BAK" "$CUR" || { echo "还原失败"; exit 1; }
    echo "已还原: ${BAK}"
    show
    echo "下一步：重启一次使定制版 OpenCore.efi 生效。"
    ;;
  *)
    echo "用法: bash \"$0\" {on|off|status}"
    exit 2
    ;;
esac
