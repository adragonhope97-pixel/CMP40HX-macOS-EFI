#!/bin/bash
# CMP40HX-disp-test.command — 3b 受控实验开关（-cmpprobedisp）
#
# 用法：
#   bash "/Volumes/系统/CMP40HX-disp-test.command" on      # 开启并备份 config.plist
#   bash "/Volumes/系统/CMP40HX-disp-test.command" off     # 关闭（实验后必做）
#   bash "/Volumes/系统/CMP40HX-disp-test.command" status  # 查看状态
#
# 原理：SIP 开启时 `sudo nvram boot-args=...` 会被拒 (iokit/common) not permitted。
#       本机 boot-args 由 OpenCore 从 ESP config.plist 的 NVRAM->Add 注入，
#       直接改该文件即可，无需 sudo，无需关闭 SIP。

set -u
FLAG="-cmpprobedisp"
GUID="7C436110-AB2A-4BBB-A880-FE41995C9F82"
VOLROOT="/Volumes"
PB="/usr/libexec/PlistBuddy"
KEY=":NVRAM:Add:${GUID}:boot-args"

find_cfg() {
  local dev out name vol
  for dev in $(diskutil list | awk '/EFI/ {for(i=1;i<=NF;i++) if($i ~ /^disk[0-9]+s[0-9]+$/) print $i}'); do
    if [ -f "$VOLROOT/EFI/EFI/OC/config.plist" ]; then echo "$VOLROOT/EFI/EFI/OC/config.plist"; return 0; fi
    out="$(diskutil mount "$dev" 2>/dev/null || sudo diskutil mount "$dev" 2>/dev/null || true)"
    name="$(printf '%s\n' "$out" | sed -n 's/^Volume \(.*\) on .* mounted$/\1/p')"
    for vol in ${name:+"$VOLROOT/$name"} "$VOLROOT/EFI"; do
      if [ -f "$vol/EFI/OC/config.plist" ]; then echo "$vol/EFI/OC/config.plist"; return 0; fi
    done
  done
  return 1
}

if [ -f "$VOLROOT/EFI/EFI/OC/config.plist" ]; then
  CFG="$VOLROOT/EFI/EFI/OC/config.plist"
else
  CFG="$(find_cfg)" || { echo "找不到带 OpenCore 的 ESP 配置（需要管理员密码挂载 ESP）"; exit 1; }
fi
[ -w "$CFG" ] || { echo "无写权限: ${CFG}，请确认 ESP 以读写方式挂载"; exit 1; }

CUR="$($PB -c "Print ${KEY}" "$CFG" 2>/dev/null)"
if [ -z "$CUR" ]; then
  echo "读取 boot-args 失败: ${KEY}"
  exit 1
fi

has_flag() {
  case " $1 " in
    *" ${FLAG} "*) return 0 ;;
    *) return 1 ;;
  esac
}

strip_flag() {
  printf '%s\n' "$1" | sed -E "s/(^| )${FLAG}( |$)/ /g" | sed -E 's/^ +//; s/ +$//; s/  +/ /g'
}

ACTION="${1:-status}"
case "$ACTION" in
  status)
    if has_flag "$CUR"; then echo "状态: 已开启 (-cmpprobedisp)"; else echo "状态: 已关闭"; fi
    echo "config.plist boot-args: ${CUR}"
    echo "当前 NVRAM boot-args  : $(nvram boot-args 2>/dev/null | sed -E 's/^boot-args[[:space:]]+//')"
    exit 0
    ;;
  on)
    if has_flag "$CUR"; then
      echo "已是开启状态，无需修改；重启后生效。"
      exit 0
    fi
    NEW="${CUR} ${FLAG}"
    BAK="$HOME/Desktop/CMP40HX-config-before-disp-test-$(date '+%Y%m%d-%H%M%S').plist"
    cp -p "$CFG" "$BAK" || { echo "备份失败"; exit 1; }
    $PB -c "Set ${KEY} ${NEW}" "$CFG" || { echo "写入失败，已备份: ${BAK}"; exit 1; }
    plutil -lint "$CFG" | grep -q ': OK' || { cp -p "$BAK" "$CFG"; echo "lint 失败，已还原"; exit 1; }
    echo "已开启 -cmpprobedisp（备份: ${BAK}）"
    echo "新 boot-args: ${NEW}"
    echo "下一步：重启（F8 → 120GB 盘 → MacOS），然后跑审计："
    echo "  bash \"/Volumes/系统/CMP40HX-7layer-audit.command\""
    echo "实验完成后务必执行：bash \"/Volumes/系统/CMP40HX-disp-test.command\" off"
    ;;
  off)
    if ! has_flag "$CUR"; then
      echo "已是关闭状态，无需修改。"
      exit 0
    fi
    NEW="$(strip_flag "$CUR")"
    BAK="$HOME/Desktop/CMP40HX-config-before-disp-off-$(date '+%Y%m%d-%H%M%S').plist"
    cp -p "$CFG" "$BAK" || { echo "备份失败"; exit 1; }
    $PB -c "Set ${KEY} ${NEW}" "$CFG" || { echo "写入失败，已备份: ${BAK}"; exit 1; }
    plutil -lint "$CFG" | grep -q ': OK' || { cp -p "$BAK" "$CFG"; echo "lint 失败，已还原"; exit 1; }
    echo "已移除 -cmpprobedisp（备份: ${BAK}）"
    echo "新 boot-args: ${NEW}"
    echo "重启后生效。"
    ;;
  *)
    echo "用法: bash \"$0\" {on|off|status}"
    exit 2
    ;;
esac
