#!/bin/bash
# ============================================================
# CMP40HX 一键取证 v1.2 (2026-11-28)
# v1.1 结论: NullMoth 四件套被 kernelmanagerd 以 "invalid codeful" 拒入
#            restricted lookup table; 探针注入 Success 但内核无痕迹。
# v1.2 新增判定点:
#   A2  注入的 13 个 kext(Lilu 等)是否真的加载了 → 系统级 vs 探针特有
#   E2  sudo dmesg 完整捕获(kxld / 链接 / NullMoth 内核消息)
#   H2  NVRM.kext(被拒) vs NVRMAGDC.kext(活着) vs 探针 的代码签名对照
#   H3  NVRAM 里 csr / amfi 实际生效值
# 全程只读。无需重启。
# ============================================================

TS=$(date +%Y%m%d-%H%M%S)
OUT="$HOME/Desktop/CMP40HX-VERIFY-$TS.txt"
# 自动定位含 EFI/OC/config.plist 的卷(不写死卷标)
USB=""
for v in /Volumes/*; do [ -f "$v/EFI/OC/config.plist" ] && { USB="$v"; break; }; done

R() { echo "$*" | tee -a "$OUT"; }
RC() { echo "\$ $*" | tee -a "$OUT"; eval "$*" 2>&1 | tee -a "$OUT"; }

R "===== CMP40HX 一键取证 v1.2  $TS ====="
RC "sw_vers"
RC "uptime; sysctl -n kern.boottime"

echo "[提示] 接下来请求一次管理员密码(dmesg 取证需要)。直接回车 = 跳过 dmesg 节。"
sudo -v 2>/dev/null && SUDO_OK=1 || SUDO_OK=0

R ""
R "--- A. NullMoth/探针 加载状态 ---"
RC "kmutil showloaded --list-only 2>/dev/null | grep -iE 'cmp40|nvrm|nvaccel|nullmoth' | head -20; echo '(以上为空 = 相关 kext 未加载)'"

R ""
R "--- A2. 注入管线是否正常: Lilu 等注入 kext 加载计数 ---"
RC "kmutil showloaded --list-only 2>/dev/null | grep -cE 'Lilu|WhateverGreen|VirtualSMC|AMFIPass|USBToolBox|RestrictEvents'"
RC "kmutil showloaded --list-only 2>/dev/null | grep -E 'Lilu|WhateverGreen|VirtualSMC|AMFIPass|RestrictEvents' | head -12"

R ""
R "--- B. 探针 IORegistry / 目录证据 ---"
RC "ioreg -r -n CMP40HXAccelerator 2>/dev/null | grep -E '\"CMP40HX,' || echo '(无探针节点)'"
RC "ioreg -l 2>/dev/null | grep -c 'cmp40hx'; echo '(IORegistry 中 cmp40hx 出现次数)'"

R ""
R "--- C. /Library/Extensions 真实内容 ---"
RC "ls -la /Library/Extensions 2>/dev/null | grep -iE 'NVRM|NVAccel|CMP40|NullMoth|Lilu'; echo '(以上 = Extensions 中相关 kext)'"
RC "ls /Library/Extensions 2>/dev/null | wc -l; echo '(Extensions kext 总数)'"

R ""
R "--- D. /Library/NullMoth 状态 ---"
RC "cat /Library/NullMoth/driver-version 2>/dev/null"
RC "tail -8 /Library/NullMoth/bootguard.log 2>/dev/null"

R ""
R "--- E. 内核日志: 探针/链接(最近 6 小时, 30-60 秒) ---"
RC "log show --last 6h --predicate 'process == \"kernel\"' 2>/dev/null | grep -iE 'cmp40hx|skeleton|kxld|link fail|cannot link|invalid kext|rejected' | head -40; echo '(内核日志节结束)'"

R ""
R "--- E2. dmesg 环形缓冲(sudo) ---"
if [ "$SUDO_OK" = "1" ]; then
  sudo dmesg > "$HOME/Desktop/dmesg-$TS.txt" 2>/dev/null
  RC "grep -iE 'kxld|cmp40|skeleton|OSKext|link' \"$HOME/Desktop/dmesg-$TS.txt\" | head -50; echo '(dmesg kext 节结束)'"
  RC "grep -iE 'nvrm|nullmoth|nvaccel' \"$HOME/Desktop/dmesg-$TS.txt\" | head -30; echo '(dmesg NullMoth 节结束)'"
  [ -n "$USB" ] && sudo cp "$HOME/Desktop/dmesg-$TS.txt" "$USB/dmesg-$TS.txt" 2>/dev/null
else
  R "(跳过 —— 未提供密码)"
fi

R ""
R "--- F. kernelmanagerd: codeful 拒绝记录(最近 12 小时, 30-60 秒) ---"
RC "log show --last 12h --predicate 'process == \"kernelmanagerd\"' 2>/dev/null | grep -iE 'codeful|restricted lookup|nullmoth|nvrm' | head -40; echo '(kernelmanagerd 节结束)'"

R ""
R "--- G. OpenCore 注入证据(最新 OC 日志) ---"
if [ ! -d /Volumes/EFI ]; then
  SYS_DISK=$(diskutil info / 2>/dev/null | awk '/Part of Whole:/ {print $4}')
  [ "$SUDO_OK" = "1" ] && sudo diskutil mount "${SYS_DISK}s1" >/dev/null 2>&1 && echo "(已挂载内置 ESP)"
fi
ESP=""
[ -d /Volumes/EFI ] && ESP="/Volumes/EFI"
NEWEST=$(ls -t "$USB"/opencore-*.txt "$ESP"/opencore-*.txt 2>/dev/null | head -1)
if [ -n "$NEWEST" ]; then
  R "最新 OC 日志: $NEWEST"
  RC "grep -a -n -iE 'Prelinked injection.*Success|Invalid Parameter|XNU hook|Should boot from' \"$NEWEST\" | tail -30"
  cp "$NEWEST" "$HOME/Desktop/CMP40HX-VERIFY-$TS-oclog.txt" 2>/dev/null
  [ -n "$USB" ] && cp "$NEWEST" "$USB/CMP40HX-VERIFY-$TS-oclog.txt" 2>/dev/null
else
  R "(未找到 opencore-*.txt)"
fi

R ""
R "--- H. 签名与安全策略对照 ---"
RC "codesign -dv --verbose=2 /Library/Extensions/NVRM.kext 2>&1 | grep -E 'Identifier|TeamIdentifier|Signature|CDHash|flags' | head -8; echo '(NVRM.kext —— 被拒的那个)'"
RC "codesign -dv --verbose=2 /Library/Extensions/NVRMAGDC.kext 2>&1 | grep -E 'Identifier|TeamIdentifier|Signature|CDHash|flags' | head -8; echo '(NVRMAGDC.kext —— 活着的那个)'"
RC "codesign -dv --verbose=2 \"$USB/EFI/OC/Kexts/CMP40HXAccelerator.kext\" 2>&1 | grep -E 'Identifier|TeamIdentifier|Signature|CDHash|flags' | head -8; echo '(探针 v0.3.1)'"
RC "nvram -p 2>/dev/null | grep -iE 'csr-active|amfi|boot-args'; echo '(NVRAM 实际生效值)'"
RC "diskutil info / 2>/dev/null | grep -iE 'SMART|Disk Size'"

R ""
R "===== 自动判读 ====="
LILU=$(kmutil showloaded --list-only 2>/dev/null | grep -cE 'Lilu|WhateverGreen|VirtualSMC')
if [ "$LILU" -gt 0 ]; then
  R "★ Lilu 等注入 kext 有 $LILU 个在加载 → 注入管线正常, 探针是特有问题 → 重点看 E/E2 节链接失败原因。"
else
  R "★ Lilu 等注入 kext 也全部未加载 → 系统级 kext 签名策略变化(与 NullMoth 同根因) → 看 H 节签名对照与 F 节。"
fi

[ -n "$USB" ] && cp "$OUT" "$USB/CMP40HX-VERIFY-$TS.txt" 2>/dev/null
R ""
if [ -n "$USB" ] && [ -f "$USB/CMP40HX-VERIFY-$TS.txt" ]; then
  R "报告已保存: $OUT"
  R "同步 U 盘  : $USB/CMP40HX-VERIFY-$TS.txt  (Windows 侧 G:\\ 直接可读)"
else
  R "报告已保存: $OUT  (U 盘未挂载,未同步)"
fi
echo ""
echo "按 Enter 退出..."
read _
