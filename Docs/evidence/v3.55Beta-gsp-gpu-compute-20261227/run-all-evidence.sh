#!/bin/bash
# CMP 40HX 在 v3.55Beta EFI 下 GSP / GPU 初始化 / Metal / Vulkan / OpenCL 一键采证脚本
# 用法：bash run-all-evidence.sh （建议先执行 sudo -v 后加 sudo 跑可额外抓 dmesg GSP 日志；不加 sudo 也可跑完核心测试）
V="$(cd "$(dirname "$0")" && pwd)"
TS="$(date +%Y%m%d-%H%M%S)"
OUT="$V/evidence-$TS"
mkdir -p "$OUT"
# copy binaries so Metal compute verifier can write its PNG into $OUT easily (it already writes to outDir)
echo "=== CMP40HX v3.55Beta EFI — GSP / GPU Init / Compute Evidence Run ===" | tee "$OUT/summary.txt"
{
  echo "Date: $(date)"
  echo "Uptime: $(uptime)"
  echo "boot-args: $(nvram boot-args 2>/dev/null)"
  echo "macOS: $(sw_vers)"
} | tee -a "$OUT/summary.txt"

echo "=== Kernel Extensions Loaded (NVIDIA/CMP40HX) ===" >> "$OUT/kernel-and-pci.txt"
kextstat 2>/dev/null | grep -iE "nvrm|nvaccel|nvidia|cmp40hx|nullmoth|nvrmfb" >> "$OUT/kernel-and-pci.txt" 2>&1
echo "=== NVAccel services in IORegistry ===" >> "$OUT/kernel-and-pci.txt"
ioreg -r -c NVAccel -l -w0 2>/dev/null | head -80 >> "$OUT/kernel-and-pci.txt"
echo "=== PCIe Link Status (cmp40hx-gen3-helper status) ===" >> "$OUT/kernel-and-pci.txt"
/usr/local/libexec/cmp40hx-gen3-helper status >> "$OUT/kernel-and-pci.txt" 2>&1 || true
echo "=== system_profiler SPDisplaysDataType ===" >> "$OUT/kernel-and-pci.txt"
system_profiler SPDisplaysDataType >> "$OUT/kernel-and-pci.txt" 2>&1 || true

echo "--- Running Metal 40HX Compute + GSP/RM Init Verification ---"
"$V/bin/cmp40hx-compute-verify" "$OUT" 2>&1 | tee "$OUT/metal-gsp-gpu-init.log"
MTL_RC=${PIPESTATUS[0]}
echo "Metal verifier exit code: $MTL_RC" >> "$OUT/summary.txt"

echo "--- Running OpenCL Probe ---"
"$V/bin/opencl-probe" > "$OUT/opencl.log" 2>&1
echo "OpenCL exit code: $?" >> "$OUT/summary.txt"
cat "$OUT/opencl.log"

echo "--- Running Vulkan NVK Compute Test ---"
SPV_PATH="$V/src/kernel/kernel.spv" VK_ICD_FILENAMES=/Library/GPUBundles/nvmtl/nvk_icd.json DYLD_LIBRARY_PATH=/Library/GPUBundles/nvmtl \
  "$V/bin/vk-compute-test" > "$OUT/vulkan.log" 2>&1
echo "Vulkan exit code: $?" >> "$OUT/summary.txt"
cat "$OUT/vulkan.log"

if [ "$(id -u)" = "0" ]; then
  echo "--- Capturing dmesg GSP/RM/NVRM boot lines (root) ---"
  dmesg | grep -iE "GSP|NVRM|rm_init|nvidia|nvaccel|booter" > "$OUT/dmesg-gsp-rm.log" 2>&1 || true
  /usr/bin/log show --last boot --style compact --info --predicate 'eventMessage CONTAINS[c] "GSP" OR eventMessage CONTAINS[c] "NVRM"' 2>/dev/null | head -200 > "$OUT/unified-log-gsp-rm.log" || true
fi

echo "Evidence saved to: $OUT"
ls -la "$OUT"
