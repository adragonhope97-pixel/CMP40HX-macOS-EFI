# CMP 40HX macOS 驱动适配工程

面向 **NVIDIA CMP 40HX（`10DE:1F0B`）** 的 macOS / OpenCore EFI 与**自研驱动面板**工程。

本 README 只展示当前三个交付物：**EFI v3.5**、**EFI v3.55Beta**、**CMP40HX 控制面板 v1.05**。历史版本、旧软件、原理研究与全部测试证据已归档至 [`Docs/`](Docs/README.md)，见文末[文档导航](#文档导航)。

简体中文 | [English](#english-brief) | [繁體中文](#繁體中文簡介)

---

## 一、EFI v3.5（稳定推荐）

**PCIe Gen2 → Gen3 x16 解锁**正式版：冷启动在 OpenCore 菜单运行 `CMP40HX Gen3 Unlock (EFI)`（易失熔丝 shadow 解锁，**不写 OTP**），进入 macOS 后以管理员下发调速指令，链路训练到 **Gen3 x16（8.0 GT/s）**；Gen2 中间档同样可用。

| 项 | 实测结果（L4 实机） |
|---|---|
| EFI 解锁 | `CMPUNLOCKER-GEN3: RESULT Ok(()) LCAP=00453d03 … gpu_tls=true port_tls=true`、`HANDOFF_READY` |
| 链路能力 / 当前链路 | `LCAP=0x00454d03`（max Gen3 x16）· `LNKSTA=0x11030140` = **Gen3 x16 · 8.0 GT/s** · `genInfo=0x00022000`（cap=Gen3 cur=Gen3） |
| Gen3 下计算 | Metal compute **1024/1024 PASS**，空闲后保持 Gen3 |
| 计算后端 | **Metal（NVMTL）**、**Vulkan（NVK，推荐 PhysicalStorageBuffer 寻址）**、**OpenCL（CLVK + clspv on NVK）**、**MetalFX Spatial / Temporal** 均已适配并实测通过 |
| 显示 | 由主板核显（UHD P630）正常加速输出；本卡无显示头 |

- **目录与文件**：[`EFI-v3.5-GEN2-GEN3-VERIFIED/`](EFI-v3.5-GEN2-GEN3-VERIFIED/) · [版本说明](EFI-v3.5-GEN2-GEN3-VERIFIED-README.md) · [`EFI-v3.5-GEN2-GEN3-VERIFIED.zip`](EFI-v3.5-GEN2-GEN3-VERIFIED.zip) · [SHA 清单](Docs/archive/checksums/CMP40HX-v3.5-20261226-files.sha256)
- **安装与调速**：运行 [`Tools/CMP40HX-install-gen3-efi.command`](Tools/CMP40HX-install-gen3-efi.command) 或手动把 `OC/` 拷入 ESP 的 `EFI/`（`PlatformInfo` 的 Serial/MLB/UUID/ROM 已清空，需自行生成）→ 冷启动在 OpenCore 菜单选 `CMP40HX Gen3 Unlock (EFI)` → 进系统后 `sudo Tools/CMP40HX-gen3-pcie-tool.command gen3`（或用控制面板「PCIe 链路 › Gen2 → Gen3 切换」）。全部工具见 [`Tools/README.md`](Tools/README.md)。
- **使用边界**：熔丝 shadow 为易失状态，**每次完全关机后需重新走一次 EFI 解锁 + 调速**；可用控制面板「开机自动 Gen3」（LaunchDaemon）自动完成。
- **实测报告**：[`Docs/PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md`](Docs/PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md)

## 二、EFI v3.55Beta（实验性发行，仅供技术人员）

> 这是一次**实验性视频输出解锁**的 Beta 发行 + 最后一代 `40hxGen3 v0.15Beta`，供技术人员研究 DP/DVI 显示解锁并二次修改；**不建议普通用户日常使用**，日常请用 EFI v3.5。

- **EFI `40HXDISP.EFI`（实验视频解锁）**：基于上游 cmpunlocker `40HXUNLK.EFI` 尝试 PDISP 前端熔丝/时钟/UPHY 初始化；**视频全链路当时未完成**，接 DP/DVI 不保证出画面。审计见 [`Docs/40HX-DISPLAY-EFI-AUDIT.md`](Docs/40HX-DISPLAY-EFI-AUDIT.md)。
- **菜单选择**：日常算力请选 `CMP40HX Gen3 Unlock (EFI)`；显示测试项 `CMP40HX Display Unlock Test (EFI)` 仅供技术人员冷启动测试，同一上电周期不要连击多个解锁 EFI。
- **目录与存档**：[`EFI-v3.55Beta-VIDEO-UNLOCK-BETA/`](EFI-v3.55Beta-VIDEO-UNLOCK-BETA/) · [详细说明存档](Docs/archive/v3.55Beta-详细说明存档.md)
- 下载（Release [`v3.55Beta`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/v3.55Beta)）：

| 资产 | 说明 | SHA-256 |
|---|---|---|
| [`CMP40HX-EFI-v3.55Beta.zip`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/download/v3.55Beta/CMP40HX-EFI-v3.55Beta.zip) | 实验显示 EFI + 原 Gen3 EFI 与配置 | `195de87aa1bedba985fb7b82218a40871f033f4b41748e6fe1b665a7401b14fc` |
| [`40hxGen3-v0.15Beta.dmg`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/download/v3.55Beta/40hxGen3-v0.15Beta.dmg) | `40hxGen3` 工具箱 v0.15Beta（控制面板前身，含信号切换页） | `23a555f62fe41d86fb090d13a03b44c7c623da0de7d4f5dc11f54a4e6ca3141e` |

## 三、CMP40HX 控制面板 v1.05（自研驱动面板 · 最新）

**CMP40HX 控制面板是本项目自研的 macOS 原生驱动面板**（SwiftUI 编写，源码完全开源）：参照经典显卡控制面板的「左侧分类树 + 右侧功能页」布局，用原生 SwiftUI + IOKit / RUSD / RM 通道**自行实现**。它不是 NVIDIA 官方软件，也不是 Windows 控制面板的移植或重打包（Windows 官方包仅有 PE 二进制、无源码且依赖 WinRT/DXGI/NVAPI 与 Windows 驱动），不包含 Windows 二进制与 NVIDIA 商标图标。

> **前身声明**：`40hxGen3` 图形界面工具箱（v0.1 / v0.15Beta）是本控制面板的**前身**——其调速、监控、温控、烤机、40HX 独立渲染与信号切换等功能均已并入并升级为控制面板。`40hxGen3` 源码与完整说明已归档：[`Docs/archive/40hxGen3/`](Docs/archive/40hxGen3/) · [`Docs/archive/40hxGen3-v0.1-完整说明存档.md`](Docs/archive/40hxGen3-v0.1-完整说明存档.md)。

**下载**（Release [`controlpanel-v1.05`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/controlpanel-v1.05)）：[`CMP40HX-ControlPanel-1.05.dmg`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/download/controlpanel-v1.05/CMP40HX-ControlPanel-1.05.dmg) + [`.sha256`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/download/controlpanel-v1.05/CMP40HX-ControlPanel-1.05.dmg.sha256) · 源码 [`Tools/CMP40HX-ControlPanel/`](Tools/CMP40HX-ControlPanel/)

- 安装：挂载 DMG → 把 App 拖入「应用程序」→ 首次右键「打开」再确认（ad-hoc 签名，未公证；可自行源码构建）。写入驱动配置、调 PCIe/风扇时会弹管理员授权。
- 构建：`cd Tools/CMP40HX-ControlPanel && bash build-control-panel.sh`（产出 App 与 DMG）；测试：`bash Tests/run-smoke.sh`。

### v1.05 功能

1. **管理 3D 设置 · 全局（29 项：26 绿真实生效 / 3 灰如实标灰）** — 经典双列表格，选中行看「说明 / 典型使用情形」，每项说明区带「⚙ 实现：非 Windows 原生接口」标注：
   - **驱动/硬件级生效（8 项）**：最大帧速率（`NVMTL_FPS_LIMIT`）、低延时模式（`NVMTL_GSUB_INFLIGHT` + `NVMTL_COMMIT_AHEAD`）、着色器缓存大小（`NVMTL_SPVCACHE_*`）、线程优化（`NVMTL_PIPELINE_THREADS` / `NVMTL_PRETRANSLATE_THREADS`）、现行方法（`NVMTL_PRESENT_INLINE`）、VR 预渲染帧数（`NVMTL_GSUB_INFLIGHT`）、MetalFX 超分驱动钩子（`NVMTL_DLSS` / `_FG` / `_RR`，无 dlss 运行时时如实提示）、电源管理模式（RM `NV2080_CTRL_PERF_BOOST` 硬件升频保持）。
   - **Metal 全局覆盖层（18 项，注入库 `libcmp40hx3d.dylib`）**：采样器层 5 项（各向异性过滤、纹理过滤-质量 / 三线性优化 / 各向异性采样优化 / 负 LOD 偏移，拦截 `MTLSamplerDescriptor`，负 LOD 用 `lodMinClamp`）；呈现层 3 项（垂直同步、三重缓冲、后台最大帧速率，强制 `CAMetalLayer` 属性与 `nextDrawable` 节流）；屏幕空间后处理 6 项（锐化、FXAA、环境光吸收、灰度纠正、MFAA、VR 可变速率超级取样——present 前近似处理）；强制 MSAA 3 项（模式 / 设置 / 透明度，拦截管线与 render pass，真实 resolve）；**OpenGL 渲染 GPU**（拦截 SkyLight `SLSAcceleratorForDisplayAlias` + NVAccel kext `IOGLBundleName=AppleMetalOpenGLRenderer`，新启动的 OpenGL 进程落在 40HX：`GL_VENDOR=NVIDIA`、`GL_VERSION=4.1 Metal - 90.5`）。
   - **灰点（3 项，本机无后端，不设假开关）**：CUDA - GPUs、CUDA - 系统内存回退策略、OpenGL GDI 兼容性。
2. **管理 3D 设置 · 程序设置（即开启 40HX 独立渲染）** — 按程序建立档案、逐项覆盖全局；最大帧速率支持 NVMTL 原生「按程序名」语法（实测 `程序名=25,*=0` 恰好 25.00 FPS）；「以此程序配置启动」注入合并后的环境变量并可读回驱动日志回执；内嵌 40HX 专属渲染管线（渲染在 40HX、IOSurface 跨 GPU 上屏、像素一致性自检）与指定程序负载实测。
3. **通过预览调整图像设置** — 强制绑定 40HX 的实时 3D 预览、性能↔质量滑块（实时改变 MSAA / 各向异性 / 三线性 / Gamma / 锐度），可一键回写全局档案。
4. **MetalFX 超分**（3D / 计算设置 分组）— 真机能力探测：Spatial / Temporal 支持（实测 193.1 → 481.0 FPS = 2.49×，PSNR 29.30 dB；Temporal 217.2 FPS = 1.13×，PSNR 30.41 dB），四档实时预览 + 基准 + PNG/报告证据导出；`Frame Interpolator` / `Denoised Scaler` 本机不支持，提供**转译近似**模式（时域帧混合近似帧插值、时域累积 + 双边降噪近似降噪）并如实标注「实验」。
5. **FSR 超分**（3D / 计算设置 分组）— 从 AMD GPUOpen 官方 `ffx_fsr1.h`（MIT）把 **EASU + RCAS** 移植为 Metal：960×540 → 1920×1080 三档预览、RCAS 锐度滑条、离屏自测。**FSR 4 为 AMD RDNA4 独占 ML 路径、本机不可用；FSR 2/3 时域管线无官方 Metal 移植**——页内如实标注。
6. **系统体检 · 扩展驱动体检与补全** — 扫描 `/Library/Extensions`（版本 / 修改时间 / 是否已载入）并列出 AuxKC / EFI 注入的第三方扩展；核心驱动 **NVAccel / NVRMFB / NVRMAGDC** 缺失可从内置源一键补全，并提供「重建 AuxKC（管理员）」。另有 ESP 7 项体检与修复。
7. **硬件监控与调校** — RUSD 非 root 直读功耗/频率/利用率/显存；温度与风扇（自定义曲线 + 守护看门狗）；PCIe `Gen2 → Gen3 切换` 与 `开机自动 Gen3`；带宽基准；满载烤机；显卡主控 / 计算日志。
8. **CLI `cmp40hx-ctl` 与带注释驱动配置** — `list / status / get / set / unset / reset / diff / backup / restore`，直接读写 `nvrm610.conf` 用户块（与面板「应用」格式完全兼容）；配套 [`NVMTL-DRIVER-KEYS.md`](Tools/CMP40HX-ControlPanel/NVMTL-DRIVER-KEYS.md) 键速查与 [`nvrm610-user-example.conf`](Tools/CMP40HX-ControlPanel/nvrm610-user-example.conf) 带注释示例。
9. **界面与杂项** — 简 / 繁 / 英三语即时切换；启动宣传首图页；右上角设置中心（外观、刷新间隔、登录项、检查更新）；实验性「显示与信号输出」（DDC/CI 输入源切换，默认隐藏）。

### v1.01 → v1.05 变更

| 版本 | 主要变化 |
|---|---|
| **v1.05** | 负 LOD 偏移、VR 可变速率超级取样转绿；系统体检新增扩展驱动补全与重建 AuxKC；新增 FSR 超分页；新增 `cmp40hx-ctl` CLI 与带注释驱动键文档；绿项统一「非 Windows 原生接口」实现标注 |
| v1.04 | 修复 OpenGL 渲染 GPU：NVAccel `IOGLBundleName` + SkyLight 拦截，OpenGL 进程落在 40HX（GL 4.1 Metal - 90.5） |
| v1.03 | Metal 全局覆盖层新增屏幕空间后处理（FXAA/锐化/AO 近似/灰度纠正/MFAA）与强制 MSAA；新增各向异性采样优化、VR 预渲染帧数 |
| v1.02 | 新增「Metal 全局覆盖层」总开关（DYLD 注入 `libcmp40hx3d.dylib`），各向异性/后台帧率/垂直同步/三重缓冲/三线性/纹理过滤质量全局生效 |
| v1.01 | 新增 MetalFX 超分页（Spatial/Temporal 实测与证据导出）与 MetalFX 驱动钩子项 |

### 已知边界（如实说明）

- 视频输出（DP/DVI 点亮显示器）未完成，显示仍由核显负责；OpenCL 须经 CLVK 的 `libOpenCL` 调用。
- Metal 全局覆盖层中 AO / 锐化 / MFAA / VRSS 为屏幕空间近似实现（原生 `MTLRasterizationRateMap` 本机不支持）；负 LOD 偏移在当前 NVMTL 上已真实写入采样器，但后端把负 LOD 归一化到 mip0，画面差异暂不可观察。
- MetalFX `Frame Interpolator` / `Denoised Scaler` 原生路径在本机不可用（仅转译近似）；`/Library/NullMoth/dlss` 运行时未安装。

---

## 许可

项目内容采用 **CC BY-NC-SA 4.0**（Attribution-NonCommercial-ShareAlike 4.0 International，[LICENSE](LICENSE)；官方全文 <https://creativecommons.org/licenses/by-nc-sa/4.0/legalcode.txt>）；随包分发的第三方组件适用各自许可，见 [NOTICE](NOTICE)。

**免责声明**：本项目为独立技术研究，与 NVIDIA Corporation 无隶属关系；不包含、不分发 Windows 控制面板二进制或 NVIDIA 商标图标。EFI / kext / 驱动注入涉及内核与固件层，可能造成无法开机、数据丢失或硬件异常；**视频输出与显示解锁尚未完成**。所有操作（含 `nvrm610.conf`、DYLD 注入、kext 替换与 AuxKC 重建）请自行备份并评估风险，使用者自行承担后果。

## 文档导航

| 文档 | 内容 |
|---|---|
| [`Docs/README.md`](Docs/README.md) | Docs 总索引（研究 / 证据 / 归档） |
| [`Docs/archive/README.md`](Docs/archive/README.md) | **历史归档**：历史 EFI v1.0 / v1.1-beta / v1.2 / v2.0 / v3.0、旧软件 `40hxGen3`（含 v0.1 存档、v0.15Beta）、旧 README 全文、工作底稿、日志、校验和 |
| [`Docs/research/`](Docs/research/) | 原理研究：RM 设备门禁纠错与计划、L6 Metal 打通过程、二进制级 bug 审计、NullMoth 源码审计、EFI 溯源审计等 13 篇 |
| [`Docs/evidence/`](Docs/evidence/) | 实测证据：MetalFX（截图/报告/探针）、GSP + GPU 初始化 + Metal 计算、Vulkan / OpenCL 计算（日志、RUSD 曲线、源码、复现脚本） |
| [`Docs/PCIe-Gen3/`](Docs/PCIe-Gen3/) | EFI v3.5 Gen2 / Gen3 x16 实测报告与证据 |
| [`Tools/README.md`](Tools/README.md) | 全部脚本 / 工具说明（部署、调速、AuxKC、NVRM 补丁等） |
| [`Docs/40HX-DISPLAY-EFI-AUDIT.md`](Docs/40HX-DISPLAY-EFI-AUDIT.md) | v3.55Beta 显示解锁 EFI 源码与二进制审计 |
| [`HARDWARE.md`](HARDWARE.md) | 测试平台硬件明细 |

---

## English brief

**CMP 40HX macOS driver adaptation project** — three deliverables:

- **EFI v3.5 (stable, recommended)**: PCIe Gen2 → Gen3 x16 unlock via OpenCore tool `CMP40HX Gen3 Unlock (EFI)` (volatile fuse shadow, no OTP write) + root runtime speed change. Verified: `LNKSTA=0x11030140` (Gen3 x16, 8.0 GT/s), Metal compute 1024/1024 PASS on Gen3; Metal / Vulkan (NVK, PhysicalStorageBuffer) / OpenCL (CLVK) / MetalFX Spatial+Temporal all verified.
- **EFI v3.55Beta (experimental, for technicians only)**: experimental display-unlock EFI (`40HXDISP.EFI`, video output still incomplete) plus `40hxGen3 v0.15Beta`. Not for daily use.
- **CMP40HX Control Panel v1.05 (self-developed driver panel, latest)**: native SwiftUI macOS driver control panel built by this project (not NVIDIA software, not a port of the Windows panel). 29 global 3D settings (26 effective / 3 greyed truthfully) via NVMTL keys, RM commands and the Metal global override layer; per-program settings with 40HX dedicated rendering; image preview; MetalFX upscaling page (Spatial 2.49×, Temporal 1.13× measured) with translated Frame-Interp / Denoised preview modes; FSR upscaling page (EASU+RCAS ported from AMD FidelityFX, FSR 4 needs RDNA4 and is marked unavailable); kext checkup & repair incl. AuxKC rebuild; RUSD monitoring, fan curves, PCIe Gen3 switch; `cmp40hx-ctl` CLI + annotated `NVMTL_*` key docs. **`40hxGen3` is the predecessor of this panel.**
- **History, principles and evidence**: archived under [`Docs/`](Docs/README.md) (older EFI versions, old software, research, test evidence, logs, checksums).
- **License**: CC BY-NC-SA 4.0; third-party components keep their own licenses ([NOTICE](NOTICE)).

## 繁體中文簡介

**CMP 40HX macOS 驅動適配工程** — 目前僅三個交付物：

- **EFI v3.5（穩定推薦）**：PCIe Gen2 → Gen3 x16 解鎖（OpenCore 工具 `CMP40HX Gen3 Unlock (EFI)`，易失熔絲 shadow、不寫 OTP）+ 進入 macOS 後以 root 調速。實測 `LNKSTA=0x11030140`（Gen3 x16 · 8.0 GT/s）、Gen3 下 Metal 計算 1024/1024 PASS；Metal / Vulkan（NVK，PhysicalStorageBuffer）/ OpenCL（CLVK）/ MetalFX Spatial + Temporal 均已驗證。
- **EFI v3.55Beta（實驗性，僅供技術人員）**：實驗性顯示解鎖 EFI（`40HXDISP.EFI`，視頻輸出仍未完成）+ `40hxGen3 v0.15Beta`，不建議日常使用。
- **CMP40HX 控制面板 v1.05（自研驅動面板 · 最新）**：本專案自研的原生 SwiftUI macOS 驅動面板（非 NVIDIA 官方軟體，非 Windows 控制面板移植）。29 項全域 3D 設定（26 項真實生效 / 3 項如實標灰）；程式設定與 40HX 獨立渲染；畫質預覽；MetalFX 超分頁（Spatial 2.49×、Temporal 1.13×）；FSR 超分頁（EASU+RCAS 移植，FSR 4 需 RDNA4 已如實標註不可用）；系統體檢含擴展驅動補全與重建 AuxKC；RUSD 監控、風扇曲線、PCIe Gen3 切換；`cmp40hx-ctl` CLI 與帶註解驅動鍵文件。**`40hxGen3` 為本控制面板前身。**
- **歷史版本、原理與證據**：全部收納於 [`Docs/`](Docs/README.md)（舊 EFI 版本、舊軟體、研究、測試證據、日誌、校驗和）。
- **授權**：CC BY-NC-SA 4.0；第三方元件適用各自授權（[NOTICE](NOTICE)）。
