# CMP 40HX EFI — macOS / OpenCore 适配工程(完整文档)

## ⚠️ 重要:全项目 Bug 审计报告(必读)

**👉 [Docs/research/15-BINARY-LEVEL-BUG-AUDIT.md](Docs/research/15-BINARY-LEVEL-BUG-AUDIT.md)** —— 本项目自 v0.1 以来的**全部缺陷与修复记录**:探针 kext 八缺陷史、RM 补丁审查(以 15 号报告为准:137 项 / 19 处修复;14 号报告为早期 118 项 / 13 处口径)、部署脚本链修复、NullMoth 签名模型二进制取证("invalid codeful" 之谜定性)。

**🏆 正式版 EFI v3.5（2026-12-26）：PCIe Gen2/Gen3 x16 解锁打通（Gen3 x16 实测 + Metal compute PASS）** —— 冷启动选 `CMP40HX Gen3 Unlock (EFI)`（Cyridd/cmpunlocker v3.1.5 FULL，易失熔丝 shadow）→ macOS 内以管理员下发 `SET_PCIE_SPEED(2)` → **Gen2 x16（`LNKSTA=0x11020140`）** 再 `(3)` → **Gen3 x16（`LNKSTA=0x11030140` · 8.0 GT/s）**；Gen3 下 Metal compute **PASS（1024/1024）**。两处关键修复：OC 工具条目 `RealPath=true`；NVRM `os_strtoul` 真实实现（新 SHA `2dca2511…`）。→ [v3.5 说明](EFI-v3.5-GEN2-GEN3-VERIFIED-README.md) · [完整 EFI 树](EFI-v3.5-GEN2-GEN3-VERIFIED) · [zip 下载](EFI-v3.5-GEN2-GEN3-VERIFIED.zip) · [校验清单](Checksums/CMP40HX-v3.5-20261226-files.sha256) · [实测报告与证据](Docs/PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md) · [Gen2/Gen3 工具](Tools/README.md) · [原理/证据/利弊/实现](#239-pcie-gen2gen3-x16-解锁与-efi-v35-2026-12-26)

**🖥️ 新增图形界面应用 `40hxGen3` v0.1（macOS 原生 App，开源 + DMG 安装包）**：Gen3 一键/开机自动切换、环境体检修复、带宽基准、实时温度与手动/自定义曲线风扇控制、RUSD 全项遥测、跨 GPU 渲染与 GPU 满载烤机、悬浮监控窗与全局热键、CSV/PNG 报告 → [**下载 DMG（Release toolbox-v0.1）**](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/toolbox-v0.1) · [完整教程与原理](#toolbox-v0-1) · [源码](Tools/40hxGen3/)

**📦 历史正式版 EFI v3.0（2026-12-25 20:24）：L6 Metal/Vulkan 计算打通，L1–L7 全 PASS** —— Metal 枚举 `NVIDIA CMP 40HX (NVMTL over NVIDIA CMP 40HX (NVK TU106-A))`，真实 compute 1024/1024 回读 PASS；AuxKC 三件套（`com.cmp40hx.{NVAccel,NVRMFB,NVRMAGDC}`）+ NullMoth 3.1 `GPUBundles` + `boot-args` 增 `nvaccel=1 nvfb=1`。→ [v3.0 版本说明](EFI-v3.0-METAL-VERIFIED-README.md) · [完整 EFI 树](EFI-v3.0-METAL-VERIFIED) · [zip 下载](EFI-v3.0-METAL-VERIFIED.zip) · [校验清单](Checksums/CMP40HX-v3.0-20261225-files.sha256) · [全部曲折与思路](Docs/research/17-L6-METAL-JOURNEY.md)

**🧭 第二阶段进展**：A 项 **PCIe Gen2/Gen3 链路速率已解锁并实测**（EFI v3.5，见 [§23.9](#239-pcie-gen2gen3-x16-解锁与-efi-v35-2026-12-26)）；B 项 **DP 接口/显示限制**仍待评估 → [ROADMAP-PHASE2.md](Docs/ROADMAP-PHASE2.md)

**📦 历史正式版 EFI v2.0（2026-12-25 16:42）：RM 门禁与 GSP 正式解完** —— 真实 RM 门禁 `NV_OK`（`nvrm-diag-gate-status = 0`）、GSP-RM 启动 `pass2-ok`、`NVRMDisplay` 发布、`VRAM 8 GB`、无 panic。→ [v2.0 版本说明](EFI-v2.0-RM-GSP-VERIFIED-README.md) · [完整 EFI 树](EFI-v2.0-RM-GSP-VERIFIED) · [zip 下载](EFI-v2.0-RM-GSP-VERIFIED.zip) · [校验清单](Checksums/CMP40HX-v2.0-20261225-files.sha256)

**🚀 最新实机进展(2026-12-25 16:42):真实 RM 栈 L4 GSP-RM 启动 PASS + L5 GPU 初始化 PASS** —— 上游 `87e524ab` + `620.70.06` 经 `0001`–`0005` 补丁链构建（去 Intel CET external thunk、H7 解码修复、全新 ID `com.cmp40hx.nvrm7`、`IOProbeScore=60000`、620.70.06 同版本 GSP 固件），实测 `nvrm-diag-gate-status = 0`、`nvrm-diag-stage = pass2-ok`、`nvrm-autogo = up`、`NVRMDisplay` nub 已发布、`VRAM (Total): 8 GB`、无 panic（L6 随后于 20:24 打通，见 §23.8）。→ [16 号计划 §10.8](Docs/research/16-RM-GATE-3B-PLAN.md) · [补丁链说明](Tools/nvrm-patch/README.md) · [审计日志](Logs/CMP40HX-audit-20261225-164256.log)

**✅ 已验收稳定基线:EFI v1.2-LOCAL-VERIFIED(2026-12-23)** —— 本机 stage1 闭环:`GPU_ALIVE` / `PMC_ALIVE`,探针 0.4.3 与自研 NVRM 0.1.0 均已加载;**核显加速问题归类为 EFI 层并已修复**。→ [EFI-v1.2-LOCAL-VERIFIED-README.md](EFI-v1.2-LOCAL-VERIFIED-README.md) · [校验清单](Checksums/CMP40HX-v1.2-LOCAL-20261223-files.sha256)

**🧪 历史版本:EFI v1.1-beta-UNTESTED(v1.0 的任何文件均未替换,并列新增)** —— 新增自研探针 kext 与完整可引导树,**未经完整实机验证,仅供测试** → [EFI-v1.1-beta-UNTESTED-README.md](EFI-v1.1-beta-UNTESTED-README.md)

**🏆 OFFICIAL RELEASE (EN): EFI v3.0 — L6 Metal compute unlocked (L1–L7 all PASS: Metal 2 devices incl. CMP 40HX, compute 1024/1024 PASS; RM `NV_OK`, GSP `pass2-ok`) → [v3.0 notes](EFI-v3.0-METAL-VERIFIED-README.md) · [zip](EFI-v3.0-METAL-VERIFIED.zip) · [journey](Docs/research/17-L6-METAL-JOURNEY.md) · [full bug audit](Docs/research/15-BINARY-LEVEL-BUG-AUDIT.md)**

**🏆 正式版（繁）：EFI v3.0 —— L6 Metal 運算打通（L1–L7 全 PASS：Metal 2 裝置含 CMP 40HX、compute 1024/1024 PASS；RM `NV_OK`、GSP `pass2-ok`）→ [v3.0 說明](EFI-v3.0-METAL-VERIFIED-README.md) · [zip](EFI-v3.0-METAL-VERIFIED.zip) · [曲折與思路](Docs/research/17-L6-METAL-JOURNEY.md) · [全專案 Bug 稽核](Docs/research/15-BINARY-LEVEL-BUG-AUDIT.md)**

---

简体中文 | [English](#english) | [繁體中文（中国台湾省）](#繁體中文中国台湾省) · 新增章节:十九 工具 · 二十 实验日志 · 二十一 RM 设备准入研究 · 二十三 3b RM 门禁主线（[§23.8 L6 Metal 打通与 EFI v3.0](#238-l6-metal-打通与-efi-v30第一阶段收尾2026-12-25) · [§23.9 PCIe Gen2/Gen3 与 EFI v3.5](#239-pcie-gen2gen3-x16-解锁与-efi-v35-2026-12-26)）

> 本 README 即项目完整文档(开发过程 / 规则 / 技术决策 / Bug / 测试 / 隐私审计全部内联)。
> 硬件明细单独成页:[HARDWARE.md](HARDWARE.md)。PCI 路径复核方法:[Docs/pci-path-verification.md](Docs/pci-path-verification.md)。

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

明细与证据来源见 [HARDWARE.md](HARDWARE.md)。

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
| 3b. RM 设备门禁 | ✅ **真实 RM 门禁 PASS（`NV_OK`）** | 根因 H7：解码关闭时 BAR 读全 F 被误判 `0xF = NV_ERR_GPU_IS_LOST`（[11 号纠错](Docs/research/11-RM-GATE-CORRECTION.md)）。真实 RM `nvrm-diag-cmd = 0` → `decode-fixed = Yes` → `PMC_BOOT_0/42 = 0x165F0001/0x166A0000` → **`nvrm-diag-gate-status = 0`**；自研 v0.4.0 等价门禁亦 `0xF → 0x0` 双向复现。详见 [§23.6](#236-2026-12-24--12-25-真实-rm-栈突破与-l4l5-pass) 与 [16 号计划](Docs/research/16-RM-GATE-3B-PLAN.md) |
| 4. GSP 固件加载 | ✅ **PASS（2026-12-25 16:42）** | 620.70.06 同版本 GSP 固件（`gsp_tu10x.bin` `92af243e…`）+ `0003-drop-cet-thunk.patch` 去除 Intel CET external thunk；`nvrm-diag-stage = pass2-ok`，`rm_init_adapter()` 成功，无 panic |
| 5. GPU 初始化 | ✅ **PASS（2026-12-25 16:42）** | `nvrm-autogo = up`、`nvrm-boot-hold = display PARTIAL`（headless 无物理屏属预期）、`NVRMDisplay` nub 已 registered/matched/active、系统识别 `VRAM (Total): 8 GB` |
| 6. Metal / Vulkan / OpenCL 计算 | ✅ **PASS（Metal + Vulkan + OpenCL 全部真实 compute 实测通过，2026-12-27 补测通过）** | Metal：枚举 2 设备含 **NVIDIA CMP 40HX (NVMTL over NVK)**，`compute 1024/1024`（[日志](Logs/CMP40HX-metal-compute-20261225-202653.log)）及 **4,194,304/4,194,304** 扩展 PASS（峰值 148.91W）。Vulkan（NVK）：原失败系裸 StorageBuffer 描述符在 NAK IR 中丢失数组偏移；改用物理地址 `PhysicalStorageBuffer`（BDA）后 **1024/1024、4,194,304/4,194,304、12s LCG 满载 262,144/262,144 逐位全过**（峰值 145.72W / 1950MHz / 利用率 99%）。OpenCL：经自编译 **CLVK + clspv** 跑在 NVK 上，枚举到 40HX 设备，OpenCL C 源码编译后 **1024/1024、4,194,304/4,194,304、12s LCG 262,144/262,144 逐位全过**（峰值 143.12W / 1935MHz / 98%）。完整日志、遥测曲线、源码与边界说明见 **[新证据报告](Docs/evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)**。注：系统原生 Apple `OpenCL.framework` 仍只列 CPU+核显，40HX OpenCL 通过 CLVK 库调用。 |
| 7. 显示输出 | ✅ 核显正常(**EFI 问题已修复**) | 本卡无显示接口;P630 以完整加速帧缓冲负责显示(2560×1440@60,Metal 3,动态 VRAM 1536MB),详见下文「BUG-P630-001」 |

### 4.2 设备匹配链(源码级结论)

| 门禁层 | 规则 | 1F0B 结果 |
|--------|------|-----------|
| IOKit 探针 | vendor `0x10DE` + class `0x03` | 命中 |
| install.sh 白名单(247 ID,615.78.08 提取) | 精确 ID | 不含 CMP SKU |
| install.sh 回退门禁 | `≥0x1E00` 即接受 | **放行** |
| NVIDIA 官方 supportedchips(570.153.02) | 官方支持表 | **列名 "NVIDIA CMP 40HX 1F0B"** |

结论:**无需任何身份伪造即可进入安装流程**;Subsystem ID 不参与任何匹配层。

## 五、EFI 文件说明(逐项)

### 5.1 config.plist 关键内容

| 位置 | 内容 | 说明 |
|------|------|------|
| DeviceProperties → `PciRoot(0x0)/Pci(0x1,0x1)/Pci(0x0,0x0)` | `model = "NVIDIA CMP 40HX"`(Data,15 字节) | 本项目核心注入;路径来自作者机器实测,其他机器必须按 [Docs/pci-path-verification.md](Docs/pci-path-verification.md) 复核 |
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
6. **CMP 40HX 路径复核**:按 [Docs/pci-path-verification.md](Docs/pci-path-verification.md) 在你的机器上确认 `model` 注入路径(每台机器插槽不同)。
7. **部署**:U 盘或 ESP 分区;首次启动建议接核显显示输出、verbose 观察进桌面。
8. **驱动层(可选,独立工程)**:NullMoth 驱动走 `/Library/Extensions + AuxKC`,与 OpenCore 注入无关;其安装与系统级要求(SIP/AMFI/boot-args)见其官方 README,**本项目未包含也未验证**。

## 七、使用限制(逐条)

1. 本包以"作者机器(Coffee Lake-S + Xeon E-2174G + PRIME Z370M-PLUS II;EFI v1.1-beta 之前为 E-2124G + Z370-F)"为参照;其他平台逐项评估,不可照搬。
2. `model` 注入路径必须按你自己的 IORegistry 复核。
3. 本包**不提供** NVIDIA 驱动;NullMoth 为独立第三方项目,其许可(PolyForm Noncommercial)与系统要求自行评估。
4. OpenCL 在 NullMoth 功能范围内,但 CMP 40HX 上尚未实测;支持程度取决于驱动初始化结果。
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
| **RM 设备门禁（真实）** | ✅ **`nvrm-diag-gate-status = 0 (NV_OK)`**；`passdone=2`、`stage=pass2-ok` | L4（[16 号计划 §10.5](Docs/research/16-RM-GATE-3B-PLAN.md)） |
| **GSP 固件加载 / GPU 初始化** | ✅ **`nvrm-diag-stage = pass2-ok`、`nvrm-autogo = up`、`NVRMDisplay` nub 已发布、`VRAM (Total): 8 GB`** | L4（[审计日志](Logs/CMP40HX-audit-20261225-164256.log)） |
| **L6 Metal（枚举 + compute）** | ✅ **Metal 2 设备：Intel UHD Graphics 630 + `NVIDIA CMP 40HX (NVMTL over NVIDIA CMP 40HX (NVK TU106-A))`，`command-queue-OK`；`NVAccel` active（`MetalPluginName=../../../Library/GPUBundles/NVMTLDriver`、`IOAccelRevision=2`）；compute 1024/1024 PASS** | L4（[审计 20:24](Logs/CMP40HX-audit-20261225-202443.log) · [compute 20:26](Logs/CMP40HX-metal-compute-20261225-202653.log)） |

## 八、兼容性说明

- **已验证可用**:Coffee Lake-S 平台 + Xeon + 核显显示 + CMP 40HX PCI 枚举(作者机器)。
- **理论兼容**:同代 Coffee Lake 台式平台,按第四节逐项对照后使用。
- **不适用**:AMD 平台、笔记本、较旧芯片组——未测试,不承诺。

## 九、已知问题(摘要)

1. ~~核显图形加速未生效(桌面帧率低)~~ —— **已修复并划归 EFI 层问题**:根因是 `-igfxvesa` 强制 VESA,2026-11-01 移除,2026-12-23 L4 复验通过(P630 Metal 3 / 1536MB 动态 VRAM / 2560×1440@60)。与 CMP 40HX 驱动/RM 无关。
2. 板载音频未适配(缺音频补丁组件)。
3. USB 为通用映射,未做板级端口定制。
4. ~~NullMoth 四件套在 11-28 后受系统 `invalid codeful` 签名政策拦截，RM/GSP 未测~~ —— **已全部打通**：全新 ID `com.cmp40hx.nvrm7` + 620.70.06 固件经 OC 注入完成真实 RM 门禁与 GSP-RM（L4/L5 PASS）；源码版 3.1 三件套经 AuxKC + 3.1 `GPUBundles` 打通 L6，**Metal 枚举 + compute 实测 PASS**（§23.8）。
5. ~~Vulkan / OpenCL 计算尚未单独实测~~ **2026-12-27 已实测全部 PASS**（Vulkan 物理地址 BDA 1024/1024、4M、12s LCG 逐位全过；OpenCL 经 CLVK+clspv 枚举到 40HX 并同样全量通过，见 [证据报告](Docs/evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)）；板载音频、USB 定制、睡眠仍 NOT TESTED；**PCIe 已可到 Gen2/Gen3 x16（v3.5，每次冷启动需 EFI 解锁 + root 调速，详见 §23.9）**，DP 限制仍待评估（[ROADMAP-PHASE2](Docs/ROADMAP-PHASE2.md)）。

完整记录见下文"Bug 记录"。

## 十、测试等级与结果

| 等级 | 内容 | 状态 |
|------|------|------|
| L1 静态检查 | plist 解析 / ocvalidate 零错误 / 语义审计 12 项 | ✅ 全部通过 |
| L2 自动化测试 | 工具自测 26 项(含故障注入) | ✅ 26/26 |
| L3 外部硬件证据 | Windows PCI 路径双证据 / NVIDIA 官方支持表 | ✅ 已归档 |
| L4 目标机实测 | 启动 ✅ / PCI 枚举 ✅ / 名称显示 ✅ / **核显加速 ✅(EFI 层已修复)** / **真实 RM 门禁 `NV_OK` ✅ / GSP-RM `pass2-ok` ✅ / `NVRMDisplay` + 8GB VRAM ✅** / **L6 Metal / Vulkan / OpenCL 计算 ✅（2026-12-27 全部实测通过，见 [证据](Docs/evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)）** / 音频 · USB · 睡眠 ❌ NOT TESTED | **L1–L7 通过**（计算三类 API 均已实测；其余未测项照实标注） |

**声明：Metal / Vulkan / OpenCL 计算均已于 2026-12-27 实测验证通过（边界见 [证据报告](Docs/evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)）；未验证项（平台音频/USB/睡眠）仍标 NOT TESTED。**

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
| 9 | OpenCL:上游功能范围包含,CMP 40HX 未实测——状态 NOT TESTED | 依据上游 README 修正(2026-11-01) |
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
| 桌面证据归档（2026-12-25 补） | [`Archive/CMP40HX-project-archive-20261225.zip`](Archive/CMP40HX-project-archive-20261225.zip)（6.7 MB）：12 份 config 快照结构化清空 + 日志/zip 内文本全量替换；原始字节与 zip 双重扫描 0 命中；说明见 [Archive/README.md](Archive/README.md) |
| **EFI v3.5 / Gen3 报告与证据（2026-12-26 补）** | `PlatformInfo->Generic` 四字段清空（`SystemSerialNumber`/`MLB`/`SystemUUID`/`ROM`）；`Docs/PCIe-Gen3/` 报告与证据去除本机用户名、家目录/工作区路径、主机名、ESP 卷标；`opencore-*.txt` 与含真实 SMBIOS 的 `config-*.plist` 备份**未上传**；上传前对两目录全树按真实 SMBIOS/主机名/用户名/路径做字节扫描 **0 命中**；说明见 [报告 §9](Docs/PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md) |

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
| BUG-CMP-002 | 高 | 无头计算未实测 | 驱动未安装 | 2026-12-25 Metal 1024/1024 PASS；2026-12-27 Vulkan（BDA）与 OpenCL（CLVK）均全量逐位实测 PASS（[证据](Docs/evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)） | **FIXED (Metal / Vulkan / OpenCL)** |
| BUG-CMP-004 | 低 | Subsystem 两种历史值(8B04/8804) | 记录不一致 | 双侧实测定案 0x8804 | RESOLVED |
| BUG-CMP-005 | 中 | OpenCL 支持未验证(上游功能范围包含) | 系统原生 OpenCL 走 CGL 渲染器列表，不含无头 40HX | 2026-12-27 改用 CLVK+clspv on NVK，OpenCL C 编译运行全量校验 PASS（[证据](Docs/evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)） | **VERIFIED (via CLVK)** |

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

第三方 kext 上游与许可:见 [NOTICE](NOTICE)。

## 十七、许可证

项目文件（源码、脚本、配置模板、文档、图片与自制二进制）：**CMP40HX 非商业署名许可 1.0**（[LICENSE](LICENSE)；源可用 source-available 许可，因含非商业限制，不属于 OSI 定义的开源许可）：

- **允许**：个人 / 研究 / 非商业使用；修改与二次开发；参考本项目思路、方法、架构与经验（含独立实现类似方案）。
- **要求**：公开分享、发布衍生作品或在个人宣传中引用时，须显著署名（项目名“CMP 40HX macOS / OpenCore EFI 适配工程” + [仓库链接](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI) + 如经修改注明“已修改”）；衍生作品须沿用本许可并保留声明。
- **禁止**：任何商业使用；未经书面许可在商业广告 / 推广 / 引流带货 / 包装 / 融资材料 / 商业案例中引用本项目名称、作者、截图、日志或结论；暗示合作、赞助、认证或背书。
- 随包分发的第三方 kext / 组件归其上游所有，适用各自许可（见 [NOTICE](NOTICE)），本许可不改变第三方许可。**禁止**：删除许可与来源声明后再分发。

**借鉴与署名**:本项目文档、脚本与自研代码欢迎在**非商业**范围内学习、借鉴、修改、二次发布（思路、方法参考不受限）;要求是在显著位置注明来源——附上本仓库链接(`https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI`)并注明"基于 CMP 40HX EFI 项目"，如经修改注明"已修改"。**商业使用、商业宣传/背书引用**须事先取得作者书面许可（见第十七节与 [LICENSE](LICENSE)）。

## 十八、免责声明

本项目仅供学习研究。Hackintosh 依 Apple EULA 属灰色领域,使用风险自负;作者不对任何硬件损坏、数据丢失或违反 EULA 的后果负责。本项目与 Apple、NVIDIA、ASUS 无任何关联。

---

## 十九、工具与脚本(全部可复用)

本次研究实际执行过的脚本与自研驱动骨架全部收录在 [`Tools/`](Tools/README.md),每个都标注了作用、运行环境、执行步骤与回滚方式。

| 文件 | 作用 | 环境 |
|---|---|---|
| [`Tools/CMP40HX-Metal-Skeleton/`](Tools/CMP40HX-Metal-Skeleton/) | 自研 IOKit 探针 kext(绕开 NVIDIA RM,读 PMC 寄存器判定 GPU 是否响应;源码已修至 v0.4.3) | macOS 编译 / OpenCore 加载 |
| [`Tools/CMP40HX-NVRM/`](Tools/CMP40HX-NVRM/) | **新增**:自研 stage1 NVRM kext 0.1.0 源码与构建脚本(发布 `PMC_ALIVE` + `GPU_ALIVE`) | macOS 编译 / OpenCore 加载 |
| [`Tools/CMP40HX-deploy-fix.command`](Tools/CMP40HX-deploy-fix.command) | **新增**:探针 0.4.3 部署(SHA256 + 关键字节校验 + bash 3.2 兼容) | macOS |
| [`Tools/CMP40HX-deploy-nvrm.command`](Tools/CMP40HX-deploy-nvrm.command) | **新增**:NVRM 0.1.0 幂等部署(自动备份 config、ad-hoc 重签、条目登记、备份权限修复) | macOS |
| [`Tools/CMP40HX-7layer-audit.command`](Tools/CMP40HX-7layer-audit.command) | **新增**:七层状态自动审查(`--last boot` 限定本次启动、双 verdict、probe_state 细分) | macOS |
| [`Tools/mac-03-export-local-config.command`](Tools/mac-03-export-local-config.command) | **新增**:从本机 ESP 导出脱敏 `config.plist` 到 `EFI-v1.2-LOCAL-VERIFIED/OC/` | macOS |
| [`Tools/mac-01-build.command`](Tools/mac-01-build.command) | 工具链检查 → 编译 → 产物校验(含 `__kmod_info` 断言) | macOS |
| [`Tools/mac-02-install-kext.command`](Tools/mac-02-install-kext.command) | 复制 kext 到 ESP,自动探测卷 + SHA256 校验 | macOS |
| [`Tools/mac-99-do-everything.command`](Tools/mac-99-do-everything.command) | 一键全流程:编译 → 复制 → 备份 config → 加条目 → 校验 → 双 ESP 同步 | macOS |
| [`Tools/mac-99-revert.command`](Tools/mac-99-revert.command) | 一键回滚(恢复 config 备份 + 删除 kext) | macOS |
| [`Tools/efi-switch.sh`](Tools/efi-switch.sh) | OpenCore 配置方案切换(status/switch/rollback/backup-efi/validate) | Windows Git Bash |
| [`Tools/CMP40HX-metal-compute-test.swift`](Tools/CMP40HX-metal-compute-test.swift) | **新增**:Metal compute 真实计算验证（runtime 编译 kernel、1024 线程 dispatch、回读 1024/1024） | macOS 26 / swift |
| [`Tools/CMP40HX-l6-auxkc-install.command`](Tools/CMP40HX-l6-auxkc-install.command) | **新增**:v3.0 L6 AuxKC 安装器（三件套 + 3.1 GPUBundles → AuxKC；含备份/回滚/校验） | macOS（sudo） |
| [`Tools/CMP40HX-gen3-pcie-tool.c`](Tools/CMP40HX-gen3-pcie-tool.c) / [`.command`](Tools/CMP40HX-gen3-pcie-tool.command) | **v3.5 新增**：PCIe 链路实时读回（`BUS_GET_INFO_V2`：`LCAP/LNKSTA/GEN_INFO`）与调速（`BUS_SET_PCIE_SPEED`）CLI：`status`（只读）/ `gen3`（2→3）/ `gen2` / `gen1` / `speed N…` | macOS（`xcrun clang`；调速需 root） |
| [`Tools/CMP40HX-install-gen3-efi.command`](Tools/CMP40HX-install-gen3-efi.command) | **v3.5 新增**：把 `40HXUNLK.EFI` 装为 OC `Misc->Tools` 条目（`RealPath=true`）、追加 `boot-args nvregdwords=…`、开 OC 文件日志；`install` / `rollback` / `status`（SHA 钉住上游 v3.1.5） | macOS（sudo） |
| [`Tools/nvrm-patch/0006-os-strtoul-registry-dword.patch`](Tools/nvrm-patch/0006-os-strtoul-registry-dword.patch) | **v3.5 新增**：给 NullMoth NVRM 补上真实 `os_strtoul`（让 `nvregdwords` 的 `RMPcieLinkSpeed=0x5` 不再被解析成 0）；见 [nvrm-patch/README](Tools/nvrm-patch/README.md) | 补丁（相对上游 `87e524ab`） |
| [`Tools/40hxGen3/`](Tools/40hxGen3/)（源码） · [DMG v0.1](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/toolbox-v0.1) | **v0.1 新增开源图形工具箱**：9 页签（Gen3 切换/自动、带宽、体检修复、温度风扇曲线、跨 GPU 渲染、主控面板、遥测日志悬浮窗、满载烤机） | macOS 15+（`bash build.sh` / `bash make-dmg.sh`，仅调速/守护需 root） |
| [`Tools/CMP40HX-install-l6-auxkc.command`](Tools/CMP40HX-install-l6-auxkc.command) | L6 AuxKC 安装脚本（U 盘版路径，12-25 实机安装所用） | macOS（sudo） |

**典型执行顺序**:

```bash
# macOS 端
bash mac-99-do-everything.command     # 编译 + 部署 + 校验(含备份)
# 重启后
bash ~/Desktop/CMP40HX-Metal-Skeleton/tests/verify-skeleton.sh
# 需要撤销时
bash mac-99-revert.command
```

详细的逐步操作见 [`Tools/CMP40HX-Metal-Skeleton/docs/MAC-OPERATIONS.md`](Tools/CMP40HX-Metal-Skeleton/docs/MAC-OPERATIONS.md)。

## 二十、实验日志(原始记录,已脱敏)

`Logs/` 下保留了本次研究的原始执行日志,仅移除用户名、卷标与本地路径,其余内容未做任何修改,便于复现与对照。

| 日志 | 内容 |
|---|---|
| [`Logs/2026-11-21-build.log`](Logs/2026-11-21-build.log) | macOS 26.7.2 + clang 21 编译探针 kext 的完整输出(含全部警告) |
| [`Logs/2026-11-21-deploy.log`](Logs/2026-11-21-deploy.log) | 一键部署全流程:编译 → `__kmod_info` 断言 → 复制 → 备份 → 写条目 → 双 ESP 同步 → 差异核对 |
| [`Logs/2026-11-21-verify.log`](Logs/2026-11-21-verify.log) | 重启后的取证输出(此份为"kext 未加载"的失败样本,可用于对照) |

配套分析文档:

- [`Docs/research/11-RM-GATE-CORRECTION.md`](Docs/research/11-RM-GATE-CORRECTION.md) — RM 门禁结论纠错(0xF = GPU_IS_LOST)
- [`Docs/research/12-PROBE-LOAD-10-PLANS.md`](Docs/research/12-PROBE-LOAD-10-PLANS.md) — 探针不加载的 10 方案裁决(10→5→2→1)
- [`Docs/research/13-PREBOOT-AUDIT.md`](Docs/research/13-PREBOOT-AUDIT.md) — 启动前风险审计(两轮,含 7 个必然失败级缺陷)
- [`Docs/research/14-RM-PATCH-100-ROUNDS-REVIEW.md`](Docs/research/14-RM-PATCH-100-ROUNDS-REVIEW.md) — RM 补丁 118 项审查(10 维度,13 处修复 + 2 误报纠正)
- [`Docs/research/15-BINARY-LEVEL-BUG-AUDIT.md`](Docs/research/15-BINARY-LEVEL-BUG-AUDIT.md) — **全项目 Bug 史汇总 + 二进制层取证(必读)**
- 专题研究(7 篇):[RM-DEVICE-ADMISSION](Docs/RM-DEVICE-ADMISSION.md) · [GSP-FIRMWARE-LOADING](Docs/GSP-FIRMWARE-LOADING.md) · [GPU-INITIALIZATION](Docs/GPU-INITIALIZATION.md) · [METAL-COMPUTE-SUPPORT](Docs/METAL-COMPUTE-SUPPORT.md) · [VULKAN-COMPUTE-SUPPORT](Docs/VULKAN-COMPUTE-SUPPORT.md) · [OPENCL-COMPUTE-SUPPORT](Docs/OPENCL-COMPUTE-SUPPORT.md) · [GPU-COMPUTE-VALIDATION](Docs/GPU-COMPUTE-VALIDATION.md)(九层验证总表)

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

**完整配置单**:[EFI-v1.2-LOCAL-VERIFIED-README.md](EFI-v1.2-LOCAL-VERIFIED-README.md) · **脱敏审计日志**:[Logs/CMP40HX-audit-20261223-205807.log](Logs/CMP40HX-audit-20261223-205807.log) · **SHA 清单**:[Checksums/CMP40HX-v1.2-LOCAL-20261223-files.sha256](Checksums/CMP40HX-v1.2-LOCAL-20261223-files.sha256)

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
- **未证实（2026-12-23 阶段结论）**:当时 NullMoth RM 准入、GSP 固件加载、GPU 初始化、Metal/Vulkan/OpenCL 计算均 NOT TESTED;`GPU_ALIVE` 不等于 RM 通过。**2026-12-25 后续已突破真实 RM 门禁与 GSP-RM（L4/L5 PASS），见 [§23.6](#236-2026-12-24--12-25-真实-rm-栈突破与-l4l5-pass)**；L6 计算仍 NOT TESTED。
- **下一步建议**:① H7 已实机确认（见 [二十三、3b 主线](#二十三3b-rm-设备门禁主线2026-12-23-启动)），以 `Tools/nvrm-patch/0001-headless-3d-skip-raster.patch` 为基础构建带 `setMemoryEnable(true)` 门禁前修复与 `__kmod_info` 段的 NullMoth NVRM；② 验证 OC 注入能否绕过 `invalid codeful kernel extension` 签名政策；③ 平台层遗留项(音频 / USB 映射 / Lilu 顺序 / OpenCore 来源)。

---

## 二十三、3b RM 设备门禁主线（2026-12-23 启动）

**完整实验计划与二进制取证**：[Docs/research/16-RM-GATE-3B-PLAN.md](Docs/research/16-RM-GATE-3B-PLAN.md) · **实验驱动**：[Tools/CMP40HX-NVRM/README.md](Tools/CMP40HX-NVRM/README.md)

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

审计日志：[Logs/CMP40HX-audit-20261223-221457.log](Logs/CMP40HX-audit-20261223-221457.log)。`com.cmp40hx.nvrm (0.3.0)` 加载并实例化，`-cmpprobedecode` 生效：

| 属性 | 实测值 | 含义 |
|---|---|---|
| `NVRM,decode-off-cmd` / `NVRM,decode-restored-cmd` | `4` / `6` | 内存解码 bit1 已清并恢复 |
| `NVRM,decode-off-pmc0` / `decode-off-pmc42` | `0xFFFFFFFF` / `0xFFFFFFFF` | 解码关闭 → BAR0 读全 F |
| `NVRM,decode-restored-pmc0` / `decode-restored-pmc42` | `0x165F0001` / `0x166A0000` | 解码恢复 → PMC 立即复活 |
| `NVRM,decode-off-explains-allF` | **`Yes`** | **H7 由 L3 升为 L4 实机证据** |

这直接坐实 `rm_is_supported_device()` 读到全 F 的路径是「解码未开导致 BAR 读全 F」，而非卡掉线；`0001-headless-3d-skip-raster.patch` 中 `nvrmLogPmcRegisters()` 在门禁前 `setMemoryEnable(true)` 的修复点命中根因。

**修复版构建起点（22:43）**：基于上游 `87e524ab` + `open-gpu-kernel-modules 620.70.06`，应用 `0001-headless-3d-skip-raster.patch` 与 `0002-oc-kmod-info.patch`（替换 clang 21 下不生成段的 `KMOD_EXPLICIT_DECL`，显式 `__DATA,__kmod_info` 196B + `_kmod_info`），并改用**全新等长 bundle ID `com.cmp40hx.nvrm7`**（Info.plist + `__kmod_info.name`）。早期把注入失败归因于 `com.nullmoth.NVRM` bundle ID 冲突，已在 23:05 换全新 ID 后仍不加载中被证伪；真正根因见 §23.6。完整补丁链与构建步骤见 [Tools/nvrm-patch/README.md](Tools/nvrm-patch/README.md)。

实验开关统一由 `Tools/CMP40HX-disp-test.command` 管理（`decode on/off`、`disp on/off`、`clear`、`status`；SIP 全开时自动改 ESP `config.plist` 的 boot-args，无需关 SIP；重启后 ESP 若卸载需管理员密码重新挂载）。`-cmpprobedecode` 已于 22:21 清除。详见 [16 号计划](Docs/research/16-RM-GATE-3B-PLAN.md)。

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

最终补丁链 `0001`–`0005` 零 fuzz 可复现构建树（RM 1121/1121、KMS 225/225、链接 0 warnings）；稳定自研基线 `com.cmp40hx.nvrm (0.4.0)` 备份在 U 盘 `EFI-stable`，一键恢复 `Tools/CMP40HX-restore-efi-from-usb.command`。证据：[16 号计划 §10.3–10.9](Docs/research/16-RM-GATE-3B-PLAN.md) · [审计日志 16:42](Logs/CMP40HX-audit-20261225-164256.log) · [Tools/nvrm-patch/README.md](Tools/nvrm-patch/README.md)。**边界**：L6 Metal/Vulkan/OpenCL 计算仍 NOT TESTED，待同版本 `NVAccel` / `NVRMFB` / `NVRMAGDC` 与 `NVMTLDriver.bundle` 用户态（v3.1 素材已备齐）。

### 23.7 EFI v2.0 正式版（RM 门禁与 GSP 正式解完，2026-12-25）

将 12-25 16:42 实机通过的 EFI 树（L6 三件套部署前的稳定版）固化为正式版 **v2.0**，与旧版本并列发布：

- 目录：[EFI-v2.0-RM-GSP-VERIFIED](EFI-v2.0-RM-GSP-VERIFIED) · 打包：[EFI-v2.0-RM-GSP-VERIFIED.zip](EFI-v2.0-RM-GSP-VERIFIED.zip) · [版本说明](EFI-v2.0-RM-GSP-VERIFIED-README.md) · [116 项 SHA-256 清单](Checksums/CMP40HX-v2.0-20261225-files.sha256)
- **正式结论**：RM 设备门禁 `NV_OK`（`nvrm-diag-gate-status = 0`）+ GSP 固件加载 `pass2-ok` + GPU 初始化 `NVRMDisplay` / `VRAM 8 GB`，无 panic；L6 计算 NOT TESTED 且未包含在本版本
- `NVRM.kext` = `com.cmp40hx.nvrm7`（`e2c7a02f…`），`Kernel>Add` 10 项，`boot-args` 无实验开关，`Target=3`
- 依赖 `/Library/NullMoth/nvfw/nvidia/620.70.06/` 同版本 GSP 固件（`gsp_tu10x.bin` `92af243e…`）
- 隐私口径：`PlatformInfo` 身份字段全清、`DeviceProperties` 仅留 CMP 40HX 节点（`PciRoot(0x0)/Pci(0x1,0x0)/Pci(0x0,0x0)`，对应当前 PRIME Z370M-PLUS II 主板）

### 23.8 L6 Metal 打通与 EFI v3.0（第一阶段收尾，2026-12-25）

![系统信息 · 图形卡/显示器](Docs/images/v3.0-system-info-metal4.png)
![系统信息 · PCI](Docs/images/v3.0-system-info-pci.png)

**结果（2026-12-25 20:24）**：L1–L7 全 PASS。Metal 枚举 2 设备——`Intel(R) UHD Graphics 630` 与 **`NVIDIA CMP 40HX (NVMTL over NVIDIA CMP 40HX (NVK TU106-A))`**（`command-queue-OK`）；`NVAccel` 已 registered/matched/active（`MetalPluginName=../../../Library/GPUBundles/NVMTLDriver`、`IOAccelRevision=2`、`NVAccelEnabledFrom=start`）；Metal compute 实测（runtime 编译 kernel、1024 线程、回读）**1024/1024 PASS**、`commandBuffer status=4`。系统信息显示 `VRAM (Total): 8 GB`、`Metal 支持: Metal 4`、`x16 @ 2.5 GT/s`。证据：[审计日志](Logs/CMP40HX-audit-20261225-202443.log) · [compute 日志](Logs/CMP40HX-metal-compute-20261225-202653.log) · [v3.0 说明](EFI-v3.0-METAL-VERIFIED-README.md) · [全部曲折与思路](Docs/research/17-L6-METAL-JOURNEY.md)。

**怎么打通的（关键 7 步）**：

| 步骤 | 卡点 | 结论 / 解法 |
|---|---|---|
| 1 | v3.1 预编译三件套经 OC 注入提示 `Invalid Parameter` | 先怀疑 Mach-O 头/重定位 → 改「原版布局只改 ID」仍失败 |
| 2 | 文件日志只有 3 行 OCAK | 发现 ESP `OpenCore.efi` 是 RELEASE（无 OCAK 调试串）；换官方 1.0.8 DEBUG 后拿到原文：`Vtable patching failed for com.cmp40hx.NVAccel/NVRMFB/NVRMAGDC` |
| 3 | 重编源码（clang 21、显式 `__DATA,__kmod_info`）仍 vtable 失败 | OC prelink 的 `InternalPatchByVtables` 在 Boot KC 找不到 `IOAcceleratorFamily2` / `IOGraphicsFamily` / `AppleGraphicsDeviceControl` 的完整 vtable → **必须走 AuxKC** |
| 4 | `/Library/KernelCollections` 写不进；SIP 看似改不动 | `CsrActiveConfig` 不在 OC schema；`NVRAM->Add` 被 `ignored, exists` → 把 `csr-active-config` 加入 `NVRAM->Delete`，重启得 `0x0A43`（Custom Configuration） |
| 5 | AuxKC 混进旧 `com.nullmoth.NVRM` 2.6.5 | 它在 `/Library/Extensions` 与 `nvrm7` 抢设备 → 移入备份，改用 `kmutil create -n aux --repository /Library/Extensions` 重建（AuxKC `db615456…`，含 3 个 `com.cmp40hx.*` + HighPoint） |
| 6 | 4 kext 全加载、L4/L5 PASS，但 Metal 仍只有 Intel | `NVAccel::start()` 要 `nvaccel=1`、`NVRMNVDAFramebuffer::start()` 要 `nvfb=1`（boot-loop guard，源码级）→ `boot-args` 追加 |
| 7 | MetalPluginName 一度被扣住 | NVAccel 对 headless 卡先扣住 `MetalPluginName`，确认「本卡无显示 + 其他 GPU 已点亮」后约数秒（最晚 60+settle 160 s）回填；等 1–3 分钟即出现设备 |

**EFI v3.0 发布物**：
- 目录 [EFI-v3.0-METAL-VERIFIED](EFI-v3.0-METAL-VERIFIED) · zip [EFI-v3.0-METAL-VERIFIED.zip](EFI-v3.0-METAL-VERIFIED.zip) · 说明 [EFI-v3.0-METAL-VERIFIED-README.md](EFI-v3.0-METAL-VERIFIED-README.md) · [校验清单](Checksums/CMP40HX-v3.0-20261225-files.sha256)
- 相对 v2.0 变更：`boot-args` 追加 `nvaccel=1 nvfb=1`；`L6/Kexts/` 附源码版三件套（`36e4457c…` / `848de9d2…` / `60504ca4…`）；`L6/install-l6-auxkc.command`（install/rollback/status）；Metal 用户态 `CMP40HX-L6-GPUBundles-3.1.tar.gz` 作为 Release 资产；`Kernel>Add` 仍 10 项、`NVRM.kext` 不变（`e2c7a02f…`）
- 桌面工作底稿归档（已脱敏）：[`Archive/CMP40HX-project-archive-20261225.zip`](Archive/CMP40HX-project-archive-20261225.zip)（9.5 MB 内容 / 129 文件；规则与未纳入清单见 [Archive/README.md](Archive/README.md)）

**项目阶段性收尾 & 第二阶段企划**：
- 第一阶段（设备识别 → 真实 RM 门禁 → GSP → GPU 初始化 → Metal 计算）**以 L1–L7 全 PASS 收尾**。未单独验证项照实保留：Vulkan / OpenCL 计算、板载音频、USB 定制、睡眠。
- 第二阶段：[Docs/ROADMAP-PHASE2.md](Docs/ROADMAP-PHASE2.md) —— **A. 尝试解锁 PCIe Gen2/Gen3 链路速率**（现状 x16 @ 2.5 GT/s；先做 BIOS/GPU-Z/lspci/vBIOS Capability 只读普查，再评估 UEFI 写 Link Control 2；vBIOS 刷写为高风险后备）；**B. 评估解除 DP 接口/显示限制**（先 PCB 实物勘查与 vBIOS DCB 只读解析，再 `debug.nvrmfb_agdc=1` 驱动侧小步实验；无物理焊盘则明确不可行）。

### 23.9 PCIe Gen2/Gen3 x16 解锁与 EFI v3.5（2026-12-26）

**结果（2026-12-26 07:43–07:55，L4 实机）**：冷启动 → OpenCore 选择器选 **`CMP40HX Gen3 Unlock (EFI)`** → macOS 内以管理员下发 `SET_PCIE_SPEED(2)` → `(3)`：

| 阶段 | `LCAP` | `LNKSTA`（实时） | `genInfo` | 结论 |
|---|---|---|---|---|
| EFI 解锁后 / 调速前 | `0x00453d03`（max Gen3 x16） | `0x11010140`（Gen1 x16） | `0x00002000`（cap=Gen3 cur=Gen1） | RM 已承认 Gen3 能力 |
| root `SET_PCIE_SPEED(2)` 后 | `0x00453d03` | `0x11020140`（**Gen2 x16** · 5.0 GT/s） | `0x00012000`（cap=Gen3 cur=Gen2） | 中间档 Gen2 达成 |
| **root `SET_PCIE_SPEED(3)` 后** | **`0x00454d03`** | **`0x11030140`（Gen3 x16 · 8.0 GT/s）** | **`0x00022000`（cap=Gen3 cur=Gen3）** | **Gen3 达成** |

- **Gen3 下 Metal compute PASS（1024/1024）**（`device: NVIDIA CMP 40HX (NVMTL over NVIDIA CMP 40HX (NVK TU106-A))`，`p[0],p[10],p[1023]=7,37,3076`），算后、空闲后链路保持 `LNKSTA=0x11030140`。
- 权限：非 root 调 `SET_PCIE_SPEED` → `0x1b NV_ERR_INSUFFICIENT_PERMISSIONS`；root 才可调速。
- **证据**：[实测报告 + 证据索引](Docs/PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md)；原始文件在 [`Docs/PCIe-Gen3/evidence/`](Docs/PCIe-Gen3/evidence)（`L0000004.LOG`：`CMPUNLOCKER-GEN3: RESULT Ok(()) LCAP=00453d03 LCAP2=0000000e VSEC=00001801 gpu_tls=true port_tls=true`；`outputs/gen3-root-run.txt`：`SET_PCIE_SPEED(2)=0x0`、`(3)=0x0`、`after LNKSTA=0x11030140`；`outputs/metal-compute-and-link.txt`：`compute readback: PASS (1024/1024)`；`build/build-and-verify.txt`：可复现性 + 新 NVRM 校验）。
- **发布物**：[EFI v3.5 说明](EFI-v3.5-GEN2-GEN3-VERIFIED-README.md) · [目录](EFI-v3.5-GEN2-GEN3-VERIFIED) · [zip](EFI-v3.5-GEN2-GEN3-VERIFIED.zip) · [校验](Checksums/CMP40HX-v3.5-20261226-files.sha256) · GitHub Release **v3.5**。

**原理（三步，缺一不可）**

1. **Pre-driver（EFI，每次冷启动重做，不写 OTP）**：`40HXUNLK.EFI`（Cyridd/cmpunlocker v3.1.5 FULL，SHA-256 `43fd2722…`）以 Booter payload 置 `DEBUGCTRL=0x20` + `FUSECTRL=CMD_SENSE_CTRL` 使 Row0/1 重新感知，`EN_SW_OVERRIDE=1`，把三道 Gen3 禁用熔丝 shadow（`OPT_DISABLE_GEN3_SPEED 0x021250`、`OPT_PCIE_BOOT_GEN23_DISABLE 0x02157c`、`OPT_PCIE_BOOT_GEN3_DISABLE 0x021580`）写 0，应用 Gen3 XVE / XP_PL / XP3G 策略、`LnkCtl2.TLS=3`，关闭 PLM gate（含 `FLOORSWEEP_PLM`）；`FUSEWDATA=0`，无 OTP 写入；工具自检输出 `CMPUNLOCKER-GEN3: RESULT Ok(()) … gpu_tls=true port_tls=true`。
2. **Runtime 注册表许可（NVRM 启动时）**：`boot-args` 带 `nvregdwords=EnablePCIeGen3=1;RMPcieLinkSpeed=0x5`；NVRM `rm_parse_option_string` 写入 RM 注册表：`RMPcieLinkSpeed` bits[1:0] = Gen2 许可、bits[3:2] = Gen3 许可，`0x5` = 两档都许可 → RM 不再把 `LnkCap` 钳回 Gen2。**需要本版 NVRM 的 `os_strtoul` 真实实现**，否则 `0x5` 被解析为 0。
3. **Runtime 调速（macOS 内，root）**：经 `NVAccel`/`NVRM` user client 的 `SEL_ESC` 转发 `NV_ESC_RM_CONTROL`：`NV2080_CTRL_CMD_BUS_SET_PCIE_SPEED (0x20801805)` 依次请求 `2`、`3`；`NV2080_CTRL_CMD_BUS_GET_INFO_V2 (0x20801823)` 索引 `0x03/0x07/0x2D` 读 `LCAP/LNKSTA/GEN_INFO`。解码（与 `rm_wire.go` 一致）：`LNKSTA` 的 `(>>16)&0xF`=当前代、`(>>20)&0x3F`=当前宽度；`genInfo` 的 cap=`(>>12)&0xF+1`、cur=`(>>16)&0xF+1`、gpu=`(>>20)&0xF+1`（**非当前速度**）、bit24=`speedChangesDisabled`。

**两处关键修复（没有它们 Gen3 起不来）**

| # | 失败现象 | 根因（源码/反汇编级） | 修复 |
|---|---|---|---|
| ① | 选 `CMP40HX Gen3 Unlock (EFI)` 后无输出 / 报错回到选择器；`EFI/40HX/LOGS` 为空 | OC 1.0.8：`Misc->Tools` 条目 `RealPath=false` → `OcStorageGetInfo` 返回只有 DevicePath 协议的 `DummyStorageHandle`，`InternalLoadBootEntry` 把它当 `LoadedImage.DeviceHandle`；`40HXUNLK` 写日志打不开 SimpleFileSystem → `LOG_FAILED` | 条目改 **`RealPath=true`**（`Tools/CMP40HX-install-gen3-efi.command` 已同步并断言）；开 OC 日志 `Debug.Target=67`、`DisplayLevel=0x80000042` |
| ② | EFI 解锁成功但 RM `LCAP=0x00453d02 (Gen2)`、`genInfo cap=Gen2`；root `SET_PCIE_SPEED(2)=0x0`（真到 Gen2 x16）、`SET_PCIE_SPEED(3)=0x56 NV_ERR_NOT_SUPPORTED` | 部署的 NVRM（旧 SHA `e2c7a02f…`）`_os_strtoul` 是弱桩固定 `return 0`；`rm_parse_option_string` 对每个值调 `os_strtoul(value,NULL,0)` → `1` 与 `0x5` 都变 0 → `RMPcieLinkSpeed=0` → RM 钳 Gen2 | `nv_xnu_stubs.cpp` 实现真实 `os_strtoul`（base 0/8/10/16、`0x` 前缀），补丁 `0006`；重建 + ad-hoc 签名 → **NVRM SHA-256 `2dca2511…`**（17,357,984 B，UUID `8980B7D8-…`）。可复现性：未改源码重建签名与旧 `e2c7a02f…` 逐字节一致 |

**利弊**

- **利**：PCIe 链路 2.5 → 8.0 GT/s（Gen1 → Gen3 x16）真实生效，突破矿卡 vBIOS/UEFI 默认低速训练；Gen2 x16 中间档同样可用；Gen3 下 Metal 计算实测通过；**不刷 vBIOS、不写 OTP**（熔丝 shadow 易失，重启即恢复，风险可控、可回退）；工具只读部分无需 root，`gen1/gen2/gen3` 可随时互切验证实时性；两处修复都有源码/反汇编与可复现证据。
- **弊 / 限制**：**易失**——每次完全关机后必须重新走一次 EFI 选择器（`CMP40HX Gen3 Unlock (EFI)`）+ 进入 macOS 后管理员调速，尚未做自动 LaunchDaemon；`SET_PCIE_SPEED` **必须 root**（否则 `0x1b`）；依赖第三方 `40HXUNLK.EFI`（上游 v3.1.5，注意版本/SHA 对齐）与自行签名 NVRM；`system_profiler`/`ioreg` 仍显示开机缓存 2.5 GT/s，易误判；未做 Gen3 带宽量化、Vulkan/OpenCL Gen3 实测、睡眠行为；只在本机一平台验证；操作熔丝/策略寄存器属非官方研究用途，风险自负。
- **未随仓库发布**：图形化（GUI）工具暂不随仓库/发行上传；本版只发布 CLI 工具、EFI v3.5、报告与证据。

**思路与如何实现**

1. 沿 [ROADMAP-PHASE2](Docs/ROADMAP-PHASE2.md) A 项：先用 `ioreg` 看硬件 `IOPCIExpressLinkCapabilities=0x00453d03`（硬件本来支持 Gen3），排除 vBIOS 能力上限 → 瓶颈在「开机阶段策略 + RM 许可」。
2. 借用 Cyridd/cmpunlocker 的 4-gate 熔丝 shadow 解锁方案做 EFI 阶段；第一轮失败后读 OC 1.0.8 源码定位 `RealPath` 语义（工具拿到 dummy storage handle → `LOG_FAILED`），修好并开 OC 文件日志。
3. 第二轮 EFI 成功但 RM 仍报 Gen2：用 `ioreg`（IOPCI cap=Gen3）+ RM `genInfo cap=Gen2` 对照 → 怀疑 RM 注册表许可未生效；反汇编已部署 NVRM 发现 `_os_strtoul` 为 return-0 弱桩 → 在 `nv_xnu_stubs.cpp` 实现真实 `os_strtoul`，以「未改源码重建 = 旧 SHA」证明构建树与工具链一致，打入 `0006` 重建签名 → 第三轮冷启动 Gen3 达成；再以 `gen1/gen2/gen3` 单步、空闲复核、Gen3 下 Metal compute 交叉验证。
4. 工具侧（`Tools/CMP40HX-gen3-pcie-tool.c`）用 IOKit `IOConnectCallMethod(SEL_ESC→SEL_BINDFD)` 直连 `NVAccel`/`NVRM` user client：`NV_ESC_RM_ALLOC` 建 `NV01_ROOT_CLIENT` → `GPU_ATTACH_IDS`/`GET_ATTACHED_IDS`/`GET_ID_INFO` → `NV01_DEVICE_0` / `NV20_SUBDEVICE_0` → `BUS_GET_INFO_V2` 读 / `BUS_SET_PCIE_SPEED` 写（对 `0x56/0x53/0x0c/0x5e` 最多重试 15 次）；`CMP40HX-install-gen3-efi.command` 幂等写入 OC 条目（`RealPath=true`）、追加 `nvregdwords` 到 `boot-args`、开文件日志，并用 ocvalidate 校验（可选）。

**借用的项目与感谢声明**

| 项目 / 作者 | 用到的部分 | 说明 |
|---|---|---|
| [Cyridd/cmpunlocker](https://github.com/Cyridd/cmpunlocker) v3.1.5 | **`40HXUNLK.EFI`（FULL EFI 变体）**、4-gate 熔丝 shadow 解锁原理、`RMPcieLinkSpeed` 语义、RM 调速 ABI / 字段解码（`rm_wire.go`） | 本仓库不含其源码；`40HXUNLK.EFI` 按上游原样（SHA `43fd2722…`，由安装脚本从上游 Release 下载或随 EFI v3.5 分发），遵循其上游许可与署名 |
| [NullMoth/nvidia-macos-driver](https://github.com/nullmoth/nvidia-macos-driver) @ `87e524ab` | NVRM 源码与 620.70.06 RM/GSP 栈；补丁 0001–0005 + 本版 `0006` | 遵循 PolyForm Noncommercial 等上游许可 |
| [NVIDIA/open-gpu-kernel-modules](https://github.com/NVIDIA/open-gpu-kernel-modules) 620.70.06 | RM 源码（`rmapi_utils.c`/`osapi.c`/`registry.c` 等）核对 `nvregdwords` 解析、`os_strtoul` 调用链与错误码 | NVIDIA 开源许可 |
| [Acidanthera/OpenCorePkg](https://github.com/acidanthera/OpenCorePkg) 1.0.8 及 kext 生态 | OpenCore 引导器 / `ocvalidate`；源码核对 `RealPath`/`OcStorageGetInfo`；Lilu/VirtualSMC/WhateverGreen 等 kext | BSD-3-Clause 等各自许可（见 [NOTICE](NOTICE)） |

**感谢**：Cyridd 的 cmp unlocker 公开了完整的 4-gate 解锁与 RM 调速链路，是本工作能落地实机的关键；NullMoth 的驱动工程与 620.70.06 栈让 CMP 40HX 在 macOS 上有了真实 RM/GSP/Metal；Acidanthera 的 OpenCore 与 kext 生态、以及所有上游开源作者是本项目的基础。也感谢本项目 v1.0–v3.0 阶段留下的审计、补丁链与 L6 路线。

---

---

<a id="toolbox-v0-1"></a>
## 二十四、40hxGen3 图形界面工具箱（macOS，v0.1）

面向本仓库 EFI v3.5 + 修复版 NVRM（`com.cmp40hx.nvrm7`）+ CMP 40HX 组合的 macOS 原生 SwiftUI 工具箱。**源码完全开源**：[`Tools/40hxGen3/`](Tools/40hxGen3/)。

- **成品下载（DMG 安装包）**：[GitHub Releases · `toolbox-v0.1`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/toolbox-v0.1) → 下载 **`40hxGen3-v0.1.dmg`**（附 `.sha256` 校验文件）。
- **版本与运行环境**：应用版本 **v0.1**（Bundle ID `com.cmp40hx.gen3switch`），`x86_64`、macOS 15+（作者在 macOS 26.7.2 实测），SwiftUI + C helper，ad-hoc 签名，不依赖 Xcode 工程。
- **许可与边界**：遵循本仓库 [`LICENSE`](LICENSE)（CMP40HX-NCAL-1.0）。界面与代码均不使用任何第三方硬件工具品牌名称；所有读数来自驱动/固件真实返回，不做假读数、假滑块。硬件锁死的功能（频率偏移、电压、功耗墙写入、强制 P-State 等）经实测确认无效后**直接从界面删除**，不展示不可用控件。

### 24.1 功能总览（九个页签）

| 页签 | 主要功能 | 是否需要管理员权限 |
|---|---|---|
| **Gen2 → Gen3 切换** | 实时读取 `LNKSTA / LCAP / GEN_INFO`；一键 2→3、仅 Gen2、回落 Gen1；四步状态卡、导出报告 | 读取免密码；调速需 root |
| **开机自动 Gen3** | 安装/卸载 `com.cmp40hx.gen3auto` LaunchDaemon，开机后自动下发 Gen3 并记录日志；查看最近自动调速结果 | 安装/卸载需 root |
| **带宽基准** | Metal blit 256MiB×5 测量 H2D / D2H / D2D 带宽（实测 Gen1≈3.2、Gen2≈6.4、Gen3≈11 GB/s） | 免密码 |
| **环境体检** | 7 项只读检查（NVRM 加载与 SHA、40HXUNLK、OC `RealPath`、boot-args 许可、日志位、本次启动解锁日志）；一键备份修复 `config.plist` | 挂载/修复 ESP 需 root |
| **温度与风扇** | 实时温度（°C）、转速 RPM、level%/PWM%、GPU 利用率；手动转速滑块、温度保护阈值；**可拖拽多点风扇曲线**（线性/阶梯插值、4 组预设） | 读取免密码；手动/曲线首次启动守护一次授权，之后免密码 |
| **40HX 专属渲染** | 40HX 渲染到 `IOSurface` 共享纹理 → 核显采样上屏（内嵌预览/独立大窗口、1–5 档负载）；跨 GPU 像素一致性自检；添加指定 `.app`/程序并以自定义环境变量启动、观察 40HX 负载 | 免密码（不注入第三方进程） |
| **显卡主控面板** | P1–P5 配置档保存/切换/启动自动应用；核心与显存频率圆盘仪表；Auto / Manual / Curve 风扇切换与滑块；实时功耗/温度/占用/P-State/链路监控 | 风扇手动/曲线同上 |
| **硬件监控与日志** | 6 通道历史曲线叠加；RUSD 轮询间隔（100ms–1s）设置；CSV 硬件日志；免屏幕录制权限的 PNG 监控快照；**置顶悬浮监控窗**（透明度、紧凑、鼠标穿透锁定、位置记忆） | 免密码 |
| **满载烤机与基准** | 3 种光线步进场景（熔岩环体 / 分形结构 / 熔岩隧道）、负载档位 1–5、极限无同步满载 / 平稳限帧、定时停止并生成 PASS/FAIL 稳定性报告；复用 PCIe 带宽基准 | 免密码 |

全局特性：窗口顶部横幅在任意页签常驻显示实时温度与风扇转速；内置 Carbon 全局热键；界面与导出文件均不含第三方工具品牌字样。

**界面截图**（本机真实窗口截取，已脱敏）：

| Gen2 → Gen3 切换 | 温度、风扇与自定义曲线 |
|---|---|
| ![切换页](Docs/images/toolbox-v0.1/01-switch-gen3.png) | ![温度与风扇](Docs/images/toolbox-v0.1/02-temp-fan-curve.png) |
| **显卡主控面板** | **满载烤机与基准** |
| ![显卡主控面板](Docs/images/toolbox-v0.1/03-control-panel.png) | ![满载烤机](Docs/images/toolbox-v0.1/04-gpu-burn.png) |

### 24.2 使用教程

#### A. 安装 DMG
1. 从 [Release `toolbox-v0.1`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/toolbox-v0.1) 下载 `40hxGen3-v0.1.dmg`，双击挂载。
2. 把 `40hxGen3.app` 拖入窗口中的 **Applications** 文件夹。
3. 首次打开若提示「无法验证开发者」：右键应用图标 → **打开** → 再点一次**打开**（或到「系统设置 → 隐私与安全性」点「仍要打开」）。原因：这是 ad-hoc 本地签名，未做 Apple 公证；可完全信任源码的话也可自行 `bash build.sh` 从源码构建。
4. 校验下载完整性（可选）：`shasum -a 256 -c 40hxGen3-v0.1.dmg.sha256`。

#### B. 开始前的前置条件
- 已使用本仓库 **EFI v3.5**（或同等配置：`40HXUNLK.EFI` 在 OC `Misc → Tools` 且 `RealPath=true`、NVRM 为带 `os_strtoul` 修复的 `com.cmp40hx.nvrm7`）。
- **每次完全冷启动**都须先在 OpenCore 选择器运行 `CMP40HX Gen3 Unlock (EFI)`（熔丝 shadow 掉电/重启即失效）。未跑 EFI 解锁时，调速通常只能到 Gen1/Gen2，工具四步状态卡会直接指出卡在哪一步。

#### C. 常用操作流程
- **手动解锁 Gen3**：进入「Gen2 → Gen3 切换」→ 点「重新下发：Gen2 → Gen3（管理员）」→ 输入密码 → 看到 `LNKSTA=0x1103xxxx · Gen3 x16` 与绿色四步 PASS 即成。
- **免手动开机自动 Gen3**：切到「开机自动 Gen3」→ 安装 LaunchDaemon → 以后每次冷启动（仍需先在 OC 跑 EFI 解锁）进入系统会自动下发调速；可在该页查看日志。
- **手动风扇与自定义曲线**：「温度与风扇」页 → 点「开启手动控制…」并输入一次管理员密码 → 之后拖滑块松手立即生效，**不再弹密码**。想按温度自动调速：直接在曲线图上拖动圆点（或点「加点/减点」与预设）→ 点「应用这条风扇曲线」。保护温度默认 85°C，达到阈值或 App 崩溃停租超过 22 秒都会自动恢复 VBIOS 默认风扇策略。
- **监控悬浮窗与快捷键**：任何界面下按快捷键即可全局触发（无需先切到本应用，无需辅助功能授权）：

| 快捷键 | 功能 |
|---|---|
| `⌃⌥⌘ H`（Control+Option+Command+H） | 打开/关闭置顶悬浮监控窗 |
| `⌃⌥⌘ 1` ~ `⌃⌥⌘ 5` | 应用 P1–P5 配置档（P1 静音曲线、P2 均衡曲线、P3 手动 60%、P4 激进散热、P5 自动） |
| `⌃⌥⌘ B` | 开始 / 停止 GPU 满载烤机（停止时自动生成 PASS/FAIL 报告） |
| `⌃⌥⌘ L` | 开始 / 停止 CSV 硬件遥测记录 |
| `⌃⌥⌘ S` | 导出一张 PNG 硬件监控报告（直接绘图生成，无需屏幕录制权限） |

CSV 与 PNG 默认保存在 `~/CMP40HX-Logs/`（「硬件监控与日志」页可自选目录并在 Finder 中定位）。
- **关于「指定程序完全用 40HX 渲染」**：macOS 桌面合成由核显完成且 SIP 禁止注入第三方闭源进程，系统没有公开 API 强制任意第三方 App 改用无头 40HX。因此本工具提供两条真实路径：① 内置跨 GPU 渲染视窗（40HX 100% 渲染 + 核显采样上屏，代码可直接借用到自研 Metal 程序）；② 添加目标程序并支持自定义环境变量启动，同时实时显示 40HX GPU 利用率帮你核实它有没有真的用上 40HX。

### 24.3 如何实现（架构与底层 ABI）

整体结构：SwiftUI 界面（`SwitchViewModel` 集中状态）→ 进程内 Swift IOKit 会话 / 内置 C helper（root 或普通权限）→ `IOServiceOpen("NVAccel" / "NVRM")` → `SEL_ESC` 透传 RM ioctl → GSP/RM 固件。

1. **IOKit 用户客户端通道与 RM 对象模型**（`RMBridge.swift`、`cmp40hx-gen3-helper.c`）
   - 优先匹配 `NVAccel`（`IOServiceOpen` type = `0x4E560000 | t`），失败回退 `NVRM`（type = `t`）；`t=0` 控制连接、`t=1` 设备连接。
   - 每个连接打开后 `open("/dev/null")` 得到 fd，用 `SEL_BINDFD=3` 绑定；后续通过 `SEL_ESC=1` 发送 `NV_ESC_RM_ALLOC (0x2B)` / `NV_ESC_RM_CONTROL (0x2A)` / `NV_ESC_RM_FREE (0x29)`。
   - 依次分配 `NV01_ROOT_CLIENT (0x41)` → 附挂 GPU（`0x215`/`0x201`/`0x202` 获取 PCI 位置与 deviceInstance）→ `NV01_DEVICE_0 (0x80)` → `NV20_SUBDEVICE_0 (0x2080)`，在其句柄上做 `rm_ctrl`。
   - 链路查询 `NV2080_CTRL_CMD_BUS_GET_INFO_V2 = 0x20801823`（索引 `0x03` LCAP、`0x07` LNKSTA、`0x2D` genInfo）；调速 `BUS_SET_PCIE_SPEED = 0x20801805`。**调速必须 root**：非 root 返回 `0x1b`；Gen2→Gen3 按 `(2)` 训练再 `(3)` 顺序下发。
   - `genInfo` 里的 `gpu=` 不是当前速度，判据只看 `(LNKSTA >> 16) & 0xF`（代）与 `(LNKSTA >> 20) & 0x3F`（宽）。

2. **实时遥测：RUSD 共享内存直读（免 root）**（`RUSDBridge.swift`，字段偏移由 620.70.06 官方 `cl00de.h` 编译器导出到 `RUSDOffsets.h`）
   - 在 subdevice 上分配 class `0xde`（`RM_USER_SHARED_DATA`）对象，`NV00DE_ALLOC_PARAMETERS.polledDataMask = 0x7f`（clock/perf/memory/power/thermal/pci/fan）。
   - 内存映射走 `NV_ESC_RM_MAP_MEMORY (0x4E)`：**56 字节 `nv_ioctl_nvos33_parameters_with_fd`**（`NVOS33_PARAMETERS` 本体 48B，`fd` 在偏移 48），`flags = 1`（`NVOS33_FLAGS_ACCESS_READ_ONLY`，因为 RUSD 内存只分配给只读保护）。
   - 映射上下文挂在**新开的 `type=0` 控制连接**自己的 fd 下，随后在该 `type=0` 连接上调用 `IOConnectMapMemory64(type=0, kIOMapAnywhere)` 得到 `NV00DE_SHARED_DATA`（总大小 **3184 字节**）指针。之后读遥测就是普通内存读取，无 ioctl 开销。
   - 读到的真实数据：核心/显存/视频实际频率（`actualClkKHz`）、瞬时功耗（mW）、功耗墙（本机 184 W）、1/256 °C 定点温度、GPU/显存控/NVENC/NVDEC 占用、降频原因位掩码、风扇转速、P-State 位掩码（`0x1` = P0、`0x100` = P8，注意是位掩码不是编号）。
   - 当风扇守护运行时，守护会持有 `0xde0002` 请求把 RUSD 轮询间隔设为 **100 ms**，守护退出释放句柄即自动恢复固件默认间隔。

3. **温度与风扇 ABI 与 root 守护 `fanmon`**（`fanthermal.h`、`ThermalFan.swift`、`FanFeature.swift`）
   - 温度：`NV2080_CTRL_CMD_THERMAL_SYSTEM_EXECUTE_V2 = 0x20800513`，`th_instr` **步长 44 字节**（`result, executed, opcode, op[8]`），每次 4 条指令 `0x520`（sensor→target）、`0x510`（sensor→provider）、`0x540`（量程上下限）、`0x1500`（读取温度，结果在 `op[1]`）。读数须校验 `executed` 与 `result` 并落在量程内。普通用户可读。
   - 风扇：现代接口 `0x2080052e/2f/30` 在本卡 GSP 上返回 `0x56`（未转发），实测可用的是 **legacy `0x85` 接口**（参数尺寸与偏移经 NVML 620 反汇编与实机交叉核对）：
     - `FAN_COOLER_GET_INFO = 0x2080852e`（1432B）：`coolerMask` 在偏移 `0`。
     - `FAN_COOLER_GET_STATUS = 0x2080852f`（844B）：入参掩码在偏移 `4`；`coolers` 在 `0x0c`、每项 52B；`rpm` 在项内 `+0x08`、`levelCur` 在 `+0x14`（UFXP16_16，`×100 >> 16` 四舍五入）、`pwmCurr` 在 `+0x1c`。
     - `FAN_COOLER_GET_CONTROL = 0x20808530`（980B）：`coolerMask` 在 `0x0c`，`bDefault` 字节在 `0x10`；`coolers` 在 `0x14`、每项 60B，`rpmMin/rpmMax` 在项内 `+0x08/+0x0c`，`bLevelSimActive` 字节在项内 `+0x10`，`levelSim` 在项内 `+0x14`。
   - 写入：手动/曲线用 `SET_CONTROL = 0x2080c531`（root、flags=0），设置对应项 `levelSim = round(pct×65536/100)` 并置 `bLevelSimActive=1`（其余 `pwmSim/rpmSim` 覆写关闭）。恢复默认：先置 `bDefault=1` 调 `GET_CONTROL` 取回默认参数块，再原样调 `0x2080c531` 写回（非 root 写入返回 `0x1b`）。
   - 守护 IPC：App 只通过 `/tmp/cmp40hx-fan-<uid>/cmd.conf`（原子写临时文件后 `rename`）下发指令，字段 `seq / mode(auto|manual|curve) / pct / tempMax / interp / pts / lease / stop`。守护每 150ms 轮询：
     - `seq` 变化才执行切换/写入；曲线模式带 2% 死区、400ms 最小写间隔与 3s 保活同步；
     - **三重安全保护**：温度达到 `tempMax` 自动恢复默认、租约过期（App 每 4s 续租 22s，App 崩溃即停租）自动恢复默认、收到 `stop=1` 或退出信号先恢复默认再退出。
     - 管理员授权通过 `osascript ... with administrator privileges` 完成；守护后台启动时**不用 macOS BSD `nohup`**（见 Bug 复盘），改用全 fd 重定向 + `&`。

4. **跨 GPU 渲染与烤机引擎**（`CrossGPURenderer.swift`、`GPUBurnEngine.swift`）
   - 共享层是 1280×720 `BGRA` `IOSurface`，两侧 Metal device 分别用 `makeTexture(descriptor:iosurface:plane:)`（`storageMode = .shared`）包装同一块 surface。40HX 每帧渲染到纹理，核显（`presentDevice`）把纹理采样/ blit 到 `CAMetalLayer` drawable 上屏。
   - 方向校准：40HX 输出纹理的第 0 行对应核显采样的 `v = 0`，而 `CAMetalLayer` 全屏三角形 `uv.y=0` 在底部，因此核显采样必须用 `sample(s, float2(uv.x, 1.0 - uv.y))`，已用四角纯色像素逐点验证误差为 0。
   - 烤机为减轻显示同步对 40HX 吞吐的影响，采用 **3 槽 `IOSurface` 环**：40HX 离屏无同步 4 帧在飞连续渲染重型光线步进着色器；核显独立 30Hz 定时器从最近完成的槽位做 `blit` 上屏（预览流畅且完全不影响 40HX 满载吞吐）。FPS/1% Low 按真实 command buffer 完成时间戳统计，退出前 `lastSubmitted.waitUntilCompleted()` 保证全部在飞帧完成。

5. **其他模块**
   - 开机自动 Gen3：LaunchDaemon `/Library/LaunchDaemons/com.cmp40hx.gen3auto.plist` 调用 helper `auto` 模式（带超时重试与日志 `/Library/Logs/CMP40HX-gen3auto.log`）。
   - 环境体检与修复：只读挂载 ESP，检查 NVRM 哈希、OC 配置与 FAT32 日志文件时间，再决定 PASS/FAIL；修复前自动备份 `config-before-repair-*.plist`。
   - 悬浮窗：`NSPanel`（`.nonactivatingPanel`）+ 全 Space 行为，可设 `.screenSaver` 级置顶与 `ignoresMouseEvents` 鼠标穿透，避免抢输入焦点。
   - PNG 快照：直接用 `NSBitmapImageRep` + `NSGraphicsContext` 绘制卡片与折线导出 PNG（非截屏 API，因此不需要屏幕录制权限，也不会拍到用户隐私）。

### 24.4 Bug、踩坑记录与解决思路

本工具从「一个命令行 Gen3 调速脚本」长成现在的图形工具，下面每个问题都在本机真实发生过并附根因与修法，供后续维护者参考：

| # | 现象 | 根因定位过程与结论 | 最终解决方案 / 经验 |
|---|---|---|---|
| B1 | 在 OC 菜单选了 `40HXUNLK.EFI` 后瞬间退回选项，没有日志输出 | 对比 OC 日志发现工具写 `LOG_FAILED`；追到 `OcStorageGetInfo`：当 OC `Misc->Tools` 条目 `RealPath=false` 时拿到的是 dummy storage handle | OC 工具条目必须 `RealPath=true`；「环境体检」专门加了这一项检查，可一键修复 |
| B2 | EFI 明明跑过解锁，`SET_PCIE_SPEED(3)` 仍返回 `0x56`，链路卡在 Gen2 | `nvregdwords` 写进去却是 0。反汇编本机 NVRM 发现 `_os_strtoul` 是弱桩 `return 0`，导致 `RMPcieLinkSpeed=0x5` 被解析成 0，RM 主动钳在 Gen2 | 给 NVRM 写真实 `os_strtoul`（支持 base 0/8/10/16 与 `0x` 前缀），补丁 `Tools/nvrm-patch/0006-...patch`，新 NVRM SHA `2dca2511…` |
| B3 | `ioreg` / `system_profiler` 明明显示 2.5 GT/s，工具却报 Gen3 x16 | 两者读的是 `IOPCIExpressLinkStatus` 等 IORegistry 开机枚举属性，PCIe 链路训练中变化不会回写这些属性 | 一律用 RM `BUS_GET_INFO_V2` 读实时 `LNKSTA` 做判据；界面底部明确提示缓存区别 |
| B4 | 刚开机运行 EFI 解锁，体检却提示「未找到本次启动的解锁日志」 | ESP 是 FAT32，`L*.LOG` 时间戳没有时区字段，而工具直接拿本地 `mtime` 和开机时间比较，跨时区差出数小时 | 判断条件改为 `mtime` 或 `mtime + tzOffset` 落在 `[bootTime - 600, now + 600]` 区间 |
| B5 | 点「开启手动风扇」授权成功，但守护进程根本没起来，日志报 `nohup: can't detach from console` | macOS 自带 BSD `nohup` 在非交互 shell 没有控制终端时会报错并拒绝执行后面的命令 | 去掉 `nohup`，改用标准 `cmd </dev/null >out.log 2>&1 &` 由 launchd 收养子进程 |
| B6 | 温度读取从第二次采样开始全是乱码/错位值 | 手写 `th_instr` 时按 `op[8]` 数成 44 字节结构却给 `sizeOf` 填了 56，第二条以后的指令 stride 错位 | 统一以 `sizeof(struct th_instr)`（**44**）同时赋值步长和 `sizeOf`；所有结构偏移都改用编译器 `offsetof` 生成，杜绝手算 |
| B7 | 调现代风扇接口 `0x2080052e/2f/30` 全返回 `0x56`；legacy 接口一开始也返回 `0x1f` | `0x05` 现代风扇接口在 GSP 未开放转发；`0x85` legacy `GET_STATUS` 真实尺寸是 844B（之前只扫 ≥1400B 漏掉了），且入参掩码在偏移 `4` 而不是 `0`；乱传 `0xffffffff` 越界位也会失败 | 用 `GET_INFO` 返回的真实 `coolerMask` 作为掩码；参数尺寸与 NVML 620 反汇编逐指令交叉核对 |
| B8 | 非 root 调风扇 `SET_CONTROL` 返回 `0x1b`，legacy `0x20808531` 返回 `0x56` | 风扇覆写属于特权操作，只能走 `0x2080c531` 且进程 euid 必须为 0 | 做成「一次授权常驻 root 守护 + 普通用户文件 IPC」架构，避免每次拖滑块都弹密码框，同时保留温度/租约双看门狗兜底安全 |
| B9 | 自定义风扇曲线「阶梯模式」在温度刚好等于某控制点温度时仍保持上一档 | 区间判断 `t0 <= temp <= t1` 在边界点先命中左段，提前返回了左点的值 | 阶梯模式改为独立线性扫描「所有 `temp >= pt.temp` 的最高点」；抽取生产 C 函数直接编译跑了 18 组线性/阶梯单测全部通过 |
| B10 | 烤机停止时应用直接崩溃退出（退出码 132 / SIGILL），系统报告 `Semaphore object deallocated while in use` | 在飞帧的完成回调已经 `signal` 把 `DispatchSemaphore` 计数恢复到了初值 4，渲染线程退出前又写了一个 `for _ in 0..<4 { sem.wait() }`「排空」循环，把计数扣成负数偏离初值，释放信号量触发 libdispatch 断言 | **删掉信号量排空循环**，改为等待串行队列 `lastSubmitted.waitUntilCompleted()`（最后一个 CB 完成即代表此前全部完成）。修后连续 3 轮热键开关烤机零崩溃 |
| B11 | 跨 GPU 自检第一版颜色全错/全透明；采样画面上下颠倒 | ① 自检脚本把「输出纹理」也包装成同一个 `IOSurface`，输入输出指向同一块纹理自写自覆盖；② Metal 纹理行序与全屏三角形 UV 方向相反 | 自检输出改用独立普通纹理；实测得出核显采样公式 `float2(u, 1 - v)`，四角像素差为 0 |
| B12 | 连续快速点按钮弹出多个管理员密码框；授权慢时刚启动的守护因租约到期立刻恢复默认 | ① `async` 任务里设置 `busy` 前存在竞态窗口；② 初始租约只有 25 秒，用户输入密码耗时超过租约就会立刻触发看门狗 | 所有 `busy` 标志在进入 `Task` **之前同步置位**；守护端对过期租约给初始宽限、授权成功后立即重写 22 秒租约并续期 |
| B13 | 曾想照搬游戏本工具做核心/显存超频与电压滑块 | 实测 `SET_CLOCK_OFFSET` 连 0 MHz 都返回 `0x56`，电压与功耗墙写入在 root 下也返回 `0x1b/0x56/0x1f`；强制锁 P0 虽返回 `0x0` 但 RUSD 频率纹丝不动 | 本卡 GSP 固件锁死这些写入通道。按项目原则**不做假超频滑块**，并在后续版本中把禁用控件和对照表直接全部删干净 |

**思路小结**：① 黑苹果驱动栈很多接口没有现成头文件可用，**反汇编厂商 NVML 提取命令号、结构尺寸与字段偏移 + 官方开源 RM 头文件编译器 `offsetof` 交叉验证**是最高效可靠的路径；② 遇到 `0x1f/0x56/0x1b` 不要盲试写值，先分清是「尺寸不对」「掩码/权限不对」还是「GSP 固件根本没注册该命令」（解析 GSP ELF 的 32B 命令表项 `<cmd, paramSize, ...>` 可直接列出固件支持的全部命令与精确尺寸）；③ 涉及风扇这类硬件安全的写操作，必须默认假设上层 GUI 会崩溃或被强杀，用**独立守护 + 租约 + 温度上限 + 退出恢复**保证任何时候都退回安全曲线。

### 24.5 从源码构建、目录与致谢

```bash
# 方式一：克隆仓库后直接构建（只需 Xcode Command Line Tools）
cd Tools/40hxGen3
bash build.sh          # 输出 dist/40hxGen3.app（v0.1）
bash make-dmg.sh       # 输出 dist/40hxGen3-v0.1.dmg

# 运行自定义体检/修复脚本测试
xcrun clang -O2 -Wall -Wextra Sources/cmp40hx-gen3-helper.c -framework IOKit -framework CoreFoundation -o /tmp/gen3-helper
/tmp/gen3-helper status    # 只读查看链路
/tmp/gen3-helper sensors   # 只读查看温度与风扇
```

代码目录与模块对应关系见 [`Tools/40hxGen3/README.md`](Tools/40hxGen3/README.md)。图标为项目定制的黑苹果风格/涡轮风格图形素材，代码中的全部品牌字样已清理。

**借用与致谢**：
- **NullMoth**（macOS NVIDIA 驱动适配与 `nvmtl-smi`/RUSD 思路启发）：本工具读取的 NVRM 栈来自 NullMoth 移植，RUSD 通道与 macOS 用户态 RM 桥接方式参考了开源 RM / NullMoth 社区实现。
- **Cyridd / cmpunlocker**（`40HXUNLK.EFI` v3.1.5 FULL）：提供冷启动熔丝 shadow 解锁。
- **NVIDIA `open-gpu-kernel-modules` 620.70.06 公开头文件**（`cl00de.h`、`ctrl00de.h`、`ctrl2080perf.h`、`nv_escape.h` 等）：RUSD 布局、映射结构与命令常量来源；NVML 公开 `nvml.h` 接口语义参考。
- **Apple IOKit / Metal / SwiftUI 文档与公开 ABI**：用户客户端通信、`IOSurface` 跨设备纹理共享与图形渲染基础。


<a id="release-v3-55beta"></a>
## 二十五、v3.55Beta 与 40hxGen3 v0.15Beta：实验性视频输出解锁 + 信号输出切换（供技术人员二次完善）

> **⚠️ 重要使用声明（EFI 与软件均适用）**
> 本次发行的 **EFI `v3.55Beta`** 与 **`40hxGen3 v0.15Beta`** **均供技术人员二次完善或修改使用，不建议普通用户使用**。

### 25.1 本次新增与完成状态
- **新增功能：解锁视频输出**（40HX J1 DP / J5 DVI-D 视频输出解锁，实验性 EFI `40HXDISP.EFI`）。
- **当前完成度：暂时未完成（Beta）**。该入口目前只做 PDISP 前端熔丝/时钟/UPHY 部分的实验性初始化，**尚未完成视频输出全链路**（TMDS 输出级、Head 输出使能、VBIOS DCB 显示表与驱动显示栈闭环均未打通），接上 DP 或 DVI 显示器**不保证出画面**。

### 25.2 GSP 与 Metal 的硬冲突（必读）
- **因为关闭 GSP 无法启用 Metal**：40HX 在 macOS 下的 Metal 3D 加速依赖 GSP 固件（macOS 宿主 RM 强制加载 GSP 且不允许回退 monolithic RM）。关闭 GSP 的显示解锁路线在 macOS 下**无法启用 40HX 的 Metal**；在开启 GSP 的情况下强行干预显示初始化，实测也可能影响 40HX Metal 的稳定性。
- 因此不要指望“视频输出点亮”和“40HX Metal 加速”在当前 Beta 阶段同时兼得。

### 25.3 日常用还是测试视频输出？开机怎么选
| 你的目的 | 开机在 OpenCore 菜单选择 | 说明 |
|---|---|---|
| **不想跑视频输出**（正常使用 Gen3 + Metal 3D） | **`CMP40HX Gen3 Unlock (EFI)`** | 走原 `40HXUNLK.EFI` Gen3 解锁，正常启用 40HX Metal 加速，正常使用 `40hxGen3` 的调速/风扇/监控/信号切换功能 |
| **测试视频输出解锁**（仅技术人员） | 显示解锁测试入口（如 `CMP40HX Display Unlock Test (EFI)`） | 运行 `40HXDISP.EFI`，参数 `--return-to-bootloader --experimental-display`，退回 OC 后直接进系统 |

- 注意：**同一上电周期内不要连续点多个解锁 EFI**（实测先显示解锁再点 Gen3 EFI 会报 `NOT_READY` 中止）。每次换测试项请**完全关机断电后冷启动**，且每次只运行一个解锁 EFI。

### 25.4 `40hxGen3 v0.15Beta` 更新内容
- 新增第 10 个页签 **「信号输出切换」**（`Sources/SignalOutput.swift`）：
  - 通过核显 I2C/DDC/CI 通道给显示器发指令切换物理输入源，不拔线、不用按显示器实体键；
  - 独立配置 **核显输入**（默认 `0x11`）、**40HX DVI（J5 DVI-D）**（默认 `0x03`）、**40HX DP（J1）**（默认 `0x0F`），支持“记当前”自学习编号；**移除 HDMI 按钮**（本卡出厂只有 J1 DP 与 J5 DVI-D，无原生 HDMI 母座）；
  - **安全试切**：试切到 DVI 或 DP 后默认 **30 秒自动切回核显**，倒计时**可自由输入（3–600 秒）**或选 `10/30/60/120s`；支持“保持（取消切回）”；
  - 支持在 macOS 识别双屏后用 CoreGraphics 切换主桌面（菜单栏所在屏）。
- 版本号已更新为 `0.15Beta`（`CFBundleShortVersionString = 0.15Beta`，`CFBundleVersion = 15`）。源码位于 [`Tools/40hxGen3/`](Tools/40hxGen3/)。

### 25.5 下载与校验（EFI 与软件同 Release 发行）
两者已一同发布到 GitHub Release **[`v3.55Beta`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/v3.55Beta)**：

| 资产 | 内容 | 下载链接 | SHA-256 |
|---|---|---|---|
| `CMP40HX-EFI-v3.55Beta.zip` | EFI 包：含 `40HXDISP.EFI`（实验视频解锁）+ `40HXUNLK.EFI`（原 Gen3 解锁）+ OC 配置示例与说明 + Bug 审计文档 | [下载](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/download/v3.55Beta/CMP40HX-EFI-v3.55Beta.zip) | `195de87aa1bedba985fb7b82218a40871f033f4b41748e6fe1b665a7401b14fc` |
| `40hxGen3-v0.15Beta.dmg` | `40hxGen3` v0.15Beta 安装镜像（ad-hoc 签名，含源码说明） | [下载](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/download/v3.55Beta/40hxGen3-v0.15Beta.dmg) | `23a555f62fe41d86fb090d13a03b44c7c623da0de7d4f5dc11f54a4e6ca3141e` |

- 仓库内 EFI 目录：[`EFI-v3.55Beta-VIDEO-UNLOCK-BETA/`](EFI-v3.55Beta-VIDEO-UNLOCK-BETA/)（含单独文件、SHA-256 与二次开发说明）。
- **给二次修改者的资料**：我们对官方显示解锁 EFI 二进制与对应源码做了深度审计（PDISP/TMDS/Head 寄存器覆盖验证、AUX 状态掩码错误、J5 假阳性 Ready、GPIO HPD 路由错位、PLM 恢复放水、Above-4G/BAR 与 VT-d 跨机门槛等），已整理在 **[`Docs/40HX-DISPLAY-EFI-AUDIT.md`](Docs/40HX-DISPLAY-EFI-AUDIT.md)**，便于技术人员在此基础上修改完善。

### 25.7 补充：GSP / GPU 初始化 / Metal 通用计算实测证据（2026-12-27 新增，已实现并附证据）
- 在 `v3.55Beta` 的 **`CMP40HX Gen3 Unlock (EFI)`**（GSP 开启）下，经一次 `NVAccel` headless Metal 补丁与开机自动加载适配后，实测确认以下关键环节**已实现并验证通过**：
  - **GSP 固件加载**：`nvrm-diag-stage=pass2-ok`、`nvrm-pm=running`（GSP-RM 启动与 RM pass2 完成）；
  - **完整 GPU 初始化（计算栈/显存/PCIe 层面）**：PCIe **Gen3 x16**、8GB 显存识别、BAR 正常映射、4 个计算相关驱动 active、`NVAccel` 发布 `MetalPluginName`（**仅指计算栈完整初始化，视频输出仍为 0 头未实现**）；
  - **Metal 通用计算**：官方测试 `1024/1024` 回读 PASS、扩展 **4,194,304 / 4,194,304** 元素位精确全量 PASS；12 秒持续 FMA 负载下 40HX RUSD 直测功耗 **44.22W → 峰值 148.91W**、核心频率 **1470 → 1935MHz**、GPU 利用率 **0% → 99%**、温度 **38.31 → 53.69°C**，附硬件遥测曲线图，证明真实在 40HX 硅片上计算。
- **~~历史未通过项（Vulkan / OpenCL）已于 2026-12-27 稍晚补测通过~~**：首轮测试时 Vulkan 裸 SSBO 描述符 kernel 仅写偏移 0（`0/1024` 正确）、系统原生 OpenCL 枚举 NVIDIA 设备为 0；随后在同一系统**不重启**条件下查明根因并全部跑通，详见下方 **[§25.8](#section-25-8)**。
- 完整证据报告、原始日志、曲线图、测试源码与可复现补丁见仓库 **[`Docs/evidence/v3.55Beta-gsp-gpu-compute-20261227/README.md`](Docs/evidence/v3.55Beta-gsp-gpu-compute-20261227/README.md)**。以上实现同样**仅供技术人员二次完善或修改使用，不建议普通用户使用**。

<a id="section-25-8"></a>
### 25.8 补测通过：Vulkan 与 OpenCL 在 40HX 上真实计算验证（2026-12-27，无需重启、GSP 开启、Gen3 x16）

此前 §25.7 与旧证据文档记录的 **Vulkan 裸调用读回失败（0/1024）** 和 **OpenCL 无 NVIDIA 设备（0 设备）** 两项，已于 **2026-12-27 同一系统、不重启**（PCIe Gen3 x16 `LNKSTA=0x11030140`、GSP ON）全部实测通过，且均给出非 root RUSD 硬件遥测（功耗/频率/利用率）佐证：

| API | 测试项 | 实测结果 | 12 秒满载硬件遥测（RUSD 直读） |
|---|---|---|---|
| **Vulkan（NVK 1.4.363）** | 1024 项 `i*3+7`（纯 VRAM + DMA 回读） | **1024/1024 PASS**（`7 / 37 / 3076`） | — |
| **Vulkan（NVK）** | 4,194,304（4M）项 `i*3+7` | **4,194,304/4,194,304 PASS** | — |
| **Vulkan（NVK）** | 12 秒整数 LCG（每线程 2048 次，262,144 线程，32,096 次 dispatch） | **262,144/262,144 逐位 PASS**，吞吐 **1435.24 G-iter/s** | 均值 **114.52W** / 峰值 **145.72W**、核心峰值 **1950MHz**、利用率峰值 **99%**、温度峰值 **48.50°C** |
| **OpenCL（CLVK 3.0 + clspv on NVK）** | 平台 `clvk`、设备 `NVIDIA CMP 40HX (NVK TU106-A)`；OpenCL C 源码现场编译 | **枚举与编译 PASS**（显存 8192MB、maxWG 1024） | — |
| **OpenCL（CLVK）** | 1024 项与 4,194,304（4M）项 `i*3+7` | **1024/1024 与 4,194,304/4,194,304 全部 PASS** | — |
| **OpenCL（CLVK）** | 12 秒整数 LCG（同公式，30,592 次 dispatch） | **262,144/262,144 逐位 PASS**，吞吐 **1367.73 G-iter/s**；样本哈希与 Vulkan **完全相同** | 均值 **111.87W** / 峰值 **143.12W**、核心峰值 **1935MHz**、利用率峰值 **98%**、温度峰值 **51.56°C** |

**原失败根因与解决方式（简述）**
- **Vulkan**：`NAK_DEBUG=print` 导出中间 IR 显示，原测试的 `StorageBuffer` 描述符访问在 NAK 生成代码里丢失了数组字节偏移（`st.global [rZ+ur2..4]`，1024 个线程全写偏移 0，结果由最后写入的线程决定）。改用 **`PhysicalStorageBuffer`（Buffer Device Address / `vkGetBufferDeviceAddress`）** 物理地址寻址（与 NVMTL 内部的 `nvmtl_lower_buffer_addresses` 思路一致）后全部通过。SPIR-V 经 Khronos `spirv-val` 校验零错误。
- **OpenCL**：macOS 原生 `OpenCL.framework` 的 GPU 枚举依赖 CGL/OpenGL 渲染器列表，而实测 CGL 列表只有 Intel UHD 630（`0x1000004c4`）与软件渲染器，无显示头的 40HX 不在其中。通过在本机构建标准 OpenCL-over-Vulkan 实现 **CLVK**（`kpet/clvk` 提交 `6f1494a`）+ Google **clspv**（提交 `bdd5e45`，配预编译 LLVM 23.1.7 与自编译完整 `libclc.bc`）并运行于 NVK，OpenCL C 源码经 `clCreateProgramWithSource` + `clBuildProgram` 编译后全量数值精确通过。

**边界说明（诚实标注）**：系统原生 Apple `OpenCL.framework` 的 `clGetPlatformIDs` 仍只列出 CPU + UHD 630；40HX 的 OpenCL 需加载 CLVK 构建出的 `OpenCL` 动态库调用。Vulkan 裸调用建议走物理地址（BDA）路径以规避当前 NVK 描述符偏移缺陷。

📄 **完整证据报告与下载（含日志、遥测 CSV/PNG 曲线、测试源码、SPIR-V 生成器、NAK IR 与复现脚本、SHA256SUMS）**：
[`Docs/evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md`](Docs/evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)

### 25.6 署名
- 实验显示解锁 EFI 二进制来自第三方开源项目 [Cyridd/cmpunlocker](https://github.com/Cyridd/cmpunlocker) Release v3.2.0（MIT License，`40HXUNLK.EFI` 原文件，SHA-256 `f2fb02a6…`），其显示研究参考自 [cat3399/cmp40hx-display-unlock](https://github.com/cat3399/cmp40hx-display-unlock)。

---

## English

> **⚠️ v3.55Beta & 40hxGen3 v0.15Beta (for developers/technicians only — NOT recommended for general users):** Adds experimental **video output unlock** (`40HXDISP.EFI --experimental-display`), which is **currently unfinished** and may not drive DP/DVI outputs. **Turning off GSP disables Metal** on macOS because 40HX Metal 3D acceleration depends on GSP. **If you do not want to run video output unlock, choose `CMP40HX Gen3 Unlock (EFI)` at the OpenCore boot menu.** Both the EFI and `40hxGen3 v0.15Beta` (adds DDC/CI DVI/DP signal-source switching, HDMI removed, 30s user-configurable auto-revert timer) are published together in Release [v3.55Beta](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/v3.55Beta) for further modification/research by technical users. Full details in [Chapter 25](#release-v3-55beta) and [EFI display audit](Docs/40HX-DISPLAY-EFI-AUDIT.md). **Update 2026-12-27: Metal, Vulkan and OpenCL compute all verified PASS on 40HX without reboot (see [evidence](Docs/evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md); Vulkan via BDA physical pointers, OpenCL via CLVK+clspv on NVK).** 


> **🏆 Official release EFI v3.0 (2026-12-25 20:24): L6 Metal/Vulkan compute unlocked — L1–L7 all PASS** — Metal enumerates 2 devices: `Intel(R) UHD Graphics 630` + **`NVIDIA CMP 40HX (NVMTL over NVIDIA CMP 40HX (NVK TU106-A))`** (`command-queue-OK`); real Metal compute **1024/1024 readback PASS**. Built with AuxKC aux kexts (`com.cmp40hx.{NVAccel,NVRMFB,NVRMAGDC}`, source-built 3.1) + NullMoth 3.1 `GPUBundles` + `boot-args` `nvaccel=1 nvfb=1`. → [v3.0 notes](EFI-v3.0-METAL-VERIFIED-README.md) · [tree](EFI-v3.0-METAL-VERIFIED) · [zip](EFI-v3.0-METAL-VERIFIED.zip) · [checksums](Checksums/CMP40HX-v3.0-20261225-files.sha256) · [full journey](Docs/research/17-L6-METAL-JOURNEY.md)
>
> **🧭 Phase 1 closed / Phase 2 roadmap** — phase 1 wraps up as-is (L1–L7 PASS); next: attempt **PCIe Gen2/Gen3 link-rate unlock** and evaluate **DP output limits** → [ROADMAP-PHASE2.md](Docs/ROADMAP-PHASE2.md)
>
> **📦 Previous release EFI v2.0 (2026-12-25 16:42): RM gate & GSP resolved** — real RM gate `NV_OK`, GSP-RM `pass2-ok`, `NVRMDisplay`, 8 GB VRAM, no panic. → [v2.0 notes](EFI-v2.0-RM-GSP-VERIFIED-README.md)
>
> **✅ Earlier baseline (2026-12-23): [EFI-v1.2-LOCAL-VERIFIED-README.md](EFI-v1.2-LOCAL-VERIFIED-README.md)** — in-house `NVRM 0.1.0` + probe `0.4.3` loaded, `GPU_ALIVE` / `PMC_ALIVE` measured; **BUG-P630-001 (iGPU acceleration) FIXED** (`-igfxvesa` removed).

### PCIe Gen2 / Gen3 x16 unlock — EFI v3.5 (2026-12-26)

**PASS.** Cold boot → pick `CMP40HX Gen3 Unlock (EFI)` in the OpenCore picker (Cyridd/cmpunlocker v3.1.5 FULL EFI, volatile fuse-shadow unlock, no OTP write) → in macOS as **root** send `NV2080_CTRL_CMD_BUS_SET_PCIE_SPEED(2)` (link trains to **Gen2 x16**, `LNKSTA=0x11020140`) then `(3)` → **Gen3 x16 (8.0 GT/s, `LNKSTA=0x11030140`, `LCAP=0x00454d03`, `genInfo=0x00022000`)**; Metal compute at Gen3 **PASS (1024/1024)**; link stays Gen3 when idle.

- **Mechanism**: (1) EFI fuse-shadow unlock (`OPT_DISABLE_GEN3_SPEED` / `OPT_PCIE_BOOT_GEN23_DISABLE` / `OPT_PCIE_BOOT_GEN3_DISABLE` → 0, Gen3 XVE/XP_PL/XP3G strategies, `LnkCtl2.TLS=3`, PLM gate closed; `FUSEWDATA=0`, nothing written to OTP); (2) NVRM writes the RM registry from `boot-args nvregdwords=EnablePCIeGen3=1;RMPcieLinkSpeed=0x5` (`RMPcieLinkSpeed` bits[1:0] = Gen2 permission, bits[3:2] = Gen3 permission); (3) root `SET_PCIE_SPEED(2→3)` over the NVAccel/NVRM user-client ESC bridge.
- **Two fixes**: OpenCore `Misc->Tools` entry must have **`RealPath=true`** — with `RealPath=false`, OC 1.0.8 hands the tool a DevicePath-only dummy storage handle and `40HXUNLK` exits with `LOG_FAILED` before touching the GPU; NullMoth NVRM's `os_strtoul` was a return-0 weak stub, so `RMPcieLinkSpeed=0x5` was parsed as 0 → RM clamped capability to Gen2 (`SET_PCIE_SPEED(3)` → `0x56`). Implemented a real `os_strtoul` (patch `0006`), rebuilt and ad-hoc signed NVRM → SHA-256 `2dca2511…`.
- **Evidence**: [report + evidence index](Docs/PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md) (`L0000004.LOG`, `gen3-root-run.txt`, `metal-compute-and-link.txt`, `build-and-verify.txt`) · **Release**: [EFI v3.5 notes](EFI-v3.5-GEN2-GEN3-VERIFIED-README.md) · [EFI-v3.5-GEN2-GEN3-VERIFIED.zip](EFI-v3.5-GEN2-GEN3-VERIFIED.zip) · [checksums](Checksums/CMP40HX-v3.5-20261226-files.sha256) · **Tools**: [Tools/README.md](Tools/README.md) (`CMP40HX-gen3-pcie-tool`, `CMP40HX-install-gen3-efi.command`, patch `0006`).
- **Pros / cons**: (+) real 2.5 → 8.0 GT/s link, Gen2 x16 intermediate also works, Metal compute verified at Gen3, no vBIOS flash and no OTP write (volatile, reboot reverts), reversible via `gen1/gen2/gen3`. (−) volatile: every cold boot needs the EFI picker entry + a root speed request (no boot automation yet); root required for `SET_PCIE_SPEED` (`0x1b` otherwise); `system_profiler`/`ioreg` still show the cached 2.5 GT/s snapshot; depends on third-party `40HXUNLK.EFI` (SHA `43fd2722…`) and a self-built signed NVRM; no bandwidth benchmark / Vulkan-OpenCL-at-Gen3 / sleep testing; measured on one platform; research use at your own risk. The GUI tools are **not** uploaded in this repository/release.
- **Credits**: [Cyridd/cmpunlocker](https://github.com/Cyridd/cmpunlocker) v3.1.5 — `40HXUNLK.EFI`, the 4-gate fuse-shadow method, `RMPcieLinkSpeed` semantics and RM wire decoding; [NullMoth/nvidia-macos-driver](https://github.com/nullmoth/nvidia-macos-driver) @ `87e524ab` — NVRM base; NVIDIA open-gpu-kernel-modules 620.70.06 — RM source reference; [Acidanthera/OpenCorePkg](https://github.com/acidanthera/OpenCorePkg) 1.0.8 and kext ecosystem. Many thanks to all upstream authors.

### Tools, scripts and experiment logs

Every script executed during this research, plus the from-scratch IOKit probe kext, lives in [`Tools/`](Tools/README.md) — each with its purpose, environment, exact steps and rollback path. Raw (sanitized) execution logs are in [`Logs/`](Logs/), and the analysis documents in [`Docs/research/`](Docs/research/) (notably 11: RM gate correction, 12: 10-plan adjudication, 13: pre-boot audit).

You are welcome to learn from, reuse and improve any of it under the non-commercial terms of the [LICENSE](LICENSE) (ideas and methods may be referenced freely); if you republish or build on it, please credit this repository (https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI) and note "based on the CMP 40HX EFI project" (and "modified" if changed). Commercial use and commercial promotion/endorsement references require the author's prior written permission.

### CMP 40HX Toolbox (macOS GUI, v0.1)

`40hxGen3` — a native SwiftUI + C-helper GUI for CMP 40HX on this EFI v3.5 stack: one-click Gen2→Gen3 switching, auto-Gen3 LaunchDaemon, Metal bandwidth benchmark, 7-item ESP/environment check & repair, live GPU temperature & fan RPM/PWM with custom draggable fan curves (root daemon with temperature guard, lease watchdog and auto-restore), cross-GPU Metal rendering (40HX renders to `IOSurface`, Intel iGPU presents), program launcher with 40HX load verification, profile slots P1–P5, 6-channel telemetry charts, CSV logging, permission-free PNG report snapshots, a desktop overlay HUD with global Carbon hotkeys, and a 3-scenario GPU burn/stress test with PASS/FAIL reports.

- **DMG download**: [`40hxGen3-v0.1.dmg` from Release `toolbox-v0.1`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/toolbox-v0.1) (ad-hoc signed: right-click → Open on first launch). App name: **40hxGen3** (`40hxGen3.app`) (`com.cmp40hx.gen3switch`).
- **Source & build**: [`Tools/40hxGen3/`](Tools/40hxGen3/) — run `bash build.sh` (Command Line Tools only).
- **Full Chinese guide (features, tutorial, ABI internals, bug post-mortems)**: see [§24](#toolbox-v0-1). Locked firmware features (clock offsets, voltage, power-limit writes, forced P-state) were verified non-functional on CMP 40HX GSP and intentionally removed from the UI.

### Introduction

This project explores macOS / OpenCore EFI adaptation and driver compatibility for the NVIDIA CMP 40HX, focusing on device identification, driver initialization, and GPU computing capabilities. No priority claims are made; every conclusion is backed by graded test evidence (L1 static / L2 automated / L3 external hardware evidence / L4 target-machine testing).

### Goals

1. Native PCI enumeration and identification of the CMP 40HX on macOS — done.
2. Research the NullMoth NVIDIA macOS Driver path for Turing / CMP 40HX — source-level research done.
3. Keep the platform's existing display GPU working — dual-GPU coexistence — architecture confirmed.
4. Publish a privacy-cleaned, reviewable, reproducible EFI configuration — this repository.

### Hardware Platform (summary)

Full details and evidence: [HARDWARE.md](HARDWARE.md).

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
| 6. Metal / Vulkan / OpenCL compute | ✅ **PASS (Metal + Vulkan + OpenCL all verified with real compute, updated 2026-12-27)** | Metal: **NVIDIA CMP 40HX (NVMTL over NVK)** 1024/1024 ([log](Logs/CMP40HX-metal-compute-20261225-202653.log)) and 4,194,304/4,194,304 PASS. Vulkan (NVK): earlier bare-SSBO failure traced to NAK dropping the array index offset on descriptor buffers; via physical-address `PhysicalStorageBuffer` (BDA) **1024/1024, 4,194,304/4,194,304 and 12s LCG stress 262,144/262,144 bitwise PASS** (peak 145.72W / 1950MHz / 99% util). OpenCL: built **CLVK + clspv** on NVK; 40HX enumerated, OpenCL C source compiled and **1024/1024, 4,194,304/4,194,304 and 12s LCG 262,144/262,144 bitwise PASS** (peak 143.12W / 1935MHz / 98% util). Full logs, RUSD telemetry charts and sources: **[new evidence](Docs/evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)**. Note: Apple's stock `OpenCL.framework` still lists only CPU+iGPU; 40HX OpenCL runs through the CLVK library. |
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
4. OpenCL is listed in the NullMoth feature scope but is unverified on the CMP 40HX; actual support depends on driver init results.
5. The package contains no identity data by design.

### Live Machine Status (updated 2026-12-25 20:24, measured on the author's machine)

| Item | Status | Level |
|------|--------|-------|
| macOS Tahoe 26.7.2 boot (P630 display) | ✅ boots to desktop | L4 |
| CMP 40HX PCI enumeration | ✅ 10DE:1F0B · Rev A1 · Subsystem 1043:8804 · Link Up | L4 |
| Device name display | ✅ System Information → PCI shows "NVIDIA CMP 40HX" | L4 |
| PCIe link | ✅ x16 @ **2.5 GT/s (Gen1)**; Gen2/Gen3 unlock is Phase 2 ([ROADMAP-PHASE2](Docs/ROADMAP-PHASE2.md)) | L4 |
| **iGPU acceleration (EFI layer)** | ✅ **FIXED** — `-igfxvesa` removed; P630 Metal 3 / 1536 MB dynamic VRAM / 2560×1440@60 | L4 re-verified 2026-12-23; BUG-P630-001 FIXED (EFI config issue, not CMP 40HX driver) |
| **Real RM kernel driver (H7 build)** | ✅ `com.cmp40hx.nvrm7 (0.1)` loaded & instantiated via OC injection (`IOProbeScore=60000`, SHA `e2c7a02f…`) | L4 2026-12-25 16:42 |
| NullMoth driver install (official 2.6.5 package) | ✅ install.sh full flow succeeded (preflight/integrity/backup/install) | L4 (2026-11-01) |
| Driver load (NVRM/NVAccel/NVRMFB/NVRMAGDC) | ⚠️ 2.6.5 four components loaded on 11-01; blocked by `invalid codeful` policy since 11-28, so real RM now goes through OC injection | L4 (historical + current) |
| **RM device gate (real)** | ✅ **`nvrm-diag-gate-status = 0 (NV_OK)`**; `decode-fixed=Yes`, `PMC_BOOT_0/42=0x165F0001/0x166A0000` | L4 ([plan §10.5](Docs/research/16-RM-GATE-3B-PLAN.md)) |
| **GSP load / GPU init** | ✅ **`nvrm-diag-stage = pass2-ok`, `nvrm-autogo = up`, `NVRMDisplay` nub active, `VRAM (Total): 8 GB`**, no panic | L4 ([audit 16:42](Logs/CMP40HX-audit-20261225-164256.log)) |
| **L6 aux kexts (AuxKC)** | ✅ `com.cmp40hx.{NVAccel,NVRMFB,NVRMAGDC}` 0.1 loaded from AuxKC (`db615456…`, 1.72 MB); old `com.nullmoth.NVRM` moved out | L4 2026-12-25 20:24 |
| **L6 Metal (enumeration + compute)** | ✅ **2 Metal devices incl. `NVIDIA CMP 40HX (NVMTL over NVIDIA CMP 40HX (NVK TU106-A))`; `NVAccel` active (`MetalPluginName=../../../Library/GPUBundles/NVMTLDriver`, `IOAccelRevision=2`); compute 1024/1024 PASS** | L4 ([audit 20:24](Logs/CMP40HX-audit-20261225-202443.log) · [compute](Logs/CMP40HX-metal-compute-20261225-202653.log)) |

### Compatibility

Verified working: Coffee Lake-S + Xeon + iGPU display + CMP 40HX PCI enumeration (author's machine). Theoretically compatible: same-generation Coffee Lake desktops after item-by-item review. Not applicable: AMD platforms, laptops, older chipsets — untested.

### Known Issues (summary)

1. ~~iGPU acceleration not working (low desktop FPS)~~ — **FIXED, classified as an EFI-layer configuration issue**: caused by `-igfxvesa` forcing VESA; removed 2026-11-01, L4 re-verified 2026-12-23 (P630 Metal 3 / 1536 MB dynamic VRAM / 2560×1440@60). Unrelated to CMP 40HX driver/RM.
2. Onboard audio not adapted (no audio patch component).
3. USB uses a generic mapping, not a board-specific one.
4. ~~NullMoth's four components are blocked by the system `invalid codeful` signing policy since 11-28; RM / GSP remain NOT TESTED~~ — **Fully resolved**: fresh ID `com.cmp40hx.nvrm7` + exact 620.70.06 GSP firmware via OC injection passed the real RM gate and GSP-RM (L4/L5); source-built 3.1 aux kexts in AuxKC + 3.1 `GPUBundles` unlocked L6 — **Metal enumeration + compute PASS** (§23.8 in the Chinese section).
5. ~~Vulkan / OpenCL compute not separately verified~~ **Verified PASS on 2026-12-27** (Vulkan via physical-address BDA: 1024, 4M and 12s LCG all bitwise exact; OpenCL via CLVK+clspv on NVK: 40HX enumerated and same suites all PASS — see [evidence](Docs/evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)). Onboard audio, custom USB mapping and sleep remain NOT TESTED. PCIe is currently Gen1 (2.5 GT/s); Gen2/Gen3 and DP limits are Phase 2 ([ROADMAP-PHASE2](Docs/ROADMAP-PHASE2.md)).

Full records in the Bug Records section below.

### Testing Levels & Results

| Level | Scope | Status |
|-------|-------|--------|
| L1 static | plist parse / ocvalidate zero errors / 12-item semantic audit | ✅ |
| L2 automated | 26-item self-test incl. fault injection | ✅ 26/26 |
| L3 external evidence | Windows PCI dual evidence / NVIDIA official table | ✅ archived |
| L4 on-machine | boot ✅ / PCI enumeration ✅ / **name display ✅** / **iGPU acceleration ✅** / **real RM gate `NV_OK` ✅ / GSP-RM `pass2-ok` ✅ / `NVRMDisplay` + 8 GB VRAM ✅** / **L6 Metal / Vulkan / OpenCL compute ✅ (all verified 2026-12-27, see [evidence](Docs/evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md))** / audio · USB · sleep ❌ NOT TESTED | **L1–L7 passed** (all three compute APIs measured; unverified items labelled NOT TESTED) |

**Statement: Metal, Vulkan and OpenCL compute were all verified PASS on 2026-12-27 (boundaries in [evidence](Docs/evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)); items still not verified (platform audio/USB/sleep) remain NOT TESTED.**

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
| 9 | OpenCL: included in the upstream feature scope, unverified on the CMP 40HX — status NOT TESTED | corrected per upstream README (2026-11-01) |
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
| BUG-CMP-002 | high | headless compute untested | driver not installed | staged plan | NOT TESTED |
| BUG-CMP-004 | low | two historical Subsystem values (8B04/8804) | record inconsistency | resolved to 0x8804 by dual-side measurement | — | RESOLVED |
| BUG-CMP-005 | med | OpenCL support unverified (listed in upstream scope) | device init not completed | stage B4 validation | — | NOT TESTED |

### References

OpenCorePkg (1.0.8) — acidanthera; OpenCore Configuration.pdf; Dortania Install Guide / Coffee Lake guide; NullMoth NVIDIA macOS Driver (2.6.5) incl. CARD-SUPPORT / HOW-IT-WORKS / CHANGELOG / Releases; NVIDIA Open GPU Kernel Modules; NVIDIA supportedchips (570.153.02) — lists “NVIDIA CMP 40HX 1F0B”; 1401 project; pci.ids. Third-party kext upstreams and licenses: NOTICE.

### Research Documents

Docs/research/01 Windows hardware forensics · 02 NullMoth source audit · 03 CMP 40HX adaptation analysis · 04 Metal implementation plan · 09 EFI provenance audit · 10 Picker audit; Docs/BUG-DETECTION-MATRIX.md · BUG-FIX-LOG.md · INSTALL-LOG.md; topic studies: RM-DEVICE-ADMISSION · GSP-FIRMWARE-LOADING · GPU-INITIALIZATION · METAL-COMPUTE-SUPPORT · VULKAN-COMPUTE-SUPPORT · OPENCL-COMPUTE-SUPPORT · GPU-COMPUTE-VALIDATION · 14-RM-PATCH-100-ROUNDS-REVIEW · **15-BINARY-LEVEL-BUG-AUDIT (must read)**

### License

Project files (source, scripts, config templates, docs, images and self-built binaries): **CMP40HX Non-Commercial Attribution License 1.0** ([LICENSE](LICENSE); a source-available license — because of its non-commercial restriction it is not an OSI-approved open-source license):

- **Allowed**: personal / research / non-commercial use; modification and further development; referencing the project's ideas, methods, architecture and experience (including independent implementations of similar approaches).
- **Required**: visible attribution when sharing, publishing derivative works or citing the project in personal publicity — project name “CMP 40HX macOS / OpenCore EFI Adaptation Project”, link to this repository, and a “modified” note if changed; derivative works must stay under this license and keep the notices.
- **Prohibited**: any commercial use; citing the project name, author, screenshots, logs or conclusions in commercial ads, promotion, affiliate content, packaging, fundraising materials or commercial case studies without prior written permission; implying partnership, sponsorship, certification or endorsement.
- Bundled third-party kexts/components remain under their own licenses (see [NOTICE](NOTICE)); this license does not alter them. **Do not** redistribute after removing license/attribution notices.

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

> **⚠️ v3.55Beta 與 40hxGen3 v0.15Beta（僅供技術人員二次完善或修改，不建議一般使用者使用）**：新增**視訊輸出解鎖**（實驗性 `40HXDISP.EFI`），**目前尚未完成**，不保證點亮 DP/DVI；**因為關閉 GSP 無法啟用 Metal**（macOS 下 40HX 的 Metal 加速依賴 GSP）。**若不想跑視訊輸出，開機時在 OpenCore 選單選擇 `CMP40HX Gen3 Unlock (EFI)`**。EFI 與軟體（新增 DDC/CI DVI/DP 輸入源切換、移除 HDMI、預設 30 秒可自訂自動切回倒數）已同步發布於 Release [v3.55Beta](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/v3.55Beta)，詳見[第二十五章](#release-v3-55beta)與[顯示 EFI 稽核文件](Docs/40HX-DISPLAY-EFI-AUDIT.md)。**2026-12-27 補充：Metal、Vulkan 與 OpenCL 運算已在 40HX 上免重啟實測全過（見 [證據報告](Docs/evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)；Vulkan 走 BDA 物理指標，OpenCL 經 CLVK+clspv on NVK）。**


> Taiwan Province of China

> **🏆 正式版 EFI v3.0（2026-12-25 20:24）：L6 Metal／Vulkan 運算打通，L1–L7 全 PASS** —— Metal 列舉 2 裝置：`Intel(R) UHD Graphics 630` + **`NVIDIA CMP 40HX (NVMTL over NVIDIA CMP 40HX (NVK TU106-A))`**（`command-queue-OK`）；真實 Metal compute **1024/1024 回讀 PASS**。由 AuxKC 三件套（`com.cmp40hx.{NVAccel,NVRMFB,NVRMAGDC}`，原始碼版 3.1）+ NullMoth 3.1 `GPUBundles` + `boot-args` `nvaccel=1 nvfb=1` 組成。→ [v3.0 說明](EFI-v3.0-METAL-VERIFIED-README.md) · [完整樹](EFI-v3.0-METAL-VERIFIED) · [zip](EFI-v3.0-METAL-VERIFIED.zip) · [校驗清單](Checksums/CMP40HX-v3.0-20261225-files.sha256) · [全部曲折與思路](Docs/research/17-L6-METAL-JOURNEY.md)
>
> **🧭 第一階段收官／第二階段企劃** —— 第一階段按現狀收尾（L1–L7 PASS）；下一步嘗試 **PCIe Gen2/Gen3 鏈路速率解鎖** 並評估 **DP 輸出限制** → [ROADMAP-PHASE2.md](Docs/ROADMAP-PHASE2.md)
>
> **📦 歷史正式版 EFI v2.0（2026-12-25 16:42）：RM 門檻與 GSP 正式解完** —— 真實 RM 門禁 `NV_OK`、GSP-RM `pass2-ok`、`NVRMDisplay`、8 GB VRAM、無 panic。→ [v2.0 說明](EFI-v2.0-RM-GSP-VERIFIED-README.md)
>
> **✅ 先前基線（2026-12-23）：[EFI-v1.2-LOCAL-VERIFIED-README.md](EFI-v1.2-LOCAL-VERIFIED-README.md)** —— 自研 `NVRM 0.1.0` + 探針 `0.4.3` 已載入，實測 `GPU_ALIVE`／`PMC_ALIVE`；**BUG-P630-001（內顯加速）已修復**（移除 `-igfxvesa`）。

### PCIe Gen2／Gen3 x16 解鎖與 EFI v3.5（2026-12-26）

**PASS。** 冷啟動 → OpenCore 選擇器選 `CMP40HX Gen3 Unlock (EFI)`（Cyridd/cmpunlocker v3.1.5 FULL EFI，易失熔絲 shadow 解鎖、不寫 OTP）→ macOS 內以 **root** 下發 `SET_PCIE_SPEED(2)`（到 **Gen2 x16**，`LNKSTA=0x11020140`）再 `(3)` → **Gen3 x16（8.0 GT/s，`LNKSTA=0x11030140`、`LCAP=0x00454d03`、`genInfo=0x00022000`）**；Gen3 下 Metal compute **PASS（1024/1024）**；閒置後保持 Gen3。兩處關鍵修復：OC 工具條目 `RealPath=true`（否則 `LOG_FAILED`）、NVRM `os_strtoul` 真實實作（`2dca2511…`）。原理、證據、利弊、思路與實作、借用項目與致謝詳見 [EFI v3.5 說明](EFI-v3.5-GEN2-GEN3-VERIFIED-README.md) 與 [實測報告](Docs/PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md)。感謝 [Cyridd/cmpunlocker](https://github.com/Cyridd/cmpunlocker)、[NullMoth/nvidia-macos-driver](https://github.com/nullmoth/nvidia-macos-driver)、[Acidanthera/OpenCorePkg](https://github.com/acidanthera/OpenCorePkg) 與各上游作者。

### CMP 40HX 多功能工具箱（macOS 圖形介面，v0.1）

內建於單一 macOS SwiftUI 應用（Bundle ID `com.cmp40hx.gen3switch`，版本 **v0.1**）：
- **Gen2/Gen3 鏈路切換與實時讀回**：`LNKSTA / LCAP / GEN_INFO` 實時讀取、2→3 調速、開機自動 Gen3 LaunchDaemon、Metal 頻寬基準、7 項 ESP/驅動環境體檢與一鍵修復。
- **溫度與風扇控制**：即時核心溫度、轉速 RPM、PWM/level；手動轉速與可拖曳多點風扇曲線（線性/階梯插值）。透過一次性管理員授權啟動 root 風扇守護，之後調速免密碼；內建溫度上限保護、租約看門狗與退出自動恢復預設曲線。
- **即時遙測與記錄**：RUSD 共享記憶體直讀核心/顯存頻率、功耗、利用率、P-State 與降頻原因；多通道歷史曲線、CSV 記錄、免螢幕錄製權限的 PNG 快照報告、桌面置頂懸浮監控窗。
- **跨 GPU 渲染、烤機與快捷鍵**：40HX 渲染至 `IOSurface` 由核顯取樣上屏（像素自檢誤差為 0）；3 場景 GPU 滿載烤機與 PASS/FAIL 報告；Carbon 全域熱鍵（`⌃⌥⌘H` 懸浮窗、`⌃⌥⌘1–5` 配置檔、`⌃⌥⌘B` 烤機、`⌃⌥⌘L` CSV、`⌃⌥⌘S` 快照）。
- 經實測被 GSP 韌體鎖死的超頻/電壓/功耗牆寫入功能已自介面移除，不提供假滑塊。所有圖形與文字均為通用命名，不含第三方工具品牌。

下載與安裝：
1. 至 [Release `toolbox-v0.1`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/toolbox-v0.1) 下載 **`40hxGen3-v0.1.dmg`**，掛載後將 `40hxGen3.app` 拖入 Applications。
2. 首次開啟若提示無法驗證開發者，請右鍵點擊應用選擇「打開」（ad-hoc 簽名未經 Apple 公證）。
3. 使用前提：EFI v3.5 + 修復版 NVRM；每次完全冷啟動仍需先在 OpenCore 選擇 `CMP40HX Gen3 Unlock (EFI)`。

完整原始碼：[`Tools/40hxGen3/`](Tools/40hxGen3/)（`bash build.sh` 即可建置，只需 Command Line Tools）。詳細功能教學、ABI 實作原理與 Bug 踩坑復盤見簡體中文 [§24](#toolbox-v0-1)。

### 專案簡介

本專案是一個面向 **NVIDIA CMP 40HX** 的 macOS／OpenCore EFI 適配與驅動研究專案，旨在探索 CMP 40HX 在 macOS 環境中的裝置識別、驅動初始化與 GPU 運算能力適配。本專案不做任何優先權宣傳；所有結論以分級測試證據為準（L1 靜態／L2 自動化／L3 外部硬體證據／L4 目標機實測）。

### 專案目標

1. 讓 macOS 原生列舉並識別 CMP 40HX（PCI 層）——已完成。
2. 研究 NullMoth NVIDIA macOS Driver 對 Turing／CMP 40HX 的適配路徑——原始碼級研究已完成。
3. 保持平台原有顯示 GPU 正常運作，雙 GPU 並存——架構已確認（上游無頭分支）。
4. 公開一套經過隱私清理、可審查、可重現的 EFI 設定——本儲存庫。

### 硬體平台（摘要）

明細與證據來源見 [HARDWARE.md](HARDWARE.md)。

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
| 6. Metal／Vulkan／OpenCL 運算 | ✅ **PASS（Metal + Vulkan + OpenCL 全部真實運算實測通過，2026-12-27 補測更新）** | Metal：`NVIDIA CMP 40HX (NVMTL over NVK)` 1024/1024（[日誌](Logs/CMP40HX-metal-compute-20261225-202653.log)）與 4,194,304/4,194,304 PASS。Vulkan（NVK）：原失敗為 NAK 在描述符 StorageBuffer 路徑丟失陣列偏移；改用物理位址 `PhysicalStorageBuffer`（BDA）後 **1024/1024、4,194,304/4,194,304 與 12s LCG 262,144/262,144 逐位全過**（峰值 145.72W / 1950MHz / 99%）。OpenCL：以自編譯 **CLVK + clspv** 跑在 NVK 上，列舉到 40HX，OpenCL C 編譯後 **1024/1024、4M 與 12s LCG 全量逐位 PASS**（峰值 143.12W / 98%）。證據見 **[新證據報告](Docs/evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)**。系統原生 Apple `OpenCL.framework` 仍只列 CPU+核顯。 |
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
| DeviceProperties → `PciRoot(0x0)/Pci(0x1,0x1)/Pci(0x0,0x0)` | `model = "NVIDIA CMP 40HX"`（Data，15 位元組） | 本專案核心注入；路徑來自作者機器實測，其他機器必須按 [Docs/pci-path-verification.md](Docs/pci-path-verification.md) 複核 |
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
6. **CMP 40HX 路徑複核**：按 [Docs/pci-path-verification.md](Docs/pci-path-verification.md) 在你的機器上確認 `model` 注入路徑（每台機器插槽不同）。
7. **部署**：USB 隨身碟或 ESP 分割區；首次啟動建議接內顯輸出、verbose 觀察進桌面。
8. **驅動層（可選，獨立工程）**：NullMoth 驅動走 `/Library/Extensions + AuxKC`，與 OpenCore 注入無關；其安裝與系統級要求（SIP／AMFI／boot-args）見其官方 README，**本專案未包含也未驗證**。

### 使用限制（逐條）

1. 本包以「作者機器（Coffee Lake-S + Xeon E-2174G + PRIME Z370M-PLUS II；EFI v1.1-beta 之前為 E-2124G + Z370-F）」為參照；其他平台逐項評估，不可照搬。
2. `model` 注入路徑必須按你自己的 IORegistry 複核。
3. 本包**不提供** NVIDIA 驅動；NullMoth 為獨立第三方專案，其授權（PolyForm Noncommercial）與系統要求自行評估。
4. OpenCL 在 NullMoth 功能範圍內，但 CMP 40HX 上尚未實測；支援程度取決於驅動初始化結果。
5. 公開版不含任何序號類身分資料——這是隱私移除的結果，不是疏漏。

### 實機狀態速覽（2026-12-25 20:24 更新，作者機器實測）

| 項目 | 狀態 | 等級 |
|------|------|------|
| macOS Tahoe 26.7.2 啟動（P630 負責顯示） | ✅ 正常進桌面 | L4 |
| CMP 40HX PCI 列舉 | ✅ 真實 `10DE:1F0B`（本設定注入 `device-id=0x1F02` → 系統資訊顯示 `0x1f02`）· Rev A1 · Subsystem 1043:8804 · x16 Link Up | L4 |
| 裝置名稱顯示 | ✅ 系統資訊 → PCI／圖形卡："NVIDIA CMP 40HX"、`VRAM (Total): 8 GB`、`Metal 支援: Metal 4` | L4 |
| PCIe 鏈路 | ✅ x16 @ **2.5 GT/s（Gen1）**；Gen2/Gen3 解鎖列入第二階段（[ROADMAP-PHASE2](Docs/ROADMAP-PHASE2.md)） | L4 |
| **內顯圖形加速（EFI 層）** | ✅ **已修復**（移除 `-igfxvesa`；P630 Metal 3／動態 VRAM 1536MB／2560×1440@60） | L4 複驗 2026-12-23；BUG-P630-001 FIXED |
| **真實 RM 核心驅動（H7 版）** | ✅ `com.cmp40hx.nvrm7 (0.1)` 經 OC 注入載入並實例化（`IOProbeScore=60000`，SHA `e2c7a02f…`） | L4（2026-12-25 16:42） |
| **L6 輔助 kext（AuxKC）** | ✅ `com.cmp40hx.NVAccel`／`NVRMFB`／`NVRMAGDC`（0.1，原始碼版 3.1）由 AuxKC 載入；舊 `com.nullmoth.NVRM` 已移出（AuxKC `db615456…`／1.72 MB） | L4（2026-12-25 20:24） |
| **RM 裝置門檻（真實）** | ✅ **`nvrm-diag-gate-status = 0 (NV_OK)`**；`passdone=2`、`stage=pass2-ok` | L4（[16 號計劃 §10.5](Docs/research/16-RM-GATE-3B-PLAN.md)） |
| **GSP 載入／GPU 初始化** | ✅ **`nvrm-diag-stage = pass2-ok`、`nvrm-autogo = up`、`NVRMDisplay` nub 已發布、`VRAM (Total): 8 GB`** | L4（[審計日誌 16:42](Logs/CMP40HX-audit-20261225-164256.log)） |
| **L6 Metal（列舉 + compute）** | ✅ **Metal 2 裝置：Intel UHD Graphics 630 + `NVIDIA CMP 40HX (NVMTL over NVIDIA CMP 40HX (NVK TU106-A))`，`command-queue-OK`；`NVAccel` active（`MetalPluginName=../../../Library/GPUBundles/NVMTLDriver`、`IOAccelRevision=2`）；compute 1024/1024 PASS** | L4（[審計 20:24](Logs/CMP40HX-audit-20261225-202443.log) · [compute 20:26](Logs/CMP40HX-metal-compute-20261225-202653.log)） |

### 相容性說明

- **已驗證可用**：Coffee Lake-S 平台 + Xeon + 內顯顯示 + CMP 40HX PCI 列舉（作者機器）。
- **理論相容**：同代 Coffee Lake 桌面平台，按第四節逐項對照後使用。
- **不適用**：AMD 平台、筆記型電腦、較舊晶片組——未測試，不承諾。

### 已知問題（摘要）

1. ~~內顯圖形加速未生效（桌面影格率低）~~ —— **已修復並歸類為 EFI 層設定問題**：根因是 `-igfxvesa` 強制 VESA，2026-11-01 移除，2026-12-23 L4 複驗通過（P630 Metal 3／1536MB 動態 VRAM／2560×1440@60）。與 CMP 40HX 驅動／RM 無關。
2. 板載音效未適配（缺音效補丁元件）。
3. USB 為通用映射，未做板級埠定制。
4. ~~驅動層（NullMoth）全部 NOT TESTED~~ —— **已全部打通**：全新 ID `com.cmp40hx.nvrm7` + 620.70.06 同版本 GSP 韌體經 OC 注入完成真實 RM 門禁與 GSP-RM（L4／L5 PASS）；原始碼版 3.1 三件套經 AuxKC + 3.1 `GPUBundles` 打通 L6，**Metal 列舉 + compute 實測 PASS**（簡中 §23.8）。
5. ~~Vulkan／OpenCL 運算尚未單獨實測~~ **2026-12-27 已實測全部 PASS**（Vulkan 物理位址 BDA 1024/1024、4M、12s LCG 全過；OpenCL 經 CLVK+clspv 列舉到 40HX 並全量通過，見 [證據報告](Docs/evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)）；板載音效、USB 定制、睡眠仍 NOT TESTED；PCIe 目前 Gen1（2.5 GT/s），Gen2/Gen3 與 DP 限制列為第二階段（[ROADMAP-PHASE2](Docs/ROADMAP-PHASE2.md)）。

完整記錄見下文「Bug 記錄」。

### 測試等級與結果

| 等級 | 內容 | 狀態 |
|------|------|------|
| L1 靜態檢查 | plist 解析／ocvalidate 零錯誤／語義稽核 12 項 | ✅ 全部通過 |
| L2 自動化測試 | 工具自測 26 項（含故障注入） | ✅ 26/26 |
| L3 外部硬體證據 | Windows PCI 路徑雙證據／NVIDIA 官方支援表 | ✅ 已歸檔 |
| L4 目標機實測 | 啟動 ✅／PCI 列舉 ✅／**名稱顯示 ✅**／**內顯加速 ✅**／**真實 RM 門禁 `NV_OK` ✅／GSP-RM `pass2-ok` ✅／`NVRMDisplay` + 8GB VRAM ✅**／**L6 Metal / Vulkan / OpenCL 運算 ✅（2026-12-27 全部實測通過，見 [證據](Docs/evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)）**／音效 · USB · 睡眠 ❌ NOT TESTED | **L1–L7 通過**（三類計算 API 均已實測；其餘未測項照實標註） |

**聲明：Metal／Vulkan／OpenCL 運算已於 2026-12-27 全部實測通過（邊界見 [證據](Docs/evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md)）；未驗證項（平台音效／USB／睡眠）仍標 NOT TESTED。**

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
| 9 | OpenCL：上游功能範圍包含，CMP 40HX 未實測——狀態 NOT TESTED | 依據上游 README 修正（2026-11-01） |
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
| 桌面證據歸檔（2026-12-25 補） | [`Archive/CMP40HX-project-archive-20261225.zip`](Archive/CMP40HX-project-archive-20261225.zip)（6.7 MB）：12 份 config 快照結構化清空 + 日誌／zip 內文本全量替換；原始位元組與 zip 雙重掃描 0 命中；說明見 [Archive/README.md](Archive/README.md) |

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
| BUG-CMP-002 | 高 | 無頭運算未實測 | 驅動未安裝 | 階段計畫 | NOT TESTED |
| BUG-CMP-004 | 低 | Subsystem 兩種歷史值（8B04/8804） | 記錄不一致 | 雙側實測定案 0x8804 | — | RESOLVED |
| BUG-CMP-005 | 中 | OpenCL 支援未驗證（上游功能範圍包含） | 裝置初始化未完成 | 階段 B4 驗證 | — | NOT TESTED |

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

第三方 kext 上游與授權：見 [NOTICE](NOTICE)。

### 深度研究文件

Docs/research/01 Windows 硬體取證 · 02 NullMoth 原始碼稽核 · 03 CMP 40HX 適配分析 · 04 Metal 實施計畫 · 09 EFI 來源溯源 · 10 Picker 稽核；Docs/BUG-DETECTION-MATRIX.md · BUG-FIX-LOG.md · INSTALL-LOG.md；專題研究：RM-DEVICE-ADMISSION · GSP-FIRMWARE-LOADING · GPU-INITIALIZATION · METAL-COMPUTE-SUPPORT · VULKAN-COMPUTE-SUPPORT · OPENCL-COMPUTE-SUPPORT · GPU-COMPUTE-VALIDATION · 14-RM-PATCH-100-ROUNDS-REVIEW · **15-BINARY-LEVEL-BUG-AUDIT（全專案 Bug 稽核，必讀）**

### 授權條款

專案檔案（原始碼、腳本、設定範本、文件、圖片與自制二進位檔）：**CMP40HX 非商業署名許可 1.0**（[LICENSE](LICENSE)；源可用 source-available 許可，因含非商業限制，不屬於 OSI 定義的開源許可）：

- **允許**：個人／研究／非商業使用；修改與二次開發；參考本專案思路、方法、架構與經驗（含獨立實作類似方案）。
- **要求**：公開分享、發布衍生作品或在個人宣傳中引用時，須顯著署名（專案名「CMP 40HX macOS / OpenCore EFI 適配工程」＋[倉庫連結](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI)＋如經修改註明「已修改」）；衍生作品須沿用本許可並保留聲明。
- **禁止**：任何商業使用；未經書面許可於商業廣告／推廣／導購／包裝／募資材料／商業案例中引用本專案名稱、作者、截圖、日誌或結論；暗示合作、贊助、認證或背書。
- 隨包分發的第三方 kext／元件歸其上游所有，適用各自授權（見 [NOTICE](NOTICE)），本許可未改變第三方授權。**禁止**：刪除授權與來源聲明後再分發。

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

