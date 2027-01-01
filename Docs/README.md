# Docs — 文档总索引

本目录收纳本项目的**原理研究、测试证据、归档历史与工具说明**。主 README 只保留当前三个交付物（EFI v3.5 / EFI v3.55Beta / 控制面板 v1.05），其余全部在此。

← 返回 [主 README](../README.md)

## 1. 归档（历史版本、旧软件、旧文档）

见 **[`archive/README.md`](archive/README.md)** — 历史 EFI v1.0 / v1.1-beta / v1.2 / v2.0 / v3.0（目录 + zip + 版本说明）、旧软件 `40hxGen3`（源码 + v0.1 完整说明 + v0.15Beta 说明）、旧 README 全文、工作底稿归档、全部日志与 SHA 清单。

## 2. 证据（实测日志、截图、复现脚本）

| 文档 | 内容 |
|---|---|
| [`evidence/metalfx-20261231/`](evidence/metalfx-20261231/README.md) | MetalFX 超分真机实测：Spatial 2.49× / Temporal 1.13×、PSNR 29–30 dB、四档截图与 harness 输出 |
| [`evidence/v3.55Beta-gsp-gpu-compute-20261227/`](evidence/v3.55Beta-gsp-gpu-compute-20261227/README.md) | GSP 固件加载、GPU 初始化、Metal 计算（1024 / 4M）日志、RUSD 遥测与复现脚本 |
| [`evidence/v3.55Beta-vulkan-opencl-compute-20261227/`](evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md) | Vulkan（NVK，PhysicalStorageBuffer）与 OpenCL（CLVK + clspv on NVK）计算验证、RUSD 曲线、源码与复现脚本 |
| [`PCIe-Gen3/`](PCIe-Gen3/README.md) | EFI v3.5 PCIe Gen2 / Gen3 x16 实测报告与分段证据（[完整报告](PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md)） |

## 3. 原理研究

### 3.1 专项研究（`research/`）

| 文档 | 主题 |
|---|---|
| [01-WINDOWS-HARDWARE-AUDIT](research/01-WINDOWS-HARDWARE-AUDIT.md) | Windows 平台硬件与驱动现状审计 |
| [02-NULLMOTH-SOURCE-AUDIT](research/02-NULLMOTH-SOURCE-AUDIT.md) | NullMoth 源码与依赖树审计（含 r620 更正说明） |
| [03-CMP40HX-ADAPTATION-ANALYSIS](research/03-CMP40HX-ADAPTATION-ANALYSIS.md) | CMP 40HX 适配可行性分析 |
| [04-METAL-IMPLEMENTATION-PLAN](research/04-METAL-IMPLEMENTATION-PLAN.md) | Metal 实现路线规划 |
| [09-EFI-PROVENANCE-AND-ORDER-AUDIT](research/09-EFI-PROVENANCE-AND-ORDER-AUDIT.md) | EFI 文件溯源与装载顺序审计 |
| [10-OPENCORE-PICKER-AUDIT](research/10-OPENCORE-PICKER-AUDIT.md) | OpenCore 启动选择器审计 |
| [11-RM-GATE-CORRECTION](research/11-RM-GATE-CORRECTION.md) | RM 门禁结论纠错：`0xF` 是「GPU 无响应」而非「不支持」 |
| [12-PROBE-LOAD-10-PLANS](research/12-PROBE-LOAD-10-PLANS.md) | 探针不加载的 10 方案裁决 |
| [13-PREBOOT-AUDIT](research/13-PREBOOT-AUDIT.md) | 探针加载前的风险审计 |
| [14-RM-PATCH-100-ROUNDS-REVIEW](research/14-RM-PATCH-100-ROUNDS-REVIEW.md) | RM 补丁 100 项错误审查 |
| [15-BINARY-LEVEL-BUG-AUDIT](research/15-BINARY-LEVEL-BUG-AUDIT.md) | 二进制级 Bug 审计与全项目 Bug 史 |
| [16-RM-GATE-3B-PLAN](research/16-RM-GATE-3B-PLAN.md) | RM 设备门禁（3b）单点受控实验计划 |
| [17-L6-METAL-JOURNEY](research/17-L6-METAL-JOURNEY.md) | L6 Metal 打通全程复盘（曲折、误判与思路） |

### 3.2 专题文档（`Docs/` 根）

| 文档 | 主题 |
|---|---|
| [RM-DEVICE-ADMISSION](RM-DEVICE-ADMISSION.md) | NVIDIA Resource Manager 设备准入检查机制研究 |
| [GPU-INITIALIZATION](GPU-INITIALIZATION.md) | RM 生命周期与 GPU 初始化 |
| [GSP-FIRMWARE-LOADING](GSP-FIRMWARE-LOADING.md) | GSP 固件加载与启动流程 |
| [METAL-COMPUTE-SUPPORT](METAL-COMPUTE-SUPPORT.md) | macOS Metal GPU 计算路径 |
| [VULKAN-COMPUTE-SUPPORT](VULKAN-COMPUTE-SUPPORT.md) | Vulkan 计算路径（NVK） |
| [OPENCL-COMPUTE-SUPPORT](OPENCL-COMPUTE-SUPPORT.md) | OpenCL 计算路径（CLVK） |
| [GPU-COMPUTE-VALIDATION](GPU-COMPUTE-VALIDATION.md) | 端到端计算验证总表 |
| [40HX-DISPLAY-EFI-AUDIT](40HX-DISPLAY-EFI-AUDIT.md) | v3.55Beta 显示解锁 EFI（`40HXDISP.EFI`）审计 |
| [RESEARCH-LOG-NVRM-GATE](RESEARCH-LOG-NVRM-GATE.md) | NullMoth 2.6.5 在 CMP 40HX 上的门禁研究日志 |
| [pci-path-verification](pci-path-verification.md) | 在其他机器上复核 CMP 40HX 注入的 PCI 路径 |
| [BUG-DETECTION-MATRIX](BUG-DETECTION-MATRIX.md) · [BUG-FIX-LOG](BUG-FIX-LOG.md) | Bug 检测矩阵与修复记录 |
| [UNIT-TEST-REPORT](UNIT-TEST-REPORT.md) · [REGRESSION-TEST-REPORT](REGRESSION-TEST-REPORT.md) · [REMAINING-RISKS](REMAINING-RISKS.md) | 单测 / 回归 / 遗留风险 |
| [INSTALL-LOG](INSTALL-LOG.md) | NullMoth 驱动安装实机记录 |
| [ROADMAP-PHASE2](ROADMAP-PHASE2.md) | 第一阶段收官与第二阶段企划 |

## 4. 工具与驱动键

| 文档 | 内容 |
|---|---|
| [`Tools/README.md`](../Tools/README.md) | 全部脚本 / 工具说明（EFI 部署、Gen3 调速、AuxKC、NVRM 补丁等） |
| [`Tools/CMP40HX-ControlPanel/README.md`](../Tools/CMP40HX-ControlPanel/README.md) | 控制面板 v1.05 源码、功能与构建说明 |
| [`Tools/CMP40HX-ControlPanel/NVMTL-DRIVER-KEYS.md`](../Tools/CMP40HX-ControlPanel/NVMTL-DRIVER-KEYS.md) | `NVMTL_*` 驱动键速查（含义 / 合法值 / Windows 对应 / 实测结论） |
| [`Tools/CMP40HX-ControlPanel/nvrm610-user-example.conf`](../Tools/CMP40HX-ControlPanel/nvrm610-user-example.conf) | 带注释的 `nvrm610.conf` 用户块示例 |
| [`HARDWARE.md`](../HARDWARE.md) | 测试平台硬件明细 |
