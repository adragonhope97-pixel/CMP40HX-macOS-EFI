#!/bin/bash
# ============================================================
#  CMP 40HX — macOS 七层状态审查（只读一键脚本 v4）
#  用法（macOS 中）：
#     Finder 双击本文件；或终端执行：bash CMP40HX-7layer-audit.command
#  特性：只读、不联网、不修改系统；报告保存到 ~/Desktop
#  v2: 每步打印进度；所有采集带超时；log 查询仅限 kernel 进程（更快）
#  v3: 探针「加载失败」识别（kmutil 有记录但内核日志 fail 时不误报已加载）
#  v4: 日志谓词改回不区分大小写（能抓到小写 com.cmp40hx 的失败行）；
#      剔除 sandbox.reporting 噪音；L4/L5 过滤收紧（不再被 "SettingsPlugin" 的 gsp 误匹配）
# ============================================================

export LC_ALL=C

TS=$(date +%Y%m%d-%H%M%S)
OUT="$HOME/Desktop/CMP40HX-audit-$TS.log"
: > "$OUT"
TMP=$(mktemp -d /tmp/cmp40hx.XXXXXX 2>/dev/null)
[ -n "$TMP" ] || TMP="/tmp/cmp40hx-$$"
mkdir -p "$TMP"
trap 'rm -rf "$TMP"' EXIT

say(){ printf '%s\n' "$*" | tee -a "$OUT"; }
sec(){ printf '\n──── %s ────\n' "$*" | tee -a "$OUT"; }
has(){ printf '%s\n' "$1" | grep -qiE "$2"; }

# run_cap <秒数> <输出文件> <命令> [参数...]
# 在后台跑命令，超过秒数就杀掉；输出重定向到文件
run_cap(){
  local secs="$1" outf="$2"; shift 2
  : > "$outf"
  "$@" > "$outf" 2>/dev/null &
  local pid=$! i=0
  while kill -0 "$pid" 2>/dev/null; do
    if [ "$i" -ge "$secs" ]; then
      kill -TERM "$pid" 2>/dev/null
      sleep 1
      kill -KILL "$pid" 2>/dev/null
      break
    fi
    sleep 1
    i=$((i + 1))
  done
  wait "$pid" 2>/dev/null
}

say "================================================================"
say " CMP 40HX 七层状态审查    $(date '+%Y-%m-%d %H:%M:%S')"
say " macOS: $(sw_vers -productName) $(sw_vers -productVersion) (build $(sw_vers -buildVersion))"
say " 机型:  $(sysctl -n hw.model 2>/dev/null)"
say " 报告:  $OUT"
say "================================================================"

# ---------------- 数据采集（每步有进度 + 超时） ----------------
say "  [1/6] 读取 PCI 设备表 system_profiler SPPCIDataType ..."
run_cap 30 "$TMP/sp_pci" system_profiler SPPCIDataType

say "  [2/6] 读取 显示/GPU 信息 system_profiler SPDisplaysDataType ..."
run_cap 20 "$TMP/sp_gpu" system_profiler SPDisplaysDataType

say "  [3/6] 读取已加载内核扩展 kmutil showloaded ..."
run_cap 20 "$TMP/kext" kmutil showloaded

say "  [4/6] 读取 IORegistry ..."
run_cap 30 "$TMP/ioreg" ioreg -l -w0

PRED='process == "kernel" AND (eventMessage CONTAINS[c] "nvrm" OR eventMessage CONTAINS[c] "cmp40hx" OR eventMessage CONTAINS[c] "rm_is_supported_device" OR eventMessage CONTAINS "GSP")'
say "  [5/6] 读取本次启动日志（最多等 90 秒）..."
# 用 --last boot 严格限定本次启动，避免把前几次启动的探针失败行误报为当前失败
run_cap 90 "$TMP/log" log show --last boot --info --style compact --predicate "$PRED"

say "  [6/6] Metal 枚举检测（swift，可能需等一会儿）..."
METAL_OUT=""
if command -v swift >/dev/null 2>&1; then
  SW="/tmp/cmp_metal_$$.swift"
  cat > "$SW" <<'SWIFT'
import Metal
let devs = MTLCopyAllDevices()
print("METAL_DEVICE_COUNT=\(devs.count)")
for d in devs {
    var q = "no-queue"
    if d.makeCommandQueue() != nil { q = "command-queue-OK" }
    print("METAL_DEVICE=\(d.name)|headless=\(d.isHeadless)|\(q)")
}
SWIFT
  run_cap 90 "$TMP/metal" swift "$SW"
  METAL_OUT=$(cat "$TMP/metal" 2>/dev/null)
  rm -f "$SW"
else
  say "  (swift 不可用，跳过 Metal 枚举)"
fi

SP_PCI=$(cat "$TMP/sp_pci" 2>/dev/null)
SP_GPU=$(cat "$TMP/sp_gpu" 2>/dev/null)
KEXT=$(cat "$TMP/kext" 2>/dev/null)
IOREG=$(cat "$TMP/ioreg" 2>/dev/null)
LOG=$(cat "$TMP/log" 2>/dev/null)
LOG_EMPTY=0
[ -z "$LOG" ] && LOG_EMPTY=1
# 剔除沙箱文件访问噪音（duetexpertd 读桌面 CMP40HX-* 文件等），保留真正的内核行
LOG=$(printf '%s\n' "$LOG" | grep -vi 'sandbox.reporting')

# ---------------- L1: PCI 枚举 ----------------
IO_MODEL=$(printf '%s\n' "$IOREG" | grep -ic '"model" = <"NVIDIA CMP 40HX">')
L1=FAIL
if has "$SP_PCI" '0x10de' && has "$SP_PCI" 'CMP 40HX'; then L1=PASS; fi
if [ "$L1" = "FAIL" ] && [ "$IO_MODEL" -ge 1 ]; then L1=PASS; fi

# ---------------- L2: 设备名称显示 ----------------
L2=FAIL
if has "$SP_GPU" 'CMP 40HX' || [ "$IO_MODEL" -ge 1 ]; then L2=PASS; fi

# ---------------- L3: NVIDIA 内核驱动 ----------------
nv_n=0; nv_hit=""
for k in NVRM NVAccel NVRMFB NVRMAGDC; do
  if printf '%s\n' "$KEXT" | grep -qi "$k"; then nv_n=$((nv_n+1)); nv_hit="$nv_hit $k"; fi
done
if [ "$nv_n" -ge 1 ]; then
  L3="PASS ($nv_n/4 已加载:$nv_hit)"
else
  L3="NOT TESTED（NullMoth 驱动未安装）"
fi

# ---------------- L3b: RM 设备门禁 ----------------
rm_line=$(printf '%s\n' "$LOG" | grep -i 'rm_is_supported_device' | tail -1)
rm_hex=""
[ -n "$rm_line" ] && rm_hex=$(printf '%s\n' "$rm_line" | grep -oE '0x[0-9a-fA-F]+' | tail -1)
fob=$(printf '%s\n' "$LOG" | grep -ic 'fallen off the bus')
rm_gate_line=$(printf '%s\n' "$IOREG" | grep -i '"NVRM,rm-gate"' | head -1)
rm_gate=$(printf '%s' "$rm_gate_line" | sed -E 's/.*= *//; s/[<>"]//g' | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')
rm_gate_hex_line=$(printf '%s\n' "$IOREG" | grep -i '"NVRM,rm-gate-status"' | head -1)
rm_gate_hex=$(printf '%s' "$rm_gate_hex_line" | sed -E 's/.*= *//; s/[<>"]//g' | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')
diag_gate=$(printf '%s\n' "$IOREG" | grep -i '"nvrm-diag-gate-status"' | head -1 | sed -E 's/.*= *//; s/[<>"]//g' | tr -d '[:space:]')
diag_stage=$(printf '%s\n' "$IOREG" | grep -i '"nvrm-diag-stage"' | head -1 | sed -E 's/.*= *//; s/[<>"]//g' | tr -d '[:space:]')
diag_pass=$(printf '%s\n' "$IOREG" | grep -i '"nvrm-diag-passdone"' | head -1 | sed -E 's/.*= *//; s/[<>"]//g' | tr -d '[:space:]')
# pass2-ok is set after fPassDone=2; 0005 only published passdone on the failure path
if [ "${diag_stage}" = "pass2-ok" ] && [ -z "${diag_pass}" ]; then diag_pass=2; fi
if [ -n "${diag_gate}" ]; then
  if [ "${diag_gate}" = "0" ]; then L3B="PASS（真实 RM 门禁 NV_OK，IORegistry nvrm-diag-*；passdone=${diag_pass}, stage=${diag_stage}）"
  else L3B="FAIL（真实 rm_is_supported_device -> ${diag_gate} / stage=${diag_stage}）"; fi
elif [ -z "$rm_hex" ]; then
  if [ "$fob" -ge 1 ]; then L3B="FAIL（NVRM: GPU fallen off the bus）"
  elif [ "$rm_gate" = "NV_OK" ]; then L3B="PASS（RM 等价门禁 NV_OK，自研驱动源码等价计算，非真实 RM 日志）"
  elif [ -n "$rm_gate" ]; then L3B="FAIL（RM 等价门禁 ${rm_gate} / status=${rm_gate_hex}）"
  else L3B="NOT TESTED（未发现 NVRM / RM 日志）"; fi
else
  rmlc=$(printf '%s' "$rm_hex" | tr 'A-F' 'a-f')
  case "$rmlc" in
    0x0|0x00|0x00000000) L3B="PASS（rm_is_supported_device -> ${rm_hex}）" ;;
    0xf|0xf0000000)      L3B="FAIL（${rm_hex} = NV_ERR_GPU_IS_LOST）" ;;
    *)                   L3B="FAIL（rm_is_supported_device -> ${rm_hex}）" ;;
  esac
fi

# ---------------- L4: GSP 固件加载 ----------------
# -v 下 kprintf 不进 unified log，以 nvrm-diag-stage=pass2-ok 作为真实 GSP-RM 启动证据
gsp_hits=$(printf '%s\n' "$LOG" | grep -c 'GSP')
nub_n=$(printf '%s\n' "$IOREG" | grep -c '+-o NVRMDisplay')
if [ "${diag_stage}" = "pass2-ok" ]; then L4="PASS（真实 GSP-RM 启动：rm_init_adapter=OK，nvrm-diag-stage=pass2-ok）"
elif [ "$nv_n" -lt 1 ]; then L4="NOT TESTED（依赖 L3）"
elif [ "$gsp_hits" -ge 1 ]; then L4="有 GSP 日志（见明细，需人工判定）"
else L4="NOT TESTED（无 GSP 日志）"; fi

# ---------------- L5: GPU 初始化 ----------------
init_hits=$(printf '%s\n' "$LOG" | grep -icE 'GSP.*(ready|loaded|init|success)|gpu.*initiali[sz]ed|gpuInit|rm_init_rm.*ok')
if [ "${diag_stage}" = "pass2-ok" ] && [ "$nub_n" -ge 1 ]; then L5="PASS（GPU adapter up + NVRMDisplay nub 已发布，见 VRAM 识别）"
elif [ "${diag_stage}" = "pass2-ok" ]; then L5="PASS（GPU adapter up，NVRMDisplay nub 未发布）"
elif [ "$nv_n" -lt 1 ]; then L5="NOT TESTED（依赖 L3）"
elif [ "$init_hits" -ge 1 ]; then L5="有初始化日志（见明细，需人工判定）"
else L5="NOT TESTED"; fi

# ---------------- L6: Metal / Vulkan / OpenCL ----------------
L6="NOT TESTED"
if [ -n "$METAL_OUT" ]; then
  if has "$METAL_OUT" 'CMP 40HX'; then
    L6="PASS（Metal 枚举到 CMP 40HX；compute 用 Tools/CMP40HX-metal-compute-test.swift 另行验证）"
  else
    L6="FAIL（Metal 未枚举到 CMP 40HX，见明细）"
  fi
fi

# ---------------- L7: 显示输出 ----------------
RES=$(printf '%s\n' "$SP_GPU" | grep -E 'Resolution|分辨率|UI Looks like' | head -5)
if [ -n "$RES" ]; then L7="核显输出正常（见明细）"; else L7="未检测到显示输出信息"; fi

# ---------------- 探针 ----------------
probe_listed=0
printf '%s\n' "$KEXT" | grep -qi 'cmp40hx' && probe_listed=1
probe_fail_log=$(printf '%s\n' "$LOG" | grep -i 'cmp40hx' | grep -iE 'failed to load|start failed|NULL module start|Couldn.t alloc class' | tail -3)
probe_failed=0
[ -n "$probe_fail_log" ] && probe_failed=1
probe_instances=$(printf '%s\n' "$IOREG" | grep -o '"CMP40HXAccelerator"=[0-9]*' | head -1 | cut -d= -f2)
probe_state="未加载"
if [ "$probe_failed" = 1 ]; then probe_state="加载失败（见日志）"
elif [ "$probe_listed" = 1 ] && [ "${probe_instances:-0}" -ge 1 ]; then probe_state="已加载并实例化"
elif [ "$probe_listed" = 1 ]; then probe_state="模块已加载（未实例化：PCI 设备由 NVRM 接管）"; fi

verdict_line=$(printf '%s\n' "$IOREG" | grep -i 'CMP40HX,verdict' | head -1)
verdict="(未找到)"
if [ -n "$verdict_line" ]; then
  verdict=$(printf '%s' "$verdict_line" | sed -E 's/.*= *//; s/[<>"]//g')
  verdict=$(printf '%s' "$verdict" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')
fi
nvrm_verdict_line=$(printf '%s\n' "$IOREG" | grep -i 'NVRM,verdict' | head -1)
nvrm_verdict="(未找到)"
if [ -n "$nvrm_verdict_line" ]; then
  nvrm_verdict=$(printf '%s' "$nvrm_verdict_line" | sed -E 's/.*= *//; s/[<>"]//g')
  nvrm_verdict=$(printf '%s' "$nvrm_verdict" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')
fi
disp_test_line=$(printf '%s\n' "$IOREG" | grep -i 'NVRM,disp-test' | head -1)
disp_test="(未执行)"
if [ -n "$disp_test_line" ]; then
  disp_test=$(printf '%s' "$disp_test_line" | sed -E 's/.*= *//; s/[<>"]//g')
  disp_test=$(printf '%s' "$disp_test" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')
fi
disp_kills_line=$(printf '%s\n' "$IOREG" | grep -i 'NVRM,disp-read-kills-card' | head -1)
disp_kills="(未执行)"
if [ -n "$disp_kills_line" ]; then
  disp_kills=$(printf '%s' "$disp_kills_line" | sed -E 's/.*= *//; s/[<>"]//g')
  disp_kills=$(printf '%s' "$disp_kills" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')
fi
decode_test_line=$(printf '%s\n' "$IOREG" | grep -i 'NVRM,decode-test' | head -1)
decode_test="(未执行)"
if [ -n "$decode_test_line" ]; then
  decode_test=$(printf '%s' "$decode_test_line" | sed -E 's/.*= *//; s/[<>"]//g')
  decode_test=$(printf '%s' "$decode_test" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')
fi
decode_allf_line=$(printf '%s\n' "$IOREG" | grep -i 'NVRM,decode-off-explains-allF' | head -1)
decode_allf="(未执行)"
if [ -n "$decode_allf_line" ]; then
  decode_allf=$(printf '%s' "$decode_allf_line" | sed -E 's/.*= *//; s/[<>"]//g')
  decode_allf=$(printf '%s' "$decode_allf" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')
fi

# ==================== 汇总表 ====================
say ""
say "================ 七层状态表（本机自动审查） ================"
say "  L1   PCI 枚举            : $L1"
say "  L2   设备名称显示         : $L2"
say "  L3   NVIDIA 内核驱动      : $L3"
say "  L3b  RM 设备门禁          : $L3B"
say "  L4   GSP 固件加载         : $L4"
say "  L5   GPU 初始化           : $L5"
say "  L6   Metal/Vulkan/OpenCL  : $L6"
say "  L7   显示输出             : $L7"
say "-----------------------------------------------------------"
say "  探针 CMP40HXAccelerator   : $probe_state"
say "  CMP40HX,verdict           : $verdict"
say "  NVRM,verdict              : $nvrm_verdict"
say "  3b 显示寄存器实验         : ${disp_test} / kills-card=${disp_kills}"
say "  3b 内存解码实验 (H7)      : ${decode_test} / decode-off-explains-allF=${decode_allf}"
say "  3b RM 等价门禁            : ${rm_gate:-（未执行）} / status=${rm_gate_hex:-（未执行）}"
say "  3b 真实 RM 门禁 (H7)      : gate=${diag_gate:-（未执行）} / passdone=${diag_pass:-（未执行）} / stage=${diag_stage:-（未执行）}"
say "==========================================================="

# ==================== 证据明细 ====================
sec "证据 · L1/L2 (PCI & 显示)"
printf '%s\n' "$SP_PCI" | grep -i -B2 -A14 'CMP 40HX' | head -40 | tee -a "$OUT"
printf '%s\n' "$SP_GPU" | grep -i -A12 'CMP 40HX' | head -20 | tee -a "$OUT"

sec "证据 · L3 驱动加载 (kmutil)"
printf '%s\n' "$KEXT" | grep -Ei 'NVRM|NVAccel|NVRMFB|NVRMAGDC|cmp40hx|NullMoth' | head -20 | tee -a "$OUT"
if [ -z "$(printf '%s\n' "$KEXT" | grep -Ei 'NVRM|NVAccel|cmp40hx')" ]; then
  say "  (无匹配的 NVIDIA / 探针 kext 加载记录)"
fi

sec "证据 · L3b RM 门禁 / GPU 附属日志"
say "  rm_is_supported_device 行: ${rm_line:-（无）}"
say "  'fallen off the bus' 命中次数: ${fob}"
say "  -cmpprobedisp 实验       : ${disp_test} / kills-card=${disp_kills}"
say "  -cmpprobedecode 实验(H7) : ${decode_test} / decode-off-explains-allF=${decode_allf}"
say "  RM 等价门禁              : ${rm_gate:-（无）} / status=${rm_gate_hex:-（无）}"
say "  真实 RM 门禁 (nvrm-diag) : gate=${diag_gate:-（无）} / passdone=${diag_pass:-（无）} / stage=${diag_stage:-（无）}"
printf '%s\n' "$IOREG" | grep -iE '"(NVRM|CMP40HX),(disp-test|disp-reg-value|pmc-before-disp|pmc-after-disp|pmc42-after-disp|disp-read-kills-card|decode-test|decode-off-cmd|decode-off-pmc0|decode-off-pmc42|decode-restored-cmd|decode-restored-pmc0|decode-restored-pmc42|decode-off-explains-allF|rm-gate|rm-gate-status|rm-gate-decode-test|rm-gate-off-status|rm-gate-on-status|rm-gate-h7-reproduced)"|"nvrm-diag-(gate-status|decode-fixed|cmd|pmc0|pmc42|stage|passdone|go2-result)"' | head -28 | tee -a "$OUT"
printf '%s\n' "$LOG" | grep -iE 'fallen off the bus|rm_is_supported_device|RM will not drive|NV_ERR|NVRM: disp-test|NVRM: decode-test|NVRM: rm-gate' | tail -10 | tee -a "$OUT"

sec "证据 · L4/L5 GSP / 初始化日志（尾部 15 行）"
printf '%s\n' "$LOG" | grep -E 'GSP|rm_init_rm|gpuInit|initiali[sz]ed' | tail -15 | tee -a "$OUT"

sec "证据 · L6 Metal 设备"
if [ -n "$METAL_OUT" ]; then printf '%s\n' "$METAL_OUT" | tee -a "$OUT"
else say "  swift 不可用或未返回 Metal 设备列表"; fi

sec "证据 · L7 显示输出"
printf '%s\n' "$RES" | tee -a "$OUT"

sec "证据 · 探针 (IORegistry 属性)"
printf '%s\n' "$IOREG" | grep -i 'CMP40HX' | head -25 | tee -a "$OUT"
if [ -z "$(printf '%s\n' "$IOREG" | grep -i 'CMP40HX')" ]; then say "  (IORegistry 中无 CMP40HX 属性)"; fi

sec "证据 · 探针内核日志（尾部 15 行）"
printf '%s\n' "$LOG" | grep -i 'CMP40HX' | tail -15 | tee -a "$OUT"

say ""
say "报告已保存: $OUT"
if [ "$LOG_EMPTY" = "1" ]; then
  say "注: 本次未取到日志（log show 超时或为空），可重跑或 sudo bash 本脚本。"
fi
say "判定口径: PASS/FAIL/NOT TESTED 仅代表本脚本自动采集的证据，不等于算力验证。"
exit 0
