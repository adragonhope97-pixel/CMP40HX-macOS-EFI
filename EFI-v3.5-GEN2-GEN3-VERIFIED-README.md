# EFI v3.5 — PCIe Gen2 / Gen3 x16 解锁与实测通过（2026-12-26）

> **状态：✅ 正式版（v3.5）。** 在 v3.0（真实 RM + GSP + Metal 计算）基础上，把 **PCIe 链路从 Gen1 空闲提升到 Gen2 x16 / Gen3 x16** 完整打通并实机验证（Gen2 x16 为中间档，Gen3 x16 为目标档）：
> 冷启动 → OpenCore 选择器运行 `CMP40HX Gen3 Unlock (EFI)`（易失熔丝 shadow 解锁）→ 进入 macOS → 以管理员下发 `SET_PCIE_SPEED(2)` → 链路到 **Gen2 x16（5.0 GT/s）** → `SET_PCIE_SPEED(3)` → **链路训练到 Gen3 x16（8.0 GT/s）**；Gen3 下 Metal compute **PASS（1024/1024）**，空闲后保持 Gen3。
> 目录与 v1.0 / v1.1 / v1.2 / v2.0 / v3.0 并列新增，不替换历史版本文件。

- 实测报告（含证据索引、三轮冷启动时间线、失败码）：[`Docs/PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md`](Docs/PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md)
- 调速 / 读回工具（CLI，源码 + 一键脚本）：[`Tools/CMP40HX-gen3-pcie-tool.c`](Tools/CMP40HX-gen3-pcie-tool.c) · [`Tools/CMP40HX-gen3-pcie-tool.command`](Tools/CMP40HX-gen3-pcie-tool.command) · 安装脚本 [`Tools/CMP40HX-install-gen3-efi.command`](Tools/CMP40HX-install-gen3-efi.command) · NVRM 补丁 [`Tools/nvrm-patch/0006-os-strtoul-registry-dword.patch`](Tools/nvrm-patch/0006-os-strtoul-registry-dword.patch)
- 校验清单：[`Checksums/CMP40HX-v3.5-20261226-files.sha256`](Docs/archive/checksums/CMP40HX-v3.5-20261226-files.sha256) · 打包下载：[`EFI-v3.5-GEN2-GEN3-VERIFIED.zip`](EFI-v3.5-GEN2-GEN3-VERIFIED.zip)

---

## 1. 正式结论（L4 实机）

| 项 | 结果 | 证据 |
|---|---|---|
| EFI 解锁（Booter payload） | ✅ `CMPUNLOCKER-GEN3: RESULT Ok(()) LCAP=00453d03 LCAP2=0000000e VSEC=00001801 gpu_tls=true port_tls=true`、`HANDOFF_READY` | `EFI/40HX/LOGS/L0000004.LOG`（第 3 轮冷启动；第 2 轮 `L0000001/0000003.LOG` 同） |
| RM 承认 Gen3 能力 | ✅ `LCAP=0x00453d03 (max Gen3 x16)`、`genInfo=0x00002000 (cap=Gen3)` | `CMP40HX-gen3-pcie-tool.command status`（EFI 后、调速前） |
| root 下发 Gen2 → Gen3 | ✅ `SET_PCIE_SPEED(2) -> 0x0`、`SET_PCIE_SPEED(3) -> 0x0` | `Docs/PCIe-Gen3/evidence/outputs/gen3-root-run.txt` |
| 中间档 Gen2 | ✅ `SET_PCIE_SPEED(2) -> 0x0` 后链路真到 **`LNKSTA=0x11020140` = Gen2 x16 · 5.0 GT/s**，`genInfo=0x00012000 (cap=Gen3 cur=Gen2)` | 报告 §4 / `round2-before-fix-transcript.txt`、`gen2` 模式实测 |
| 目标档 Gen3（当前链路，实时 LnkSta） | ✅ **`LNKSTA=0x11030140` = Gen3 x16 · 8.0 GT/s**；`LCAP=0x00454d03`；`genInfo=0x00022000 (cap=Gen3 cur=Gen3)` | 同上 `after:` 行；空闲后与复测保持 |
| Gen3 下计算验证 | ✅ Metal compute **PASS (1024/1024)**，`p[0],p[10],p[1023] = 7, 37, 3076`；算后链路仍 Gen3 x16 | `Docs/PCIe-Gen3/evidence/outputs/metal-compute-and-link.txt` |

> 实机平台：macOS 26.7.2 / iMac20,1（Coffee Lake-S + Xeon E-2174G + PRIME Z370M-PLUS II）· CMP 40HX（`10de:1f0b`，macOS 经 `device-id=0x1f02` 匹配）· 核显 UHD P630 负责显示。
> 边界：熔丝 shadow 是**易失**的，每次完全关机后都要重走 EFI 解锁 + 管理员调速；未做开机自动化（LaunchDaemon 等）；Gen3 的 D2H/H2D 带宽量化未做；Vulkan/OpenCL 未单独实测。

## 2. 原理（三步，缺一不可）

1. **Pre-driver（EFI，每次冷启动重做，不写 OTP）**
   `40HXUNLK.EFI`（Cyridd/cmpunlocker v3.1.5 FULL，SHA-256 `43fd27228f94fc9df801730d9c917971c0555f442c88df6aa86025c09695c89f`）以 Booter payload 置 `DEBUGCTRL=0x20` + `FUSECTRL=CMD_SENSE_CTRL` 让 Row0/1 重新感知，置 `EN_SW_OVERRIDE=1`，把三道 Gen3 禁用熔丝 shadow（`OPT_DISABLE_GEN3_SPEED 0x021250`、`OPT_PCIE_BOOT_GEN23_DISABLE 0x02157c`、`OPT_PCIE_BOOT_GEN3_DISABLE 0x021580`）写 0，应用 Gen3 的 XVE / XP_PL / XP3G 策略、`LnkCtl2.TLS=3`，关闭 PLM gate；`FUSEWDATA=0`，**无任何 OTP 写入**。工具自行校验并输出 `CMPUNLOCKER-GEN3: RESULT … gpu_tls=true port_tls=true`。
2. **Runtime 注册表许可（NVRM 启动时）**
   `boot-args` 带 `nvregdwords=EnablePCIeGen3=1;RMPcieLinkSpeed=0x5`。NVRM 的 `rm_parse_option_string` 把它写进 RM 注册表：`RMPcieLinkSpeed` bits[1:0] = Gen2 许可、bits[3:2] = Gen3 许可，值 `0x5`（0101b）= 两档都许可。RM 因此不再把 `LnkCap`/能力钳回 Gen2。**本版 NVRM 修复了 `os_strtoul` 弱桩**（见 §3），否则 `0x5` 会被解析为 0。
3. **Runtime 调速（macOS 内，root）**
   通过 `NVAccel`/`NVRM` user client 的 `SEL_ESC` 转发 `NV_ESC_RM_CONTROL`，对 `NV2080_CTRL_CMD_BUS_SET_PCIE_SPEED (0x20801805)` 依次请求 `2`（5.0 GT/s）再 `3`（8.0 GT/s）；`NV2080_CTRL_CMD_BUS_GET_INFO_V2 (0x20801823)` 索引 `0x03/0x07/0x2D` 读回 `LCAP / LNKSTA / GEN_INFO`。

**字段解码**（与 Cyridd/cmpunlocker `windows/tools/40hxcore/rm_wire.go` 一致）：

- `LCAP`：低 4 位 = 最大代（3 = Gen3），bits[9:4] = 最大宽度（16）
- `LNKSTA`：bits[19:16] = 当前代（3 = Gen3），bits[25:20] = 当前宽度（16）
- `GEN_INFO`：`(>>12)&0xF + 1` = 能力代（cap），`(>>16)&0xF + 1` = 当前代（cur），`(>>20)&0xF + 1` = GPU 代号（`gpu`，静态字段，**不是**当前速度），bit24 = `speedChangesDisabled`

## 3. 两处关键修复（v3.0 → v3.5）

| 问题 | 现象 | 根因（源码/反汇编级） | 修复 |
|---|---|---|---|
| **① OC 工具装载** | 选择器选 `CMP40HX Gen3 Unlock (EFI)` 后无输出秒回 / 报错 | `Misc->Tools` 条目 `RealPath=false`：OpenCore 1.0.8 `OcStorageGetInfo` 返回仅挂 DevicePath 协议的 `DummyStorageHandle`，`InternalLoadBootEntry` 把它作为 `LoadedImage.DeviceHandle`；`40HXUNLK` 的 `Output::open` 打不开 SimpleFileSystem → `LOG_FAILED`，在写任何 GPU 寄存器前退出 | 条目改 **`RealPath=true`**（`Tools/CMP40HX-install-gen3-efi.command` 已同步并断言）；同时开 OC 文件日志 `Misc->Debug.Target=67`、`DisplayLevel=0x80000042` |
| **② NVRM 解析注册表** | EFI 解锁成功、但 RM `LCAP=0x00453d02 (Gen2)`、`genInfo cap=Gen2`；root `SET_PCIE_SPEED(2)=0x0`（链路到 Gen2 x16）、`SET_PCIE_SPEED(3)=0x56 NV_ERR_NOT_SUPPORTED` | 部署的 NullMoth NVRM（旧 SHA `e2c7a02f…`）里 `_os_strtoul` 是弱桩固定 `return 0`；`rm_parse_option_string` 对 `EnablePCIeGen3=1`、`RMPcieLinkSpeed=0x5` 的值都调 `os_strtoul` → 全写成 0 → `RMPcieLinkSpeed=0` → RM 钳 Gen2 | `kexts/NVRM/nv_xnu_stubs.cpp` 实现真实 `os_strtoul`（base 0/8/10/16、`0x` 前缀、越界字符停），补丁 `Tools/nvrm-patch/0006-os-strtoul-registry-dword.patch`；用 `rm620-nocet2/ogkm-620.70.06` 重建 + ad-hoc 签名 → **新 NVRM SHA-256 `2dca2511…`**（17,357,984 B，`com.cmp40hx.nvrm7`，UUID `8980B7D8-DA73-3B2B-8BBA-897318F98A41`） |

> 可复现性：未改源码重建 + 签名得到的 SHA 与旧部署 `e2c7a02f…` **逐字节一致**，确认工具链与部署物对应；改后导入符号与旧版完全一致、`__kmod_info` 段 1、无 `___x86_return_thunk`、`STUB os_strtoul` 字符串 0。详见 `Docs/PCIe-Gen3/evidence/build/build-and-verify.txt`。

## 4. 与 v3.0 的差异

| 项 | v3.0 | **v3.5（本版本）** |
|---|---|---|
| `OC/Kexts/NVRM.kext` | `e2c7a02f…`（`os_strtoul` 弱桩） | **`2dca2511…`（`os_strtoul` 真实实现，可解析 `nvregdwords`）** |
| `OC/Tools/` | 空 | **`40HXUNLK.EFI`**（Cyridd/cmpunlocker v3.1.5 FULL，SHA `43fd2722…`） |
| `Misc->Tools` | 3 项（均 Disabled） | 新增 **`CMP40HX Gen3 Unlock (EFI)`**：`40HXUNLK.EFI`、`Arguments=--return-to-bootloader`、`Enabled=true`、`Auxiliary=false`、**`RealPath=true`** |
| `Misc->Debug` | `Target=3`、`DisplayLevel=0x80000002` | **`Target=67`（0x43）**、**`DisplayLevel=0x80000042`**（把 OC 文本日志写到 ESP 根，便于取证） |
| `boot-args` | `… nvaccel=1 nvfb=1` | 追加 **`nvregdwords=EnablePCIeGen3=1;RMPcieLinkSpeed=0x5`** |
| `DeviceProperties` | 仅 CMP 40HX 节点（核显/音频节点被脱敏移除） | 由实机 ESP 导出：保留 CMP 40HX 节点 + 核显显示/音频布局节点（均为通用平台值，**不含个人身份**） |
| `PlatformInfo` SMBIOS | Serial/MLB/UUID/ROM 清空 | 同样**全部清空**（使用者自行生成） |
| `BOOT/` `OpenCore.efi` `L6/` | v3.0 同款 | 完全不变（OpenCore 1.0.8、`9ef21f9d…`；L6 三件套 `36e4457c…`/`848de9d2…`/`60504ca4…`） |

## 5. 关键 SHA-256

| 文件 | SHA-256 |
|---|---|
| `OC/Kexts/NVRM.kext/Contents/MacOS/NVRM` | `2dca251197e27e1538edbdbb094abd92c20c0cabb45035bbc2f1ca4db1d8aff1` |
| `OC/Tools/40HXUNLK.EFI` | `43fd27228f94fc9df801730d9c917971c0555f442c88df6aa86025c09695c89f` |
| `OC/OpenCore.efi` | `9ef21f9d846a992c030fa5858736a6d9efa70a3b4ad88b8d747338bb457b14d4` |
| `BOOT/BOOTx64.efi` | `d0163dfbe5d2ea46aececd7d7349acfa5b75dfed2993e8489816f3dda71914c8` |

全部文件哈希：[`Checksums/CMP40HX-v3.5-20261226-files.sha256`](Docs/archive/checksums/CMP40HX-v3.5-20261226-files.sha256)（含 `EFI-v3.5-GEN2-GEN3-VERIFIED-README.md` 与本包 zip）。

## 6. 目录结构

```
EFI-v3.5-GEN2-GEN3-VERIFIED/
├── BOOT/                      # 与 v3.0 相同（OpenCore 1.0.8）
├── OC/
│   ├── config.plist           # 由实测 ESP 脱敏导出（SMBIOS 清空；见 §4）
│   ├── OpenCore.efi
│   ├── OpenCore.efi etc.      # ACPI/Drivers/Kexts/Resources
│   ├── Kexts/ (17 个，含 NVRM.kext = com.cmp40hx.nvrm7 @ 2dca2511…)
│   └── Tools/40HXUNLK.EFI     # 必配 RealPath=true 的工具条目（见 §3①）
└── L6/                        # 与 v3.0 完全相同（AuxKC 三件套 + 安装/回滚脚本）
```

## 7. 安装步骤

> **完整流程**：v3.0 的 L6（AuxKC 三件套 + GPUBundles 3.1）使能仍按 `L6/README.md`；本包只替换 `EFI/OC` 中变化的文件（`config.plist`、`Tools/`、`Kexts/NVRM.kext`）。从 v3.0 升级如下。

1. 备份现有 ESP 的 `EFI/OC`（至少备份 `config.plist` 与 `NVRM.kext`）。
2. 拷贝本目录 `BOOT/`、`OC/`、`L6/` 到 ESP 的 `EFI/`（合并；保留你自己的 SMBIOS 字段，或由 OpenCore 自动生成）。
3. 确保 `EFI/OC/Tools/40HXUNLK.EFI` 存在；确认 `Misc->Tools` 条目 `CMP40HX Gen3 Unlock (EFI)` 的 **`RealPath=true`**、`Enabled=true`、`Arguments=--return-to-bootloader`（本包 `config.plist` 已配好，可用 `Tools/CMP40HX-install-gen3-efi.command install` 幂等校验/重写）。若你的 OC 没有文件日志，可不管 `Debug` 两项；保留则可得到 `opencore-*.txt`。
4. 确认 `boot-args` 含 `nvregdwords=EnablePCIeGen3=1;RMPcieLinkSpeed=0x5`（以及 v3.0 的 `nvaccel=1 nvfb=1`）。
5. 若你从零安装（而不是从 v3.0 升级）：先按 [v3.0 说明](Docs/archive/EFI-v3.0-METAL-VERIFIED-README.md) 完成 AuxKC + GPUBundles 3.1（`sudo bash L6/install-l6-auxkc.command install`）。
6. 校验配置：`ocvalidate EFI/OC/config.plist`（OpenCore 1.0.8；本包 `No issues found`）。

**每次冷启动后的操作（熔丝 shadow 易失）**

1. **完全关机** → 开机 → OpenCore 选择器选 **`CMP40HX Gen3 Unlock (EFI)`**。
   - 假设回到选择器（`--return-to-bootloader`）。屏幕可能不显示滚动输出，属正常；ESL 日志看 `EFI/40HX/LOGS/L*.LOG` 是否新增且含 `CMPUNLOCKER-GEN3: RESULT Ok(()) … gpu_tls=true port_tls=true`。
   - 若本次开机没走该工具：RM 能力停在 Gen1/Gen2（`genInfo cap=Gen2`），`SET_PCIE_SPEED(3)` 会 `0x56`。
2. 回到选择器后，选 **macOS** 启动。
3. 进入 macOS 后**以管理员**下发调速并读回：

```bash
# 只读状态（随时，无需 root）
bash Tools/CMP40HX-gen3-pcie-tool.command status

# 管理员：Gen2 → Gen3 并读回（弹密码框）
osascript -e 'do shell script "bash '"$PWD"'/Tools/CMP40HX-gen3-pcie-tool.command gen3 2>&1" with administrator privileges'
# 或直接 root：
sudo bash Tools/CMP40HX-gen3-pcie-tool.command gen3
```

4. 成功判据：输出 `SET_PCIE_SPEED(2) -> status=0x0`、`SET_PCIE_SPEED(3) -> status=0x0`；`after` 行 `LNKSTA` 的 `(sta>>16)&0xF == 3` 且 `(sta>>20)&0x3F == 16`、`genInfo` 的 `cap=Gen3 cur=Gen3`。
5. 仅查看（不调速）：`bash Tools/CMP40HX-gen3-pcie-tool.command status`（非 root 即可）。
6. `gen1` / `gen2` / `speed 2 3` 可用于单步测试（`gen1` 回落 Gen1 x16 用来验证 `LNKSTA` 是实时值）。

## 8. 容易误读的点（重要）

- **`system_profiler SPPCIDataType` 的 `Link Speed: 2.5 GT/s` 与 `ioreg` 的 `IOPCIExpressLinkStatus = 0x1101 (4353)` 是开机枚举时 IOPCIFamily 写入的缓存**，不会随 RM 重训刷新。实时值以 `CMP40HX-gen3-pcie-tool.command status` 的 `LNKSTA`（`0x11030140`）为准。同一份 ioreg 里 `IOPCIExpressLinkCapabilities = 0x00453d03`（Gen3 能力）而 `LinkStatus` 仍 `0x1101`，正是"开机快照"。
- `genInfo` 里的 `gpu=Gen1` 是 GPU 静态代号字段，**不是**当前速度；当前速度看 `LNKSTA` 高 4 位或 `genInfo cur`。
- 屏幕没有 `CMPUNLOCKER` 输出 ≠ 工具失败：以 `EFI/40HX/LOGS/` 的日志与 RM 读回为准。
- 普通用户调 `SET_PCIE_SPEED` 返回 `0x1b NV_ERR_INSUFFICIENT_PERMISSIONS`（RM 要求管理员）；`0x56 NV_ERR_NOT_SUPPORTED` 表示 RM 未承认 Gen3（未走 EFI 解锁、或 NVRM 未解析 `nvregdwords`）。

## 9. 隐私与安全

- **SMBIOS 已清空**：`PlatformInfo->Generic` 的 `SystemSerialNumber` / `MLB` / `SystemUUID` 为空串、`ROM` 为空字节（使用者启动时由 OpenCore 生成或自行填写）。
- **只由已验证 ESP 导出**：`BOOT/`、`OC/` 来自实机验证用 ESP；排除了 `config.plist.bak-*`、`config-before-gen3-*`、`config-gen3-r1-*` 等含真实 SMBIOS 的备份与空 `OC/Logs/`。
- **本地路径/用户名**：全部文本与配置中无本机用户名、家目录路径、主机名；最终树用真实 SMBIOS 值、主机名、用户名做全量字节扫描，**0 命中**（二进制 kext 中出现的 `Desktop`/`dragon` 仅为上游字符串，例如 `ALC221 … by dragonbbc`、`Qualcomm Snapdragon`）。
- **未随包上传**：OpenCore 文本日志（`opencore-*.txt`，可能含硬件标识，仅本地留存）、`40HXUNLK` 运行日志 `EFI/40HX/LOGS/`、旧 `NVRM.kext` 备份（`e2c7a02f…`）。
- 上游 `40HXUNLK.EFI` 会写 GPU 策略寄存器（易失，不写 OTP）；若不需要 Gen3，可删除本包 `Tools/40HXUNLK.EFI` 及 `Misc->Tools` 中该条目、并从 `boot-args` 去掉 `nvregdwords=…`。风险自负（见仓库免责声明）。

## 10. 已知限制

- 熔丝 shadow + 调速均为**易失**：每次完全关机后重新执行 §7 的 1–3 步。合盖睡眠/重启（非断电）通常无需重做（本次未单独验证睡眠）。
- **需要 root**运行 `gen3`（非 root 会 0x1b）。
- 尚未做：开机自动执行 `gen3` 的 LaunchDaemon；Gen3 链路带宽（D2H/H2D）量化；Vulkan / OpenCL 在 Gen3 下的单独验证。
- 仅在本机平台验证（Coffee Lake-S + Xeon E-2174G + Z370M-PLUS II + CMP 40HX）；其他平台请自行评估。

## 11. 借用的项目与致谢

| 项目 / 作者 | 用到的部分 | 许可 / 说明 |
|---|---|---|
| [Cyridd/cmpunlocker](https://github.com/Cyridd/cmpunlocker) v3.1.5 | **`40HXUNLK.EFI`（FULL EFI 变体）**、4-gate 熔丝 shadow 解锁原理、`RMPcieLinkSpeed` 注册表语义、`BUS_GET_INFO_V2 / SET_PCIE_SPEED` ABI 与字段解码（`windows/tools/40hxcore/rm_wire.go`、`linux/preboot/cmp40_pcie_speed.c`、`docs/research/PCIe_GEN2_CMP40HX_RESEARCH.md` 等） | 本仓库**不包含**其源码；`40HXUNLK.EFI` 按上游原样（SHA `43fd2722…`）随 EFI 分发/由安装脚本从上游 Release 下载；遵循其上游许可与署名 |
| [NullMoth/nvidia-macos-driver](https://github.com/nullmoth/nvidia-macos-driver) @ `87e524ab` | NVRM kext 源码与 620.70.06 RM/GSP 栈；补丁 0001–0005 既有；本版新增补丁 `0006-os-strtoul-registry-dword.patch`（`os_strtoul` 真实实现） | 按其上游许可（PolyForm Noncommercial 等）使用；仅非商业研究 |
| [NVIDIA open-gpu-kernel-modules](https://github.com/NVIDIA/open-gpu-kernel-modules) 620.70.06 | RM 源码（`rmapi_utils.c` / `osapi.c` / `registry.c` 等）用于核对 `nvregdwords` 解析、`os_strtoul` 调用链与状态码 | NVIDIA 开源许可 |
| [Acidanthera/OpenCorePkg](https://github.com/acidanthera/OpenCorePkg) 1.0.8 | OpenCore 引导器（`OpenCore.efi` / `BOOTx64.efi` / `OpenRuntime.efi` 等）、`ocvalidate`；源码用于核对 `RealPath` / `OcStorageGetInfo` 行为 | BSD-3-Clause |
| Acidanthera 其它 kext（Lilu、VirtualSMC、WhateverGreen、AppleALC、RestrictEvents、NVMeFix 等）与 USBToolBox、IntelMausi、CtlnaAHCIPort、XHCI-unsupported、AMFIPass 等 | `OC/Kexts/` 第三方 kext | 各自许可，详见 [NOTICE](NOTICE) |
| Apple Open Source (xnu / IOKit / IOPCIFamily) | `NVAccel`/`NVRM` user client `SEL_ESC` 桥接、`IORegistry` 属性语义参考 | Apple 开源许可 |

**谢谢**：Cyridd 的 cmp unlocker 把 4-gate shadow 与 RM 调速链路完整公开，是本工作能落到实机的关键；NullMoth 的驱动工程与 620.70.06 栈让 CMP 40HX 在 macOS 上有了真实 RM/GSP/Metal；Acidanthera 的 OpenCore 与 kext 生态、以及所有上游开源作者，是本项目的基础。也感谢此前 v1.0–v3.0 阶段留下的审计、补丁链与 L6 路线（[README](README.md)）。

## 12. 许可

本包项目文件沿用 **CC BY-NC-SA 4.0**（Attribution-NonCommercial-ShareAlike 4.0 International，[LICENSE](LICENSE) / [NOTICE](NOTICE)）：允许个人/研究/非商业使用、修改与二次开发（须署名并以 CC BY-NC-SA 4.0 相同方式共享）；**禁止任何商业使用**及未经书面许可的商业宣传/背书引用。随包第三方组件（`40HXUNLK.EFI`、NullMoth 衍生 NVRM、各 kext、OpenCore 二进制等）仍归各自上游所有，适用其各自许可；本许可不改变第三方许可。
