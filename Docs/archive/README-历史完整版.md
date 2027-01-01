> **【归档文档】** 本文件是简化前主 README 的完整保留副本（历史内容，仅供查阅）。当前交付物与入口见主 [README](../../README.md) 与 [Docs 索引](../README.md)。

# CMP 40HX EFI — macOS / OpenCore 适配工程

> ## ✅ 计算后端已适配：Metal · Vulkan（NVK）· OpenCL（CLVK）
> **CMP 40HX 的 Metal、Vulkan、OpenCL 通用计算均已在本项目正式栈上适配并实测通过**（GSP 开启、EFI `CMP40HX Gen3 Unlock (EFI)`）。
> - **Metal（NVMTL）**：原生枚举 `NVIDIA CMP 40HX` Metal 设备，compute 1024/1024 与 4,194,304/4,194,304 全量回读 PASS（满载峰值功耗 148.91W、利用率 99%），同时支持 Metal 3D 离屏/实时渲染。
> - **Vulkan（NVK）**：NVK Vulkan 驱动（API 1.4）计算已适配；裸调用推荐 **PhysicalStorageBuffer（BDA 物理地址寻址）**，1024 / 4M / 12 秒满载 LCG 262,144/262,144 逐位精确 PASS（峰值功耗 145.72W、1950MHz、利用率 99%）。
> - **OpenCL（CLVK）**：通过标准 OpenCL-over-Vulkan 方案 **CLVK + clspv**（运行在 NVK 上）已适配 40HX OpenCL 设备与 OpenCL C 编译执行；OpenCL 应用通过**链接或加载 CLVK 构建的 `libOpenCL` 动态库**即可枚举 40HX 并运行（1024 / 4M / 12 秒 LCG 全量 PASS，样本哈希与 Vulkan 完全一致）。
> - **MetalFX 超分**：Apple `MetalFX.framework` 的 **Spatial / Temporal** 缩放器已在本机 40HX（NVMTL over NVK）上实测通过（960×540 → 1920×1080 2×，PSNR ≈ 29–30 dB；`work=1024` 时 Spatial **2.49×** 原生 1080p、Temporal 1.13×），已集成进控制面板「3D / 计算设置 › MetalFX 超分」页（实时预览 + 基准 + 证据导出）；`Frame Interpolator` / `Denoised Scaler` 在 40HX 上不支持（如实置灰）。证据：**[MetalFX 实测](../evidence/metalfx-20261231/README.md)**。
> - 📄 完整证据（测试日志、RUSD 功耗/频率/利用率曲线、测试源码、复现脚本与 NAK 分析）：**[计算适配验证报告](../evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)**。

## 最新发布与稳定组合

- **🖥️ 最新图形控制台：[CMP40HX 控制面板 v1.05](#controlpanel-v1)**（macOS 原生 SwiftUI，完整 3D 设置 + 40HX 独立渲染 + MetalFX/FSR 超分 + 硬件监控 + 三语界面）：
  - **下载 DMG**：GitHub Release [`controlpanel-v1.05`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/controlpanel-v1.05)（`CMP40HX-ControlPanel-1.05.dmg` + `.sha256` 校验文件）
  - **开源代码**：[`Tools/CMP40HX-ControlPanel/`](../../Tools/CMP40HX-ControlPanel)（一条脚本构建） · [详细功能介绍](#controlpanel-v1)
- **✅ 稳定推荐 EFI：v3.5**（PCIe Gen2→Gen3 x16 解锁）：冷启动在 OpenCore 菜单选 **`CMP40HX Gen3 Unlock (EFI)`**（纯 Gen3 解锁，不做视频解锁实验），进系统后 root 下调至 Gen3。→ [v3.5 说明](../../EFI-v3.5-GEN2-GEN3-VERIFIED-README.md) · [完整 EFI 树](../../EFI-v3.5-GEN2-GEN3-VERIFIED) · [Gen3 实测报告](../PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md) · [调速工具](../../Tools/README.md)
- **📚 审计与硬件资料**：[全项目 Bug 二进制级审计报告](../research/15-BINARY-LEVEL-BUG-AUDIT.md) · [硬件明细 HARDWARE.md](../../HARDWARE.md) · [PCI 路径复核方法](../pci-path-verification.md)

## 历史版本速览（简要）

| 历史版本 | 一句话说明 | 链接 |
|---|---|---|
| EFI v3.0（历史正式版） | 首个打通 Metal 枚举与计算（1024/1024）的版本 | [说明](EFI-v3.0-METAL-VERIFIED-README.md) · [Metal 历程](../research/17-L6-METAL-JOURNEY.md) · [§23.8](#238-l6-metal-打通与-efi-v30第一阶段收尾2026-12-25) |
| EFI v2.0（历史正式版） | 打通真实 RM 门禁 `NV_OK` 与 GSP-RM `pass2-ok` | [说明](EFI-v2.0-RM-GSP-VERIFIED-README.md) · [§23.7](#237-efi-v20-正式版rm-门禁与-gsp-正式解完2026-12-25) |
| EFI v1.2 / v1.1-beta（早期基线） | 自研探针 / 早期 NVRM 闭环与核显加速修复基线 | [v1.2 说明](EFI-v1.2-LOCAL-VERIFIED-README.md) |
| `toolbox-v0.1`（早期工具箱） | 首版 `40hxGen3` macOS 调速/风扇/监控 GUI | [Release](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/toolbox-v0.1) · [§24](#toolbox-v0-1) |
| `v3.55Beta`（实验性发行） | 早期实验视频输出 EFI + `40hxGen3 v0.15Beta`（视频解锁未完成，仅技术人员） | [Release](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/v3.55Beta) · [§25](#release-v3-55beta) |

---

简体中文 | [English](#english) | [繁體中文](#繁體中文中国台湾省)

> 本 README 为项目主文档；第十一、二十、二十二、二十三章等为**历史开发过程与当时版本记录**，其中早期测试状态仅代表当时节点，当前适配状态以顶部与第四章为准。

---

## 一、项目简介

本项目是一个面向 **NVIDIA CMP 40HX** 的 macOS / OpenCore EFI 适配与驱动研究项目，目标是探索 CMP 40HX 在 macOS 环境中的设备识别、驱动初始化和 GPU 计算能力适配。

本项目不做任何优先权宣传；所有结论以分级测试证据为准（L1 静态 / L2 自动化 / L3 外部硬件证据 / L4 目标机实测）。

## 二、项目目标

1. 让 macOS 原生枚举并识别 CMP 40HX（PCI 层）——已完成。
2. 研究 NullMoth NVIDIA macOS Driver 对 Turing / CMP 40HX 的适配路径——源码级研究已完成。
3. 保持平台原有显示 GPU 正常工作，双 GPU 并存——架构已确认（上游无头分支）。
4. 公开一套经过隐私清理、可审查、可复现的 EFI 配置——本仓库。

## 三、硬件平台(摘要)

明细与证据来源见 [HARDWARE.md](../../HARDWARE.md)。

**平台沿革**:EFI v1.1-beta 之前为旧硬件平台;自 EFI v1.1-beta 起更换为主板 ASUS PRIME Z370M-PLUS II + CPU Intel Xeon E-2174G,其余硬件不变。

| 类别 | 型号 | 证据 |
|------|------|------|
| 主板(EFI v1.1-beta 之前,旧硬件) | ASUS ROG STRIX Z370-F GAMING | 历史实测环境 |
| CPU(EFI v1.1-beta 之前,旧硬件) | Intel Xeon E-2124G(Coffee Lake-S) | 历史实测环境 |
| 主板(EFI v1.1-beta 起,当前) | ASUS PRIME Z370M-PLUS II | 用户声明 + 当前实测环境 |
| CPU(EFI v1.1-beta 起,当前) | Intel Xeon E-2174G(Coffee Lake-S) | 用户声明 + 当前实测环境 |
| NVIDIA GPU | CMP 40HX — `10DE:1F0B`,Rev `0x00A1` | macOS 系统报告实测 |
| 内存 / Wi-Fi | BLOCKED(无实测证据,不填写) | — |

## 四、CMP 40HX 适配情况

### 4.1 七层状态表(不得混同)

| 层级 | 状态 | 说明 |
|------|------|------|
| 1. PCI 枚举 | ✅ PASS(L4) | 10DE:1F0B 出现在系统信息 → PCI,Link Up |
| 2. 设备名称显示 | ✅ **实机确认** | 系统信息 → PCI 显示 "NVIDIA CMP 40HX"(2026-10-31) |
| 3. NVIDIA 内核驱动(NVRM 等) | ✅ **真实 RM 栈 4/4 已加载（2026-12-25 20:24）** | `com.cmp40hx.nvrm7 (0.1)`（SHA `e2c7a02f…`，上游 `87e524ab` + `620.70.06` + 补丁链 `0001`–`0005`，OC 注入）+ **`com.cmp40hx.NVAccel` / `NVRMFB` / `NVRMAGDC`（源码版 3.1，AuxKC）**；探针 `0.4.3` 模块已加载（PCI 由 NVRM 接管）。稳定自研基线 `com.cmp40hx.nvrm (0.4.0)` 备份在 U 盘 `EFI-stable` |
| 3b. RM 设备门禁 | ✅ **真实 RM 门禁 PASS（`NV_OK`）** | 根因 H7：解码关闭时 BAR 读全 F 被误判 `0xF = NV_ERR_GPU_IS_LOST`（[11 号纠错](../research/11-RM-GATE-CORRECTION.md)）。真实 RM `nvrm-diag-cmd = 0` → `decode-fixed = Yes` → `PMC_BOOT_0/42 = 0x165F0001/0x166A0000` → **`nvrm-diag-gate-status = 0`**；自研 v0.4.0 等价门禁亦 `0xF → 0x0` 双向复现。详见 [§23.6](#236-2026-12-24--12-25-真实-rm-栈突破与-l4l5-pass) 与 [16 号计划](../research/16-RM-GATE-3B-PLAN.md) |
| 4. GSP 固件加载 | ✅ **PASS（2026-12-25 16:42）** | 620.70.06 同版本 GSP 固件（`gsp_tu10x.bin` `92af243e…`）+ `0003-drop-cet-thunk.patch` 去除 Intel CET external thunk；`nvrm-diag-stage = pass2-ok`，`rm_init_adapter()` 成功，无 panic |
| 5. GPU 初始化 | ✅ **PASS（2026-12-25 16:42）** | `nvrm-autogo = up`、`nvrm-boot-hold = display PARTIAL`（headless 无物理屏属预期）、`NVRMDisplay` nub 已 registered/matched/active、系统识别 `VRAM (Total): 8 GB` |
| 6. Metal / Vulkan / OpenCL 计算 | ✅ **PASS（Metal + Vulkan + OpenCL 全部真实 compute 实测通过，2026-12-27 补测通过）** | Metal：枚举 2 设备含 **NVIDIA CMP 40HX (NVMTL over NVK)**，`compute 1024/1024`（[日志](logs/CMP40HX-metal-compute-20261225-202653.log)）及 **4,194,304/4,194,304** 扩展 PASS（峰值 148.91W）。Vulkan（NVK）：原失败系裸 StorageBuffer 描述符在 NAK IR 中丢失数组偏移；改用物理地址 `PhysicalStorageBuffer`（BDA）后 **1024/1024、4,194,304/4,194,304、12s LCG 满载 262,144/262,144 逐位全过**（峰值 145.72W / 1950MHz / 利用率 99%）。OpenCL：经自编译 **CLVK + clspv** 跑在 NVK 上，枚举到 40HX 设备，OpenCL C 源码编译后 **1024/1024、4,194,304/4,194,304、12s LCG 262,144/262,144 逐位全过**（峰值 143.12W / 1935MHz / 98%）。完整日志、遥测曲线、源码与边界说明见 **[新证据报告](../evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)**。注：系统原生 Apple `OpenCL.framework` 仍只列 CPU+核显，40HX OpenCL 通过 CLVK 库调用。 |
| 7. 显示输出 | ✅ 核显正常(**EFI 问题已修复**) | 本卡无显示接口;P630 以完整加速帧缓冲负责显示(2560×1440@60,Metal 3,动态 VRAM 1536MB),详见下文「BUG-P630-001」 |

### 4.2 设备匹配链(源码级结论)

| 门禁层 | 规则 | 1F0B 结果 |
|--------|------|-----------|
| IOKit 探针 | vendor `0x10DE` + class `0x03` | 命中 |
| install.sh 白名单(247 ID,615.78.08 提取) | 精确 ID | 不含 CMP SKU |
| install.sh 回退门禁 | `≥0x1E00` 即接受 | **放行** |
| NVIDIA 官方 supportedchips(570.153.02) | 官方支持表 | **列名 "NVIDIA CMP 40HX 1F0B"** |

结论:**无需任何身份伪造即可进入安装流程**;Subsystem ID 不参与任何匹配层。

### 4.3 计算后端适配说明（Metal / Vulkan / OpenCL — 均已适配通过）

为避免误读，本项目当前正式计算栈的三个通用计算后端状态统一说明如下（对应开启 GSP 的 EFI `CMP40HX Gen3 Unlock (EFI)`）：

| 后端 | 适配实现 | 推荐调用方式 | 实机验证结果 |
|---|---|---|---|
| **Metal** | NullMoth `NVMTL`（`NVMTL over NVK`）+ 本机 `NVAccel` headless Metal 适配 | 直接用系统 Metal API（`MTLCopyAllDevices` 选择名称含 `40HX` 的设备） | 设备枚举 ✅、官方 kernel `1024/1024` ✅、4M 元素扩展 `4,194,304/4,194,304` ✅、3D 离屏渲染像素精确 ✅ |
| **Vulkan** | Nouveau **NVK** macOS 移植版（NVK 1.4.x，运行在 40HX 上） | 裸 Vulkan 计算用 **`PhysicalStorageBuffer`（BDA / `vkGetBufferDeviceAddress`）** 物理地址寻址（与 NVMTL 内部地址改写方式一致） | 1024 / 4M `i*3+7` 全量 PASS；12s LCG `262,144/262,144` 逐位 PASS；峰值 145.72W、1950MHz、利用率 99% |
| **OpenCL** | **CLVK**（OpenCL-over-Vulkan）+ Google **clspv** 编译器，底层运行在 NVK 上 | 应用编译/链接或 `dlopen` CLVK 生成的 **`libOpenCL` 动态库**（调用标准 `clGetPlatformIDs`/`clBuildProgram` 等 API）；若应用只按进程环境匹配，也可直接用 Vulkan/Metal 接口 | 枚举到平台 `clvk` 与设备 `NVIDIA CMP 40HX (NVK TU106-A)`；OpenCL C 源码现场编译后 1024 / 4M / 12s LCG 全量 PASS |

- **为什么 OpenCL 使用 CLVK 库而不是系统默认 OpenCL 框架入口**：macOS 自带 OpenCL 框架的 GPU 发现走 CGL/OpenGL 渲染器列表（不含无物理显示头的 40HX），而标准 OpenCL-over-Vulkan（CLVK）直接调用已适配好的 NVK Vulkan 驱动，使 40HX 的 OpenCL 计算真正落地。这是调用入口选择，而非算力限制。
- 构建/使用提示：VKK/CLVK 运行环境需指向项目中的 NVK Vulkan ICD（如 `VK_ICD_FILENAMES` 指向 NVK 的 ICD json），CLVK 调用还需将 `DYLD_LIBRARY_PATH` 指向 NVK Vulkan loader 所在目录；OpenCL 程序运行时把 `DYLD_LIBRARY_PATH` 或链接库路径指向包含适配版 `libOpenCL` 的目录即可。详见[计算适配验证报告 §3](../evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)。

## 五、EFI 文件说明(逐项)

### 5.1 config.plist 关键内容

| 位置 | 内容 | 说明 |
|------|------|------|
| DeviceProperties → `PciRoot(0x0)/Pci(0x1,0x1)/Pci(0x0,0x0)` | `model = "NVIDIA CMP 40HX"`(Data,15 字节) | 本项目核心注入;路径来自作者机器实测,其他机器必须按 [Docs/pci-path-verification.md](../pci-path-verification.md) 复核 |
| NVRAM → boot-args | `-v debug=0x100 keepsyms=1 igfxonln=1 -igfxvesa revpatch=sbvmm` | **历史 v1.0/v1.1 公开模板基线**(含 `-igfxvesa`);本机在用 EFI 已移除该参数以恢复核显加速,见 [EFI-v1.2-LOCAL-VERIFIED-README.md](EFI-v1.2-LOCAL-VERIFIED-README.md) §2 |
| NVRAM → csr-active-config | `03000000` | SIP 状态(原样保留) |
| PlatformInfo | 机型 `iMac19,1`,身份字段**全空** | 使用者必须自行生成(见安装步骤) |
| Kernel → Quirks | AppleXcpmCfgLock / CustomSMBIOSGuid / DisableIoMapper / DisableRtcChecksum / PanicNoKextDump / PowerTimeoutKernelPanic | Coffee Lake-S Xeon 惯例 |

### 5.2 ACPI(SSDT,6 个)

| 文件 | 作用 |
|------|------|
| SSDT-SBUS.aml | SMBus 控制器补齐 |
| SSDT-EC.aml | 虚拟 EC 设备(桌面机必需) |
| SSDT-MCHC.aml | 内存控制器设备补齐 |
| SSDT-PMC.aml | 300 系 NVRAM/PMC 支持 |
| SSDT-PLUG.aml | CPU XCPM 电源管理 |
| SSDT-USBX.aml | USB 电源属性 |

### 5.3 Kexts(11 个,版本与上游)

| Kext | 版本 | 作用 |
|------|------|------|
| Lilu | 1.7.3 | 补丁框架(必须最先加载于其插件) |
| VirtualSMC / SMCProcessor / SMCSuperIO | 1.3.9 | SMC 仿真与传感器 |
| WhateverGreen | 1.7.2 | 图形补丁框架 |
| RestrictEvents | 1.1.7 | 限制事件修正(revpatch) |
| USBToolBox + UTBDefault | 1.0 | USB 端口映射(通用版) |
| IntelMausiEthernet | 3.0.3 | Intel I219-V 网卡 |
| CtlnaAHCIPort | 341.0.2 | SATA AHCI 端口 |
| XHCI-unsupported | 0.9.2 | XHCI 控制器解锁 |

## 六、安装步骤(逐步)

> 本包是"平台定制模板",不是开箱即用 EFI。缺以下任何一步都无法启动,这是隐私剥离的结果而非缺陷。

1. **生成 SMBIOS**:用 GenSMBIOS 按你的平台生成机型(本项目原机为 `iMac19,1`),把 Serial/MLB/UUID/ROM 填入 `PlatformInfo → Generic`(公开版这些字段为空)。
2. **获取 OpenCore 引导二进制**(本包不含,原因见"隐私清理"):
   - [OpenCore 1.0.8 RELEASE](https://github.com/acidanthera/OpenCorePkg/releases) → `X64/EFI/BOOT/BOOTX64.EFI`、`X64/EFI/OC/OpenCore.efi`、`X64/EFI/OC/Drivers/OpenRuntime.efi`、`X64/EFI/OC/Drivers/ResetNvramEntry.efi`
   - HfsPlus.efi:[OcBinaryData](https://github.com/acidanthera/OcBinaryData) → `Drivers/HfsPlus.efi`
   - Tahoe 300 系平台另需 `apfs_aligned.efi`(来源:OpenCore Legacy Patcher 项目),按需取舍。
3. **核显用户**:自行按 Dortania 指南补 `DeviceProperties` 的核显属性(公开版已按隐私规则剥离)。
4. **组装目录**:`EFI/OC/{config.plist, ACPI/, Kexts/, Drivers/(上面4个)}` + `EFI/BOOT/BOOTX64.EFI`。
5. **校验**:`ocvalidate`(官方发布包 Utilities 内)零错误后再部署。
6. **CMP 40HX 路径复核**:按 [Docs/pci-path-verification.md](../pci-path-verification.md) 在你的机器上确认 `model` 注入路径(每台机器插槽不同)。
7. **部署**:U 盘或 ESP 分区;首次启动建议接核显显示输出、verbose 观察进桌面。
8. **驱动层(可选,独立工程)**:NullMoth 驱动走 `/Library/Extensions + AuxKC`,与 OpenCore 注入无关;其安装与系统级要求(SIP/AMFI/boot-args)见其官方 README,**本项目未包含也未验证**。

## 七、使用限制(逐条)

1. 本包以"作者机器(Coffee Lake-S + Xeon E-2174G + PRIME Z370M-PLUS II;EFI v1.1-beta 之前为 E-2124G + Z370-F)"为参照;其他平台逐项评估,不可照搬。
2. `model` 注入路径必须按你自己的 IORegistry 复核。
3. 本包**不提供** NVIDIA 驱动;NullMoth 为独立第三方项目,其许可(PolyForm Noncommercial)与系统要求自行评估。
4. Metal / Vulkan（NVK）/ OpenCL（CLVK）计算后端均已适配实测通过（调用方式见 §4.3）；OpenCL 应用链接或加载适配版 CLVK `libOpenCL` 即可。
5. 公开版不含任何序列号类身份数据——这是隐私剥离的结果,不是疏漏。

### 实机状态速览（2026-12-25 20:24 更新，作者机器实测）

| 项目 | 状态 | 等级 |
|------|------|------|
| macOS Tahoe 26.7.2 启动（P630 负责显示） | ✅ 正常进桌面 | L4 |
| CMP 40HX PCI 枚举 | ✅ 真实 `10DE:1F0B`（本配置注入 `device-id=0x1F02` → 系统信息显示 `0x1f02`）· Rev A1 · Subsystem 1043:8804 · x16 Link Up | L4 |
| 设备名称显示 | ✅ 系统信息 → PCI / 图形卡："NVIDIA CMP 40HX"、`VRAM (Total): 8 GB`、`Metal 支持: Metal 4` | L4 |
| **PCIe 链路（v3.5）** | ✅ **x16 @ 8.0 GT/s（Gen3）**：冷启动选 `CMP40HX Gen3 Unlock (EFI)` 后，macOS 内 root `SET_PCIE_SPEED(2)` → `(3)`；实时 `LNKSTA=0x11030140`（Gen3 x16）；单独 `(2)` 为 `0x11020140`（Gen2 x16）；空闲保持 Gen3（易失，每次冷启动重做）。`system_profiler/ioreg` 的 2.5 GT/s 为开机缓存 | L4（[§23.9](#239-pcie-gen2gen3-x16-解锁与-efi-v35-2026-12-26)） |
| **核显图形加速（EFI 层）** | ✅ **已修复**（移除 `-igfxvesa`；P630 Metal 3 / 动态 VRAM 1536MB / 2560×1440@60） | L4 复验 2026-12-23；[BUG-P630-001 FIXED](#十五bug-记录完整表) |
| **真 RM 内核驱动（H7 版）** | ✅ `com.cmp40hx.nvrm7 (0.1)` 经 OC 注入加载并实例化（`IOProbeScore=60000`，SHA `e2c7a02f…`） | L4（2026-12-25 16:42） |
| **NVRM（v3.5 Gen3 版）** | ✅ `com.cmp40hx.nvrm7` SHA-256 `2dca2511…`（`os_strtoul` 真实实现，可解析 `nvregdwords`）+ OC `Misc->Tools` 的 `40HXUNLK.EFI`（`RealPath=true`） | L4（2026-12-26） |
| **L6 辅助 kext（AuxKC）** | ✅ `com.cmp40hx.NVAccel` / `NVRMFB` / `NVRMAGDC`（0.1，源码版 3.1）由 AuxKC 加载；旧 `com.nullmoth.NVRM` 已移出（AuxKC `db615456…` / 1.72 MB） | L4（2026-12-25 20:24） |
| **RM 设备门禁（真实）** | ✅ **`nvrm-diag-gate-status = 0 (NV_OK)`**；`passdone=2`、`stage=pass2-ok` | L4（[16 号计划 §10.5](../research/16-RM-GATE-3B-PLAN.md)） |
| **GSP 固件加载 / GPU 初始化** | ✅ **`nvrm-diag-stage = pass2-ok`、`nvrm-autogo = up`、`NVRMDisplay` nub 已发布、`VRAM (Total): 8 GB`** | L4（[审计日志](logs/CMP40HX-audit-20261225-164256.log)） |
| **计算后端（Metal / Vulkan / OpenCL）** | ✅ **全部已适配实测 PASS**：Metal（NVMTL）1024 与 4M 全量通过；Vulkan（NVK，BDA 物理地址寻址）1024 / 4M / 12s LCG 逐位通过；OpenCL（CLVK + clspv on NVK）枚举到 40HX 并全量通过（见 §4.3 与[证据报告](../evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)） | L4（2026-12-27 实测） |

## 八、兼容性说明

- **已验证可用**:Coffee Lake-S 平台 + Xeon + 核显显示 + CMP 40HX PCI 枚举(作者机器)。
- **理论兼容**:同代 Coffee Lake 台式平台,按第四节逐项对照后使用。
- **不适用**:AMD 平台、笔记本、较旧芯片组——未测试,不承诺。

## 九、已知问题(摘要)

1. ~~核显图形加速未生效(桌面帧率低)~~ —— **已修复并划归 EFI 层问题**:根因是 `-igfxvesa` 强制 VESA,2026-11-01 移除,2026-12-23 L4 复验通过(P630 Metal 3 / 1536MB 动态 VRAM / 2560×1440@60)。与 CMP 40HX 驱动/RM 无关。
2. 板载音频未适配(缺音频补丁组件)。
3. USB 为通用映射,未做板级端口定制。
4. ~~NullMoth 四件套在 11-28 后受系统 `invalid codeful` 签名政策拦截，RM/GSP 未测~~ —— **已全部打通**：全新 ID `com.cmp40hx.nvrm7` + 620.70.06 固件经 OC 注入完成真实 RM 门禁与 GSP-RM（L4/L5 PASS）；源码版 3.1 三件套经 AuxKC + 3.1 `GPUBundles` 打通 L6，**Metal 枚举 + compute 实测 PASS**（§23.8）。
5. **Metal / Vulkan / OpenCL 计算均已适配通过**（非问题项，验证证据见 §4.3）。尚未验证的仅为板载音频、USB 端口定制与睡眠（NOT TESTED）；PCIe 可到 Gen2/Gen3 x16（EFI v3.5，见 §23.9）；DP/DVI 物理视频输出仍处实验探索阶段。

完整记录见下文"Bug 记录"。

## 十、测试等级与结果

| 等级 | 内容 | 状态 |
|------|------|------|
| L1 静态检查 | plist 解析 / ocvalidate 零错误 / 语义审计 12 项 | ✅ 全部通过 |
| L2 自动化测试 | 工具自测 26 项(含故障注入) | ✅ 26/26 |
| L3 外部硬件证据 | Windows PCI 路径双证据 / NVIDIA 官方支持表 | ✅ 已归档 |
| L4 目标机实测 | 启动 ✅ / PCI 枚举 ✅ / 名称显示 ✅ / **核显加速 ✅(EFI 层已修复)** / **真实 RM 门禁 `NV_OK` ✅ / GSP-RM `pass2-ok` ✅ / `NVRMDisplay` + 8GB VRAM ✅** / **L6 Metal / Vulkan / OpenCL 计算 ✅（2026-12-27 全部实测通过，见 [证据](../evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)）** / 音频 · USB · 睡眠 ❌ NOT TESTED | **L1–L7 通过**（计算三类 API 均已实测；其余未测项照实标注） |

**声明：Metal / Vulkan / OpenCL 计算均已于 2026-12-27 实测验证通过（边界见 [证据报告](../evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)）；未验证项（平台音频/USB/睡眠）仍标 NOT TESTED。**

## 十一、开发过程(10 阶段,全部真实发生)

| 阶段 | 内容 | 结果 |
|------|------|------|
| 1 硬件识别 | pci.ids 核对 + 系统报告取证 | 10DE:1F0B 确认 |
| 2 PCI 路径分析 | Windows 双证据 → OpenCore 路径推导 | 候选路径 + 复核方法 |
| 3 EFI 现状审计 | 结构化解析 + 语义审计脚本(12 项) | 发现音频/USB/链首/来源问题 |
| 4 案例研究 | 同代 Xeon 现代 OC 案例(config 实读)+ 同主板历史案例 | 交叉验证 ACPI/Quirks 基线 |
| 5 配置迭代 | 多轮修订,每轮备份/差异/回滚 | model 注入写入实测路径 |
| 6 NullMoth 研究 | HEAD 源码按 commit 固定取证 | 匹配链/门禁/无头路径全解 |
| 7 无头 GPU 研究 | NVAccel 源码精读 | 上游显式支持"无头 + 其他 GPU 显示桌面" |
| 8 显示诊断 | 诊断脚本与取证方案 | 根因指向显示参数,待实机闭环 |
| 9 隐私清理 | 逐文件剥离 + 全树扫描 | 本公开版 |
| 10 发布 | GitHub 新仓库 + Release | 本仓库 |
| 11 NullMoth 源码研究 | HEAD 门禁/无头路径/兼容链全解 | Docs/research/02 |
| 12 EFI 迭代 | Exp-N1 变体部署(NullMoth 要求全集) | Docs/research/04 |
| 13 驱动安装与加载验证 | install.sh 成功 + 四组件加载 | Docs/INSTALL-LOG.md |

## 十二、开发规则(15 条,全程遵守)

1. 不伪造测试结果;所有结论可溯源。
2. 不将 L1/L2/L3 称为 L4 实机验证。
3. 不随意修改无关硬件配置。
4. 不覆盖未经备份的 EFI;原始版本永久保留。
5. 每次修改记录差异(前后值/原因/回滚)。
6. 每个补丁说明原因与影响。
7. 每项结论提供证据。
8. 未验证项目标注 NOT TESTED。
9. 不隐瞒已知 Bug。
10. 不把理论兼容性描述为实际可用。
11. 不泄露用户隐私。
12. 不公开未经授权的硬件信息。
13. 不破坏原始可启动 EFI。
14. 不使用"全球首个"等未经证实的宣传。
15. 不把 PCI 名称显示成功描述为驱动适配完成。

## 十三、技术决策(10 项)

| # | 决策 | 依据 |
|---|------|------|
| 1 | 以"平台定制模板"发布而非"通用 EFI" | SMBIOS 属隐私红线;不伪造开箱即用 |
| 2 | 移除核显 DeviceProperties | 核显专用配置属未授权信息;ocvalidate 复检零错误 |
| 3 | 排除全部 bootloader 二进制 | 所用 OpenCore 为定制构建,版本不可证;供应链原则 |
| 4 | 保留 CMP `model` 注入 | 项目核心内容,无隐私 |
| 5 | 路径 = Windows 双证据推导 + 实机复核流程 | ACPI 节点名不单独证明 _ADR |
| 6 | 匹配研究:回退门禁放行,不改任何身份 | 白名单不含 CMP 但回退 ≥0x1E00 接受;NVIDIA 官方表含 1F0B |
| 7 | Subsystem ID 已定案:1043:8804(Windows PnP + nvidia-smi + macOS IORegistry 三源一致);历史值 0x8B04 标记为错误记录,不再沿用 | 已定案(2026-11-01) |
| 8 | 无头计算写入路线图 | 上游 headlessCheck 源码确认;前置 = Intel IOFramebuffer 存在 |
| 9 | OpenCL 计算通过 CLVK（OpenCL-over-Vulkan）+ clspv on NVK 适配 | 2026-12-27 全量计算实测 PASS（§4.3） |
| 10 | 内存/Wi-Fi 不填写 | 无实测证据,禁止猜测 |

## 十四、隐私清理明细

| 项 | 处理 |
|----|------|
| SMBIOS 身份(Serial/MLB/UUID/ROM) | 字段保留、**值清空**;使用者自行生成 |
| 核显 DeviceProperties | **整条移除**(核显用户按 Dortania 自补) |
| bootloader 二进制 | **全部排除**(官方渠道获取,见安装步骤) |
| 全树扫描 | 未验证硬件字面值:**零命中**（本机用户名与家目录路径已清理） |
| ACPI/kext 二进制 | ASCII 扫描零隐私命中 |
| 历史日志残留（2026-12-25 补） | 2 份 OpenCore 调试日志中的 SMBIOS Serial/MLB 已替换为 `REDACTED-*` 占位符 |
| 桌面证据归档（2026-12-25 补） | [`Archive/CMP40HX-project-archive-20261225.zip`](workdrafts/CMP40HX-project-archive-20261225.zip)（6.7 MB）：12 份 config 快照结构化清空 + 日志/zip 内文本全量替换；原始字节与 zip 双重扫描 0 命中；说明见 [Archive/README.md](workdrafts/README.md) |
| **EFI v3.5 / Gen3 报告与证据（2026-12-26 补）** | `PlatformInfo->Generic` 四字段清空（`SystemSerialNumber`/`MLB`/`SystemUUID`/`ROM`）；`Docs/PCIe-Gen3/` 报告与证据去除本机用户名、家目录/工作区路径、主机名、ESP 卷标；`opencore-*.txt` 与含真实 SMBIOS 的 `config-*.plist` 备份**未上传**；上传前对两目录全树按真实 SMBIOS/主机名/用户名/路径做字节扫描 **0 命中**；说明见 [报告 §9](../PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md) |

## 十五、Bug 记录(完整表)

| ID | 严重度 | 描述 | 根因 | 修复 | 状态 |
|----|--------|------|------|------|------|
| BUG-EFI-004 | 低 | Lilu 不在 kext 链首 | 工具链生成顺序 | 链首重排 | OPEN |
| BUG-EFI-007 | 中 | HfsPlus 等二进制来源不可追溯 | 定制构建产物 | 公开版排除二进制 | FIXED(公开范围) |
| BUG-EFI-008 | 中 | OpenCore 为定制构建,版本不可证 | 1401 工具链 | 升级独立立项 | OPEN |
| BUG-EFI-009 | 高 | 板载音频未适配 | 基线未含音频组件 | AppleALC + layout 试错 | OPEN |
| BUG-EFI-010 | 中 | USB 为通用映射 | 基线未定制 | 实机采集出映射 | OPEN |
| BUG-P630-001 | 高 | 核显加速未生效(桌面约 20FPS / 14MB VRAM) | **EFI 层配置**:`boot-args` 含 `-igfxvesa` 强制 VESA(非 CMP 40HX 驱动/RM 问题) | 2026-11-01 在用 EFI 移除 `-igfxvesa`(FIX-6);2026-12-23 L4 复验 Metal 3 / 1536MB / 2560×1440@60 | **FIXED(EFI 层)** |
| BUG-CMP-001 | 信息 | 1F0B 不在提取表 | 提取口径排除 CMP | 无需修复(回退放行) | WONTFIX |
| BUG-CMP-002 | 高 | 无头计算链路打通与验证 | 早期驱动及辅助 kext 未部署 | Metal 1024/1024；Vulkan（BDA）与 OpenCL（CLVK）全量逐位实测 PASS（[证据](../evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)） | **FIXED (Metal / Vulkan / OpenCL)** |
| BUG-CMP-004 | 低 | Subsystem 两种历史值(8B04/8804) | 记录不一致 | 双侧实测定案 0x8804 | RESOLVED |
| BUG-CMP-005 | 中 | OpenCL 设备发现入口适配 | 系统默认 OpenCL 枚举依赖 CGL 渲染器列表，不含无头 40HX | 采用 CLVK+clspv on NVK 标准 OpenCL-over-Vulkan 通道，全量校验 PASS（[证据](../evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)） | **FIXED (OpenCL via CLVK)** |

## 十六、参考资料

| 名称 | 链接 | 用途 |
|------|------|------|
| OpenCorePkg(1.0.8) | https://github.com/acidanthera/OpenCorePkg | ocvalidate / 官方二进制 |
| OpenCore Configuration.pdf | https://github.com/acidanthera/OpenCorePkg/blob/master/Docs/Configuration.pdf | 配置项语义 |
| Dortania Install Guide / Coffee Lake | https://github.com/dortania/OpenCore-Install-Guide | 平台基线方法论 |
| NullMoth NVIDIA macOS Driver(2.6.5) | https://github.com/nullmoth/nvidia-macos-driver | 驱动研究对象(未集成其代码) |
| NullMoth CARD-SUPPORT / HOW-IT-WORKS / CHANGELOG | 见仓库 docs/ | 验证矩阵 / 架构 / Turing 案例 |
| NVIDIA Open GPU Kernel Modules | https://github.com/NVIDIA/open-gpu-kernel-modules | Turing GSP 支持 |
| NVIDIA supportedchips(570.153.02) | https://us.download.nvidia.com/XFree86/Linux-x86_64/570.153.02/README/supportedchips.html | 官方表含 CMP 40HX |
| 1401 项目 | https://github.com/nullmoth/1401 | 安装器形态 |
| pci.ids | https://pci-ids.ucw.cz/ | 10DE:1F0B = TU106 [CMP 40HX] |
| Cyridd/cmpunlocker v3.1.5 | https://github.com/Cyridd/cmpunlocker | `40HXUNLK.EFI`（EFI 4-gate 熔丝 shadow 解锁）、`RMPcieLinkSpeed` 语义、RM 调速 ABI 与字段解码（`rm_wire.go`） |

第三方 kext 上游与许可:见 [NOTICE](../../NOTICE)。

## 十七、许可证

项目文件（源码、脚本、配置模板、文档、图片与自制二进制）：**CC BY-NC-SA 4.0**（Attribution-NonCommercial-ShareAlike 4.0 International，[LICENSE](../../LICENSE)；官方全文 https://creativecommons.org/licenses/by-nc-sa/4.0/legalcode.txt ）：

- **允许**：个人 / 研究 / 非商业使用；修改与二次开发；参考本项目思路、方法、架构与经验（含独立实现类似方案）。
- **要求（BY）**：公开分享、发布衍生作品或在个人宣传中引用时，须显著署名（项目名“CMP 40HX macOS / OpenCore EFI 适配工程” + [仓库链接](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI) + 本许可 + 如经修改注明“已修改”）；衍生作品须继续以 **CC BY-NC-SA 4.0** 授权（SA）并保留声明。
- **禁止（NC）**：任何商业使用；未经书面许可在商业广告 / 推广 / 引流带货 / 包装 / 融资材料 / 商业案例中引用本项目名称、作者、截图、日志或结论；暗示合作、赞助、认证或背书。
- 随包分发的第三方 kext / 组件归其上游所有，适用各自许可（见 [NOTICE](../../NOTICE)），本许可不改变第三方许可。**禁止**：删除许可与来源声明后再分发。

**借鉴与署名**:本项目文档、脚本与自研代码欢迎在**非商业**范围内学习、借鉴、修改、二次发布（思路、方法参考不受限）;要求是在显著位置注明来源——附上本仓库链接(`https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI`)并注明"基于 CMP 40HX EFI 项目"，如经修改注明"已修改"，并以 **CC BY-NC-SA 4.0** 授权衍生作品。**商业使用、商业宣传/背书引用**须事先取得作者书面许可（见第十七节与 [LICENSE](../../LICENSE)）。

## 十八、免责声明

本项目仅供学习研究。Hackintosh 依 Apple EULA 属灰色领域,使用风险自负;作者不对任何硬件损坏、数据丢失或违反 EULA 的后果负责。本项目与 Apple、NVIDIA、ASUS 无任何关联。

---

## 十九、工具与脚本(全部可复用)

本次研究实际执行过的脚本与自研驱动骨架全部收录在 [`Tools/`](../../Tools/README.md),每个都标注了作用、运行环境、执行步骤与回滚方式。

| 文件 | 作用 | 环境 |
|---|---|---|
| [`Tools/CMP40HX-Metal-Skeleton/`](../../Tools/CMP40HX-Metal-Skeleton) | 自研 IOKit 探针 kext(绕开 NVIDIA RM,读 PMC 寄存器判定 GPU 是否响应;源码已修至 v0.4.3) | macOS 编译 / OpenCore 加载 |
| [`Tools/CMP40HX-NVRM/`](../../Tools/CMP40HX-NVRM) | **新增**:自研 stage1 NVRM kext 0.1.0 源码与构建脚本(发布 `PMC_ALIVE` + `GPU_ALIVE`) | macOS 编译 / OpenCore 加载 |
| [`Tools/CMP40HX-deploy-fix.command`](../../Tools/CMP40HX-deploy-fix.command) | **新增**:探针 0.4.3 部署(SHA256 + 关键字节校验 + bash 3.2 兼容) | macOS |
| [`Tools/CMP40HX-deploy-nvrm.command`](../../Tools/CMP40HX-deploy-nvrm.command) | **新增**:NVRM 0.1.0 幂等部署(自动备份 config、ad-hoc 重签、条目登记、备份权限修复) | macOS |
| [`Tools/CMP40HX-7layer-audit.command`](../../Tools/CMP40HX-7layer-audit.command) | **新增**:七层状态自动审查(`--last boot` 限定本次启动、双 verdict、probe_state 细分) | macOS |
| [`Tools/mac-03-export-local-config.command`](../../Tools/mac-03-export-local-config.command) | **新增**:从本机 ESP 导出脱敏 `config.plist` 到 `EFI-v1.2-LOCAL-VERIFIED/OC/` | macOS |
| [`Tools/mac-01-build.command`](../../Tools/mac-01-build.command) | 工具链检查 → 编译 → 产物校验(含 `__kmod_info` 断言) | macOS |
| [`Tools/mac-02-install-kext.command`](../../Tools/mac-02-install-kext.command) | 复制 kext 到 ESP,自动探测卷 + SHA256 校验 | macOS |
| [`Tools/mac-99-do-everything.command`](../../Tools/mac-99-do-everything.command) | 一键全流程:编译 → 复制 → 备份 config → 加条目 → 校验 → 双 ESP 同步 | macOS |
| [`Tools/mac-99-revert.command`](../../Tools/mac-99-revert.command) | 一键回滚(恢复 config 备份 + 删除 kext) | macOS |
| [`Tools/efi-switch.sh`](../../Tools/efi-switch.sh) | OpenCore 配置方案切换(status/switch/rollback/backup-efi/validate) | Windows Git Bash |
| [`Tools/CMP40HX-metal-compute-test.swift`](../../Tools/CMP40HX-metal-compute-test.swift) | **新增**:Metal compute 真实计算验证（runtime 编译 kernel、1024 线程 dispatch、回读 1024/1024） | macOS 26 / swift |
| [`Tools/CMP40HX-l6-auxkc-install.command`](../../Tools/CMP40HX-l6-auxkc-install.command) | **新增**:v3.0 L6 AuxKC 安装器（三件套 + 3.1 GPUBundles → AuxKC；含备份/回滚/校验） | macOS（sudo） |
| [`Tools/CMP40HX-gen3-pcie-tool.c`](../../Tools/CMP40HX-gen3-pcie-tool.c) / [`.command`](../../Tools/CMP40HX-gen3-pcie-tool.command) | **v3.5 新增**：PCIe 链路实时读回（`BUS_GET_INFO_V2`：`LCAP/LNKSTA/GEN_INFO`）与调速（`BUS_SET_PCIE_SPEED`）CLI：`status`（只读）/ `gen3`（2→3）/ `gen2` / `gen1` / `speed N…` | macOS（`xcrun clang`；调速需 root） |
| [`Tools/CMP40HX-install-gen3-efi.command`](../../Tools/CMP40HX-install-gen3-efi.command) | **v3.5 新增**：把 `40HXUNLK.EFI` 装为 OC `Misc->Tools` 条目（`RealPath=true`）、追加 `boot-args nvregdwords=…`、开 OC 文件日志；`install` / `rollback` / `status`（SHA 钉住上游 v3.1.5） | macOS（sudo） |
| [`Tools/nvrm-patch/0006-os-strtoul-registry-dword.patch`](../../Tools/nvrm-patch/0006-os-strtoul-registry-dword.patch) | **v3.5 新增**：给 NullMoth NVRM 补上真实 `os_strtoul`（让 `nvregdwords` 的 `RMPcieLinkSpeed=0x5` 不再被解析成 0）；见 [nvrm-patch/README](../../Tools/nvrm-patch/README.md) | 补丁（相对上游 `87e524ab`） |
| [`Tools/40hxGen3/`](40hxGen3)（源码） · [DMG v0.1](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/toolbox-v0.1) | **v0.1 新增开源图形工具箱**：9 页签（Gen3 切换/自动、带宽、体检修复、温度风扇曲线、跨 GPU 渲染、主控面板、遥测日志悬浮窗、满载烤机） | macOS 15+（`bash build.sh` / `bash make-dmg.sh`，仅调速/守护需 root） |
| [`Tools/CMP40HX-install-l6-auxkc.command`](../../Tools/CMP40HX-install-l6-auxkc.command) | L6 AuxKC 安装脚本（U 盘版路径，12-25 实机安装所用） | macOS（sudo） |

**典型执行顺序**:

```bash
# macOS 端
bash mac-99-do-everything.command     # 编译 + 部署 + 校验(含备份)
# 重启后
bash ~/Desktop/CMP40HX-Metal-Skeleton/tests/verify-skeleton.sh
# 需要撤销时
bash mac-99-revert.command
```

详细的逐步操作见 [`Tools/CMP40HX-Metal-Skeleton/docs/MAC-OPERATIONS.md`](../../Tools/CMP40HX-Metal-Skeleton/docs/MAC-OPERATIONS.md)。

## 二十、实验日志(原始记录,已脱敏)

`Logs/` 下保留了本次研究的原始执行日志,仅移除用户名、卷标与本地路径,其余内容未做任何修改,便于复现与对照。

| 日志 | 内容 |
|---|---|
| [`Logs/2026-11-21-build.log`](logs/2026-11-21-build.log) | macOS 26.7.2 + clang 21 编译探针 kext 的完整输出(含全部警告) |
| [`Logs/2026-11-21-deploy.log`](logs/2026-11-21-deploy.log) | 一键部署全流程:编译 → `__kmod_info` 断言 → 复制 → 备份 → 写条目 → 双 ESP 同步 → 差异核对 |
| [`Logs/2026-11-21-verify.log`](logs/2026-11-21-verify.log) | 重启后的取证输出(此份为"kext 未加载"的失败样本,可用于对照) |

配套分析文档:

- [`Docs/research/11-RM-GATE-CORRECTION.md`](../research/11-RM-GATE-CORRECTION.md) — RM 门禁结论纠错(0xF = GPU_IS_LOST)
- [`Docs/research/12-PROBE-LOAD-10-PLANS.md`](../research/12-PROBE-LOAD-10-PLANS.md) — 探针不加载的 10 方案裁决(10→5→2→1)
- [`Docs/research/13-PREBOOT-AUDIT.md`](../research/13-PREBOOT-AUDIT.md) — 启动前风险审计(两轮,含 7 个必然失败级缺陷)
- [`Docs/research/14-RM-PATCH-100-ROUNDS-REVIEW.md`](../research/14-RM-PATCH-100-ROUNDS-REVIEW.md) — RM 补丁 118 项审查(10 维度,13 处修复 + 2 误报纠正)
- [`Docs/research/15-BINARY-LEVEL-BUG-AUDIT.md`](../research/15-BINARY-LEVEL-BUG-AUDIT.md) — **全项目 Bug 史汇总 + 二进制层取证(必读)**
- 专题研究(7 篇):[RM-DEVICE-ADMISSION](../RM-DEVICE-ADMISSION.md) · [GSP-FIRMWARE-LOADING](../GSP-FIRMWARE-LOADING.md) · [GPU-INITIALIZATION](../GPU-INITIALIZATION.md) · [METAL-COMPUTE-SUPPORT](../METAL-COMPUTE-SUPPORT.md) · [VULKAN-COMPUTE-SUPPORT](../VULKAN-COMPUTE-SUPPORT.md) · [OPENCL-COMPUTE-SUPPORT](../OPENCL-COMPUTE-SUPPORT.md) · [GPU-COMPUTE-VALIDATION](../GPU-COMPUTE-VALIDATION.md)(九层验证总表)

## 二十一、NVIDIA Resource Manager（RM）设备准入检查机制研究

> Analysis of NVIDIA Resource Manager Device Admission and GPU Initialization Checks
> 研究状态:进行中(PMC 探针实机验证阶段)· 更新:2026-11-28 · 结论一律标注证据级 L1–L4

### 21.1 RM 是什么

- **RM(Resource Manager,资源管理器)**是 NVIDIA GPU 驱动栈的核心组件,源代码位于 NVIDIA 开源仓库 open-gpu-kernel-modules。
- 本项目实机安装的 NullMoth 2.6.5(2026-11-01)对应 NVIDIA 开源栈 615.78.08;NullMoth 当前源码树(87e524ab,3.0 开发版)与正式发布 v3.1(2026-11-24)的内核驱动和 GSP 固件已改基 **r620(620.70.06)**——上游 PROVENANCE.md(P7)明确记载 "615.78.08" 是旧文档的过期表述并已修正。产物即 `NVRM.kext`(配套 NVAccel / NVRMFB / NVRMAGDC 共四件)。
- `NVRM.kext` 位于 `/Library/Extensions`,经 AuxKC(辅助内核集合)加载——与 OpenCore 注入无关。
- **OpenCore/EFI 与这套机制无关**:OC 只负责把 kext 送进内核、修改 IORegistry;是否"接纳"这张卡,由 macOS 内核里的 NVIDIA 代码自行决定。

```
UEFI / OpenCore(引导层)        ← 与准入检查无关;DeviceProperties 注入止步于 IORegistry
         ↓
macOS XNU 内核
   └─ NVRM.kext(RM 所在)      ← 准入检查在这里执行:内核态 CPU 上的软件逻辑
         ↓  经 BAR0 MMIO 读卡上寄存器
GPU 硬件(TU106)               ← 检查对象:PMC_BOOT_0 / PMC_BOOT_42 硅片寄存器
```

### 21.2 实机准入序列(L4,已证实)

首次实机安装 NullMoth 2.6.5(macOS 26.7.2)后的初始化时间线:

```
rm_init_rm OK                                   ← RM 框架初始化成功
os_map_kernel_space start=0xf6000000            ← 映射 BAR0(16MB)
NVRM: GPU 0000:02:00.0 (10de:1f0b) has fallen off the bus
                                                ← 寄存器读时卡停止应答
rm_is_supported_device -> 0xf                   ← 准入检查返回 0xF
auto-go: go(2) -> 0xe00002c7 (fPassDone 0)
boot hold RELEASED (go(2) failed)               ← 优雅降级:卡保持原样,系统照常启动
```

结果:NVRM 类实例 = 1(已绑定 PCI 节点)、NVRMFBClaim 抢位成功(ProbeScore 30000 > IONDRVSupport 20000),但 NVAccel = 0,GSP / GPU 初始化 / Metal 全部 NOT REACHED。失败模式安全:无 panic、无系统不稳。

### 21.3 认知演进:两阶段修正

**阶段一假设(已被修正)**:0xF 表示设备 ID 不在 R615 支持表(消费卡子集不含 CMP SKU),按 PCI ID 拒绝。

- 对应实测(L4):DeviceProperties 注入 `device-id = 0x1F02`(RTX 2070)→ IORegistry 层生效(`device-id = <021f0000>`),但 RM 依旧读到 0x1F0B 并拒绝。原因:DeviceProperties 只改 IORegistry 属性,不改 PCI 配置空间,更触达不到卡上的硅片寄存器。

**阶段二修正(源码级,L3,已对照 620.70.06 原文逐行核验)**:

- `nvstatuscodes.h`(620.70.06):`NV_ERR_GPU_IS_LOST` = **0x0000000F**("GPU lost from the bus");`NV_ERR_NOT_SUPPORTED` = `0x00000056`。实测日志的 0xF 是前者。
- `rm_is_supported_device`(osapi.c:3221,620.70.06)**没有 PCI-ID 表**,判据全部来自硅片寄存器:映射 BAR0 首页 → 读 `PMC_BOOT_0/1/42` → **BOOT_0 与 BOOT_42 均为 0xFFFFFFFF 时,函数自己打印 "fallen off the bus and is not responding to commands" 并返回 NV_ERR_GPU_IS_LOST(0xF)**——L4 时间线中的 "fallen off the bus" 与 "-> 0xf" 出自同一函数同一代码路径,逐行吻合。
- 门禁后半段:`rm_is_legacy_arch`(旧架构 → 0x56)→ `halmgrGetHalForGpu`(按 PMC 硅片 ARCH/IMPL 选 HAL;无 HAL 才报 "does not include the required GSP")。**TU106 的 HAL 在 620.70.06 中存在:只要卡应答寄存器读,门禁即通过**。
- 因此日志文案 "RM will not drive device 0x1f0b" 是 NullMoth 包装层(NVRM.cpp:1929)的翻译;底层语义是:**卡不应答寄存器读,RM 视为 GPU 已掉线并放弃**。

### 21.4 两层检查对照

| 层 | 检查内容 | CMP 40HX 结果 | 证据级 |
|----|----------|---------------|--------|
| 开源层(osapi.c) | class=0x03、subclass 0x00/0x02、vendor=0x10DE、device≥0x0020 | 全部通过 | L3 |
| 硅片层(PMC 寄存器) | PMC_BOOT_0 / PMC_BOOT_42 可读且非全 F | 实测失败(0xF) | L4 |

### 21.5 工作假设:显示寄存器读杀卡(L3,未验证)

NullMoth 的 `measureBootRaster()` / `headWatch()` 在准入检查**之前**就读 BAR0 的显示光栅/head 寄存器(0x616330、0x682064、0x688000+0x1000)。CMP 40HX 是 class 0302(3D controller,无显示引擎):若这些读会让卡从总线消失,紧接着的准入检查就会读到全 F,误报 GPU_IS_LOST。该假设与 L4 时间线(先 "fallen off the bus",后准入失败)自洽,待实机检验。

### 21.6 验证路径(进行中)

1. **PMC 探针 kext(自研)**:绕过 RM,直接读 PMC_BOOT_0/1/42,verdict = GPU_ALIVE / GPU_NOT_RESPONDING——回答"卡在 macOS 下到底响不响应寄存器读"。**✅ 2026-12-23 已闭环**:探针源码重建版 v0.4.3(去掉非法的 `(kmod_start_func_t)` 强转,由编译器生成 proper local relocation)+ 自研 `NVRM 0.1.0` 实机加载,实测 `PMC_BOOT_0 = 0x165F0001`、`PMC_BOOT_42 = 0x166A0000`、`GPU_ALIVE / PMC_ALIVE`,`is-tu106 = Yes`。结论:卡在 macOS 下**并非整体不应答寄存器**。
   - 工程细节:两者 `IOKitPersonalities` 相同,NVRM 的 `IOProbeScore=60000` > 探针 `40000`,故 NVRM 接管 PCI 设备、探针仅作为模块驻留(预期行为);`CMP40HX,verdict` 由 NVRM 按同口径发布。
   - 历史故障归因:0.4.3 早期手工补丁版把 `start/stop` 设为 `0x2400`(落在 `__text` 外)导致 XNU 报 `outside of kext range`;源码重建后彻底解决。详见 [EFI-v1.2-LOCAL-VERIFIED-README.md](EFI-v1.2-LOCAL-VERIFIED-README.md)。
2. **可选显示寄存器测试(`-cmpprobedisp`,默认关闭)**:读显示寄存器 → 等 100ms → 再读 PMC,直接检验 21.5 假设。由于 PCI 设备由 NVRM 接管,需在 NVRM 侧加入受控测试(或临时调低其 ProbeScore),**下一步待做**。
3. **NVRM 源码补丁 `0001-headless-3d-skip-raster`(已写入源码树,未构建)**:headless 3D 卡(class 0302)跳过 boot raster / head watch,并在准入检查前记录 PMC 值(`nvrmIsHeadless3D` + `nvrmLogPmcRegisters`)。**上游 v3.1(2026-11-24)changelog 不含同类修复——单独升级官方版不能解决本卡问题**。
4. **安装器设备表**:`package/install.sh` SUPPORTED_IDS(251 个 ID,源自 620.70.06)不含 1F0B,但有 `device >= 0x1E00`(Turing+)回退,1F0B 安装不被拦截;RM 运行时门禁与该表无关(见 21.3 硅片判据)。
5. **构建路径**:补丁基于源码树 87e524ab + open-gpu-kernel-modules 620.70.06 pristine,经 `build/build_nvrm.sh` 在 Mac 上构建(Xcode 16)。
6. **剩余未知**:即使宿主侧准入通过,GSP 固件(gsp_tu10x.bin,运行于 GPU 内部处理器)是否有自己的设备校验仍未知(官方 GSP 文档未记载);但由于门禁本体已证实为活体检查而非 ID 表、TU106 的 HAL 存在,本路径前景显著好于早期 <30% 的保守评估。

### 21.7 结论边界(防误读)

- 不把"kext 已加载"当成"Metal 可用";不把"PCI 设备识别"当成"GPU 初始化成功"。
- 所有结论按 L1(静态分析)/ L2(自动化测试)/ L3(源码级,可复现)/ L4(目标机实测)分级;21.5 的假设尚未实机验证。
- 完整日志:Docs/RESEARCH-LOG-NVRM-GATE.md · Docs/INSTALL-LOG.md。
- 2026-12-23 更新:PMC 活体应答已获 L4 证实(见第 22 节),但 21.5 的「显示寄存器读杀卡」仍**未做定向验证**,不得据此宣称 RM 路径已解决。

---

## 二十二、2026-12-23 实机闭环与本机配置单

**完整配置单**:[EFI-v1.2-LOCAL-VERIFIED-README.md](EFI-v1.2-LOCAL-VERIFIED-README.md) · **脱敏审计日志**:[Logs/CMP40HX-audit-20261223-205807.log](logs/CMP40HX-audit-20261223-205807.log) · **SHA 清单**:[Checksums/CMP40HX-v1.2-LOCAL-20261223-files.sha256](checksums/CMP40HX-v1.2-LOCAL-20261223-files.sha256)

### 22.1 本轮关键修复

| 类别 | 修复内容 |
|------|----------|
| 编译 | SDK 中 `kmod_start_func_t` / `kmod_stop_func_t` 是**函数类型**而非函数指针;去掉 `(kmod_start_func_t)` C 风格强转后,探针与 NVRM 均编译通过并由编译器生成合法 local relocation |
| 加载 | 探针 0.4.3 源码重建版(start=0x8F0 / stop=0x910,在 `__text` 内)解决 `NULL module start pointer` / `outside of kext range` |
| 脚本 | macOS bash 3.2 + `set -u` 下未加花括号变量紧跟中文会误报 unbound variable;3 个脚本共 12 处改为 `${VAR}` 界定 |
| 审计 | 日志采集改 `log show --last boot`,避免混入前几次启动的旧失败行;新增 `NVRM,verdict` 行与 `probe_state` 细分 |
| EFI 层 | **BUG-P630-001 划归 EFI 配置问题并声明已修复**(`-igfxvesa` 移除,P630 核显加速恢复),与 CMP 40HX 驱动进展解耦 |
| 部署 | 备份 `config.plist` 补 `chown`/`chmod 600`,避免 ESP 的 root 0700 权限继承致桌面备份不可读 |

### 22.2 验收结果（2026-12-23 20:58:07，L4）

```
L1 PCI 枚举            : PASS
L2 设备名称显示         : PASS
L3 NVIDIA 内核驱动      : PASS (1/4 已加载: NVRM)
CMP40HX,verdict        : GPU_ALIVE
NVRM,verdict           : PMC_ALIVE
探针 CMP40HXAccelerator : 模块已加载（未实例化：PCI 设备由 NVRM 接管）
L7 显示输出            : 核显 P630 输出正常（Metal 3 / 1536MB / 2560×1440@60）
```

### 22.3 结论边界与下一步

- **已证实**:卡在 macOS 下 PMC 寄存器活体应答正常,并非整体 `GPU_IS_LOST`;核显加速为 EFI 层问题且已修复。
- **未证实（2026-12-23 阶段结论）**:当时 NullMoth RM 准入、GSP 固件加载、GPU 初始化、Metal/Vulkan/OpenCL 计算均 NOT TESTED;`GPU_ALIVE` 不等于 RM 通过。**2026-12-25 后续已突破真实 RM 门禁与 GSP-RM（L4/L5 PASS），见 [§23.6](#236-2026-12-24--12-25-真实-rm-栈突破与-l4l5-pass)**；此处 L6 NOT TESTED 仅为 2026-12-23 当时记录，现已全部适配实测 PASS（见顶部）。
- **下一步建议**:① H7 已实机确认（见 [二十三、3b 主线](#二十三3b-rm-设备门禁主线2026-12-23-启动)），以 `Tools/nvrm-patch/0001-headless-3d-skip-raster.patch` 为基础构建带 `setMemoryEnable(true)` 门禁前修复与 `__kmod_info` 段的 NullMoth NVRM；② 验证 OC 注入能否绕过 `invalid codeful kernel extension` 签名政策；③ 平台层遗留项(音频 / USB 映射 / Lilu 顺序 / OpenCore 来源)。

---

## 二十三、3b RM 设备门禁主线（2026-12-23 启动）

**完整实验计划与二进制取证**：[Docs/research/16-RM-GATE-3B-PLAN.md](../research/16-RM-GATE-3B-PLAN.md) · **实验驱动**：[Tools/CMP40HX-NVRM/README.md](../../Tools/CMP40HX-NVRM/README.md)

### 23.1 收敛结论

12-23 的活体基线（`PCI command=0x6`、`PMCSR=0x8` D0、`PMC_BOOT_0=0x165F0001`、`PMC_BOOT_42=0x166A0000`、`arch=0x16 / impl=0x6`）已排除 H1（内存解码未开）、H2（D3hot），并证明 TU106 HAL 匹配。RM 门禁 `osapi.c:3221` 不查 PCI ID 表，故「不支持 CMP」彻底证伪；11-01 的 `0xF` 必由 NullMoth 做过、而自研 NVRM 没做的某个动作引起。

### 23.2 二进制级静态取证（L3，本轮新增）

对官方 2.6.5 `NVRM.kext`（SHA `51621ea4…`）反汇编，在 `__TEXT` 中定位到 5 处 `0x00616330`（PDISP vline, head 0）：

| 符号 | 函数内偏移 | 说明 |
|---|---|---|
| `NVRM::measureBootRaster()` | `+0x160` / `+0x16e` / `+0x245` | 3 处直接读 `BAR0 + 0x616330` |
| `NVRM::headWatch(void *)` | `+0x174` | 1 处直接读 `BAR0 + 0x616330` |
| `_kdispReadRgLineCountAndFrameCount_v03_00_KERNEL` | `+0x37` | RM 核心计算 `0x616330` |

CMP 40HX 是 class `0302` 的 headless 3D 控制器、无显示引擎。这正是 `0001-headless-3d-skip-raster.patch` 试图跳过的两个函数。

### 23.3 单点实验与判据（21:55 已实机：分支 B）

自研 `NVRM.kext v0.2.0` 新增默认关闭的 `-cmpprobedisp`：读 `PMC_BOOT_0` → 读 `BAR0+0x616330` → 等 100ms → 复测 `PMC_BOOT_0/42`。21:55 实机结果（`Logs/CMP40HX-audit-20261223-215513.log`）：`disp-reg-value = 0xbadf1301`，PMC 前后均 `0x165F0001` / `0x166A0000`，`NVRM,disp-read-kills-card = No`，无 panic、无 `fallen off the bus` → **H9 单次显示寄存器读杀卡证伪，走分支 B**。

> 边界：只否定「单次读该寄存器」这一机制，不排除 NullMoth 完整 `measureBootRaster()`/`headWatch()` 序列的其他读写或持续轮询。

### 23.4 主线转向 H7（v0.3.0，已实机确认）

`0001-headless-3d-skip-raster.patch` 的 `nvrmLogPmcRegisters()` 注释给出与全部实测自洽的新头号假设：**`osapi.c` 映射 BAR0 时不碰 PCI command，`go(2)` 要到 pass 1 后才开内存解码；解码关闭时 BAR 读返回全 F，被 RM 门禁误判 `0xF = NV_ERR_GPU_IS_LOST`**。自研 NVRM 升 **v0.3.0**，新增默认关闭的 `-cmpprobedecode` 做前后对照（临时清 `PCI command` bit1 → 读 PMC → 立即恢复解码 → 复测），发布 `NVRM,decode-off-explains-allF`。

### 23.5 H7 实机结果（22:14，根因定案）

审计日志：[Logs/CMP40HX-audit-20261223-221457.log](logs/CMP40HX-audit-20261223-221457.log)。`com.cmp40hx.nvrm (0.3.0)` 加载并实例化，`-cmpprobedecode` 生效：

| 属性 | 实测值 | 含义 |
|---|---|---|
| `NVRM,decode-off-cmd` / `NVRM,decode-restored-cmd` | `4` / `6` | 内存解码 bit1 已清并恢复 |
| `NVRM,decode-off-pmc0` / `decode-off-pmc42` | `0xFFFFFFFF` / `0xFFFFFFFF` | 解码关闭 → BAR0 读全 F |
| `NVRM,decode-restored-pmc0` / `decode-restored-pmc42` | `0x165F0001` / `0x166A0000` | 解码恢复 → PMC 立即复活 |
| `NVRM,decode-off-explains-allF` | **`Yes`** | **H7 由 L3 升为 L4 实机证据** |

这直接坐实 `rm_is_supported_device()` 读到全 F 的路径是「解码未开导致 BAR 读全 F」，而非卡掉线；`0001-headless-3d-skip-raster.patch` 中 `nvrmLogPmcRegisters()` 在门禁前 `setMemoryEnable(true)` 的修复点命中根因。

**修复版构建起点（22:43）**：基于上游 `87e524ab` + `open-gpu-kernel-modules 620.70.06`，应用 `0001-headless-3d-skip-raster.patch` 与 `0002-oc-kmod-info.patch`（替换 clang 21 下不生成段的 `KMOD_EXPLICIT_DECL`，显式 `__DATA,__kmod_info` 196B + `_kmod_info`），并改用**全新等长 bundle ID `com.cmp40hx.nvrm7`**（Info.plist + `__kmod_info.name`）。早期把注入失败归因于 `com.nullmoth.NVRM` bundle ID 冲突，已在 23:05 换全新 ID 后仍不加载中被证伪；真正根因见 §23.6。完整补丁链与构建步骤见 [Tools/nvrm-patch/README.md](../../Tools/nvrm-patch/README.md)。

实验开关统一由 `Tools/CMP40HX-disp-test.command` 管理（`decode on/off`、`disp on/off`、`clear`、`status`；SIP 全开时自动改 ESP `config.plist` 的 boot-args，无需关 SIP；重启后 ESP 若卸载需管理员密码重新挂载）。`-cmpprobedecode` 已于 22:21 清除。详见 [16 号计划](../research/16-RM-GATE-3B-PLAN.md)。

### 23.6 2026-12-24 ~ 12-25 真实 RM 栈突破与 L4/L5 PASS

用官方 OpenCore 1.0.8 DEBUG `OpenCore.efi` + `Target=0x43` 抓到 ESP 根目录 OCAK 日志，逐步打通真实 RM 栈：

| 时间 | 卡点 | 根因与修复 |
|---|---|---|
| 12-24 07:00 | OC 注入 17.4MB kext 失败 | `OCAK: Symbol ___x86_return_thunk has 0-value` + RIP-relative overflow → 加本地 stub（`0003` 初版） |
| 12-24 07:10 | 注入成功但不实例化 | `IOProbeScore=1000` < 探针 `40000` → `0004-raise-io-probe-score.patch` 提到 `60000`，`NVRM=1`、探针 `0` |
| 12-24 07:42 | **真实 RM 门禁 PASS** | `nvrm-diag-cmd=0` → `decode-fixed=Yes` → `PMC_BOOT_0/42=0x165F0001/0x166A0000` → **`nvrm-diag-gate-status=0 (NV_OK)`**；H7 在真实 RM 上最终坐实 |
| 12-24 07:53 | `rm_init_adapter` 失败 | `os-xnu2.cpp` 硬编码 `/Library/NullMoth/nvfw/nvidia/620.70.06/`，本机仅 `615.78.08` → 从官方 `NVIDIA-Linux-x86_64-620.70.06.run` 提取同版本 `gsp_tu10x.bin` / `ucodes_tu10x.bin` |
| 12-25 16:06 | Kernel NX fault | `_nv_vasprintf ← NVRM::go() + 0xb90`；615.78.08 固件对照不 panic，定位为 NVIDIA Linux Makefile `-fcf-protection=full -mfunction-return=thunk-extern`（Intel CET external thunk）与 XNU 不兼容 |
| 12-25 16:36 | 根治 | **`0003-drop-cet-thunk.patch`** 覆盖 `-fcf-protection=none -mfunction-return=keep -mno-retpoline`，移除本地 stub；`nm -u`/`nm -m` 中 `___x86_return_thunk` 均为 0，SHA `e2c7a02f…5b32` |
| **12-25 16:42** | **L4 / L5 PASS** | `nvrm-diag-stage = pass2-ok`、`nvrm-autogo = up`、`NVRMDisplay` nub 已发布、`VRAM (Total): 8 GB`、无 panic |

最终补丁链 `0001`–`0005` 零 fuzz 可复现构建树（RM 1121/1121、KMS 225/225、链接 0 warnings）；稳定自研基线 `com.cmp40hx.nvrm (0.4.0)` 备份在 U 盘 `EFI-stable`，一键恢复 `Tools/CMP40HX-restore-efi-from-usb.command`。证据：[16 号计划 §10.3–10.9](../research/16-RM-GATE-3B-PLAN.md) · [审计日志 16:42](logs/CMP40HX-audit-20261225-164256.log) · [Tools/nvrm-patch/README.md](../../Tools/nvrm-patch/README.md)。**当时边界（2026-12-25 16:42 节点记录）**：此阶段 L6 尚未部署；随后已于 12-25/12-27 把 Metal、Vulkan、OpenCL 全部适配并实测通过（当前状态见 §4.3 与顶部）。

### 23.7 EFI v2.0 正式版（RM 门禁与 GSP 正式解完，2026-12-25）

早期正式版：在 2026-12-25 实机通过的 EFI 树基础上固化，打通真实 RM 门禁 `NV_OK`（`nvrm-diag-gate-status=0`）、GSP `pass2-ok`、`NVRMDisplay` 与 8GB VRAM，无 panic（该历史版本发布时仅包含 RM/GSP 初始化，未随包集成后续的计算辅助组件）。`NVRM.kext` 为 `com.cmp40hx.nvrm7`（SHA `e2c7a02f…`）。
→ [EFI 目录](EFI-v2.0-RM-GSP-VERIFIED) · [zip](EFI-v2.0-RM-GSP-VERIFIED.zip) · [版本说明](EFI-v2.0-RM-GSP-VERIFIED-README.md) · [SHA-256 清单](checksums/CMP40HX-v2.0-20261225-files.sha256)

### 23.8 L6 Metal 打通与 EFI v3.0（第一阶段收尾，2026-12-25）

首个打通 Metal 计算的历史正式版：通过把源码版 3.1 `NVAccel / NVRMFB / NVRMAGDC` 三件套放入 AuxKC（避开 OC vtable patch 找不到 IOAcceleratorFamily2 的问题）+ `boot-args` 增加 `nvaccel=1 nvfb=1` + 3.1 `GPUBundles`，Metal 枚举到 `Intel UHD Graphics 630 + NVIDIA CMP 40HX (NVMTL over NVK)`，compute `1024/1024` PASS。
→ [EFI 目录](EFI-v3.0-METAL-VERIFIED) · [zip](EFI-v3.0-METAL-VERIFIED.zip) · [版本说明](EFI-v3.0-METAL-VERIFIED-README.md) · [完整踩坑历程](../research/17-L6-METAL-JOURNEY.md) · 系统截图：[图形卡](../images/v3.0-system-info-metal4.png) / [PCI](../images/v3.0-system-info-pci.png)

### 23.9 PCIe Gen2/Gen3 x16 解锁与 EFI v3.5（2026-12-26）

**EFI v3.5 是当前推荐使用的正式 EFI**：通过 EFI 熔丝 shadow 解锁（不写 OTP、易失）+ NVRM 注册表许可 + 进系统后 root 调速，把 PCIe 链路从默认 Gen1 提到 **Gen2/Gen3 x16**。

**使用三步**
1. 完全冷启动，在 OpenCore 菜单选择 **`CMP40HX Gen3 Unlock (EFI)`**（工具 `40HXUNLK.EFI` SHA `43fd2722…` 跑完显示 `RESULT Ok(())` 后回到选择器，再进 macOS）。
2. 确认 `boot-args` 含 `nvregdwords=EnablePCIeGen3=1;RMPcieLinkSpeed=0x5`（v3.5 包已配好），且 NVRM 为带 `os_strtoul` 修复的 `2dca2511…` 版本。
3. 进 macOS 后运行调速（需 root）：`sudo bash Tools/CMP40HX-gen3-pcie-tool.command gen3`（或用工具箱 GUI 一键调速）。

| 调速阶段 | 实时 `LNKSTA` | 速度 |
|---|---|---|
| 解锁后调速前 | `0x11010140` | Gen1 x16（2.5 GT/s） |
| root `SET_PCIE_SPEED(2)` | `0x11020140` | Gen2 x16（5.0 GT/s） |
| root `SET_PCIE_SPEED(3)` | `0x11030140` | **Gen3 x16（8.0 GT/s）** |

- **两个必备修复**：OC `Misc → Tools` 条目必须 `RealPath=true`（否则工具拿不到真实磁盘句柄报 `LOG_FAILED`）；NVRM 必须有真实 `os_strtoul` 实现（早期弱桩返回 0 导致 `RMPcieLinkSpeed=0x5` 被解析为 0 而卡在 Gen2，补丁 `0006` 已修）。
- **边界与提醒**：熔丝 shadow **易失**，每次完全冷启动都要重新选一次 EFI 解锁；调速必须 root（非 root 返回 `0x1b`）；`system_profiler/ioreg` 显示的 2.5 GT/s 是开机枚举缓存，判据看 RM 实时 `LNKSTA`。
- **发布物**：[EFI v3.5 说明](../../EFI-v3.5-GEN2-GEN3-VERIFIED-README.md) · [EFI 目录](../../EFI-v3.5-GEN2-GEN3-VERIFIED) · [zip](../../EFI-v3.5-GEN2-GEN3-VERIFIED.zip) · [实测报告与证据](../PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md) · GitHub Release [v3.5](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/v3.5)
- **致谢**：`40HXUNLK.EFI` 来自 [Cyridd/cmpunlocker](https://github.com/Cyridd/cmpunlocker) v3.1.5；NVRM 基于 [NullMoth/nvidia-macos-driver](https://github.com/nullmoth/nvidia-macos-driver) 与 NVIDIA 620.70.06 RM 源码补丁构建；引导使用 OpenCore 生态。

<a id="toolbox-v0-1"></a>
## 二十四、40hxGen3 图形界面工具箱（macOS，v0.1）

早期首版 GUI 工具箱（已被更新的 [`CMP40HX 控制面板 v1.05`](#controlpanel-v1) 在体验与 3D 设置上扩展升级；本版本仍保留供参考）。
`40hxGen3` 是原生 SwiftUI + C helper 工具，源码在 [`Tools/40hxGen3/`](40hxGen3)，DMG 下载见 Release [`toolbox-v0.1`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/toolbox-v0.1)（`40hxGen3-v0.1.dmg`，附 `.sha256`）。

- **九个页签**：Gen2→Gen3 切换、开机自动 Gen3、带宽基准、环境体检与一键修复、温度与风扇（手动滑块/可拖拽曲线）、40HX 专属渲染（IOSurface 跨 GPU 上屏 + 程序负载监测）、显卡主控面板（P1–P5 配置档）、硬件监控与日志（RUSD 曲线、CSV/PNG 报告、置顶悬浮窗）、满载烤机与基准。
- **安装与前提**：拖入 Applications 后首次右键「打开」（ad-hoc 签名）；需 EFI v3.5 与修复版 NVRM，冷启动先选 `CMP40HX Gen3 Unlock (EFI)`。常用全局热键：`⌃⌥⌘H` 悬浮窗、`⌃⌥⌘B` 烤机、`⌃⌥⌘L` CSV、`⌃⌥⌘S` PNG 快照。
- **完整细节存档**：九个页签的完整功能表、使用教程、底层 IOKit/RM/RUSD/风扇 ABI 原理与 B1–B13 踩坑复盘已全部保留在 **[`Docs/40hxGen3-v0.1-完整说明存档.md`](40hxGen3-v0.1-完整说明存档.md)**，代码级说明另见 [`Tools/40hxGen3/README.md`](40hxGen3/README.md)。构建：`cd Tools/40hxGen3 && bash build.sh`。

<a id="release-v3-55beta"></a>
## 二十五、历史实验发行：v3.55Beta EFI 与 40hxGen3 v0.15Beta（仅供技术人员二次开发）

> **定位说明（供普通用户避坑）**：这是一次**实验性视频输出解锁**的 Beta 发行，发布目的是给技术人员研究 DP/DVI 显示解锁并二次修改，**不建议普通用户使用**。日常正常使用请直接用稳定 EFI **v3.5**（菜单 `CMP40HX Gen3 Unlock (EFI)`）——在该正式入口（GSP 开启）下 **Metal / Vulkan / OpenCL 计算均已适配实测通过**（证据见 §4.3 与[计算验证报告](../evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)）。

- **EFI `40HXDISP.EFI`（实验视频解锁）**：基于上游 cmpunlocker v3.2.0 `40HXUNLK.EFI`（MIT License），尝试 PDISP 前端熔丝/时钟/UPHY 部分初始化；**视频输出全链路当时未完成**，接 DP/DVI 不保证出画面。我们对它做了源码与二进制审计（PDISP/TMDS/Head 寄存器缺失、AUX 掩码错误、J5 Ready 假阳性、GPIO 错位、Above4G/VT-d 跨机门槛等），审计文档：[Docs/40HX-DISPLAY-EFI-AUDIT.md](../40HX-DISPLAY-EFI-AUDIT.md)。
- **开机菜单怎么选**：日常算力/游戏请选 `CMP40HX Gen3 Unlock (EFI)`（正常启用 40HX Metal 加速）；显示测试项（`CMP40HX Display Unlock Test (EFI)`，参数 `--return-to-bootloader --experimental-display`）仅供技术人员冷启动测试，且同一上电周期不要连点多个解锁 EFI。
- **`40hxGen3 v0.15Beta`**：在工具箱基础上新增「信号输出切换」页（DDC/CI 切核显 / J5 DVI / J1 DP 物理输入源，无 HDMI 按钮；默认 30 秒可自定义 3–600 秒自动切回；支持 CoreGraphics 主屏切换）。
- **下载与校验**（GitHub Release [`v3.55Beta`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/v3.55Beta)）：

| 资产 | 说明 | 下载 | SHA-256 |
|---|---|---|---|
| `CMP40HX-EFI-v3.55Beta.zip` | 实验显示 EFI + 原 Gen3 EFI 与配置 | [下载](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/download/v3.55Beta/CMP40HX-EFI-v3.55Beta.zip) | `195de87aa1bedba985fb7b82218a40871f033f4b41748e6fe1b665a7401b14fc` |
| `40hxGen3-v0.15Beta.dmg` | 含信号切换页的 v0.15Beta | [下载](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/download/v3.55Beta/40hxGen3-v0.15Beta.dmg) | `23a555f62fe41d86fb090d13a03b44c7c623da0de7d4f5dc11f54a4e6ca3141e` |

- 仓库内目录：[`EFI-v3.55Beta-VIDEO-UNLOCK-BETA/`](../../EFI-v3.55Beta-VIDEO-UNLOCK-BETA) · 本 beta 详细历史章节存档：[`Docs/v3.55Beta-详细说明存档.md`](v3.55Beta-详细说明存档.md)

<a id="controlpanel-v1"></a>
## 二十六、CMP40HX 控制面板 v1.05（macOS 原生显卡控制台 · 最新发布）

**CMP40HX 控制面板**是本项目最新推出的 macOS 原生显卡控制面板（SwiftUI 编写，源码完全开源）。它参照经典显卡控制面板的「左侧分类树 + 右侧功能页」布局重新设计，集成了完整的 **3D 设置（全局/程序）**、**40HX 独立渲染**、**实时 3D 画质预览**、**硬件监控/温控/PCIe Gen3 调速**，提供多语言界面与在线检查更新，并在「3D / 计算设置」分组内置 **MetalFX 超分**（Spatial / Temporal 实时预览与基准）与 **FSR 超分**（AMD FidelityFX EASU+RCAS Metal 移植）。

> **v1.05 更新要点**：v1.01 新增 MetalFX 超分页与驱动钩子；v1.02 新增 Metal 全局覆盖层（6 项全局生效）；v1.03 新增屏幕空间后处理（FXAA/锐化/AO 近似/灰度纠正/MFAA）与强制 MSAA；v1.04 修复 OpenGL 渲染 GPU（NVAccel kext + SkyLight 拦截，GL 4.1 Metal on 40HX）；v1.05 转绿「负 LOD 偏移」「VR 可变速率超级取样」、系统体检新增「扩展驱动体检与补全」（NVAccel/NVRMFB/NVRMAGDC 内置源补全 + 重建 AuxKC）、新增 FSR 超分页与 CLI `cmp40hx-ctl`（驱动控制 + 带注释配置）。

> **关于与 Windows 版的关系**：Windows 官方 NVIDIA 控制面板 8.1.969.0 商店包只有 PE 编译二进制（无源码，且依赖 WinRT/MFC、DXGI、NVAPI 与 Windows 驱动），无法直接重编译到 macOS。本面板是用原生 SwiftUI + IOKit/RUSD/RM 通道在 macOS 上重新实现的等价与扩展控制台。

### 26.1 下载与安装

GitHub Release：**[`controlpanel-v1.05`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/controlpanel-v1.05)**（应用版本号显示为 **v1.05**；历史 Release `controlpanel-v1.0` 与之并存）。

| 资产 | 内容 | 链接 |
|---|---|---|
| `CMP40HX-ControlPanel-1.05.dmg` | macOS 安装镜像（拖入 Applications 即可） | [直接下载 DMG](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/download/controlpanel-v1.05/CMP40HX-ControlPanel-1.05.dmg) |
| `CMP40HX-ControlPanel-1.05.dmg.sha256` | DMG 的 SHA-256 校验文件 | [下载校验文件](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/download/controlpanel-v1.05/CMP40HX-ControlPanel-1.05.dmg.sha256) |

- **源码目录**：[`Tools/CMP40HX-ControlPanel/`](../../Tools/CMP40HX-ControlPanel)（v1.05 源码已随 main 分支同步，含 `FSREngine.swift`/`FSRViews.swift`/`cmp40hx-3dshim.m`/`cmp40hx-ctl.swift` 与带注释驱动键文档）
- **安装步骤**：下载并挂载 DMG → 将 `CMP40HX-ControlPanel.app` 拖入 Applications → 首次打开右键图标选「**打开**」再确认一次（本应用为 ad-hoc 签名、未做 Apple 公证；信任源码可自行构建）。校验完整性：`shasum -a 256 -c CMP40HX-ControlPanel-1.05.dmg.sha256`。
- **权限说明**：界面浏览与只读遥测免密码；点击「应用」写入驱动配置 `nvrm610.conf`、调节 PCIe 链路或风扇时会弹出 macOS 管理员密码框，请留意密码提示。
- **从源码构建**（macOS 15+ / x86_64，只需 Xcode Command Line Tools）：
  ```bash
  cd Tools/CMP40HX-ControlPanel
  bash build-control-panel.sh   # 输出 dist/CMP40HX-ControlPanel.app 与 dist/CMP40HX-ControlPanel-1.05.dmg
  bash Tests/run-smoke.sh       # 可选：运行逻辑断言、真实 GitHub 检查更新与离屏渲染测试
  ```

### 26.2 界面与功能详细介绍

**（1）启动宣传首图页（每次启动仅初始显示一次）**
- 每次启动软件时，在左侧栏右边的功能区域展示 CMP40HX Gen3 主题首图（完整 16:9 原图展示）与亮点文字（GSP 加载、三类计算适配、Gen3 x16 解锁）。
- 页面下方内置醒目的 **「前往项目 GitHub」** 按钮，点击即在默认浏览器打开本仓库（`https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI`）。
- **自动消失规则**：点击左侧边栏任意功能后，该宣传页立即消失，本次运行内不再出现；下次重新启动软件时再出现。

**（2）管理 3D 设置 — 全局设置**
- 按经典控制面板「功能 / 设置」双列表格呈现 **29 项设置**，点击任意行底部显示「**说明：**」「**典型的使用情形：**」，支持单项恢复默认、右上角「恢复默认设置」与底部 `应用 / 仅保存档案 / 放弃未写入更改`。
- 29 项中 **26 项绿点真实生效 / 3 项灰点如实标灰**，每项左侧圆点标明生效通道（不展示假滑块）：

| 圆点 | 含义 | 对应设置与底层实现（已在 40HX 真机验证） |
|---|---|---|
| 🟢 绿点 | **驱动/硬件级生效（8 项）** | 写入 `/Library/GPUBundles/nvmtl/nvrm610.conf` 用户块（或 RM 硬件命令），对之后新启动的进程生效：<br>• **最大帧速率** → `NVMTL_FPS_LIMIT`（驱动原生 Max Frame Rate；实测设 30 输出 29.99–30.00 FPS、设 60 输出 59.98 FPS、不限速 120.22 FPS，驱动日志输出 `frame-rate limit N fps`）<br>• **低延时模式** → `NVMTL_GSUB_INFLIGHT`（16/2/1）+ `NVMTL_COMMIT_AHEAD`（实测 `1` 时驱动日志回执 `at most 1 parts in flight`）<br>• **着色器缓存大小** → `NVMTL_SPVCACHE_OFF` / `NVMTL_SPVCACHE_MAX_MB`（含禁用/512MB/1GB/4GB/无限制）<br>• **线程优化** → `NVMTL_PIPELINE_THREADS` + `NVMTL_PRETRANSLATE_THREADS`<br>• **现行方法** → `NVMTL_PRESENT_INLINE`<br>• **VR 预渲染帧数** → `NVMTL_GSUB_INFLIGHT`（与低延时取较小值合并）<br>• **MetalFX 超分（驱动钩子）** → `NVMTL_DLSS` / `NVMTL_DLSS_FG` / `NVMTL_DLSS_RR`（本机无 `/Library/NullMoth/dlss` 运行时，界面如实提示）<br>• **电源管理模式** → RM `NV2080_CTRL_PERF_BOOST` 硬件升频保持（「最高性能优先」启动 `cmp40hx-power-helper` 守护，实测 BOOST 与 CLEAR 均返回 `status=0x0`；切回自适应自动释放） |
| 🟢 绿点 | **Metal 全局覆盖层（18 项）** | 顶部「Metal 全局覆盖层」总开关安装的用户态注入库 `/Library/NullMoth/libcmp40hx3d.dylib`（`DYLD_INSERT_LIBRARIES` 经 LaunchAgent 全局注入，配置在 `/Library/NullMoth/cmp40hx-3d-override.plist`；按程序名可单独覆盖）——全部为非 Windows 原生接口的 macOS 等价实现，每项说明区顶部均有「⚙ 实现：非 Windows 原生接口」标注：<br>• **采样器层（5 项）**：各向异性过滤、纹理过滤 - 质量 / 三线性优化 / 各向异性采样优化 / 负 LOD 偏移——拦截 `newSamplerStateWithDescriptor:` 改写 `MTLSamplerDescriptor`（负 LOD 偏移用 `lodMinClamp`：允许放宽到 -4.0、锁定钳 0）<br>• **呈现层（3 项）**：垂直同步、三重缓冲、后台应用程序最大帧速率——强制 `CAMetalLayer` 的 `displaySyncEnabled` / `maximumDrawableCount` 并拦截 `nextDrawable` 节流<br>• **屏幕空间后处理（6 项）**：图像锐化、FXAA、环境光吸收、灰度纠正、MFAA、虚拟现实 - 可变速率超级取样——在 present 前对 drawable 做临时纹理后处理（近似实现：AO/锐化/MFAA/VRSS 为屏幕空间近似，VRSS 遇原生 `MTLRasterizationRateMap` 不支持时以中心注视点 1:1 + 边缘 2×2 平均模拟）<br>• **强制 MSAA（3 项）**：平滑处理 - 模式 / 设置 / 透明度——拦截管线创建与 render pass，真实 MSAA 纹理并 resolve<br>• **OpenGL 渲染 GPU（1 项）**：拦截 SkyLight `SLSAcceleratorForDisplayAlias` 把显示别名加速器替换为 NVAccel，配合 NVAccel kext 的 `IOGLBundleName=AppleMetalOpenGLRenderer`，新启动的 OpenGL 进程落在 40HX（实测 `GL_VENDOR=NVIDIA` / `GL_VERSION=4.1 Metal - 90.5`） |
| ⚪ 灰点 | **本机不支持（3 项）** | **CUDA - GPUs**、**CUDA - 系统内存回退策略**（本机无 CUDA 后端）、**OpenGL GDI 兼容性**（Windows 专属）——明确标灰禁用并写明原因，不设假开关、不冒称生效 |

- **实测验证面板**：设置页底部自带三个探针按钮（测试当前面板未写入选择 / 测试已写入 `nvrm610.conf` 的配置 / 验证电源模式对频率功耗的影响），会在 40HX Metal 设备上跑真实呈现帧并抓取驱动自己输出的日志作为回执。

**（3）管理 3D 设置 — 程序设置（即开启 40HX 独立渲染）**
- 顶部以绿色横幅明确标注 **「程序设置即开启 40HX 独立渲染」**：为每个指定程序建立独立的 40HX 渲染/计算参数档案。
- **添加程序**：支持选择 `.app` 应用或命令行可执行文件，每项可「跟随全局」或单独覆盖，右侧显示当前全局值。
- **程序专属生效通道**：
  1. **最大帧速率按程序名生效**：NVMTL 驱动原生支持 `程序名=帧率,*=默认` 语法（已实测给探针配置 `程序名=25,*=0` 时实测恰为 **25.00 FPS**），点「应用程序配置到驱动」后正常启动该程序也会命中限速。
  2. **带档案启动**：点「以此程序配置启动」会把合并后的全局+程序环境变量注入该进程（带 `NVMTL_PROCESS_ENV=1` 确保驱动读取），之后点「读取该程序的驱动日志回执」可核验驱动真实加载的参数。
- **集成 40HX 全权渲染模块**：原工具箱「40 系跨 GPU 渲染」的全部能力已收纳进程序设置页底部：
  - **40HX 专属渲染管线**：渲染场景 100% 在 40HX Metal 设备着色，输出至 `IOSurface` 再由核显上屏（附跨 GPU 像素一致性自检，实测误差为 0；支持独立大窗口与 1–5 档负载档位）。
  - **指定程序负载实测**：把程序同步到实测列表后，可分别「常规启动」「带环境变量启动」，并实时读取 40HX 利用率与温度，客观核实该程序是否把负载交给 40HX（受 macOS SIP 与核显合成架构限制，闭源第三方 App 是否选择 40HX 由其自身/环境变量决定，面板不做虚假注入）。

**（4）通过预览调整图像设置**
- 左侧实时生成「**性能**」「**质量**」两张离屏缩略图；右侧大窗口预览强制指定 **40HX Metal 设备**渲染（非核显，左下角标注 `✓ 在 40HX GPU 上渲染` 和实时 FPS）。
- 提供 `暂停 (P)` 按钮、三个单选（`由 3D 应用程序决定` / `使用“高级 3D 图像”设置`（带 `通过高级设置` 跳转按钮） / `使用我的优先选择` 的 `性能 ↔ 质量` 滑块）。
- 拖滑块可直观看到画面在 1x–8x MSAA、AlphaToCoverage、各向异性/三线性/最近邻采样、Gamma 与锐度之间的变化；点「应用」可把当前预览画质同步回全局 3D 设置档案。

**（5）实验性「显示与信号输出」（默认隐藏收纳在设置中）**
- 该功能标注 **`实验性功能 · 非技术人员不要使用`**，**默认不出现在侧栏**。
- 需要在 `右上角 设置 → 实验性功能` 打开开关后，才会浮现在侧栏（带橙色「实验性」徽标和页面顶部警示横幅）；关闭开关立即从侧栏收回。
- 开启后功能：通过显示器 DDC/CI 通道切换物理输入源（核显默认 `0x11`、J5 DVI `0x03`、J1 DP `0x0F`，支持「记当前」自学习；已按硬件实况移除 HDMI 按钮），试切默认 **30 秒自动切回核显**（可自由输入 3–600 秒），支持 CoreGraphics 切换 macOS 主桌面。

**（6）保留的硬件控制与诊断分组（固定显示在侧栏）**
- **`PCIe 链路` 分组（固定保留）**：`Gen2 → Gen3 切换`（实时读 LNKSTA/LCAP/GEN_INFO 并一键调速）与 `开机自动 Gen3`（安装/卸载 LaunchDaemon 自动调速守护）。
- **`诊断与压力测试` 分组（固定保留）**：`带宽基准`（Gen1/Gen2/Gen3 H2D/D2H/D2D 对比）与 `烤机与稳定性`（满载烤机与稳定性报告）。
- **`性能` 与系统工具**：`系统信息`（驱动/GSP 状态与 ESP 7 项体检修复）、`性能监控（RUSD）`（非 root 直读功耗/频率/利用率/显存）、`温度与风扇`（实时 RPM、温度保护、可拖拽自定义风扇曲线与守护看门狗）、`显卡主控 / 计算日志`。

**（7）右上角「设置」中心与多语言**
- 窗口右上角常驻 **`设置`** 按钮（快捷键 `⌘,`），打开分类设置弹窗：
  - **通用**：外观模式（跟随系统 / 浅色 / 深色）、侧栏底部实时链路/温度状态开关、硬件状态刷新间隔（1s / 2s / 5s）、登录 macOS 自动启动（`SMAppService` 系统登录项）、一键打开配置与日志目录、恢复面板界面默认偏好（不动驱动文件）。
  - **语言**：内置 **简体中文 / English / 繁體中文**，一键即时切换侧栏、3D 设置项名称/下拉选项/说明与典型情形、预览页、宣传页及设置弹窗；底层驱动参数键值不受影响。
  - **实验性功能**：「显示与信号输出」收纳开关与风险警告。
  - **关于**：显示当前版本 **v1.05** 与硬件状态；点击「关于」会弹出**独立的关于弹窗**（也可点弹窗按钮重开），展示本应用图标、Windows 8.1.969.0 → macOS 功能对照表与开源免责说明。
- **检查更新**：在设置「通用」与「关于」页均提供 **`检查更新`** 按钮，真实联网查询本仓库 GitHub Releases API 最新发布版本并显示版本号与日期，可一键在浏览器打开发布页（同时明确提示控制面板自身版本为 v1.05）。

**（8）MetalFX 超分（3D / 计算设置 分组）**
- **能力探测（真机实时查询）**：`MTLFXSpatialScalerDescriptor` / `MTLFXTemporalScalerDescriptor` 的 `supportsDevice` 在 40HX（NVMTL over NVK）上均为 **支持**（Temporal 输入缩放范围 1.0×–2.0×）；`Frame Interpolator` 与 `Denoised Scaler` 为不支持，界面如实置灰，不设假开关。
- **实时预览**：40HX 离屏渲染 960×540 → MetalFX 2× → 1920×1080 → 呈现到页面；四档切换（原生 1920×1080 / 低分辨率 960×540 直出 / Spatial 2× / Temporal 2×）与实时 FPS。Temporal 管线带 MRT 运动矢量 + 深度 + Halton 2/3 亚像素 jitter（±0.5 px，`motionVectorScale=1.0`）。
- **基准（实测，可导出证据）**：依次跑 原生 / 低分辨率直出 / Spatial 2× / Temporal 2× 四组（每组 ≥3 秒、上限 1500 帧），给出 FPS、GPU ms/帧、相对原生倍数、PSNR（对照原生 1080p），并同步用 RUSD 采功耗/频率/利用率/温度；证据写入 `~/Library/Application Support/CMP40HX-ControlPanel/metalfx-evidence/`（`01_native…png` / `02_low…png` / `03_spatial…png` / `04_temporal…png` + `report.txt`，每次运行覆盖同名文件）。
- **本机 40HX 实测（macOS 26.7.2，Gen3 x16，像素着色负载 1024）**：原生 1920×1080 **193.1 FPS / 4.80 ms**；960×540 直出 662.0 FPS / 1.27 ms；**Spatial 2× 481.0 FPS / 1.72 ms（2.49× 原生，PSNR 29.30 dB）**；**Temporal 2× 217.2 FPS / 4.28 ms（1.13× 原生，PSNR 30.41 dB）**；基准期间 RUSD 峰值 163.9 W / 99% / 1950 MHz / 49 °C。着色负载 512 时 Spatial 2.16×、Temporal 0.66×——Temporal 缩放器每帧固定开销约 3 ms，轻负载下不划算，重着色场景才有收益，表格如实显示。
- 证据与复现：[`Docs/evidence/metalfx-20261231/`](../evidence/metalfx-20261231/README.md)。

### 26.3 实机运行截图

| 启动宣传首图页（默认简体中文） | 英文界面（三语即时切换） |
|---|---|
| ![启动宣传首图页](../images/controlpanel-v1.0/01-welcome-splash.png) | ![英文界面](../images/controlpanel-v1.0/04-english-ui.png) |

| 程序设置（程序设置即开启 40HX 独立渲染 + 40HX 渲染管线） | 设置页版本 v1.0 与真实 GitHub 检查更新回显 |
|---|---|
| ![程序设置与40HX独立渲染](../images/controlpanel-v1.0/02-program-40hx-render.png) | ![检查更新与版本](../images/controlpanel-v1.0/03-settings-update-check.png) |

| MetalFX 超分：实时预览（Temporal 2×，实时 FPS 58） | MetalFX 超分：基准结果（FPS / GPU ms / PSNR / RUSD 遥测） |
|---|---|
| ![MetalFX 实时预览](../images/controlpanel-v1.0/05-metalfx-live.png) | ![MetalFX 基准结果](../images/controlpanel-v1.0/06-metalfx-bench.png) |

### 26.4 已知边界（如实说明）
- **视频输出（DP/DVI 点亮显示器）尚未完成**：目前显示输出仍由主板核显负责；`显示与信号输出` 只是给已连接显示器发送 DDC/CI 输入源切换指令。
- **OpenCL 的调用方式**：40HX 的 OpenCL 通过 CLVK（OpenCL-over-Vulkan）实现并已在 40HX 上实测通过；应用需链接或加载适配后的 CLVK `libOpenCL` 动态库（macOS 自带默认 OpenCL 入口只按 CGL 渲染器列表枚举 GPU，不含无头 40HX）。
- **品牌与许可**：本项目为独立技术研究项目，与 NVIDIA Corporation 无隶属关系；不包含、不分发 Windows 控制面板二进制或 NVIDIA 商标图标；软件图标为本项目原创素材，命名沿用 `CMP40HX` / `40hxGen3` 体系。

---

## English

> **✅ Compute backends adapted and verified: Metal, Vulkan (NVK) and OpenCL (via CLVK) all run and pass on CMP 40HX** (with GSP enabled, using EFI `CMP40HX Gen3 Unlock (EFI)`).
> - **Metal (NVMTL)**: native Metal device enumeration and compute (1024 and 4M bitwise PASS, plus Metal 3D rendering).
> - **Vulkan (NVK)**: NVK Vulkan driver compute via `PhysicalStorageBuffer` (Buffer Device Address) pointers — 1024, 4M and 12s LCG stress bitwise PASS (peak 145.72W, 1950MHz, 99% util).
> - **OpenCL (via CLVK)**: OpenCL-over-Vulkan using **CLVK + clspv** on NVK exposes an `NVIDIA CMP 40HX` OpenCL device and compiles OpenCL C source (1024, 4M and 12s LCG all PASS). Link or `dlopen` the CLVK-built **`libOpenCL`** dylib to call it (macOS's stock CGL-based OpenCL discovery only enumerates display-bound renderers).
> - **MetalFX upscaling**: Apple `MetalFX.framework` **Spatial / Temporal** scalers verified on the 40HX (NVMTL over NVK), 960×540 → 1920×1080 2×, PSNR ≈ 29–30 dB; at shading load `work=1024`, Spatial reaches **2.49×** native 1080p and Temporal 1.13×. Integrated into the control panel page 「3D / 计算设置 › MetalFX 超分」 (live preview, benchmark, evidence export). Frame Interpolator / Denoised Scaler are unsupported on the 40HX and greyed out truthfully. Evidence: [MetalFX verification](../evidence/metalfx-20261231/README.md).
> - Evidence (logs, RUSD power/clock/utilization charts, sources, repro): [Compute Adaptation Evidence](../evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md).

- **Latest GUI: [CMP40HX Control Panel v1.05](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/controlpanel-v1.05)** (`CMP40HX-ControlPanel-1.05.dmg` + `.sha256`) — native SwiftUI control panel with global/program 3D settings, 40HX dedicated rendering, 3D quality preview, hardware monitoring, Simplified Chinese / English / Traditional Chinese UI switcher, GitHub update check, a **MetalFX upscaling** page (Spatial/Temporal live preview + measured benchmark + translated Frame Interp / Denoised preview modes), an **FSR upscaling** page (AMD FidelityFX EASU+RCAS port), OpenGL rendering GPU fix (GL 4.1 on 40HX), a kext checkup/repair section, the Metal global override layer (18 global items), and the `cmp40hx-ctl` driver CLI. Source: [`Tools/CMP40HX-ControlPanel/`](../../Tools/CMP40HX-ControlPanel) · Full Chinese feature guide: [§26](#controlpanel-v1).
- **Recommended stable EFI: v3.5** — cold boot → choose `CMP40HX Gen3 Unlock (EFI)` in OpenCore → in macOS run root PCIe speed to Gen3. [Notes](../../EFI-v3.5-GEN2-GEN3-VERIFIED-README.md) · [Gen3 report](../PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md).
- **Older versions (brief)**:
  - `EFI v3.0` — first Metal compute release ([notes](EFI-v3.0-METAL-VERIFIED-README.md) · [journey](../research/17-L6-METAL-JOURNEY.md)).
  - `EFI v2.0` — RM gate `NV_OK` and GSP-RM bring-up ([notes](EFI-v2.0-RM-GSP-VERIFIED-README.md)).
  - `toolbox-v0.1` — original `40hxGen3` GUI ([Release](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/toolbox-v0.1)).
  - `v3.55Beta` — experimental video-output beta (video output unfinished, technicians only; for compute use the standard `CMP40HX Gen3 Unlock (EFI)` entry on EFI v3.5, where Metal/Vulkan/OpenCL compute all pass) ([Release](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/v3.55Beta)).
- Full [Bug audit](../research/15-BINARY-LEVEL-BUG-AUDIT.md) · [Hardware](../../HARDWARE.md) · Tools & logs in [`Tools/`](../../Tools/README.md) and [`Logs/`](logs).

### PCIe Gen2 / Gen3 x16 unlock — EFI v3.5 (2026-12-26)

**PASS.** Cold boot → pick `CMP40HX Gen3 Unlock (EFI)` in the OpenCore picker (Cyridd/cmpunlocker v3.1.5 FULL EFI, volatile fuse-shadow unlock, no OTP write) → in macOS as **root** send `NV2080_CTRL_CMD_BUS_SET_PCIE_SPEED(2)` (link trains to **Gen2 x16**, `LNKSTA=0x11020140`) then `(3)` → **Gen3 x16 (8.0 GT/s, `LNKSTA=0x11030140`, `LCAP=0x00454d03`, `genInfo=0x00022000`)**; Metal compute at Gen3 **PASS (1024/1024)**; link stays Gen3 when idle.

- **Mechanism**: (1) EFI fuse-shadow unlock (`OPT_DISABLE_GEN3_SPEED` / `OPT_PCIE_BOOT_GEN23_DISABLE` / `OPT_PCIE_BOOT_GEN3_DISABLE` → 0, Gen3 XVE/XP_PL/XP3G strategies, `LnkCtl2.TLS=3`, PLM gate closed; `FUSEWDATA=0`, nothing written to OTP); (2) NVRM writes the RM registry from `boot-args nvregdwords=EnablePCIeGen3=1;RMPcieLinkSpeed=0x5` (`RMPcieLinkSpeed` bits[1:0] = Gen2 permission, bits[3:2] = Gen3 permission); (3) root `SET_PCIE_SPEED(2→3)` over the NVAccel/NVRM user-client ESC bridge.
- **Two fixes**: OpenCore `Misc->Tools` entry must have **`RealPath=true`** — with `RealPath=false`, OC 1.0.8 hands the tool a DevicePath-only dummy storage handle and `40HXUNLK` exits with `LOG_FAILED` before touching the GPU; NullMoth NVRM's `os_strtoul` was a return-0 weak stub, so `RMPcieLinkSpeed=0x5` was parsed as 0 → RM clamped capability to Gen2 (`SET_PCIE_SPEED(3)` → `0x56`). Implemented a real `os_strtoul` (patch `0006`), rebuilt and ad-hoc signed NVRM → SHA-256 `2dca2511…`.
- **Evidence**: [report + evidence index](../PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md) (`L0000004.LOG`, `gen3-root-run.txt`, `metal-compute-and-link.txt`, `build-and-verify.txt`) · **Release**: [EFI v3.5 notes](../../EFI-v3.5-GEN2-GEN3-VERIFIED-README.md) · [EFI-v3.5-GEN2-GEN3-VERIFIED.zip](../../EFI-v3.5-GEN2-GEN3-VERIFIED.zip) · [checksums](checksums/CMP40HX-v3.5-20261226-files.sha256) · **Tools**: [Tools/README.md](../../Tools/README.md) (`CMP40HX-gen3-pcie-tool`, `CMP40HX-install-gen3-efi.command`, patch `0006`).
- **Pros / cons**: (+) real 2.5 → 8.0 GT/s link, Gen2 x16 intermediate also works, Metal compute verified at Gen3, no vBIOS flash and no OTP write (volatile, reboot reverts), reversible via `gen1/gen2/gen3`. (−) volatile: every cold boot needs the EFI picker entry + a root speed request (no boot automation yet); root required for `SET_PCIE_SPEED` (`0x1b` otherwise); `system_profiler`/`ioreg` still show the cached 2.5 GT/s snapshot; depends on third-party `40HXUNLK.EFI` (SHA `43fd2722…`) and a self-built signed NVRM; sleep behavior untested (Metal/Vulkan/OpenCL compute at Gen3 subsequently verified PASS); measured on one platform; research use at your own risk. The GUI tools are **not** uploaded in this repository/release.
- **Credits**: [Cyridd/cmpunlocker](https://github.com/Cyridd/cmpunlocker) v3.1.5 — `40HXUNLK.EFI`, the 4-gate fuse-shadow method, `RMPcieLinkSpeed` semantics and RM wire decoding; [NullMoth/nvidia-macos-driver](https://github.com/nullmoth/nvidia-macos-driver) @ `87e524ab` — NVRM base; NVIDIA open-gpu-kernel-modules 620.70.06 — RM source reference; [Acidanthera/OpenCorePkg](https://github.com/acidanthera/OpenCorePkg) 1.0.8 and kext ecosystem. Many thanks to all upstream authors.

### Tools, scripts and experiment logs

Every script executed during this research, plus the from-scratch IOKit probe kext, lives in [`Tools/`](../../Tools/README.md) — each with its purpose, environment, exact steps and rollback path. Raw (sanitized) execution logs are in [`Logs/`](logs), and the analysis documents in [`Docs/research/`](../research) (notably 11: RM gate correction, 12: 10-plan adjudication, 13: pre-boot audit).

You are welcome to learn from, reuse and improve any of it under the non-commercial terms of the [LICENSE](../../LICENSE) (ideas and methods may be referenced freely); if you republish or build on it, please credit this repository (https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI) and note "based on the CMP 40HX EFI project" (and "modified" if changed). Commercial use and commercial promotion/endorsement references require the author's prior written permission.

### CMP 40HX Toolbox (macOS GUI, v0.1 — earlier toolbox)

`40hxGen3` v0.1 is the earlier SwiftUI toolbox covering Gen2→Gen3 switching, auto-Gen3, bandwidth, ESP checkup, fan curves, cross-GPU rendering, telemetry/HUD and stress test. DMG in Release [`toolbox-v0.1`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/toolbox-v0.1) (`40hxGen3-v0.1.dmg`, ad-hoc signed — right-click Open); source in [`Tools/40hxGen3/`](40hxGen3). **For the latest 3D-settings and independent-render features, use [CMP40HX Control Panel v1.05](#controlpanel-v1).** Full original guide archived in [Docs/40hxGen3-v0.1-完整说明存档.md](40hxGen3-v0.1-完整说明存档.md).

### Introduction

This project explores macOS / OpenCore EFI adaptation and driver compatibility for the NVIDIA CMP 40HX, focusing on device identification, driver initialization, and GPU computing capabilities. No priority claims are made; every conclusion is backed by graded test evidence (L1 static / L2 automated / L3 external hardware evidence / L4 target-machine testing).

### Goals

1. Native PCI enumeration and identification of the CMP 40HX on macOS — done.
2. Research the NullMoth NVIDIA macOS Driver path for Turing / CMP 40HX — source-level research done.
3. Keep the platform's existing display GPU working — dual-GPU coexistence — architecture confirmed.
4. Publish a privacy-cleaned, reviewable, reproducible EFI configuration — this repository.

### Hardware Platform (summary)

Full details and evidence: [HARDWARE.md](../../HARDWARE.md).

**Platform history**: before EFI v1.1-beta the platform used the older hardware; starting with EFI v1.1-beta the motherboard was changed to ASUS PRIME Z370M-PLUS II and the CPU to Intel Xeon E-2174G. All other hardware is unchanged.

| Category | Model | Evidence |
|----------|-------|----------|
| Motherboard (before EFI v1.1-beta, old hardware) | ASUS ROG STRIX Z370-F GAMING | historical verified environment |
| CPU (before EFI v1.1-beta, old hardware) | Intel Xeon E-2124G (Coffee Lake-S) | historical verified environment |
| Motherboard (EFI v1.1-beta onward, current) | ASUS PRIME Z370M-PLUS II | author statement + current verified environment |
| CPU (EFI v1.1-beta onward, current) | Intel Xeon E-2174G (Coffee Lake-S) | author statement + current verified environment |
| NVIDIA GPU | CMP 40HX — `10DE:1F0B`, Rev `0x00A1` | measured on target machine |
| Memory / Wi-Fi | BLOCKED (no measurement evidence; left blank) | — |

### CMP 40HX Adaptation Status

Seven-layer status (layers must not be conflated):

| Layer | Status | Evidence |
|-------|--------|----------|
| 1. PCI enumeration | ✅ PASS (L4) | `10DE:1F0B`, Link Up |
| 2. Device name display | ✅ **confirmed on machine** | System Information → PCI shows "NVIDIA CMP 40HX" (2026-10-31) |
| 3. NVIDIA kernel driver (NVRM etc.) | ✅ **real RM stack 4/4 loaded (2026-12-25 20:24)** | `com.cmp40hx.nvrm7 (0.1)` SHA `e2c7a02f…` via OC injection + `com.cmp40hx.{NVAccel,NVRMFB,NVRMAGDC}` (source-built 3.1, AuxKC); probe 0.4.3 loaded; stable self-built baseline `com.cmp40hx.nvrm (0.4.0)` on USB `EFI-stable` |
| 3b. RM device admission gate | ✅ **PASS (`NV_OK`)** | H7 root cause: BAR reads all-F with memory decode off → `0xF = NV_ERR_GPU_IS_LOST`; real RM `nvrm-diag-cmd=0` → `decode-fixed=Yes` → `PMC_BOOT_0/42=0x165F0001/0x166A0000` → `nvrm-diag-gate-status=0` |
| 4. GSP firmware load | ✅ **PASS (2026-12-25 16:42)** | Exact 620.70.06 `gsp_tu10x.bin` + `0003-drop-cet-thunk.patch`; `nvrm-diag-stage = pass2-ok`, no panic |
| 5. GPU init | ✅ **PASS (2026-12-25 16:42)** | `nvrm-autogo = up`, `NVRMDisplay` nub published, `VRAM (Total): 8 GB` |
| 6. Metal / Vulkan / OpenCL compute | ✅ **PASS (Metal + Vulkan + OpenCL all verified with real compute, updated 2026-12-27)** | Metal: **NVIDIA CMP 40HX (NVMTL over NVK)** 1024/1024 ([log](logs/CMP40HX-metal-compute-20261225-202653.log)) and 4,194,304/4,194,304 PASS. Vulkan (NVK): earlier bare-SSBO failure traced to NAK dropping the array index offset on descriptor buffers; via physical-address `PhysicalStorageBuffer` (BDA) **1024/1024, 4,194,304/4,194,304 and 12s LCG stress 262,144/262,144 bitwise PASS** (peak 145.72W / 1950MHz / 99% util). OpenCL: built **CLVK + clspv** on NVK; 40HX enumerated, OpenCL C source compiled and **1024/1024, 4,194,304/4,194,304 and 12s LCG 262,144/262,144 bitwise PASS** (peak 143.12W / 1935MHz / 98% util). Full logs, RUSD telemetry charts and sources: **[new evidence](../evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)**. Note: Apple's stock `OpenCL.framework` still lists only CPU+iGPU; 40HX OpenCL runs through the CLVK library. |
| 7. Display output | ✅ iGPU normal (EFI-layer fix) | Card has no outputs; P630 Metal 3 / 2560×1440@60 |

Device matching chain (source-level): IOKit probe matches vendor `0x10DE` + class `0x03` → hit; the installer whitelist (247 IDs) excludes CMP SKUs; the fallback gate (`≥0x1E00`) accepts this card; NVIDIA's official supported-chips table lists “NVIDIA CMP 40HX 1F0B”. **No identity spoofing is required anywhere.**

### EFI Contents (file by file)

config.plist key items:

| Location | Content |
|----------|---------|
| DeviceProperties → `PciRoot(0x0)/Pci(0x1,0x1)/Pci(0x0,0x0)` | `model = "NVIDIA CMP 40HX"` (Data) — core injection; path verified on the author's machine, re-verify on yours per Docs/pci-path-verification.md |
| NVRAM → boot-args | `-v debug=0x100 keepsyms=1 igfxonln=1 -igfxvesa revpatch=sbvmm` (historical v1.0/v1.1 public template baseline; `-igfxvesa` **removed on the live machine** to restore iGPU acceleration — see [EFI-v1.2-LOCAL-VERIFIED-README.md](EFI-v1.2-LOCAL-VERIFIED-README.md) §2) |
| NVRAM → csr-active-config | `03000000` |
| PlatformInfo | model `iMac19,1`, identity fields **empty** |
| Kernel → Quirks | AppleXcpmCfgLock / CustomSMBIOSGuid / DisableIoMapper / DisableRtcChecksum / PanicNoKextDump / PowerTimeoutKernelPanic |

ACPI SSDTs: SSDT-SBUS (SMBus), SSDT-EC (virtual EC), SSDT-MCHC (memory controller), SSDT-PMC (NVRAM), SSDT-PLUG (CPU XCPM), SSDT-USBX (USB power).

Kexts: Lilu 1.7.3 (patch framework), VirtualSMC + SMCProcessor + SMCSuperIO 1.3.9, WhateverGreen 1.7.2, RestrictEvents 1.1.7, USBToolBox + UTBDefault 1.0, IntelMausiEthernet 3.0.3 (I219-V), CtlnaAHCIPort 341.0.2, XHCI-unsupported 0.9.2.

**No OpenCore / bootloader binaries are included** (provenance requirements — see Privacy section and NOTICE).

### Installation Steps

This is a “platform-specific template”, not a ready-to-boot EFI. Skipping any step below will prevent booting; that is the result of privacy stripping, not a defect.

1. Generate your own SMBIOS (GenSMBIOS) and fill `PlatformInfo → Generic` (empty in this package).
2. Get OpenCore binaries from the official 1.0.8 release: `BOOTX64.EFI`, `OpenCore.efi`, `OpenRuntime.efi`, `ResetNvramEntry.efi`; plus `HfsPlus.efi` from OcBinaryData. Tahoe/300-series may additionally need `apfs_aligned.efi` (OpenCore Legacy Patcher).
3. iGPU users: add your own framebuffer properties per Dortania (stripped here for privacy).
4. Assemble `EFI/OC/{config.plist, ACPI/, Kexts/, Drivers/}` + `EFI/BOOT/BOOTX64.EFI`.
5. Validate with `ocvalidate` (zero errors) before deploying.
6. Re-verify the CMP 40HX `model` path on YOUR machine (Docs/pci-path-verification.md).
7. Deploy to USB/ESP; first boot on the iGPU display, verbose mode.
8. Driver layer (optional, separate effort): NullMoth installs into /Library/Extensions + AuxKC and has its own system requirements — see its official README; not included or verified here.

### Usage Restrictions

1. Authored against Coffee Lake-S + Xeon E-2174G + PRIME Z370M-PLUS II (before EFI v1.1-beta: E-2124G + Z370-F); evaluate other platforms item by item.
2. Re-verify the injection path on your own hardware.
3. No NVIDIA driver is bundled; NullMoth is a separate third-party project (PolyForm Noncommercial license — evaluate yourself).
4. Metal, Vulkan (NVK via BDA physical pointers) and OpenCL (via CLVK + clspv on NVK) compute are all adapted and verified PASS. For OpenCL, link or load the CLVK-built libOpenCL library.
5. The package contains no identity data by design.

### Live Machine Status (updated 2026-12-25 20:24, measured on the author's machine)

| Item | Status | Level |
|------|--------|-------|
| macOS Tahoe 26.7.2 boot (P630 display) | ✅ boots to desktop | L4 |
| CMP 40HX PCI enumeration | ✅ 10DE:1F0B · Rev A1 · Subsystem 1043:8804 · Link Up | L4 |
| Device name display | ✅ System Information → PCI shows "NVIDIA CMP 40HX" | L4 |
| PCIe link | ✅ x16 @ **2.5 GT/s (Gen1)**; Gen2/Gen3 unlock is Phase 2 ([ROADMAP-PHASE2](../ROADMAP-PHASE2.md)) | L4 |
| **iGPU acceleration (EFI layer)** | ✅ **FIXED** — `-igfxvesa` removed; P630 Metal 3 / 1536 MB dynamic VRAM / 2560×1440@60 | L4 re-verified 2026-12-23; BUG-P630-001 FIXED (EFI config issue, not CMP 40HX driver) |
| **Real RM kernel driver (H7 build)** | ✅ `com.cmp40hx.nvrm7 (0.1)` loaded & instantiated via OC injection (`IOProbeScore=60000`, SHA `e2c7a02f…`) | L4 2026-12-25 16:42 |
| NullMoth driver install (official 2.6.5 package) | ✅ install.sh full flow succeeded (preflight/integrity/backup/install) | L4 (2026-11-01) |
| Driver load (NVRM/NVAccel/NVRMFB/NVRMAGDC) | ⚠️ 2.6.5 four components loaded on 11-01; blocked by `invalid codeful` policy since 11-28, so real RM now goes through OC injection | L4 (historical + current) |
| **RM device gate (real)** | ✅ **`nvrm-diag-gate-status = 0 (NV_OK)`**; `decode-fixed=Yes`, `PMC_BOOT_0/42=0x165F0001/0x166A0000` | L4 ([plan §10.5](../research/16-RM-GATE-3B-PLAN.md)) |
| **GSP load / GPU init** | ✅ **`nvrm-diag-stage = pass2-ok`, `nvrm-autogo = up`, `NVRMDisplay` nub active, `VRAM (Total): 8 GB`**, no panic | L4 ([audit 16:42](logs/CMP40HX-audit-20261225-164256.log)) |
| **L6 aux kexts (AuxKC)** | ✅ `com.cmp40hx.{NVAccel,NVRMFB,NVRMAGDC}` 0.1 loaded from AuxKC (`db615456…`, 1.72 MB); old `com.nullmoth.NVRM` moved out | L4 2026-12-25 20:24 |
| **L6 Metal (enumeration + compute)** | ✅ **2 Metal devices incl. `NVIDIA CMP 40HX (NVMTL over NVIDIA CMP 40HX (NVK TU106-A))`; `NVAccel` active (`MetalPluginName=../../../Library/GPUBundles/NVMTLDriver`, `IOAccelRevision=2`); compute 1024/1024 PASS** | L4 ([audit 20:24](logs/CMP40HX-audit-20261225-202443.log) · [compute](logs/CMP40HX-metal-compute-20261225-202653.log)) |

### Compatibility

Verified working: Coffee Lake-S + Xeon + iGPU display + CMP 40HX PCI enumeration (author's machine). Theoretically compatible: same-generation Coffee Lake desktops after item-by-item review. Not applicable: AMD platforms, laptops, older chipsets — untested.

### Known Issues (summary)

1. ~~iGPU acceleration not working (low desktop FPS)~~ — **FIXED, classified as an EFI-layer configuration issue**: caused by `-igfxvesa` forcing VESA; removed 2026-11-01, L4 re-verified 2026-12-23 (P630 Metal 3 / 1536 MB dynamic VRAM / 2560×1440@60). Unrelated to CMP 40HX driver/RM.
2. Onboard audio not adapted (no audio patch component).
3. USB uses a generic mapping, not a board-specific one.
4. ~~NullMoth's four components are blocked by the system `invalid codeful` signing policy since 11-28; RM / GSP remain NOT TESTED~~ — **Fully resolved**: fresh ID `com.cmp40hx.nvrm7` + exact 620.70.06 GSP firmware via OC injection passed the real RM gate and GSP-RM (L4/L5); source-built 3.1 aux kexts in AuxKC + 3.1 `GPUBundles` unlocked L6 — **Metal enumeration + compute PASS** (§23.8 in the Chinese section).
5. Metal / Vulkan / OpenCL compute are all adapted and verified PASS (see top evidence). Only onboard audio, custom USB port mapping and sleep remain untested (NOT TESTED); PCIe Gen2/Gen3 x16 is unlocked via EFI v3.5.

Full records in the Bug Records section below.

### Testing Levels & Results

| Level | Scope | Status |
|-------|-------|--------|
| L1 static | plist parse / ocvalidate zero errors / 12-item semantic audit | ✅ |
| L2 automated | 26-item self-test incl. fault injection | ✅ 26/26 |
| L3 external evidence | Windows PCI dual evidence / NVIDIA official table | ✅ archived |
| L4 on-machine | boot ✅ / PCI enumeration ✅ / **name display ✅** / **iGPU acceleration ✅** / **real RM gate `NV_OK` ✅ / GSP-RM `pass2-ok` ✅ / `NVRMDisplay` + 8 GB VRAM ✅** / **L6 Metal / Vulkan / OpenCL compute ✅ (all verified 2026-12-27, see [evidence](../evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md))** / audio · USB · sleep ❌ NOT TESTED | **L1–L7 passed** (all three compute APIs measured; unverified items labelled NOT TESTED) |

**Statement: Metal, Vulkan and OpenCL compute were all verified PASS on 2026-12-27 (boundaries in [evidence](../evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)); items still not verified (platform audio/USB/sleep) remain NOT TESTED.**

### Development Process (10 real stages)

| Stage | Result |
|-------|--------|
| 1 Hardware identification | 10DE:1F0B confirmed (pci.ids + system report) |
| 2 PCI path analysis | candidate path + re-verification method |
| 3 EFI audit | 12-item semantic audit; audio/USB/order/provenance findings |
| 4 Case studies | same-generation Xeon modern-OC case config read; same-board legacy case |
| 5 Config iteration | multiple revisions with backup/diff/rollback; model injection landed |
| 6 NullMoth research | HEAD-pinned source study: matching chain / gates / headless path |
| 7 Headless GPU research | upstream explicitly supports “headless NVIDIA GPU + another GPU driving the desktop” |
| 8 Display diagnostics | scripts ready; root cause points to the display flag; on-machine closure pending |
| 9 Privacy cleaning | file-by-file stripping + full-tree scan → this release |
| 10 Publishing | this repository |

### Development Rules (15)

1. Never fabricate test results. 2. Never call L1/L2/L3 an L4 verification. 3. Never touch unrelated hardware config. 4. Never overwrite an unbacked-up EFI. 5. Record a diff for every change. 6. Justify every patch. 7. Back every conclusion with evidence. 8. Mark unverified items NOT TESTED. 9. Never hide known bugs. 10. Never present theoretical compatibility as working. 11. Never leak user privacy. 12. Never publish unauthorized hardware info. 13. Never break the original bootable EFI. 14. No unverified “world first” claims. 15. Never present a PCI name change as driver adaptation.

### Technical Decisions (10)

| # | Decision | Basis |
|---|----------|-------|
| 1 | Publish as a platform-specific template, not a universal EFI | SMBIOS is a privacy red line; no fake “works out of the box” |
| 2 | Remove iGPU DeviceProperties | unauthorized iGPU-specific info; ocvalidate re-check clean |
| 3 | Exclude all bootloader binaries | custom-built OpenCore, version unverifiable; supply-chain principle |
| 4 | Keep the CMP `model` injection | core adaptation content, no privacy |
| 5 | Path = Windows dual evidence + on-machine re-verification | ACPI node name alone does not prove `_ADR` |
| 6 | Matching research: fallback gate admits 1F0B; no identity edits | whitelist lacks CMP but NVIDIA official table includes it |
| 7 | Subsystem ID resolved: 1043:8804 (Windows PnP + nvidia-smi + macOS IORegistry, triple-source); historical value 0x8B04 marked as an error record | resolved (2026-11-01) |
| 8 | Headless compute on the roadmap | upstream headlessCheck confirmed; prerequisite = Intel IOFramebuffer present |
| 9 | OpenCL compute adapted via CLVK (OpenCL-over-Vulkan) + clspv on NVK | verified PASS on 2026-12-27 |
| 10 | Memory/Wi-Fi left blank | no measurement evidence; guessing forbidden |

### Privacy Cleaning Details

| Item | Action |
|------|--------|
| SMBIOS identity (Serial/MLB/UUID/ROM) | fields kept, **values blanked** |
| iGPU DeviceProperties | **entry removed** |
| Bootloader binaries | **all excluded** (official channels documented) |
| Full-tree scan | usernames / local paths / network info / unverified hardware literals: **zero hits** |
| ACPI / kext binaries | ASCII scan: zero privacy hits |

### Bug Records (full)

| ID | Severity | Description | Root cause | Fix | Status |
|----|----------|-------------|-----------|-----|--------|
| BUG-EFI-004 | low | Lilu not first in kext order | toolchain ordering | reorder | OPEN |
| BUG-EFI-007 | med | HfsPlus etc. provenance unverifiable | custom build output | binaries excluded from public | FIXED (public scope) |
| BUG-EFI-008 | med | OpenCore is a custom build, version unverifiable | 1401 toolchain | upgrade as separate project | OPEN |
| BUG-EFI-009 | high | onboard audio not adapted | baseline lacks audio component | AppleALC + layout trials | OPEN |
| BUG-EFI-010 | med | USB generic mapping | baseline not customized | on-machine port capture | OPEN |
| BUG-P630-001 | high | iGPU acceleration not working (~20 FPS / 14 MB VRAM) | **EFI-layer config**: `boot-args` contains `-igfxvesa` forcing VESA (NOT a CMP 40HX driver/RM issue) | Removed on the live EFI 2026-11-01 (FIX-6); L4 re-verified 2026-12-23: Metal 3 / 1536 MB / 2560×1440@60 | **FIXED (EFI layer)** |
| BUG-CMP-001 | info | 1F0B not in extraction table | extraction excludes CMP SKUs | none needed (fallback admits) | WONTFIX |
| BUG-CMP-002 | high | headless compute bring-up | driver not installed | Metal 1024/1024; Vulkan (BDA) and OpenCL (CLVK) bitwise PASS | **FIXED (all three)** |
| BUG-CMP-004 | low | two historical Subsystem values (8B04/8804) | record inconsistency | resolved to 0x8804 by dual-side measurement | — | RESOLVED |
| BUG-CMP-005 | med | OpenCL device discovery entry | stock OpenCL enumerates CGL renderers only | adapted via CLVK + clspv on NVK; full checks PASS | **FIXED (via CLVK)** |

### References

OpenCorePkg (1.0.8) — acidanthera; OpenCore Configuration.pdf; Dortania Install Guide / Coffee Lake guide; NullMoth NVIDIA macOS Driver (2.6.5) incl. CARD-SUPPORT / HOW-IT-WORKS / CHANGELOG / Releases; NVIDIA Open GPU Kernel Modules; NVIDIA supportedchips (570.153.02) — lists “NVIDIA CMP 40HX 1F0B”; 1401 project; pci.ids. Third-party kext upstreams and licenses: NOTICE.

### Research Documents

Docs/research/01 Windows hardware forensics · 02 NullMoth source audit · 03 CMP 40HX adaptation analysis · 04 Metal implementation plan · 09 EFI provenance audit · 10 Picker audit; Docs/BUG-DETECTION-MATRIX.md · BUG-FIX-LOG.md · INSTALL-LOG.md; topic studies: RM-DEVICE-ADMISSION · GSP-FIRMWARE-LOADING · GPU-INITIALIZATION · METAL-COMPUTE-SUPPORT · VULKAN-COMPUTE-SUPPORT · OPENCL-COMPUTE-SUPPORT · GPU-COMPUTE-VALIDATION · 14-RM-PATCH-100-ROUNDS-REVIEW · **15-BINARY-LEVEL-BUG-AUDIT (must read)**

### License

Project files (source, scripts, config templates, docs, images and self-built binaries): **CC BY-NC-SA 4.0 (Attribution-NonCommercial-ShareAlike 4.0 International)** ([LICENSE](../../LICENSE); a source-available license — because of its non-commercial restriction it is not an OSI-approved open-source license):

- **Allowed**: personal / research / non-commercial use; modification and further development; referencing the project's ideas, methods, architecture and experience (including independent implementations of similar approaches).
- **Required**: visible attribution when sharing, publishing derivative works or citing the project in personal publicity — project name “CMP 40HX macOS / OpenCore EFI Adaptation Project”, link to this repository, and a “modified” note if changed; derivative works must stay under this license and keep the notices.
- **Prohibited**: any commercial use; citing the project name, author, screenshots, logs or conclusions in commercial ads, promotion, affiliate content, packaging, fundraising materials or commercial case studies without prior written permission; implying partnership, sponsorship, certification or endorsement.
- Bundled third-party kexts/components remain under their own licenses (see [NOTICE](../../NOTICE)); this license does not alter them. **Do not** redistribute after removing license/attribution notices.

### Disclaimer

For study and research only. Hackintoshing sits in a gray area of Apple's EULA; use at your own risk. The authors are not responsible for hardware damage, data loss, or EULA violations. Not affiliated with Apple, NVIDIA, or ASUS.

### Analysis of NVIDIA Resource Manager Device Admission and GPU Initialization Checks

> Status: in progress (real-machine PMC probe validation stage) · Updated: 2026-11-28 · Every conclusion graded L1–L4

#### What RM is

- **RM (Resource Manager)** is the core component of the NVIDIA GPU driver stack; its sources live in NVIDIA's open-gpu-kernel-modules repository.
- The NullMoth 2.6.5 build installed on this machine (2026-11-01) maps to NVIDIA's open stack 615.78.08; NullMoth's current tree (87e524ab, 3.0-dev) and release v3.1 (2026-11-24) base their kernel driver and GSP firmware on **r620 (620.70.06)** — upstream PROVENANCE.md (P7) records the "615.78.08" mentions as stale and corrected. The result is `NVRM.kext` (plus NVAccel / NVRMFB / NVRMAGDC).
- `NVRM.kext` lives in `/Library/Extensions` and loads via the Auxiliary Kernel Collection — not via OpenCore injection.
- **OpenCore/EFI has nothing to do with this mechanism**: OC only injects kexts and edits the IORegistry; whether the card is "admitted" is decided by NVIDIA's own code inside the macOS kernel.

```
UEFI / OpenCore (boot layer)      ← unrelated to the admission check; DeviceProperties stops at the IORegistry
         ↓
macOS XNU kernel
   └─ NVRM.kext (RM lives here)   ← the check runs here: software logic on the CPU, kernel mode
         ↓  BAR0 MMIO register reads
GPU hardware (TU106)              ← the checked object: PMC_BOOT_0 / PMC_BOOT_42 silicon registers
```

#### Measured admission sequence (L4, confirmed)

Timeline of the first real-machine install of NullMoth 2.6.5 (macOS 26.7.2):

```
rm_init_rm OK                                   ← RM framework init OK
os_map_kernel_space start=0xf6000000            ← BAR0 (16MB) mapped
NVRM: GPU 0000:02:00.0 (10de:1f0b) has fallen off the bus
                                                ← card stops answering register reads
rm_is_supported_device -> 0xf                   ← admission check returns 0xF
auto-go: go(2) -> 0xe00002c7 (fPassDone 0)
boot hold RELEASED (go(2) failed)               ← graceful degradation: card untouched, system boots on
```

Result: NVRM class instance = 1 (bound to the PCI node), NVRMFBClaim claim succeeded (ProbeScore 30000 > IONDRVSupport 20000), but NVAccel = 0 and GSP / GPU init / Metal were all NOT REACHED. The failure mode is safe: no panic, no instability.

#### Two-stage correction of our understanding

**Stage-one hypothesis (superseded)**: 0xF meant the device ID was not in the R615 support table (consumer subset without CMP SKUs) — rejection by PCI ID.

- Measured (L4): DeviceProperties injection of `device-id = 0x1F02` (RTX 2070) took effect at the IORegistry layer (`device-id = <021f0000>`), yet RM still read 0x1F0B and refused. DeviceProperties only edits IORegistry properties — it cannot touch PCI config space, let alone on-card silicon registers.

**Stage-two correction (source-level, L3, verified line-by-line against the 620.70.06 sources)**:

- `nvstatuscodes.h` (620.70.06): `NV_ERR_GPU_IS_LOST` = **0x0000000F** ("GPU lost from the bus"); `NV_ERR_NOT_SUPPORTED` = `0x00000056`. The measured 0xF is the former.
- `rm_is_supported_device` (osapi.c:3221, 620.70.06) **has no PCI-ID table**; every check reads silicon registers: map the first BAR0 page → read `PMC_BOOT_0/1/42` → **if BOOT_0 and BOOT_42 are both 0xFFFFFFFF the function itself prints "fallen off the bus and is not responding to commands" and returns NV_ERR_GPU_IS_LOST (0xF)** — in the L4 timeline "fallen off the bus" and "-> 0xf" come from the same function and the same code path, matching line by line.
- Second half of the gate: `rm_is_legacy_arch` (legacy → 0x56) → `halmgrGetHalForGpu` (selects a HAL from the silicon ARCH/IMPL in the PMC registers; no HAL → "does not include the required GSP"). **TU106 has a HAL in 620.70.06: the gate passes as soon as the card answers register reads**.
- The log line "RM will not drive device 0x1f0b" is therefore the NullMoth wrapper's wording (NVRM.cpp:1929); the underlying meaning is: **the card does not answer register reads, and RM treats it as a lost GPU and gives up**.

#### Two-layer check table

| Layer | Check | CMP 40HX result | Level |
|-------|-------|-----------------|-------|
| Open layer (osapi.c) | class=0x03, subclass 0x00/0x02, vendor=0x10DE, device≥0x0020 | all pass | L3 |
| Silicon layer (PMC registers) | PMC_BOOT_0 / PMC_BOOT_42 readable and not all-F | measured failure (0xF) | L4 |

#### Working hypothesis: display-register reads kill the card (L3, unverified)

NullMoth's `measureBootRaster()` / `headWatch()` read BAR0 display raster/head registers (0x616330, 0x682064, 0x688000+0x1000) **before** the admission check. CMP 40HX is class 0302 (3D controller, no display engine): if those reads take the card off the bus, the immediately following check reads all-F and misreports GPU_IS_LOST. Consistent with the L4 timeline ("fallen off the bus" precedes the check); pending real-machine verification.

#### Verification path (in progress)

1. **PMC probe kext (self-built, ProbeScore 40000 > NVRM 1000)**: bypasses RM, reads PMC_BOOT_0/1/42 directly, verdict = GPU_ALIVE / GPU_NOT_RESPONDING — answering "does the card answer register reads under macOS at all". (deployed binary v0.3.1; generalized source v0.4.1 ready to build)
2. **Optional display-register test (`-cmpprobedisp`, off by default)**: read display registers → wait 100 ms → read PMC again — directly tests the hypothesis above.
3. **NVRM source patch `0001-headless-3d-skip-raster` (applied to the source tree, not built)**: headless 3D cards (class 0302) skip boot raster / head watch, and PMC values are logged before the admission check (`nvrmIsHeadless3D` + `nvrmLogPmcRegisters`). **Upstream v3.1 (2026-11-24) contains no equivalent fix — upgrading the official build alone does not solve this card's problem**.
4. **Installer device table**: `package/install.sh` SUPPORTED_IDS (251 IDs from 620.70.06) does not list 1F0B, but a `device >= 0x1E00` (Turing+) fallback accepts it at install time; the RM runtime gate is unrelated to that table (silicon-based, see the correction above).
5. **Build path**: the patch is based on tree 87e524ab + open-gpu-kernel-modules 620.70.06 pristine, built on the Mac via `build/build_nvrm.sh` (Xcode 16).
6. **Remaining unknown**: whether the GSP firmware (gsp_tu10x.bin, running on the GPU's internal processor) performs its own device validation is not documented upstream; but since the gate itself is proven to be a liveness check rather than an ID table, and TU106 has a HAL, this path looks considerably better than the early conservative (<30%) estimate.

#### Reading rules (anti-misinterpretation)

- Do not read "kext loaded" as "Metal works"; do not read "PCI device identified" as "GPU initialized".
- All conclusions graded L1 (static analysis) / L2 (automated tests) / L3 (source-level, reproducible) / L4 (target-machine measurement); the display-register hypothesis is not yet machine-verified.
- Full logs: Docs/RESEARCH-LOG-NVRM-GATE.md · Docs/INSTALL-LOG.md.


---

## 繁體中文（中国台湾省）

> Taiwan Province of China

> **✅ 運算後端已適配：Metal、Vulkan（NVK）、OpenCL（CLVK）皆已在 CMP 40HX 上適配並實測通過**（開啟 GSP、使用 EFI `CMP40HX Gen3 Unlock (EFI)` 環境）。
> - **Metal（NVMTL）**：原生 Metal 裝置列舉與運算（1024 與 4M 全量 PASS）及 3D 渲染。
> - **Vulkan（NVK）**：NVK 驅動搭配 `PhysicalStorageBuffer`（BDA 物理位址）尋址，1024 / 4M / 12 秒 LCG 逐位精確 PASS。
> - **OpenCL（CLVK）**：透過 OpenCL-over-Vulkan 方案 **CLVK + clspv**（運行於 NVK 上）提供 40HX OpenCL 裝置與 OpenCL C 編譯執行；應用程式連結或載入 CLVK 編譯出的 `libOpenCL` 動態庫即可呼叫（1024 / 4M / 12 秒 LCG 全過）。
> - **MetalFX 超分**：Apple `MetalFX.framework` 的 **Spatial / Temporal** 縮放器已在本機 40HX（NVMTL over NVK）實測通過（960×540 → 1920×1080 2×，PSNR ≈ 29–30 dB），已整合進控制台「3D / 計算設定 › MetalFX 超分」頁；`Frame Interpolator` / `Denoised Scaler` 不支援（如實置灰）。證據：[MetalFX 實測](../evidence/metalfx-20261231/README.md)。
> - 完整證據：[運算適配驗證報告](../evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)。

- **最新圖形控制台：[CMP40HX 控制面板 v1.05](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/controlpanel-v1.05)**（DMG：`CMP40HX-ControlPanel-1.05.dmg`）——原生 SwiftUI 控制台，含完整 3D 設定、40HX 獨立渲染、畫質預覽、**MetalFX 超分**（Spatial / Temporal 即時預覽與基準）、**FSR 超分**（EASU+RCAS Metal 移植）、OpenGL 渲染 GPU 修復（GL 4.1 on 40HX）、擴展驅動體檢與補全、**Metal 全域覆蓋層**（18 項全域生效）、硬體監控、簡/繁/英三語切換與檢查更新。原始碼：[`Tools/CMP40HX-ControlPanel/`](../../Tools/CMP40HX-ControlPanel) · 詳細說明：[§26（簡體）](#controlpanel-v1)。
- **穩定 EFI 推薦 v3.5**：冷啟動在 OpenCore 選 `CMP40HX Gen3 Unlock (EFI)`，進系統後以 root 調至 Gen3 x16（[v3.5 說明](../../EFI-v3.5-GEN2-GEN3-VERIFIED-README.md)）。
- **歷史版本簡介**：`v3.0`（首個 Metal 計算版，[說明](EFI-v3.0-METAL-VERIFIED-README.md)）· `v2.0`（RM/GSP 初通版，[說明](EFI-v2.0-RM-GSP-VERIFIED-README.md)）· `toolbox-v0.1`（早期工具箱，[Release](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/toolbox-v0.1)）· `v3.55Beta`（實驗視訊輸出 beta，未完成、僅供技術人員；日常算力請選 v3.5 的 `CMP40HX Gen3 Unlock (EFI)`）。

### PCIe Gen2／Gen3 x16 解鎖與 EFI v3.5（2026-12-26）

**PASS。** 冷啟動 → OpenCore 選擇器選 `CMP40HX Gen3 Unlock (EFI)`（Cyridd/cmpunlocker v3.1.5 FULL EFI，易失熔絲 shadow 解鎖、不寫 OTP）→ macOS 內以 **root** 下發 `SET_PCIE_SPEED(2)`（到 **Gen2 x16**，`LNKSTA=0x11020140`）再 `(3)` → **Gen3 x16（8.0 GT/s，`LNKSTA=0x11030140`、`LCAP=0x00454d03`、`genInfo=0x00022000`）**；Gen3 下 Metal compute **PASS（1024/1024）**；閒置後保持 Gen3。兩處關鍵修復：OC 工具條目 `RealPath=true`（否則 `LOG_FAILED`）、NVRM `os_strtoul` 真實實作（`2dca2511…`）。原理、證據、利弊、思路與實作、借用項目與致謝詳見 [EFI v3.5 說明](../../EFI-v3.5-GEN2-GEN3-VERIFIED-README.md) 與 [實測報告](../PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md)。感謝 [Cyridd/cmpunlocker](https://github.com/Cyridd/cmpunlocker)、[NullMoth/nvidia-macos-driver](https://github.com/nullmoth/nvidia-macos-driver)、[Acidanthera/OpenCorePkg](https://github.com/acidanthera/OpenCorePkg) 與各上游作者。

### CMP 40HX 多功能工具箱（macOS 圖形介面，v0.1 — 早期工具箱）

早期 `40hxGen3` v0.1 提供 Gen2/Gen3 切換、開機自動 Gen3、頻寬基準、環境體檢、風扇曲線、跨 GPU 渲染、遙測懸浮窗與烤機。下載：Release [`toolbox-v0.1`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/toolbox-v0.1)（`40hxGen3-v0.1.dmg`，首次右鍵「打開」）；原始碼：[`Tools/40hxGen3/`](40hxGen3)。**需要完整 3D 設定與 40HX 獨立渲染請使用最新 [CMP40HX 控制面板 v1.05](#controlpanel-v1)。**

### 專案簡介

本專案是一個面向 **NVIDIA CMP 40HX** 的 macOS／OpenCore EFI 適配與驅動研究專案，旨在探索 CMP 40HX 在 macOS 環境中的裝置識別、驅動初始化與 GPU 運算能力適配。本專案不做任何優先權宣傳；所有結論以分級測試證據為準（L1 靜態／L2 自動化／L3 外部硬體證據／L4 目標機實測）。

### 專案目標

1. 讓 macOS 原生列舉並識別 CMP 40HX（PCI 層）——已完成。
2. 研究 NullMoth NVIDIA macOS Driver 對 Turing／CMP 40HX 的適配路徑——原始碼級研究已完成。
3. 保持平台原有顯示 GPU 正常運作，雙 GPU 並存——架構已確認（上游無頭分支）。
4. 公開一套經過隱私清理、可審查、可重現的 EFI 設定——本儲存庫。

### 硬體平台（摘要）

明細與證據來源見 [HARDWARE.md](../../HARDWARE.md)。

**平台沿革**：EFI v1.1-beta 之前為舊硬體平台；自 EFI v1.1-beta 起更換為主機板 ASUS PRIME Z370M-PLUS II ＋ CPU Intel Xeon E-2174G，其餘硬體不變。

| 類別 | 型號 | 證據 |
|------|------|------|
| 主機板（EFI v1.1-beta 之前，舊硬體） | ASUS ROG STRIX Z370-F GAMING | 歷史實測環境 |
| CPU（EFI v1.1-beta 之前，舊硬體） | Intel Xeon E-2124G（Coffee Lake-S） | 歷史實測環境 |
| 主機板（EFI v1.1-beta 起，現行） | ASUS PRIME Z370M-PLUS II | 使用者聲明 ＋ 現行實測環境 |
| CPU（EFI v1.1-beta 起，現行） | Intel Xeon E-2174G（Coffee Lake-S） | 使用者聲明 ＋ 現行實測環境 |
| NVIDIA GPU | CMP 40HX — `10DE:1F0B`，Rev `0x00A1` | macOS 系統資訊實測 |
| 記憶體／Wi-Fi | BLOCKED（無實測證據，不填寫） | — |

### CMP 40HX 適配情況

#### 七層狀態表（不得混同）

| 層級 | 狀態 | 說明 |
|------|------|------|
| 1. PCI 列舉 | ✅ PASS（L4） | 10DE:1F0B 出現在系統資訊 → PCI，Link Up |
| 2. 裝置名稱顯示 | ✅ **實機確認** | 系統資訊 → PCI 顯示 "NVIDIA CMP 40HX"（2026-10-31） |
| 3. NVIDIA 核心驅動（NVRM 等） | ✅ **真實 RM 棧 4/4 已載入（2026-12-25 20:24）** | `com.cmp40hx.nvrm7 (0.1)` SHA `e2c7a02f…` 經 OC 注入 + `com.cmp40hx.{NVAccel,NVRMFB,NVRMAGDC}`（原始碼版 3.1，AuxKC）；探針 `0.4.3` 已載入；自研穩定基線 `com.cmp40hx.nvrm (0.4.0)` 備份於 U 盤 `EFI-stable` |
| 3b. RM 裝置門禁 | ✅ **真實 RM 門禁 PASS（`NV_OK`）** | H7 根因：解碼關閉時 BAR 讀全 F → `0xF = NV_ERR_GPU_IS_LOST`；實測 `nvrm-diag-cmd=0` → `decode-fixed=Yes` → `PMC_BOOT_0/42=0x165F0001/0x166A0000` → `nvrm-diag-gate-status=0` |
| 4. GSP 韌體載入 | ✅ **PASS（2026-12-25 16:42）** | 620.70.06 同版本 GSP 韌體 + `0003-drop-cet-thunk.patch` 去除 Intel CET thunk；`nvrm-diag-stage = pass2-ok`，無 panic |
| 5. GPU 初始化 | ✅ **PASS（2026-12-25 16:42）** | `nvrm-autogo = up`、`NVRMDisplay` nub 已發布、系統識別 `VRAM (Total): 8 GB` |
| 6. Metal／Vulkan／OpenCL 運算 | ✅ **PASS（Metal + Vulkan + OpenCL 全部真實運算實測通過，2026-12-27 補測更新）** | Metal：`NVIDIA CMP 40HX (NVMTL over NVK)` 1024/1024（[日誌](logs/CMP40HX-metal-compute-20261225-202653.log)）與 4,194,304/4,194,304 PASS。Vulkan（NVK）：原失敗為 NAK 在描述符 StorageBuffer 路徑丟失陣列偏移；改用物理位址 `PhysicalStorageBuffer`（BDA）後 **1024/1024、4,194,304/4,194,304 與 12s LCG 262,144/262,144 逐位全過**（峰值 145.72W / 1950MHz / 99%）。OpenCL：以自編譯 **CLVK + clspv** 跑在 NVK 上，列舉到 40HX，OpenCL C 編譯後 **1024/1024、4M 與 12s LCG 全量逐位 PASS**（峰值 143.12W / 98%）。證據見 **[新證據報告](../evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)**。系統原生 Apple `OpenCL.framework` 仍只列 CPU+核顯。 |
| 7. 顯示輸出 | ✅ 內顯正常（EFI 層已修復） | 本卡無顯示介面；P630 Metal 3／2560×1440@60 |

#### 裝置匹配鏈（原始碼級結論）

| 門檻層 | 規則 | 1F0B 結果 |
|--------|------|-----------|
| IOKit 探針 | vendor `0x10DE` + class `0x03` | 命中 |
| install.sh 白名單（247 ID，615.78.08 提取） | 精確 ID | 不含 CMP SKU |
| install.sh 回退門檻 | `≥0x1E00` 即接受 | **放行** |
| NVIDIA 官方 supportedchips（570.153.02） | 官方支援表 | **列名 "NVIDIA CMP 40HX 1F0B"** |

結論：**無需任何身分偽造即可進入安裝流程**；Subsystem ID 不參與任何匹配層。

### EFI 檔案說明（逐項）

#### config.plist 關鍵內容

| 位置 | 內容 | 說明 |
|------|------|------|
| DeviceProperties → `PciRoot(0x0)/Pci(0x1,0x1)/Pci(0x0,0x0)` | `model = "NVIDIA CMP 40HX"`（Data，15 位元組） | 本專案核心注入；路徑來自作者機器實測，其他機器必須按 [Docs/pci-path-verification.md](../pci-path-verification.md) 複核 |
| NVRAM → boot-args | `-v debug=0x100 keepsyms=1 igfxonln=1 -igfxvesa revpatch=sbvmm` | **歷史 v1.0/v1.1 公開範本基線**（含 `-igfxvesa`）；本機在用 EFI 已移除該參數以恢復內顯加速，見 [EFI-v1.2-LOCAL-VERIFIED-README.md](EFI-v1.2-LOCAL-VERIFIED-README.md) §2 |
| NVRAM → csr-active-config | `03000000` | SIP 狀態（原樣保留） |
| PlatformInfo | 機型 `iMac19,1`，身分欄位**全空** | 使用者必須自行產生（見安裝步驟） |
| Kernel → Quirks | AppleXcpmCfgLock／CustomSMBIOSGuid／DisableIoMapper／DisableRtcChecksum／PanicNoKextDump／PowerTimeoutKernelPanic | Coffee Lake-S Xeon 慣例 |

#### ACPI（SSDT，6 個）

| 檔案 | 作用 |
|------|------|
| SSDT-SBUS.aml | SMBus 控制器補齊 |
| SSDT-EC.aml | 虛擬 EC 裝置（桌面機必需） |
| SSDT-MCHC.aml | 記憶體控制器裝置補齊 |
| SSDT-PMC.aml | 300 系 NVRAM／PMC 支援 |
| SSDT-PLUG.aml | CPU XCPM 電源管理 |
| SSDT-USBX.aml | USB 電源屬性 |

#### Kexts（11 個，版本與上游）

| Kext | 版本 | 作用 |
|------|------|------|
| Lilu | 1.7.3 | 補丁框架（必須先於其外掛載入） |
| VirtualSMC／SMCProcessor／SMCSuperIO | 1.3.9 | SMC 模擬與感測器 |
| WhateverGreen | 1.7.2 | 圖形補丁框架 |
| RestrictEvents | 1.1.7 | 限制事件修正（revpatch） |
| USBToolBox + UTBDefault | 1.0 | USB 埠映射（通用版） |
| IntelMausiEthernet | 3.0.3 | Intel I219-V 網卡 |
| CtlnaAHCIPort | 341.0.2 | SATA AHCI 埠 |
| XHCI-unsupported | 0.9.2 | XHCI 控制器解鎖 |

### 安裝步驟（逐步）

> 本包是「平台定制範本」，不是開箱即用 EFI。缺以下任何一步都無法啟動，這是隱私移除的結果而非缺陷。

1. **產生 SMBIOS**：用 GenSMBIOS 依你的平台產生機型（原作者機器為 `iMac19,1`），把 Serial／MLB／UUID／ROM 填入 `PlatformInfo → Generic`（公開版這些欄位為空）。
2. **取得 OpenCore 引導二進位檔**（本包不含，原因見「隱私清理」）：
   - [OpenCore 1.0.8 RELEASE](https://github.com/acidanthera/OpenCorePkg/releases) → `X64/EFI/BOOT/BOOTX64.EFI`、`X64/EFI/OC/OpenCore.efi`、`X64/EFI/OC/Drivers/OpenRuntime.efi`、`X64/EFI/OC/Drivers/ResetNvramEntry.efi`
   - HfsPlus.efi：[OcBinaryData](https://github.com/acidanthera/OcBinaryData) → `Drivers/HfsPlus.efi`
   - Tahoe 300 系平台另需 `apfs_aligned.efi`（來源：OpenCore Legacy Patcher 專案），按需取捨。
3. **內顯使用者**：自行依 Dortania 指南補 `DeviceProperties` 的內顯屬性（公開版已按隱私規則移除）。
4. **組裝目錄**：`EFI/OC/{config.plist, ACPI/, Kexts/, Drivers/（上面4個）}` + `EFI/BOOT/BOOTX64.EFI`。
5. **校驗**：`ocvalidate`（官方發布包 Utilities 內）零錯誤後再部署。
6. **CMP 40HX 路徑複核**：按 [Docs/pci-path-verification.md](../pci-path-verification.md) 在你的機器上確認 `model` 注入路徑（每台機器插槽不同）。
7. **部署**：USB 隨身碟或 ESP 分割區；首次啟動建議接內顯輸出、verbose 觀察進桌面。
8. **驅動層（可選，獨立工程）**：NullMoth 驅動走 `/Library/Extensions + AuxKC`，與 OpenCore 注入無關；其安裝與系統級要求（SIP／AMFI／boot-args）見其官方 README，**本專案未包含也未驗證**。

### 使用限制（逐條）

1. 本包以「作者機器（Coffee Lake-S + Xeon E-2174G + PRIME Z370M-PLUS II；EFI v1.1-beta 之前為 E-2124G + Z370-F）」為參照；其他平台逐項評估，不可照搬。
2. `model` 注入路徑必須按你自己的 IORegistry 複核。
3. 本包**不提供** NVIDIA 驅動；NullMoth 為獨立第三方專案，其授權（PolyForm Noncommercial）與系統要求自行評估。
4. Metal / Vulkan（NVK，走 BDA 物理位址）/ OpenCL（CLVK）運算皆已適配並實測通過；OpenCL 應用請連結或載入 CLVK 的 libOpenCL 函式庫。
5. 公開版不含任何序號類身分資料——這是隱私移除的結果，不是疏漏。

### 實機狀態速覽（2026-12-25 20:24 更新，作者機器實測）

| 項目 | 狀態 | 等級 |
|------|------|------|
| macOS Tahoe 26.7.2 啟動（P630 負責顯示） | ✅ 正常進桌面 | L4 |
| CMP 40HX PCI 列舉 | ✅ 真實 `10DE:1F0B`（本設定注入 `device-id=0x1F02` → 系統資訊顯示 `0x1f02`）· Rev A1 · Subsystem 1043:8804 · x16 Link Up | L4 |
| 裝置名稱顯示 | ✅ 系統資訊 → PCI／圖形卡："NVIDIA CMP 40HX"、`VRAM (Total): 8 GB`、`Metal 支援: Metal 4` | L4 |
| PCIe 鏈路 | ✅ x16 @ **2.5 GT/s（Gen1）**；Gen2/Gen3 解鎖列入第二階段（[ROADMAP-PHASE2](../ROADMAP-PHASE2.md)） | L4 |
| **內顯圖形加速（EFI 層）** | ✅ **已修復**（移除 `-igfxvesa`；P630 Metal 3／動態 VRAM 1536MB／2560×1440@60） | L4 複驗 2026-12-23；BUG-P630-001 FIXED |
| **真實 RM 核心驅動（H7 版）** | ✅ `com.cmp40hx.nvrm7 (0.1)` 經 OC 注入載入並實例化（`IOProbeScore=60000`，SHA `e2c7a02f…`） | L4（2026-12-25 16:42） |
| **L6 輔助 kext（AuxKC）** | ✅ `com.cmp40hx.NVAccel`／`NVRMFB`／`NVRMAGDC`（0.1，原始碼版 3.1）由 AuxKC 載入；舊 `com.nullmoth.NVRM` 已移出（AuxKC `db615456…`／1.72 MB） | L4（2026-12-25 20:24） |
| **RM 裝置門檻（真實）** | ✅ **`nvrm-diag-gate-status = 0 (NV_OK)`**；`passdone=2`、`stage=pass2-ok` | L4（[16 號計劃 §10.5](../research/16-RM-GATE-3B-PLAN.md)） |
| **GSP 載入／GPU 初始化** | ✅ **`nvrm-diag-stage = pass2-ok`、`nvrm-autogo = up`、`NVRMDisplay` nub 已發布、`VRAM (Total): 8 GB`** | L4（[審計日誌 16:42](logs/CMP40HX-audit-20261225-164256.log)） |
| **L6 Metal（列舉 + compute）** | ✅ **Metal 2 裝置：Intel UHD Graphics 630 + `NVIDIA CMP 40HX (NVMTL over NVIDIA CMP 40HX (NVK TU106-A))`，`command-queue-OK`；`NVAccel` active（`MetalPluginName=../../../Library/GPUBundles/NVMTLDriver`、`IOAccelRevision=2`）；compute 1024/1024 PASS** | L4（[審計 20:24](logs/CMP40HX-audit-20261225-202443.log) · [compute 20:26](logs/CMP40HX-metal-compute-20261225-202653.log)） |

### 相容性說明

- **已驗證可用**：Coffee Lake-S 平台 + Xeon + 內顯顯示 + CMP 40HX PCI 列舉（作者機器）。
- **理論相容**：同代 Coffee Lake 桌面平台，按第四節逐項對照後使用。
- **不適用**：AMD 平台、筆記型電腦、較舊晶片組——未測試，不承諾。

### 已知問題（摘要）

1. ~~內顯圖形加速未生效（桌面影格率低）~~ —— **已修復並歸類為 EFI 層設定問題**：根因是 `-igfxvesa` 強制 VESA，2026-11-01 移除，2026-12-23 L4 複驗通過（P630 Metal 3／1536MB 動態 VRAM／2560×1440@60）。與 CMP 40HX 驅動／RM 無關。
2. 板載音效未適配（缺音效補丁元件）。
3. USB 為通用映射，未做板級埠定制。
4. ~~驅動層（NullMoth）全部 NOT TESTED~~ —— **已全部打通**：全新 ID `com.cmp40hx.nvrm7` + 620.70.06 同版本 GSP 韌體經 OC 注入完成真實 RM 門禁與 GSP-RM（L4／L5 PASS）；原始碼版 3.1 三件套經 AuxKC + 3.1 `GPUBundles` 打通 L6，**Metal 列舉 + compute 實測 PASS**（簡中 §23.8）。
5. **Metal / Vulkan / OpenCL 運算均已適配實測 PASS**（見頂部證據連結）；尚未驗證的僅為板載音效、USB 連接埠定制與睡眠（NOT TESTED），PCIe 可經 EFI v3.5 解鎖至 Gen2/Gen3 x16。

完整記錄見下文「Bug 記錄」。

### 測試等級與結果

| 等級 | 內容 | 狀態 |
|------|------|------|
| L1 靜態檢查 | plist 解析／ocvalidate 零錯誤／語義稽核 12 項 | ✅ 全部通過 |
| L2 自動化測試 | 工具自測 26 項（含故障注入） | ✅ 26/26 |
| L3 外部硬體證據 | Windows PCI 路徑雙證據／NVIDIA 官方支援表 | ✅ 已歸檔 |
| L4 目標機實測 | 啟動 ✅／PCI 列舉 ✅／**名稱顯示 ✅**／**內顯加速 ✅**／**真實 RM 門禁 `NV_OK` ✅／GSP-RM `pass2-ok` ✅／`NVRMDisplay` + 8GB VRAM ✅**／**L6 Metal / Vulkan / OpenCL 運算 ✅（2026-12-27 全部實測通過，見 [證據](../evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)）**／音效 · USB · 睡眠 ❌ NOT TESTED | **L1–L7 通過**（三類計算 API 均已實測；其餘未測項照實標註） |

**聲明：Metal／Vulkan／OpenCL 運算已於 2026-12-27 全部實測通過（邊界見 [證據](../evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)）；未驗證項（平台音效／USB／睡眠）仍標 NOT TESTED。**

### 專案開發過程（10 階段，全部真實發生）

| 階段 | 內容 | 結果 |
|------|------|------|
| 1 硬體識別 | pci.ids 核對 + 系統報告取證 | 10DE:1F0B 確認 |
| 2 PCI 路徑分析 | Windows 雙證據 → OpenCore 路徑推導 | 候選路徑 + 複核方法 |
| 3 EFI 現況稽核 | 結構化解析 + 語義稽核腳本（12 項） | 發現音效／USB／鏈首／來源問題 |
| 4 案例研究 | 同代 Xeon 現代 OC 案例（config 實讀）+ 同主機板歷史案例 | 交叉驗證 ACPI／Quirks 基線 |
| 5 設定迭代 | 多輪修訂，每輪備份／差異／回滾 | model 注入寫入實測路徑 |
| 6 NullMoth 研究 | HEAD 原始碼按 commit 固定取證 | 匹配鏈／門檻／無頭路徑全解 |
| 7 無頭 GPU 研究 | NVAccel 原始碼精讀 | 上游顯式支援「無顯示頭 NVIDIA GPU + 其他 GPU 顯示桌面」 |
| 8 顯示診斷 | 診斷腳本與取證方案 | 根因指向顯示參數，待實機閉環 |
| 9 隱私清理 | 逐檔案移除 + 全樹掃描 | 本公開版 |
| 10 發布 | GitHub 新儲存庫 + Release | 本儲存庫 |

### 開發規則（15 條，全程遵守）

1. 不偽造測試結果；所有結論可溯源。 2. 不將 L1/L2/L3 稱為 L4 實機驗證。 3. 不隨意修改無關硬體配置。 4. 不覆蓋未經備份的 EFI；原始版本永久保留。 5. 每次修改記錄差異（前後值／原因／回滾）。 6. 每個補丁說明原因與影響。 7. 每項結論提供證據。 8. 未驗證項目標註 NOT TESTED。 9. 不隱瞞已知 Bug。 10. 不把理論相容性描述為實際可用。 11. 不洩漏使用者隱私。 12. 不公開未經授權的硬體資訊。 13. 不破壞原始可啟動 EFI。 14. 不使用「全球首個」等未經證實的宣傳。 15. 不把 PCI 名稱顯示成功描述為驅動適配完成。

### 技術決策（10 項）

| # | 決策 | 依據 |
|---|------|------|
| 1 | 以「平台定制範本」發布而非「通用 EFI」 | SMBIOS 屬隱私紅線；不偽造開箱即用 |
| 2 | 移除內顯 DeviceProperties | 內顯專用設定屬未授權資訊；ocvalidate 複檢零錯誤 |
| 3 | 排除全部 bootloader 二進位檔 | 所用 OpenCore 為定制構建，版本不可證；供應鏈原則 |
| 4 | 保留 CMP `model` 注入 | 專案核心內容，無隱私 |
| 5 | 路徑 = Windows 雙證據推導 + 實機複核流程 | ACPI 節點名不單獨證明 _ADR |
| 6 | 匹配研究：回退門檻放行，不改任何身分 | 白名單不含 CMP 但回退 ≥0x1E00 接受；NVIDIA 官方表含 1F0B |
| 7 | Subsystem ID 已定案：1043:8804（Windows PnP + nvidia-smi + macOS IORegistry 三源一致）；歷史值 0x8B04 標記為錯誤記錄，不再沿用 | 已定案（2026-11-01） |
| 8 | 無頭運算寫入路線圖 | 上游 headlessCheck 原始碼確認；前置 = Intel IOFramebuffer 存在 |
| 9 | OpenCL 運算經 CLVK（OpenCL-over-Vulkan）+ clspv on NVK 適配 | 2026-12-27 全量運算實測 PASS |
| 10 | 記憶體／Wi-Fi 不填寫 | 無實測證據，禁止猜測 |

### 隱私清理明細

| 項目 | 處理 |
|------|------|
| SMBIOS 身分（Serial／MLB／UUID／ROM） | 欄位保留、**值清空**；使用者自行產生 |
| 內顯 DeviceProperties | **整條移除**（內顯使用者依 Dortania 自補） |
| bootloader 二進位檔 | **全部排除**（官方管道取得，見安裝步驟） |
| 全樹掃描 | 未驗證硬體字面值：**零命中**（本機使用者名稱與家目錄路徑已清理） |
| ACPI／kext 二進位檔 | ASCII 掃描零隱私命中 |
| 歷史日誌殘留（2026-12-25 補） | 2 份 OpenCore 除錯日誌中的 SMBIOS Serial／MLB 已替換為 `REDACTED-*` 佔位符 |
| 桌面證據歸檔（2026-12-25 補） | [`Archive/CMP40HX-project-archive-20261225.zip`](workdrafts/CMP40HX-project-archive-20261225.zip)（6.7 MB）：12 份 config 快照結構化清空 + 日誌／zip 內文本全量替換；原始位元組與 zip 雙重掃描 0 命中；說明見 [Archive/README.md](workdrafts/README.md) |

### Bug 記錄（完整表）

| ID | 嚴重度 | 描述 | 根因 | 修復 | 狀態 |
|----|--------|------|------|------|------|
| BUG-EFI-004 | 低 | Lilu 不在 kext 鏈首 | 工具鏈產生順序 | 鏈首重排 | OPEN |
| BUG-EFI-007 | 中 | HfsPlus 等二進位檔來源不可追溯 | 定制構建產物 | 公開版排除二進位檔 | FIXED（公開範圍） |
| BUG-EFI-008 | 中 | OpenCore 為定制構建，版本不可證 | 1401 工具鏈 | 升級獨立立項 | OPEN |
| BUG-EFI-009 | 高 | 板載音效未適配 | 基線未含音效元件 | AppleALC + layout 試錯 | OPEN |
| BUG-EFI-010 | 中 | USB 為通用映射 | 基線未定制 | 實機採集出映射 | OPEN |
| BUG-P630-001 | 高 | 內顯加速未生效（桌面約 20FPS／14MB VRAM） | **EFI 層設定**：`boot-args` 含 `-igfxvesa` 強制 VESA（非 CMP 40HX 驅動／RM 問題） | 2026-11-01 在用 EFI 移除 `-igfxvesa`（FIX-6）；2026-12-23 L4 複驗 Metal 3／1536MB／2560×1440@60 | **FIXED（EFI 層）** |
| BUG-CMP-001 | 資訊 | 1F0B 不在提取表 | 提取口徑排除 CMP | 無需修復（回退放行） | WONTFIX |
| BUG-CMP-002 | 高 | 無頭運算鏈路打通 | 早期驅動未安裝 | Metal / Vulkan（BDA）/ OpenCL（CLVK）全量 PASS | **FIXED** |
| BUG-CMP-004 | 低 | Subsystem 兩種歷史值（8B04/8804） | 記錄不一致 | 雙側實測定案 0x8804 | — | RESOLVED |
| BUG-CMP-005 | 中 | OpenCL 裝置發現入口 | 系統預設 OpenCL 走 CGL 渲染器列表 | 採用 CLVK+clspv on NVK 適配，全量 PASS | **FIXED (via CLVK)** |

### 參考資料

| 名稱 | 連結 | 用途 |
|------|------|------|
| OpenCorePkg（1.0.8） | https://github.com/acidanthera/OpenCorePkg | ocvalidate／官方二進位檔 |
| OpenCore Configuration.pdf | https://github.com/acidanthera/OpenCorePkg/blob/master/Docs/Configuration.pdf | 設定項語義 |
| Dortania Install Guide／Coffee Lake | https://github.com/dortania/OpenCore-Install-Guide | 平台基線方法論 |
| NullMoth NVIDIA macOS Driver（2.6.5） | https://github.com/nullmoth/nvidia-macos-driver | 驅動研究對象（未整合其程式碼） |
| NullMoth CARD-SUPPORT／HOW-IT-WORKS／CHANGELOG | 見倉庫 docs/ | 驗證矩陣／架構／Turing 案例 |
| NVIDIA Open GPU Kernel Modules | https://github.com/NVIDIA/open-gpu-kernel-modules | Turing GSP 支援 |
| NVIDIA supportedchips（570.153.02） | https://us.download.nvidia.com/XFree86/Linux-x86_64/570.153.02/README/supportedchips.html | 官方表含 CMP 40HX |
| 1401 專案 | https://github.com/nullmoth/1401 | 安裝器形態 |
| pci.ids | https://pci-ids.ucw.cz/ | 10DE:1F0B = TU106 [CMP 40HX] |

第三方 kext 上游與授權：見 [NOTICE](../../NOTICE)。

### 深度研究文件

Docs/research/01 Windows 硬體取證 · 02 NullMoth 原始碼稽核 · 03 CMP 40HX 適配分析 · 04 Metal 實施計畫 · 09 EFI 來源溯源 · 10 Picker 稽核；Docs/BUG-DETECTION-MATRIX.md · BUG-FIX-LOG.md · INSTALL-LOG.md；專題研究：RM-DEVICE-ADMISSION · GSP-FIRMWARE-LOADING · GPU-INITIALIZATION · METAL-COMPUTE-SUPPORT · VULKAN-COMPUTE-SUPPORT · OPENCL-COMPUTE-SUPPORT · GPU-COMPUTE-VALIDATION · 14-RM-PATCH-100-ROUNDS-REVIEW · **15-BINARY-LEVEL-BUG-AUDIT（全專案 Bug 稽核，必讀）**

### 授權條款

專案檔案（原始碼、腳本、設定範本、文件、圖片與自制二進位檔）：**CMP40HX 非商業署名許可 1.0**（[LICENSE](../../LICENSE)；源可用 source-available 許可，因含非商業限制，不屬於 OSI 定義的開源許可）：

- **允許**：個人／研究／非商業使用；修改與二次開發；參考本專案思路、方法、架構與經驗（含獨立實作類似方案）。
- **要求**：公開分享、發布衍生作品或在個人宣傳中引用時，須顯著署名（專案名「CMP 40HX macOS / OpenCore EFI 適配工程」＋[倉庫連結](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI)＋如經修改註明「已修改」）；衍生作品須沿用本許可並保留聲明。
- **禁止**：任何商業使用；未經書面許可於商業廣告／推廣／導購／包裝／募資材料／商業案例中引用本專案名稱、作者、截圖、日誌或結論；暗示合作、贊助、認證或背書。
- 隨包分發的第三方 kext／元件歸其上游所有，適用各自授權（見 [NOTICE](../../NOTICE)），本許可未改變第三方授權。**禁止**：刪除授權與來源聲明後再分發。

### 免責聲明

本專案僅供學習研究。Hackintosh 依 Apple EULA 屬灰色地帶，使用風險自負；作者不對任何硬體損壞、資料遺失或違反 EULA 的後果負責。本專案與 Apple、NVIDIA、ASUS 無任何關聯。

---

### NVIDIA Resource Manager（RM）裝置准入檢查機制研究

> Analysis of NVIDIA Resource Manager Device Admission and GPU Initialization Checks
> 研究狀態：進行中（PMC 探針實機驗證階段）· 更新：2026-11-28 · 結論一律標註證據級 L1–L4

#### RM 是什麼

- **RM（Resource Manager，資源管理器）**是 NVIDIA GPU 驅動堆疊的核心元件，原始碼位於 NVIDIA 開源倉庫 open-gpu-kernel-modules。
- 本專案實機安裝的 NullMoth 2.6.5（2026-11-01）對應 NVIDIA 開源堆疊 615.78.08；NullMoth 目前原始碼樹（87e524ab，3.0 開發版）與正式發布 v3.1（2026-11-24）的核心驅動和 GSP 韌體已改基 **r620（620.70.06）**——上游 PROVENANCE.md（P7）明確記載「615.78.08」是舊文件的過期表述並已修正。產物即 `NVRM.kext`（配套 NVAccel／NVRMFB／NVRMAGDC 共四件）。
- `NVRM.kext` 位於 `/Library/Extensions`，經 AuxKC（輔助核心集合）載入——與 OpenCore 注入無關。
- **OpenCore／EFI 與這套機制無關**：OC 只負責把 kext 送進核心、修改 IORegistry；是否「接納」這張卡，由 macOS 核心裡的 NVIDIA 程式碼自行決定。

```
UEFI / OpenCore（引導層）        ← 與准入檢查無關；DeviceProperties 注入止步於 IORegistry
         ↓
macOS XNU 核心
   └─ NVRM.kext（RM 所在）      ← 准入檢查在這裡執行：核心態 CPU 上的軟體邏輯
         ↓  經 BAR0 MMIO 讀卡上暫存器
GPU 硬體（TU106）               ← 檢查對象：PMC_BOOT_0 / PMC_BOOT_42 矽片暫存器
```

#### 實機准入序列（L4，已證實）

首次實機安裝 NullMoth 2.6.5（macOS 26.7.2）後的初始化時間線：

```
rm_init_rm OK                                   ← RM 框架初始化成功
os_map_kernel_space start=0xf6000000            ← 映射 BAR0（16MB）
NVRM: GPU 0000:02:00.0 (10de:1f0b) has fallen off the bus
                                                ← 暫存器讀取時卡停止應答
rm_is_supported_device -> 0xf                   ← 准入檢查回傳 0xF
auto-go: go(2) -> 0xe00002c7 (fPassDone 0)
boot hold RELEASED (go(2) failed)               ← 優雅降級：卡保持原樣，系統照常啟動
```

結果：NVRM 類別實例 = 1（已綁定 PCI 節點）、NVRMFBClaim 搶位成功（ProbeScore 30000 > IONDRVSupport 20000），但 NVAccel = 0，GSP／GPU 初始化／Metal 全部 NOT REACHED。失敗模式安全：無 panic、無系統不穩。

#### 認知演進：兩階段修正

**階段一假設（已被修正）**：0xF 表示裝置 ID 不在 R615 支援表（消費卡子集不含 CMP SKU），按 PCI ID 拒絕。

- 對應實測（L4）：DeviceProperties 注入 `device-id = 0x1F02`（RTX 2070）→ IORegistry 層生效（`device-id = <021f0000>`），但 RM 依舊讀到 0x1F0B 並拒絕。原因：DeviceProperties 只改 IORegistry 屬性，不改 PCI 配置空間，更觸达不到卡上的矽片暫存器。

**階段二修正（原始碼級，L3，已對照 620.70.06 原文逐行核驗）**：

- `nvstatuscodes.h`（620.70.06）：`NV_ERR_GPU_IS_LOST` = **0x0000000F**（"GPU lost from the bus"）；`NV_ERR_NOT_SUPPORTED` = `0x00000056`。實測日誌的 0xF 是前者。
- `rm_is_supported_device`（osapi.c:3221，620.70.06）**沒有 PCI-ID 表**，判據全部來自矽片暫存器：映射 BAR0 首頁 → 讀 `PMC_BOOT_0/1/42` → **BOOT_0 與 BOOT_42 均為 0xFFFFFFFF 時，函式自己印出 "fallen off the bus and is not responding to commands" 並回傳 NV_ERR_GPU_IS_LOST（0xF）**——L4 時間線中的 "fallen off the bus" 與 "-> 0xf" 出自同一函式同一程式碼路徑，逐行吻合。
- 門禁後半段：`rm_is_legacy_arch`（舊架構 → 0x56）→ `halmgrGetHalForGpu`（按 PMC 矽片 ARCH/IMPL 選 HAL；無 HAL 才報 "does not include the required GSP"）。**TU106 的 HAL 在 620.70.06 中存在：只要卡應答暫存器讀取，門禁即通過**。
- 因此日誌文案 "RM will not drive device 0x1f0b" 是 NullMoth 包裝層（NVRM.cpp:1929）的翻譯；底層語義是：**卡不應答暫存器讀取，RM 視為 GPU 已掉線並放棄**。

#### 兩層檢查對照

| 層 | 檢查內容 | CMP 40HX 結果 | 證據級 |
|----|----------|---------------|--------|
| 開源層（osapi.c） | class=0x03、subclass 0x00/0x02、vendor=0x10DE、device≥0x0020 | 全部通過 | L3 |
| 矽片層（PMC 暫存器） | PMC_BOOT_0／PMC_BOOT_42 可讀且非全 F | 實測失敗（0xF） | L4 |

#### 工作假設：顯示暫存器讀取殺卡（L3，未驗證）

NullMoth 的 `measureBootRaster()`／`headWatch()` 在准入檢查**之前**就讀 BAR0 的顯示光柵/head 暫存器（0x616330、0x682064、0x688000+0x1000）。CMP 40HX 是 class 0302（3D controller，無顯示引擎）：若這些讀會讓卡從匯流排消失，緊接著的准入檢查就會讀到全 F，誤報 GPU_IS_LOST。該假設與 L4 時間線（先 "fallen off the bus"，後准入失敗）自洽，待實機檢驗。

#### 驗證路徑（進行中）

1. **PMC 探針 kext（自研，ProbeScore 40000 > NVRM 1000）**：繞過 RM，直接讀 PMC_BOOT_0/1/42，verdict = GPU_ALIVE／GPU_NOT_RESPONDING——回答「卡在 macOS 下到底響不響應暫存器讀取」。（部署二進位 v0.3.1；泛化原始碼 v0.4.1 已就緒待建置）
2. **可選顯示暫存器測試（`-cmpprobedisp`，預設關閉）**：讀顯示暫存器 → 等 100ms → 再讀 PMC，直接檢驗前述假設。
3. **NVRM 原始碼補丁 `0001-headless-3d-skip-raster`（已寫入原始碼樹，未建置）**：headless 3D 卡（class 0302）跳過 boot raster／head watch，並在准入檢查前記錄 PMC 值（`nvrmIsHeadless3D` + `nvrmLogPmcRegisters`）。**上游 v3.1（2026-11-24）changelog 不含同類修復——單獨升級官方版不能解決本卡問題**。
4. **安裝器裝置表**：`package/install.sh` SUPPORTED_IDS（251 個 ID，源自 620.70.06）不含 1F0B，但有 `device >= 0x1E00`（Turing+）回退，1F0B 安裝不被攔截；RM 執行時門禁與該表無關（見矽片判據）。
5. **建置路徑**：補丁基於原始碼樹 87e524ab + open-gpu-kernel-modules 620.70.06 pristine，經 `build/build_nvrm.sh` 在 Mac 上建置（Xcode 16）。
6. **剩餘未知**：即使宿主側准入通過，GSP 韌體（gsp_tu10x.bin，運行於 GPU 內部處理器）是否有自己的裝置校驗仍未知（官方 GSP 文件未記載）；但由於門禁本體已證實為活體檢查而非 ID 表、TU106 的 HAL 存在，本路徑前景顯著好於早期 <30% 的保守評估。

#### 結論邊界（防誤讀）

- 不把「kext 已載入」當成「Metal 可用」；不把「PCI 裝置識別」當成「GPU 初始化成功」。
- 所有結論按 L1（靜態分析）／L2（自動化測試）／L3（原始碼級，可重現）／L4（目標機實測）分級；顯示暫存器假設尚未實機驗證。
- 完整日誌：Docs/RESEARCH-LOG-NVRM-GATE.md · Docs/INSTALL-LOG.md。

