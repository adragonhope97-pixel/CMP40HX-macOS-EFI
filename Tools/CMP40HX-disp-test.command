#!/bin/bash
# CMP40HX-disp-test.command — 3b 受控实验启动参数开关（无需关 SIP）
#
# 用法：
#   bash "/Volumes/系统/CMP40HX-disp-test.command" status          # 查看状态
#   bash "/Volumes/系统/CMP40HX-disp-test.command" disp on|off     # H9 显示寄存器读实验 (-cmpprobedisp)
#   bash "/Volumes/系统/CMP40HX-disp-test.command" decode on|off   # H7 内存解码关闭读全 F 实验 (-cmpprobedecode)
#   bash "/Volumes/系统/CMP40HX-disp-test.command" decodegate on|off # RM 等价门禁关/开解码对照 (-cmpprobedecodegate)
#   bash "/Volumes/系统/CMP40HX-disp-test.command" on|off          # 兼容旧用法：等同 disp on|off
#   bash "/Volumes/系统/CMP40HX-disp-test.command" clear           # 移除两个实验开关
#
# 原理：SIP 开启时 `sudo nvram boot-args=...` 报 (iokit/common) not permitted。
#       本机 boot-args 由 OpenCore 从 ESP config.plist 的 NVRAM->Add 注入
#       （Delete 含 boot-args，每次启动都会重写），直接改该文件即可。

set -u
GUID="7C436110-AB2A-4BBB-A880-FE41995C9F82"
VOLROOT="/Volumes"
PB="/usr/libexec/PlistBuddy"
KEY=":NVRAM:Add:${GUID}:boot-args"
FLAG_DISP="-cmpprobedisp"
FLAG_DECODE="-cmpprobedecode"
FLAG_DECODEGATE="-cmpprobedecodegate"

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
  echo "读取 boot-args 失败: ${KEY}（文件: ${CFG}）"
  exit 1
fi

has_flag() {
  case " $1 " in
    *" $2 "*) return 0 ;;
    *) return 1 ;;
  esac
}

strip_flag() {
  printf '%s\n' "$1" | sed -E "s/(^| )${2}( |$)/ /g" | sed -E 's/^ +//; s/ +$//; s/  +/ /g'
}

apply() {
  local target="$1" want="$2" new cur="$CUR" label
  if has_flag "$cur" "$target"; then label="已开启"; else label="已关闭"; fi
  if [ "$want" = "on" ]; then
    if has_flag "$cur" "$target"; then echo "${target}: 已是开启状态"; return 0; fi
    new="${cur} ${target}"
  else
    if ! has_flag "$cur" "$target"; then echo "${target}: 已是关闭状态"; return 0; fi
    new="$(strip_flag "$cur" "$target")"
  fi
  local bak="$HOME/Desktop/CMP40HX-config-before-${target}-$(date '+%Y%m%d-%H%M%S').plist"
  cp -p "$CFG" "$bak" || { echo "备份失败"; return 1; }
  $PB -c "Set ${KEY} ${new}" "$CFG" || { echo "写入失败，已备份: ${bak}"; return 1; }
  plutil -lint "$CFG" | grep -q ': OK' || { cp -p "$bak" "$CFG"; echo "lint 失败，已还原"; return 1; }
  echo "${target}: ${want}（备份: ${bak}）"
  echo "新 boot-args: ${new}"
  CUR="$new"
}

ACTION="${1:-status}"
case "$ACTION" in
  status)
    for f in "$FLAG_DISP" "$FLAG_DECODE" "$FLAG_DECODEGATE"; do
      if has_flag "$CUR" "$f"; then echo "状态: ${f} 已开启"; else echo "状态: ${f} 已关闭"; fi
    done
    echo "config.plist boot-args: ${CUR}"
    echo "当前 NVRAM boot-args  : $(nvram boot-args 2>/dev/null | sed -E 's/^boot-args[[:space:]]+//')"
    exit 0
    ;;
  on|off)
    apply "$FLAG_DISP" "$ACTION"
    ;;
  disp)
    [ "${2:-}" = "on" ] || [ "${2:-}" = "off" ] || { echo "用法: $0 disp on|off"; exit 2; }
    apply "$FLAG_DISP" "$2"
    ;;
  decode)
    [ "${2:-}" = "on" ] || [ "${2:-}" = "off" ] || { echo "用法: $0 decode on|off"; exit 2; }
    apply "$FLAG_DECODE" "$2"
    ;;
  decodegate)
    [ "${2:-}" = "on" ] || [ "${2:-}" = "off" ] || { echo "用法: $0 decodegate on|off"; exit 2; }
    apply "$FLAG_DECODEGATE" "$2"
    ;;
  clear)
    apply "$FLAG_DISP" off
    apply "$FLAG_DECODE" off
    apply "$FLAG_DECODEGATE" off
    ;;
  *)
    echo "用法: bash \"$0\" {status|disp on|disp off|decode on|decode off|decodegate on|decodegate off|clear}"
    exit 2
    ;;
esac

echo "下一步：重启（F8 → 120GB 盘 → MacOS），然后跑："
echo "  bash \"/Volumes/系统/CMP40HX-7layer-audit.command\""
echo "实验后立即关闭对应开关。"
