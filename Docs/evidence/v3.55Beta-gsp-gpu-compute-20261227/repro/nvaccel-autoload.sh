#!/bin/bash
# CMP40HX: after NVRM kext (injected by OpenCore) has claimed the GPU (nvrm-claimed=Yes),
# load the AuxKC accelerator/framebuffer kexts via bundle ID so Metal compute is available.
LOG=/var/log/cmp40hx-nvaccel-autoload.log
echo "$(date): autoload start" >> "$LOG"
for i in $(seq 1 120); do
  if /usr/sbin/ioreg -r -c IOPCIDevice -l -w0 2>/dev/null | /usr/bin/grep -q '"nvrm-claimed" = Yes'; then
    echo "$(date): nvrm-claimed detected after ${i}s" >> "$LOG"
    break
  fi
  /bin/sleep 1
done
/usr/bin/kmutil load -b com.cmp40hx.NVAccel >> "$LOG" 2>&1
/usr/bin/kmutil load -b com.cmp40hx.NVRMFB >> "$LOG" 2>&1
/usr/bin/kmutil load -b com.cmp40hx.NVRMAGDC >> "$LOG" 2>&1
/bin/sleep 3
/usr/sbin/ioreg -r -c NVAccel -l -w0 2>/dev/null | /usr/bin/grep -E "MetalPluginName|NVAccelHeadless|NVAccelEnabledFrom" >> "$LOG" 2>&1
echo "$(date): autoload done" >> "$LOG"
