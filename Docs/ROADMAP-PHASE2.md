# ROADMAP — 第一阶段收官与第二阶段企划（PCIe 2.0/3.0 链路 & DP 输出限制）

> 状态：**第一阶段（识别 → RM 门禁 → GSP → GPU 初始化 → Metal 计算）按现状收尾**，v3.0 为当前稳定基线。
> 本文只记录**下一阶段的探索计划**：先尝试解锁 PCIe 2.0 / 3.0 链路速率，进一步评估能否解除 DP 接口/显示输出限制。
> **2026-12-26 状态更新**：A 项（PCIe Gen2/Gen3）已由 **EFI v3.5** 完成并实测通过（Gen2/Gen3 x16；见 [README §23.9](../README.md#239-pcie-gen2gen3-x16-解锁与-efi-v35-2026-12-26) 与 [Docs/PCIe-Gen3 报告](PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md)）；A 节保留为方案存档。**B 项（DP 接口/显示限制）仍为假设驱动、未验证**，失败风险与回滚方式逐项列明；任何尝试不得破坏 v3.0/v3.5 基线（保留 U 盘 `EFI-stable` + `L6 rollback` + ESP 备份）。

## 1. 第一阶段收尾基线（不可回退的成果）

| 项 | 状态 |
|---|---|
| L1–L7 | 全 PASS（见 [README §4.1](../README.md#41-七层状态表不得混同) 与 [EFI v3.0 说明](archive/EFI-v3.0-METAL-VERIFIED-README.md)） |
| Metal 枚举 | `NVIDIA CMP 40HX (NVMTL over NVIDIA CMP 40HX (NVK TU106-A))`；`command-queue-OK` |
| Metal compute | `swift Tools/CMP40HX-metal-compute-test.swift`：1024/1024 回读一致，`commandBuffer status=4` |
| 未验证边界 | Vulkan（`nvmtl/` 已安装但未跑 compute）、OpenCL、板载音频、USB 定制、睡眠 |
| 稳定配置 | `boot-args = -v debug=0x100 keepsyms=1 igfxonln=1 revpatch=sbvmm nvaccel=1 nvfb=1`；`csr-active-config=0x0A43`；AuxKC 三件套 + 3.1 GPUBundles |

## 2. 第二阶段 A：PCIe 链路速率（当前 x16 @ 2.5 GT/s = Gen1）

### 2.1 已知事实

- macOS `system_profiler SPPCIDataType`（本机实测）：`Link Width: x16`、`Link Speed: 2.5 GT/s`、`Link up`。
- 平台：Intel Xeon E-2174G（Coffee Lake-S，CPU 直连 PCIe 3.0）× ASUS PRIME Z370M-PLUS II；GPU 为 TU106 系 CMP 40HX（物理 x16 金手指）。
- CMP 40HX 为矿卡衍生型号，vBIOS 与板卡设计可能与消费级 TU106（RTX 2060 系）不同；当前链路训练结果由 UEFI/BIOS 与 GPU vBIOS 在开机阶段决定，macOS 只是读取链路状态寄存器。
- 现有 Windows 侧取证（[01-WINDOWS-HARDWARE-AUDIT](research/01-WINDOWS-HARDWARE-AUDIT.md)）尚未记录 GPU-Z 的 `Link Speed / Link Width / PCIe Link Capabilities` 对照。

### 2.2 待验证假设（按可能性排序）

| # | 假设 | 验证实验 | 成功判据 | 风险 / 回滚 |
|---|---|---|---|---|
| A1 | 主板 BIOS/PCIe 插槽设置把速率锁在 Gen1（Z370M-PLUS II 有 PCIe speed 选项 / 第二槽电气上限） | 进 BIOS 检查 Primary PCIe / PCIEX16 速率设置（Auto/Gen1/Gen2/Gen3）、Above 4G、Resizable BAR；核对显卡插的是 CPU 直连槽（不是芯片组 x4 槽） | BIOS 设为 Gen3/自动后，Windows GPU-Z 与 macOS `Link Speed` 变为 `8.0 GT/s`（Gen3） | 零风险；BIOS 恢复默认即可 |
| A2 | GPU vBIOS 的 PCIe Link Capability / Link Control 2 最高速率被写成 Gen1（矿卡节流/固定训练） | Windows GPU-Z 读取 `PCIe Link Capabilities`（Max Link Speed）与 `Current Link Speed` 对照；用 `lspci -vvv`（Linux）或 R/W 工具读 PCIe Capability 0x0C–0x1F | Cap 显示 Gen2/Gen3，仅 Current 为 Gen1 → 属训练/策略问题；Cap 上限仅 Gen1 → 属 vBIOS 限制 | 只读，零风险 |
| A3 | UEFI 固件在开机阶段即可通过写 PCIe Link Control 2（Target Link Speed）强制 Gen2/Gen3 并触发重训练 | 在 UEFI Shell 或 OpenCore 前执行自定义 EFI driver：定位 00:01.0/显卡 PCIe Capability → Link Control 2 Target Speed = 2（Gen2）/3（Gen3）+ Retrain Link；Windows 侧可用 `setpci` 先验证可行性 | 重训练后 `Link Status` 变为 5.0/8.0 GT/s 且链路稳定（不出现 AER/掉卡） | 中：错误配置可能训练失败降级或黑屏。保留 U 盘 `EFI-stable`，断电/恢复默认设置 |
| A4 | macOS 只做读取，不主动降速；若 A1/A3 方法在 Windows 已到 Gen3，macOS 也保持 | 对照 Windows 与 macOS 两侧当前链路速率；在 Windows 强制 Gen3 后进 macOS 看 `system_profiler` | 两侧一致 | 只读 |
| A5 | 需刷写同芯片（TU106）消费级 vBIOS 才能解锁 Gen2/Gen3（甚至显示输出） | 核对 PCB 供电/显存/DP 接口与 RTX 2060 系公版差异；仅在具备 CH341A/编程器备份原 vBIOS 与核显/第二显示卡兜底的前提下评估 | 刷写后链路达 Gen3 且稳定、算力/显存无异常 | **高：可能变砖**。必须先完整 dump 原 vBIOS（双份校验）、准备编程器与恢复流程；若板卡无外部供电/接口差异大，不强行刷写 |

### 2.3 建议执行顺序

1. **只读普查**（A1/A2/A4）：Windows 下 GPU-Z 截图 + `lspci -vvv`/注册表导出 + BIOS 设置核对 → 产出《PCIe 链路现状报告》（Cap 上限 / 当前训练 / 插槽拓扑）。
2. 若 A1 可解：改 BIOS → 双侧复测 → 记录到 `Logs/`。
3. 若 Cap 上限为 Gen1：评估 A3（UEFI 写 Link Control 2）作为**非刷写**首选；仅在其不可行且硬件普查通过后，才讨论 A5 刷 vBIOS。
4. 任何 A3/A5 实验只在独立 `EFI-v3.x-pcie` 实验分支/U 盘副本上进行，实验结束无论成败都回写并记录（含失败数据）。

## 3. 第二阶段 B：DP 接口 / 显示输出限制

### 3.1 已知事实与未知

- CMP 40HX 属计算卡/矿卡衍生，**当前实机没有可用的显示输出**；显示由核显 Intel UHD 630 负责（2560×1440@60）。
- 驱动栈现状：`NVRM`（RM+GSP，OC 注入）→ `NVRMFB`（AuxKC，`NVRMNVDAFramebuffer` / `NVRMFBClaim`，已加载但未匹配到显示头）→ `NVRMAGDC`（`NVDAGDCLoader` 已加载，`debug.nvrmfb_agdc=1` 才创建 AGDC 对象）；`NVAccel` 已 `registered/matched/active`。
- 是否「存在物理 DP 接口/走线被 vBIOS 关闭」属于**未验证硬件问题**：需要 PCB 照片、元件位号、vBIOS 内 DP 配置表（Display Configuration / Connector Table）核对，不能先假设「只是软件锁」。

### 3.2 待验证假设与实验

| # | 假设 | 验证实验 | 成功判据 | 风险 |
|---|---|---|---|---|
| B1 | 卡上无物理 DP 连接器（仅理论芯片能力） | 实物勘板：检查 PCB 是否有 DP 座/ESD/耦合电容焊盘，核对 [03-CMP40HX-ADAPTATION-ANALYSIS](research/03-CMP40HX-ADAPTATION-ANALYSIS.md) 的硬件记录 | 若无焊盘 → 结论为「物理不可输出」，仅能保留计算用途；若有空焊盘 → 评估补焊与 vBIOS 配置 | 只读/目视 |
| B2 | vBIOS 的 Display/Connector 配置表把 DP 输出禁用或未配置（矿卡常见） | 解析原 vBIOS（`nvflash` dump）中的 DCB（Display Configuration Block）、connector type、DP link rate 表；对照同芯片 RTX 2060 vBIOS | 找到被关掉的 DP 配置项 | 只读（dump 不写） |
| B3 | 软件栈未打通显示管线：`NVRMFB` 需 `nvrmfb_agdc=1` 才创建 `AppleGraphicsDeviceControl`/显示头，且 AGDC 依赖 WindowServer 与 `MetalPluginName` 的 allow-list（`nvmtl-allow.txt` 禁止 `WindowServer`） | 在已跑通 Metal 的 v3.0 上，尝试 `sudo sysctl -w debug.nvrmfb_agdc=1`，读取 `debug.nvrmfb_agdc_cmds / refused / fbmap` 与 `NVRMDisplay` 的 `connected-displays` | AGDC 实例出现、`IORegistry` 出现可绑定 framebuffer head | 低-中：改 sysctl 重启即恢复；勿同时改 allow-list 让 WindowServer 走 NVIDIA（会与核显冲突） |
| B4 | 若要真正输出，需要 vBIOS 改 connector 表（或 A5 刷写同芯片消费级 vBIOS）+ 物理接口（补焊 DP 座/改线） | 仅在前置条件（PCB 有焊盘、原 vBIOS 已备份、刷写恢复链完备）满足后，以独立实验卡评估 | 外接显示器在 POST/Windows 点亮 → 再评估 macOS | **高**：硬件改焊与刷写均有损毁风险，不影响现有 v3.0 基线 |

### 3.3 判断顺序

1. **先 B1 实物普查**：决定是否存在「解除」的物理前提（无焊盘则 DP 路线封顶为「不可行」，仅保留计算卡定位）。
2. **B2 vBIOS 只读解析**：确认是否存在软件禁用项。
3. **B3 驱动侧小步实验**（sysctl 级、可逆）：明确 `NVRMFB`/`NVRMAGDC` 在 macOS 上的显示管线能力边界。
4. 仅当 B1/B2 都指向「硬件具备、vBIOS 关闭」时，才进入 B4 的高风险改焊/刷写评估。

## 4. 顺手项（低成本，建议先做）

- **Vulkan 计算验证**：`/Library/GPUBundles/nvmtl/` 已带 `libvulkan_nouveau.dylib` + `nvk_icd.json`（NVK），尚未跑 Vulkan compute / `vulkaninfo`；可与 PCIe/DP 实验并行，用于把「L6 = Metal only」边界补齐。
- **OpenCL 验证**：同上，确认是否随 NVK/NVRM 栈可用。
- **文档/证据继续脱敏归档**：后续新日志入 `Logs/` 前跑同一脱敏规则（序列号/MLB/UUID/ROM/MAC 归零）。

## 5. 安全与回滚约定（第二阶段全程有效）

- 实验改动只落在实验分支 / U 盘副本 / 独立备份目录；v3.0 稳定 ESP 备份、AuxKC 备份（`/Library/NullMoth/l6-backup-*`）、U 盘 `EFI-stable` 保持不动。
- 重启前必须写清「预期现象 / 失败现象 / 回滚命令」，失败即回滚并记录失败日志（与第一阶段同样的三遍核查：构建/双份一致/配置 lint）。
- 任何 vBIOS 写入前须双份 dump + SHA-256 记录 + 编程器/恢复路径可用；没有恢复手段不做写入。

## 6. 里程碑（无日期承诺）

| 里程碑 | 内容 | 状态 |
|---|---|---|
| P2-M0 | PCIe 现状只读报告（BIOS/GPU-Z/lspci/vBIOS Cap） | 未开始 |
| P2-M1 | PCIe Gen2/Gen3 非刷写方案验证（A1/A3） | 未开始 |
| P2-M2 | DP 硬件前提普查（B1）+ vBIOS 只读解析（B2） | 未开始 |
| P2-M3 | 驱动侧显示管线边界（B3，`nvrmfb_agdc` sysctl） | 未开始 |
| P2-M4 | （条件触发）vBIOS 刷写/改焊可行性报告，或明确「物理不可行」结论 | 未开始 |

---

*第一阶段成果与证据见：[README](../README.md) · [EFI v3.0 说明](archive/EFI-v3.0-METAL-VERIFIED-README.md) · [17 号 L6 复盘](research/17-L6-METAL-JOURNEY.md) · Release `v3.0`。*
