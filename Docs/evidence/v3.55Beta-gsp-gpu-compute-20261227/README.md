# v3.55Beta EFI 下 GSP 加载 / GPU 初始化 / 通用计算实测证据（2026-12-27）

> **🟢 2026-12-27 07:00 重要更新（状态已被后续实测更新）**：本文首次采集时未通过的 **④ Vulkan** 与 **⑤ OpenCL** 两项，随后已在**同一系统、不重启**（GSP ON、PCIe Gen3 x16）条件下查明根因并**全部实测通过**（Vulkan 1024/1024、4M 全量、12s LCG 262,144/262,144 逐位 PASS；OpenCL 经 CLVK+clspv 枚举到 40HX 并完成同样全量逐位校验）。完整新证据、根因 IR 与边界说明见 **[`../v3.55Beta-vulkan-opencl-compute-20261227/README.md`](../v3.55Beta-vulkan-opencl-compute-20261227/README.md)**。下文第 2 节已同步更新最新结论，首次失败的原始日志（`vulkan.log`、`opencl.log`、`summary.txt`）保留作排障历史记录。

> **【声明】** 本次实现与证据供技术人员二次完善或修改使用，不建议普通用户使用。本文严格区分“已实现并有实测证据的功能”与“未实现/未通过的功能”，未实现项绝不标注为成功。

## 1. 测试环境与 EFI 入口
- **EFI 基础**：`v3.55Beta` EFI 包中的 **`CMP40HX Gen3 Unlock (EFI)`**（原 `40HXUNLK.EFI` Gen3 解锁入口，SHA-256 `43fd2722…`）。完全关机冷启动后选择该入口进入 macOS。
- **GSP 状态**：**GSP 开启（ON）**（未关闭 GSP，因为 40HX 的 Metal 加速依赖 GSP）。
- **操作系统**：macOS **26.7.2**（Build `25G332`）。
- **显卡硬件**：ASUS CMP 40HX（硬件真实 ID `10de:1f0b`，Subsystem `1043:8804`；OC `DeviceProperties` 注入的 `0x1f02` 仅为属性伪装，`compatible` 与硬件配置空间仍为 `10de:1f0b`）。
- **加载的内核驱动**（见 [`kernel-and-pci.txt`](kernel-and-pci.txt)）：
  - `com.cmp40hx.nvrm7` (`NVRM`) UUID `8980B7D8-DA73-3B2B-8BBA-897318F98A41`（OC 直接注入的原版 Gen3 NVRM）
  - `com.cmp40hx.NVAccel` UUID `FA4EA4CA-C8B8-3135-9E1D-FC4E5F8835F4`（**本次补丁版**，由开机自动加载守护自动拉起）
  - `com.cmp40hx.NVRMFB` UUID `8ED06253-DB25-3FC6-A0EC-AAE52A60C4FB`
  - `com.cmp40hx.NVRMAGDC` UUID `8886D875-0235-3469-9AF2-2461E6400FC8`
- 本次启动自启加载守护日志（[`nvaccel-autoload.log`](nvaccel-autoload.log)）证明自动加载全流程无需人工干预：开机后 `nvrm-claimed` 1 秒内检测到，随后自动 `kmutil load -b` 完成驱动加载并公开 `MetalPluginName`。

## 2. 各环节验证结果总表

| 关键环节 | 结果 | 核心实测证据 |
|---|---|---|
| **① GSP 固件加载** | **PASS（已实现）** | `NVRM` 节点 `nvrm-diag-stage = "pass2-ok"`、`nvrm-pm = "running"`（RM pass2 完成，本栈 `rm_init_adapter` pass2 必须经过 GSP-RM 启动 RPC 就绪）；GSP 固件 `/Library/NullMoth/nvfw/nvidia/620.70.06/gsp_tu10x.bin` SHA-256 `92af243e48c22325568ce24ef2edf5fa257b9bacc10a18fd38342cddeaf83fd8`；且 GSP 通道 RPC 依赖的 Metal 计算队列与 DMA/计算通道真实执行成功（见 3.4）。 |
| **② 完整的 GPU 初始化（计算栈/显存/总线）** | **PASS（计算栈已实现；显示输出除外）** | PCIe 链路 **Gen3 x16**（`LNKSTA=0x11030140`、`LCAP=0x00454d03`、`genInfo=0x00022000`）；BAR0/BAR1/BAR2 正常映射（`bar0@0xf6000000+0x1000000`、`bar1@0x7f90000000+0x4000000`、`bar2@0x1c:0x7f94000000+0x2000000`）；**显存 8192 MB**（`VRAM,totalMB=8192`）；`NVRM` `pass2-ok` + `NVAccel` `registered/matched/active`（`NVAccelEnabledFrom="start"`、`NVAccelEnableCount=1`）且 `MetalPluginName` 已发布；`system_profiler SPDisplaysDataType` 识别 `NVIDIA CMP 40HX`、`VRAM 8 GB`。**边界说明**：显示头仍为 `heads 0x0`（视频输出未实现，本文不声称视频输出成功）。 |
| **③ Metal 通用计算** | **PASS（已实现，全量数值校验通过）** | 见下方第 3 节详细数值与硬件遥测数据。 |
| **④ Vulkan（NVK）通用计算** | **✅ 已实测通过（2026-12-27 补测更新；首轮裸描述符路径未通过已查明原因）** | 首轮裸 SSBO 描述符测试因 NAK 丢失描述符缓冲数组偏移，仅写 `out[0]`（末写线程 `idx*3+7`，如 2791，原日志 [`vulkan.log`](vulkan.log)）。改用物理地址 `PhysicalStorageBuffer`（BDA）后：**1024/1024、4,194,304/4,194,304、12s LCG 满载 262,144/262,144 逐位 PASS**，峰值功耗 **145.72W**、1950MHz、利用率 99%。新证据见 [`../v3.55Beta-vulkan-opencl-compute-20261227/`](../v3.55Beta-vulkan-opencl-compute-20261227/README.md)。 |
| **⑤ OpenCL 通用计算** | **✅ 已实测通过（2026-12-27 补测更新，经由 CLVK+clspv）** | 系统原生 Apple `OpenCL.framework` 走 CGL 渲染器列表（只有 Intel UHD 630 与软渲染器，原日志 [`opencl.log`](opencl.log)），不含无头 40HX。改用自编译 **CLVK + clspv** 跑在 NVK 上：平台 `clvk` 枚举到设备 `NVIDIA CMP 40HX (NVK TU106-A)`，OpenCL C 源码编译后 **1024/1024、4,194,304/4,194,304、12s LCG 262,144/262,144 逐位 PASS**，峰值功耗 **143.12W**、1935MHz、利用率 98%。新证据见 [`../v3.55Beta-vulkan-opencl-compute-20261227/`](../v3.55Beta-vulkan-opencl-compute-20261227/README.md)。 |

## 3. Metal 通用计算详细证据（真机执行 + 防造假硬件旁证）

### 3.1 设备身份核实（杜绝用核显冒名）
`MTLCopyAllDevices()` 本次返回 **2** 台设备：
1. `Intel(R) UHD Graphics 630`（`IOClass=IntelAccelerator`）
2. **`NVIDIA CMP 40HX (NVMTL over NVIDIA CMP 40HX (NVK TU106-A))`**，`registryID=4294968537`，反查 IORegistry 确认其 `IOClass=NVAccel`、`MetalPluginName=../../../Library/GPUBundles/NVMTLDriver`，`maxBufferLength=4294967295`、`recommendedMaxWorkingSetSize≈5.68 GiB`。

### 3.2 官方基线测试（`src/CMP40HX-metal-compute-test.swift`）
日志 [`official-metal-1024.log`](official-metal-1024.log)：
- `commandQueue OK`，`gpu commandBuffer status: 4 error: nil`（`MTLCommandBufferStatus.completed`）
- **`compute readback: PASS (1024/1024)`**，样本 `p[0]=7, p[10]=37, p[1023]=3076`（公式 `i*3+7`）

### 3.3 扩展分块大数组位精确校验（`src/ComputeVerify.swift`）
对 `out[id] = (inp[id] * 2654435761u) ^ ((id * 40503u) + (inp[id] >> 3))` 执行 **16 次 dispatch × 262,144 线程 = 4,194,304 个 uint32 元素**，CPU 端逐一比对：
- 结果：**`PASS (4194304/4194304 elements)`**（零误差）。

### 3.4 12 秒持续 FMA 重载 + RUSD 硬件遥测（证明真在 40HX 芯片计算）
在 40HX 上持续提交 FMA 计算流水线，同时通过 **RUSD（class `0xde`）共享内存免 root 直读 40HX 自身硬件计数器**，每 250ms 采样一次：

| 指标 | 负载前基线 | 负载期间峰值 / 均值 |
|---|---|---|
| **GPU 核心利用率** | 0% | **峰值 99%**（持续稳定在 93%–99%） |
| **核心频率** | 1470 MHz | **峰值 1935 MHz**（持续 Boost） |
| **整卡功耗** | 44.22 W | **峰值 148.91 W**（平均 142.78 W） |
| **核心温度** | 38.31 °C | **峰值 53.69 °C**（持续上升曲线） |
| **提交 Command Buffer 数** | — | **2096 个（约 13 秒内）** |

原始采样日志见 [`metal-gsp-gpu-init.log`](metal-gsp-gpu-init.log)，可视化遥测曲线图：

![40HX Metal Compute Real-Time Hardware Telemetry](metal-compute-40hx-telemetry.png)

**为什么这是硬证据**：如果 Metal 计算被系统回退到 Intel UHD 630 执行，40HX 的 RUSD 计数器不可能出现功耗从 44W 飙升至 ~149W、核心频率 Boost 到 ~1935MHz、GPU 利用率持续 99%、温度上升十余度的硬件特征。数值全量正确 + 本卡功耗/频率/利用率同步拉满，证明 Metal 通用计算真实跑在 40HX 硅片上。

## 4. 本次“实现”做的改动与复现方法（`repro/`）
原版 `NVAccel` 在 macOS 26 下有两个阻碍 headless Metal 计算的问题：
1. 在 AuxKC 中的 `NVAccel` 开机时未被自动挂载（需手动 `kmutil load -b`）；
2. 手动挂载后，`NVAccel::start()` 会 `removeProperty("MetalPluginName")` 隐藏 Metal 插件名，而恢复条件（帧缓冲注册或 `headlessCheck`）在 0 显示头卡上因 `NVRMFB` 未写 `connected-displays` 及首个 `IOFramebuffer` 归属判断而不满足，导致 `MTLCopyAllDevices()` 看不到 40HX。

本次改动：
- 源码补丁 [`repro/NVAccel-publish-headless-metal.patch`](repro/NVAccel-publish-headless-metal.patch)：在 `NVAccel::start()` 成功 `armHeadlessCheck()` 后立即公开 `MetalPluginName` 并设置 `NVAccelHeadless=true`。WindowServer 已由 `/Library/GPUBundles/nvmtl-allow.txt` 中的 `!WindowServer` 排除，不占用 40HX 作为桌面显示，因此桌面仍稳定留在核显上。
- 开机自动加载守护 [`repro/nvaccel-autoload.sh`](repro/nvaccel-autoload.sh) + [`repro/com.cmp40hx.nvaccel-autoload.plist`](repro/com.cmp40hx.nvaccel-autoload.plist)：等 `nvrm-claimed` 出现后自动按 bundle ID 加载三个 AuxKC 驱动。
- 编译部署脚本（供技术人员审阅后执行）：[`repro/build-and-install-nvaccel.sh`](repro/build-and-install-nvaccel.sh)。

## 5. 原始文件清单
- `metal-gsp-gpu-init.log`：扩展 Metal 校验与 RUSD 采样完整原始日志
- `official-metal-1024.log`：官方 1024 元素 Metal 测试原始输出
- `metal-compute-40hx-telemetry.png`：负载期间功耗/频率/利用率曲线图
- `kernel-and-pci.txt`：`kextstat`、`NVAccel` ioreg 树、`gen3-helper status`、`system_profiler` 原始输出
- `pcie-link-status.txt`：PCIe LNKSTA/LCAP 链路状态
- `gsp-firmware-sha256.txt`：GSP 固件二进制 SHA-256
- `nvaccel-autoload.log`：开机自动加载驱动守护日志
- `vulkan.log`、`opencl.log`：Vulkan 与 OpenCL 未通过的原始实测日志（诚实记录）
- `src/`、`run-all-evidence.sh`：测试源码（Swift/C/Obj-C/SPV）与一键复现脚本
