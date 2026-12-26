# CMP 40HX macOS — PCIe Gen2 / Gen3 x16 实测报告（2026-12-26，EFI v3.5）

- **结论：PASS。** 在本机 macOS 26.7.2 上，Cold Boot → OpenCore 运行 Cyridd/cmpunlocker v3.1.5 FULL EFI（易失熔丝 shadow 解锁）→ macOS 内以 root 下发 `NV2080_CTRL_CMD_BUS_SET_PCIE_SPEED`（Gen2 → Gen3）后，GPU 链路实际训练到 **PCIe Gen3 x16（8.0 GT/s x16）**，并在该链路上完成 Metal 计算验证（1024/1024 PASS）、空闲后保持 Gen3。**Gen2 档位同样实测可用**（单独请求 `SET_PCIE_SPEED(2)` → `LNKSTA=0x11020140`，Gen2 x16 · 5.0 GT/s）。
- 实测完成时间：2026-12-26 07:49–07:55 CST（第三轮冷启动，开机 RTC 2026-12-25 23:43）。
- 证据目录：`Docs/PCIe-Gen3/evidence/`（已脱敏；SHA-256 清单见 `evidence/SHA256SUMS.txt`，脱敏说明见 §9）。对应 EFI 发行版本：**v3.5**（`EFI-v3.5-GEN2-GEN3-VERIFIED/`）。
- 重要说明：熔丝 shadow 为易失状态，**每次完全关机后重新开机**都需要重新走 EFI 解锁 + root 下发调速；本版未做开机自动化。

---

## 1. 测试平台与软件基线

| 项 | 值 | 证据 |
|---|---|---|
| 主板 / CPU | ASUS PRIME Z370M-PLUS II / Intel Xeon E-2174G @ 3.80GHz | `evidence/system/host-os.txt` |
| 显示 / 计算 GPU | Intel UHD P630（驱动显示）+ NVIDIA CMP 40HX 8 GB（`10de:1f0b`，VBIOS `90.06.67.00.06`；macOS 侧经 OC DeviceProperties 注入 `device-id=0x1f02` 供驱动匹配，Metal 4） | `evidence/system/pcie-host-view.txt` |
| macOS | 26.7.2 (25G332)，Darwin 25.6.0 x86_64 | `evidence/system/host-os.txt` |
| 引导 | OpenCore 1.0.8（EFI v3.5，装备工具 `40HXUNLK.EFI` 与修复版 `NVRM.kext`） | `evidence/efi-kext/oc-config-excerpt.txt` |
| 上游解锁方案 | [Cyridd/cmpunlocker](https://github.com/Cyridd/cmpunlocker) v3.1.5（FULL EFI `40HXUNLK.EFI`，4-gate Booter payload `a5d1baaf…`） | `evidence/efi-kext/sha256.txt`、`L0000004.LOG` |
| EFI 工具 SHA-256 | `43fd27228f94fc9df801730d9c917971c0555f442c88df6aa86025c09695c89f`（`EFI/OC/Tools/40HXUNLK.EFI`，438,272 B） | `evidence/efi-kext/sha256.txt` |
| NVRM kext（本次实测用） | `com.cmp40hx.nvrm7`，SHA-256 `2dca251197e27e1538edbdbb094abd92c20c0cabb45035bbc2f1ca4db1d8aff1`，17,357,984 B，ad-hoc 签名，UUID `8980B7D8-DA73-3B2B-8BBA-897318F98A41` | `evidence/efi-kext/sha256.txt`、`codesign.txt`、`nvrm-loaded.txt` |
| 常驻 boot-args | `-v debug=0x100 keepsyms=1 igfxonln=1 revpatch=sbvmm nvaccel=1 nvfb=1 nvregdwords=EnablePCIeGen3=1;RMPcieLinkSpeed=0x5` | `evidence/efi-kext/oc-config-excerpt.txt`、`nvrm-loaded.txt` |
| 自写调速/读回工具 | `CMP40HX-macOS-EFI/Tools/CMP40HX-gen3-pcie-tool`：读 `NV2080_CTRL_CMD_BUS_GET_INFO_V2 (0x20801823)` idx 0x03/0x07/0x2D；写 `NV2080_CTRL_CMD_BUS_SET_PCIE_SPEED (0x20801805)`（经 NVAccel/NVRM user client `SEL_ESC` 转发 `NV_ESC_RM_CONTROL`） | 仓库 `Tools/CMP40HX-gen3-pcie-tool.c` |

### 关键配置（已脱敏摘录；完整 config 的 SMBIOS 字段在 v3.5 发布包中已清空）

- `Misc->Tools` 条目：`Name=CMP40HX Gen3 Unlock (EFI)`，`Path=40HXUNLK.EFI`，`Arguments=--return-to-bootloader`，`Enabled=true`，`Auxiliary=false`，`RealPath=true`（**关键**）。
- `Misc->Debug`：`Target=67`（0x43：console+file+enable）、`DisplayLevel=0x80000042`（ERROR|WARN|INFO），用于把 OC 日志写到 ESP 根 `opencore-*.txt`（本次 `opencore-2026-12-25-234350.txt`）。
- `Kernel->Add`（10 项，全部 Enabled）：Lilu、VirtualSMC、WhateverGreen、AppleALC、IntelMausi、NVMeFix、RestrictEvents、AMFIPass、CMP40HXAccelerator、NVRM。
- ESP 上另有 `EFI/40HX/LOGS/`（40HXUNLK 的编号日志落盘处）。
- v3.5 发布包的 `OC/config.plist`：`PlatformInfo->Generic` 的 `SystemSerialNumber` / `MLB` / `SystemUUID` 为空串、`ROM` 为空字节；本地备份（`config.plist.bak-*`、`config-before-gen3-*`、`config-gen3-r1-*`）均未随包。`ocvalidate`（OpenCore 1.0.8）：`No issues found`。

---

## 2. 解锁机理（简述）

1. **Pre-driver（EFI，每次冷启动重做，不写 OTP）**：`40HXUNLK.EFI` 通过 Booter payload 置 `DEBUGCTRL=0x20` + `FUSECTRL=CMD_SENSE_CTRL` 使 Row0/1 重新感知，再 `EN_SW_OVERRIDE=1`，把三道 Gen3 禁用 shadow（`OPT_DISABLE_GEN3_SPEED 0x021250`、`OPT_PCIE_BOOT_GEN23_DISABLE 0x02157c`、`OPT_PCIE_BOOT_GEN3_DISABLE 0x021580`）写 0，应用 Gen3 XVE/XP_PL/XP3G 策略、`LnkCtl2.TLS=3`、关闭 PLM gate（含 `FLOORSWEEP_PLM`）；`FUSEWDATA=0`，无 OTP 写入。EFI 自行校验并输出 `CMPUNLOCKER-GEN3: RESULT Ok(()) LCAP=00453d03 LCAP2=0000000e VSEC=00001801 gpu_tls=true port_tls=true`。
2. **Runtime（macOS 内）**：NVRM 启动时经 `nvregdwords=EnablePCIeGen3=1;RMPcieLinkSpeed=0x5` 写 RM 注册表（`RMPcieLinkSpeed` bits[1:0]=Gen2 许可、bits[3:2]=Gen3 许可，值 5=二者皆启用），RM 因而不再把 LinkCap/能力钳到 Gen2；随后由 root 调 `SET_PCIE_SPEED(2)`（5.0 GT/s，Gen2 x16）再 `SET_PCIE_SPEED(3)`（8.0 GT/s，Gen3 x16）完成训练。只请求 `(2)` 时会停在 Gen2 x16（本次也实测：`LNKSTA=0x11020140`）；`(1)` 可回落 Gen1 x16。

---

## 3. 三轮冷启动时间线（含两处关键修复）

### 第 1 轮（2026-12-26 01:52 后，失败）— OC 装载方式错误

- 现象：用户在 OC picker 选 `CMP40HX Gen3 Unlock (EFI)` 后屏幕报错返回；`\EFI\40HX\LOGS\` 为空；macOS 内 `LCAP=0x00453d01`（Gen1 x16），`genInfo=0`（不可用）。
- 根因（OC 1.0.8 源码 + 日志证实）：`Misc->Tools` 条目 `RealPath=false`。`OcStorageGetInfo`（`OcStorageLib.c:468`）在 `RealPath=false` 时返回只有 DevicePath 协议的 `DummyStorageHandle` 与虚拟文件路径；`InternalLoadBootEntry` 将其作为 `LoadedImage->DeviceHandle`。40HXUNLK 的 `Output::open` 打开该卷的 SimpleFileSystem 失败 → `CMPUNLOCKER: LOG_FAILED … GPU_WRITES=0` 在写任何 GPU 寄存器前退出；OC 打印 `OCB: StartImage failed` / `OC: Boot failed` 返回 picker。
- 修复：ESP `config.plist` 中该条目改 `RealPath=true`（同时开启 OC 文件日志 `Target=67`、`DisplayLevel=0x80000042`）；`Tools/CMP40HX-install-gen3-efi.command` 同步并加校验断言。

### 第 2 轮（2026-12-26 02:06–02:22，EFI 成功，Gen3 被 RM 拒绝）

- **EFI 阶段 PASS**：新增 `L0000001.LOG`、`L0000003.LOG`（`GEN3_SHADOWS restored=8 en=1 g3=0 g23=0 bg3=0 ttu=1 ss_or=0 tpc_unlk=1 sms=36 …`；`GEN3_GATE … status=RestoredPartial`（可接受，gate 已闭合）；`CMPUNLOCKER-GEN3: RESULT Ok(()) LCAP=00453d03 LCAP2=0000000e VSEC=00001801 gpu_tls=true port_tls=true`；`HANDOFF_READY`）；`L0000002.LOG` 为同次开机重复运行的 `TRANSACTION Fresh failed_at=None result=Err(NOT_READY)` → `ABORT NOT_READY`（工具正常保护）。
- macOS 内：硬件侧 `IOPCIExpressLinkCapabilities=0x00453d03`（Gen3 物理能力在），但 RM 报 `LCAP=0x00453d02 (Gen2)`、`genInfo=0x00001000 (cap=Gen2 cur=Gen1)` → RM/GSP 把能力钳到 Gen2。
- 权限与调速实测（转录见 `evidence/outputs/round2-before-fix-transcript.txt`）：
  - 非 root：`SET_PCIE_SPEED(2)/(3) → 0x1b NV_ERR_INSUFFICIENT_PERMISSIONS`；
  - **root**：`SET_PCIE_SPEED(2) → 0x0`，链路真实训练到 `LNKSTA=0x11020140`（**Gen2 x16**）、`genInfo=0x00011000 (cap=Gen2 cur=Gen2)`；`SET_PCIE_SPEED(3)` 重试 15 次均 `0x56 NV_ERR_NOT_SUPPORTED`。
- 根因（对部署二进制反汇编证实）：已部署 NVRM（旧 SHA `e2c7a02f224a3949a2a920b922499e19a5250484a8ede9d66f290df341519b32`）的 `_os_strtoul` 是 NullMoth 弱桩，固定 `return 0`（`NVRM-xnu: STUB os_strtoul`）。RM `rm_parse_option_string` 解析 `nvregdwords` 时每个值都调用 `os_strtoul(value, NULL, 0)` → `EnablePCIeGen3=1`、`RMPcieLinkSpeed=0x5` 均被写成 **0** → `RMPcieLinkSpeed=0`（未许可 Gen3）→ RM 钳 Gen2（与上游文档“未带 Gen3 注册表标志时 RM 把 LnkCap 钳回 5.0 GT/s”一致）。
- 修复：`kexts/NVRM/nv_xnu_stubs.cpp` 用真实解析器替换 `os_strtoul` 弱桩（支持 base 0/8/10/16 与 `0x` 前缀；本机同逻辑单测 `0x5→5, 1→1, 0X0A→10, 0→0, 8→8, abc→0`）；补丁存档 `evidence/build/0006-os-strtoul-registry-dword.patch`；用 `build-nvrm-h7/build/build_nvrm.sh` + `rm620-nocet2/ogkm-620.70.06` 重建并 ad-hoc 签名。
  - 构建一致性：**未改源码**重建+adhoc 签名得到 SHA 与旧部署 `e2c7a02f…` **逐字节一致**，证明工具链与源码树对应当前部署物。
  - 新产物：SHA-256 `2dca2511…`（见上表），`__kmod_info` 段 1、`nm -u` 导入符号与旧版完全一致、无 `___x86_return_thunk`、`STUB os_strtoul` 字符串 0。
  - 部署：替换 ESP `EFI/OC/Kexts/NVRM.kext` 并回读哈希校验；旧 kext（`e2c7a02f…`）备份仅本地留存（未随仓库上传）。详细记录 `evidence/build/build-and-verify.txt`。

### 第 3 轮（2026-12-26 07:43–07:55，成功）

- 07:43 冷启动（RTC 2026-12-25 23:43）：OC picker 选 `CMP40HX Gen3 Unlock (EFI)` → EFI 日志 `L0000004.LOG` 成功；工具控制台输出未停留可见（**屏幕无输出不代表失败**，以日志与 RM 状态为准）。新 NVRM 已加载（`kextstat` UUID `8980B7D8-…` 与 `2dca2511…` 产物一致）。
- 07:48–07:49 root 下发 `gen3` → **Gen3 x16 达成**（详见 §4）。
- 07:50 空闲复核、07:54 再次 root `gen3` 复测（仍 `0x0/0x0`，保持 Gen3）、07:55 Gen3 下 Metal 计算 PASS。

---

## 4. 最终实测结果（第 3 轮）

### 4.1 EFI 阶段（`evidence/efi-logs/L0000004.LOG`）

```text
CMPUNLOCKER_LOG_V3 generation=0000004 control=full
CMPUNLOCKER: BEGIN Full; FLR=off
CMPUNLOCKER-GEN3: POLICY requested=true
TARGET 0000:01:00.0 route=Standard
CMPUNLOCKER: HANDOFF_PREPARED parent=true source=None
GEN3_PAYLOAD 4gate=true sha256=a5d1baafc80287aa6ec13ea3fe8cf8a76b1b5b7d0fc504909cf7791426c70878
CMPUNLOCKER: TRANSACTION Ready failed_at=None result=Ok(())
CMPUNLOCKER: NATIVE_READY Full
CMPUNLOCKER-GEN3: BEGIN volatile fuse-shadow unlock; FUSEWDATA=0; no OTP write
GEN3_SHADOWS restored=8 en=1 g3=0 g23=0 bg3=0 ttu=1 ss_or=0 tpc_unlk=1 sms=36 devid_swap=false devid=1f0b priv_sec=1 gsp_dbg=1 scp_sec2=00000002 scp_gsp=00000002 wdata=0
GEN3_GATE DEBUGCTRL_PLM addr=000210e0 before=ffffff8f post=ffffffff restore=ffffff8f after=ffffffef status=RestoredPartial
GEN3_GATE FLOORSWEEP_PLM addr=000210dc before=ffffff8f post=ffffffff restore=ffffff8f after=ffffffef status=RestoredPartial
GEN3_GATE XVE_B_PLM addr=00088ab4 before=ffffff8f post=ffffffff restore=ffffff8f after=ffffffef status=RestoredPartial
GEN3_GATE XP3G_PLM0 addr=0008e1b0 before=ffffff8f post=ffffffff restore=ffffff8f after=ffffffef status=RestoredPartial
CMPUNLOCKER-GEN3: RESULT Ok(()) LCAP=00453d03 LCAP2=0000000e VSEC=00001801 XP0=00000000 gpu_tls=true port_tls=true
CMPUNLOCKER-REBAR: SKIPPED no effective opt-in; stock BARs retained
CMPUNLOCKER: HANDOFF_READY Full
```

### 4.2 macOS 内：EFI 之后 / 调速之前（转录自 07:48 首次 `status` 的终端输出；`status-idle-nonroot.txt` 为 07:54 调速后只读状态）

```text
gpu: id=0x100 pci=0000:01:00.0
before: LCAP=0x00453d03 (max Gen3 x16)  LNKSTA=0x11010140 (Gen1 x16)  genInfo=0x00002000 (cap=Gen3 cur=Gen1 gpu=Gen1 speedChangesDisabled=0)
```

→ `LCAP` 已为 Gen3（0x00453d03），`genInfo CapGen=3`，链路空闲在 Gen1 x16，`speedChangesDisabled=0`。对比第 2 轮同位置 `LCAP=0x00453d02 / cap=Gen2`，说明 `os_strtoul` 修复生效、RM 未再钳 Gen2。

### 4.3 root 下发调速（`evidence/outputs/gen3-root-run.txt`；首次 07:49 与 07:54 复测结果一致）

```text
gpu: id=0x100 pci=0000:01:00.0
before: LCAP=0x00453d03 (max Gen3 x16)  LNKSTA=0x11010140 (Gen1 x16)  genInfo=0x00002000 (cap=Gen3 cur=Gen1 gpu=Gen1 speedChangesDisabled=0)
SET_PCIE_SPEED(2) -> status=0x0
SET_PCIE_SPEED(3) -> status=0x0
after: LCAP=0x00454d03 (max Gen3 x16)  LNKSTA=0x11030140 (Gen3 x16)  genInfo=0x00022000 (cap=Gen3 cur=Gen3 gpu=Gen1 speedChangesDisabled=0)
EXIT=0
```

字段解码（与上游 `40hxcore/rm_wire.go` 一致）：`MaxSpeed=caps&0xF=3`；`CurSpeed=(sta>>16)&0xF=3`；`CurWidth=(sta>>20)&0x3F=16`；`CapGen=((gen>>12)&0xF)+1=3`；`CurrGen=((gen>>16)&0xF)+1=3`；`speedChangesDisabled=(gen>>24)&1=0`。**⇒ PCIe Gen3 x16（8.0 GT/s x16）已实际激活。**

### 4.4 Gen3 链路下功能验证（`evidence/outputs/metal-compute-and-link.txt`）

```text
# 2026-12-26 07:55:24 CST Metal compute test at Gen3 x16
device: NVIDIA CMP 40HX (NVMTL over NVIDIA CMP 40HX (NVK TU106-A))
registryID: 4294968436
maxBufferLength: 4294967295
recommendedMaxWorkingSetSize: 6098853587
hasUnifiedMemory: false
commandQueue OK
gpu commandBuffer status: 4 error: nil
compute readback: PASS (1024/1024)
sample p[0],p[10],p[1023]: 7 37 3076
EXIT=0

# 2026-12-26 07:55:26 CST link status after compute (non-root read-only)
gpu: id=0x100 pci=0000:01:00.0
before: LCAP=0x00454d03 (max Gen3 x16)  LNKSTA=0x11030140 (Gen3 x16)  genInfo=0x00022000 (cap=Gen3 cur=Gen3 gpu=Gen1 speedChangesDisabled=0)
EXIT=0
```

另：07:50 在首次调试完成后空闲 5 秒读回同样为 `LCAP=0x00454d03 / LNKSTA=0x11030140 (Gen3 x16) / genInfo=0x00022000`（`evidence/outputs/status-idle-after-first-gen3-20261226.log`），说明训练后的 Gen3 链路在空闲 P-state 下保持。

### 4.5 宿主机视角旁证（`evidence/system/pcie-host-view.txt`）

- `system_profiler SPDisplaysDataType`：`NVIDIA CMP 40HX / Bus: PCIe / Slot-1 / PCIe Lane Width: x16 / VRAM 8 GB / Device ID 0x1f02 / Metal 4`。
- `ioreg`（IOPCIFamily 在探测阶段缓存的值）：`IOPCIExpressLinkCapabilities = 4537603 = 0x00453d03`、`IOPCIExpressLinkCapabilities2 = 14 (0x0e)`、`IOPCIExpressLinkStatus = 4353 = 0x1101`（该属性为 boot 期缓存，故 LinkStatus 仍显示 Gen1；实时状态以 RM `LNKSTA` 为准：`0x11030140`）。

---

### 4.6 澄清：为何 `system_profiler` / `ioreg` 仍显示 Gen1（缓存快照，非实时值）

- `system_profiler SPPCIDataType` 的 `Link Speed: 2.5 GT/s` 与 `ioreg -c IOPCIDevice` 的 `"IOPCIExpressLinkStatus" = 4353`（= `0x1101`，Gen1 x16）都来自 IOPCIFamily 在**开机枚举设备时**写入 IORegistry 的静态属性；macOS 不会在 RM/GSP 运行期重训链路后刷新这两个属性。08:11 抓取的终端快照即此情况。
- 同一快照里 `IOPCIExpressLinkCapabilities = 4537603`（= `0x00453d03`，Gen3 能力）而 `LinkStatus` 仍 `0x1101`，本身就是"开机快照"的证据：07:43 开机枚举时 EFI 已解锁（Cap=Gen3），而链路尚未下发调速（空闲 Gen1）。
- 实时值以 RM `BUS_GET_INFO_V2`（`CMP40HX-gen3-pcie-tool.command status`）为准；08:35 复查仍为 `LNKSTA=0x11030140 (Gen3 x16)`、`genInfo=0x00022000 (cap=Gen3 cur=Gen3)`（`evidence/outputs/status-recheck-0834.txt`）。`LNKSTA` 会随 `SET_PCIE_SPEED` 实时变化（`0x11010140`→`0x11020140`→`0x11030140`），证明非常量缓存。
- 误读提示：`genInfo` 中的 `gpu=Gen1` 是独立字段（非当前速度）；当前速度看 `LNKSTA` 的 `(sta>>16)&0xF==3` 或 `genInfo cur=Gen3`。

---

## 5. 权限与失败码备忘

| 调用身份 | `SET_PCIE_SPEED(2)` | `SET_PCIE_SPEED(3)` | 说明 |
|---|---|---|---|
| 普通用户（未修 os_strtoul 前） | `0x1b` | `0x1b` | `NV_ERR_INSUFFICIENT_PERMISSIONS`（RM 要求管理员） |
| root（未修 os_strtoul 前） | `0x0`（真到 Gen2 x16） | `0x56`（15 次重试均 NOT_SUPPORTED） | `RMPcieLinkSpeed` 被解析为 0 → 能力钳 Gen2 |
| **root（修复后，本次）** | **`0x0`** | **`0x0`** | 真到 **Gen3 x16** |

其他观察：第一轮 `RealPath=false` 时 EFI 报 `LOG_FAILED`（无日志文件）；第二轮 `L0000002.LOG` 的 `Fresh NOT_READY → ABORT` 为同次开机重复启动工具的预期保护，不代表故障。

---

## 6. 证据文件清单（`Docs/PCIe-Gen3/evidence/`）

所有文件校验值见 `evidence/SHA256SUMS.txt`。

| 文件 | 内容 |
|---|---|
| `evidence/efi-logs/L0000001.LOG`、`L0000003.LOG` | 第 2 轮 EFI 解锁成功日志（GEN3 RESULT Ok、LCAP=00453d03、gpu_tls/port_tls=true；v3.1.5，4502 B） |
| `evidence/efi-logs/L0000002.LOG` | 第 2 轮同次开机重复运行：`Fresh NOT_READY → ABORT`（正常保护，2568 B） |
| `evidence/efi-logs/L0000004.LOG` | **第 3 轮（本次实测）EFI 解锁成功日志**（4502 B） |
| `evidence/efi-kext/sha256.txt` | ESP 上 `NVRM.kext/Contents/MacOS/NVRM` 与 `40HXUNLK.EFI` 的 SHA-256 |
| `evidence/efi-kext/NVRM-Info.plist`、`codesign.txt` | 部署 NVRM 的 Info.plist（BundleID `com.cmp40hx.nvrm7`）与 ad-hoc 签名信息 |
| `evidence/efi-kext/oc-config-excerpt.txt` | 脱敏配置摘录：boot-args、Debug Target/DisplayLevel、Gen3 Tools 条目、Kernel->Add 列表 |
| `evidence/system/host-os.txt` | 时间/uptime、`sw_vers`、`uname`（主机名已脱敏）、CPU 型号 |
| `evidence/system/nvrm-loaded.txt` | `nvram boot-args`、`kextstat`（`com.cmp40hx.nvrm7` UUID `8980B7D8-…`）、`ioreg` NVRM 节点 |
| `evidence/system/pcie-host-view.txt` | `system_profiler` GPU 片段、`ioreg GFX0` 的 IOPCIExpressLinkCapabilities/2/Status |
| `evidence/outputs/status-idle-nonroot.txt` | 07:54 非 root 只读 `status`（调速后、复测前） |
| `evidence/outputs/gen3-root-run.txt` | **07:54 root 复测 `gen3` 完整输出（`0x0/0x0`，Gen3 x16）** |
| `evidence/outputs/status-idle-after-first-gen3-20261226.log` | 07:50 首次 `gen3` 成功并 Metal 计算后空闲读回的原始记录 |
| `evidence/outputs/metal-compute-and-link.txt` | **07:55 Gen3 下 Metal 计算完整输出（PASS 1024/1024）+ 算后链路状态** |
| `evidence/outputs/status-recheck-0834.txt` | 08:35 非 root 实时复查（仍 Gen3 x16） |
| `evidence/outputs/round2-before-fix-transcript.txt` | 第 2 轮修复前实测输出转录（`0x1b`/`0x56`、Gen2 钳制；该轮终端原始输出未单独存成文件，系据会话输出转录） |
| `evidence/build/0006-os-strtoul-registry-dword.patch` | `os_strtoul` 修复补丁（相对 nullmoth/nvidia-macos-driver @ `87e524ab`） |
| `evidence/build/build-and-verify.txt` | NVRM 重建记录：可复现性校验、新产物 SHA、导入符号/段/thunk 断言、本机单测 |

**未随仓库上传（仅本地留存）**：`opencore-*.txt` 文本日志（256 KB ×3，可能含本机硬件标识）、ESP `EFI/40HX/LOGS/` 运行日志（其副本 `L0000001..4.LOG` 已收入上方 `efi-logs/`）、`config-before-gen3-*.plist` / `config-gen3-r1-*.plist` 等含真实 SMBIOS 的备份、旧 NVRM kext 备份（`e2c7a02f…`）。

---

## 7. 复现步骤（每次冷启动后）

1. 完全关机 → 开机 → OpenCore picker 选 **`CMP40HX Gen3 Unlock (EFI)`**（屏幕可能一闪而过/无滚动输出，不等于失败；看 ESP `\EFI\40HX\LOGS\` 是否有新 `Lxxxxxxx.LOG` 且含 `CMPUNLOCKER-GEN3: RESULT Ok(())` 与 `gpu_tls=true port_tls=true`）。
2. 回到 picker 后选 macOS 启动。
3. 以管理员执行调速（普通用户会 `0x1b`）：

```bash
# 只读查看（随时，无需管理员）
bash Tools/CMP40HX-gen3-pcie-tool.command status

# 管理员下发 Gen2 → Gen3 并读回（弹密码框）
osascript -e 'do shell script "bash '"$PWD"'/Tools/CMP40HX-gen3-pcie-tool.command gen3 2>&1" with administrator privileges'

# 只请求 Gen2（停在 Gen2 x16）/ 回落 Gen1（测试实时读回）
sudo bash Tools/CMP40HX-gen3-pcie-tool.command gen2
sudo bash Tools/CMP40HX-gen3-pcie-tool.command gen1
```

4. 成功判据：`SET_PCIE_SPEED(2)/(3)` 均 `status=0x0`；`after` 行 `LNKSTA` 的 `(sta>>16)&0xF==3`（Gen3 x16，`0x11030140`）、`genInfo` 的 `cap=Gen3 cur=Gen3`。请求 `gen2` 的判据：`LNKSTA=0x11020140`（Gen2 x16 · 5.0 GT/s）、`genInfo cur=Gen2`。

---

## 8. 边界与未完成项

- **易失**：熔丝 shadow 不写 OTP，断电/每次冷启动重新生效需重做 EFI 解锁；`gen3` 调速也是每次启动后的一次性动作。
- **root 要求**：`SET_PCIE_SPEED` 需要管理员权限（`0x1b` 即权限不足）。
- **屏幕提示**：40HXUNLK 在 OC `Misc->Tools` 下运行时输出不一定停留可见；请以 `EFI/40HX/LOGS/L*.LOG` 与 RM 返回为准。
- **未做**：开机自动执行 `gen3` 的 LaunchDaemon；Gen3 下带宽（D2H/H2D）量化；图形化工具（本次仅发布 CLI 工具与 EFI v3.5，图形界面不随本仓库上传）；Vulkan/OpenCL 在 Gen3 下单独验证。
- 本报告与证据已随仓库/发行版 v3.5 公开，均经脱敏（见 §9）。

---

## 9. 脱敏说明

- **删除/替换的个人信息**：本机用户名与家目录/工作区绝对路径、桌面文档与日志文件名、主机名（`evidence/system/host-os.txt` 的 `uname` 行替换为 `<hostname>.local`）、ESP 卷标（`sha256.txt` 用 `EFI/OC/…` 逻辑路径）、旧 kext 备份本地路径。
- **永不随仓库上传**：真实 SMBIOS 值（`SystemSerialNumber` / `MLB` / `SystemUUID` / `ROM`）——`EFI-v3.5-GEN2-GEN3-VERIFIED/OC/config.plist` 中这些字段均为空；`opencore-*.txt` 文本日志；各 `config-*.plist` 备份。
- **扫描**：上传前对 `Docs/PCIe-Gen3/` 与 `EFI-v3.5-GEN2-GEN3-VERIFIED/` 全树，用真实 SMBIOS 值、主机名、用户名、家目录路径做字节级扫描，**0 命中**（第三方 kext 二进制中既有字符串如 `… by dragonbbc`、`Qualcomm Snapdragon` 属上游原文，与个人信息无关）。
- **保留**：硬件型号（ASUS PRIME Z370M-PLUS II、Xeon E-2174G、CMP 40HX、UHD P630）、macOS 版本、kext/efe 哈希与 UUID（产物/加载标识，非个人身份）、日志时间戳。
