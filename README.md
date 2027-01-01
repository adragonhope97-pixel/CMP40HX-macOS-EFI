# CMP 40HX macOS 驱动适配工程

简体中文 | [English](#english) | [繁體中文（中国台湾省）](#繁體中文中国台湾省)

面向 **NVIDIA CMP 40HX（`10DE:1F0B`）** 的 macOS / OpenCore EFI 与**自研驱动面板**工程。

本 README 只展示当前三个交付物：**EFI v3.5**、**EFI v3.55Beta**、**CMP40HX 控制面板 v1.05**；历史版本、旧软件、原理研究与全部测试证据归档在 [`Docs/`](Docs/README.md)，见文末**[功能索引](#功能索引)**与**[文档索引](#文档索引)**。

---

## 简体中文

### 一、EFI v3.5（稳定推荐）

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
- **实测报告**：[`Docs/PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md`](Docs/PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md)；**计算证据**：[`Docs/evidence/`](Docs/evidence/)。

### 二、EFI v3.55Beta（实验性发行，仅供技术人员）

> 这是一次**实验性视频输出解锁**的 Beta 发行 + 最后一代 `40hxGen3 v0.15Beta`，供技术人员研究 DP/DVI 显示解锁并二次修改；**不建议普通用户日常使用**，日常请用 EFI v3.5。

- **EFI `40HXDISP.EFI`（实验视频解锁）**：基于上游 cmpunlocker `40HXUNLK.EFI` 尝试 PDISP 前端熔丝/时钟/UPHY 初始化；**视频全链路当时未完成**，接 DP/DVI 不保证出画面。审计见 [`Docs/40HX-DISPLAY-EFI-AUDIT.md`](Docs/40HX-DISPLAY-EFI-AUDIT.md)。
- **菜单选择**：日常算力请选 `CMP40HX Gen3 Unlock (EFI)`；显示测试项 `CMP40HX Display Unlock Test (EFI)` 仅供技术人员冷启动测试，同一上电周期不要连击多个解锁 EFI。
- **目录与存档**：[`EFI-v3.55Beta-VIDEO-UNLOCK-BETA/`](EFI-v3.55Beta-VIDEO-UNLOCK-BETA/) · [详细说明存档](Docs/archive/v3.55Beta-详细说明存档.md)
- 下载（Release [`v3.55Beta`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/v3.55Beta)）：

| 资产 | 说明 | SHA-256 |
|---|---|---|
| [`CMP40HX-EFI-v3.55Beta.zip`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/download/v3.55Beta/CMP40HX-EFI-v3.55Beta.zip) | 实验显示 EFI + 原 Gen3 EFI 与配置 | `195de87aa1bedba985fb7b82218a40871f033f4b41748e6fe1b665a7401b14fc` |
| [`40hxGen3-v0.15Beta.dmg`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/download/v3.55Beta/40hxGen3-v0.15Beta.dmg) | `40hxGen3` 工具箱 v0.15Beta（控制面板前身，含信号切换页） | `23a555f62fe41d86fb090d13a03b44c7c623da0de7d4f5dc11f54a4e6ca3141e` |

### 三、CMP40HX 控制面板 v1.05（自研驱动面板 · 最新）

**CMP40HX 控制面板是本项目自研的 macOS 原生驱动面板**（SwiftUI 编写，源码完全开源）：参照经典显卡控制面板的「左侧分类树 + 右侧功能页」布局，用原生 SwiftUI + IOKit / RUSD / RM 通道**自行实现**。它不是 NVIDIA 官方软件，也不是 Windows 控制面板的移植或重打包（Windows 官方包仅有 PE 二进制、无源码且依赖 WinRT/DXGI/NVAPI 与 Windows 驱动），不包含 Windows 二进制与 NVIDIA 商标图标。

> **前身声明**：`40hxGen3` 图形界面工具箱（v0.1 / v0.15Beta）是本控制面板的**前身**——其调速、监控、温控、烤机、40HX 独立渲染与信号切换等功能均已并入并升级为控制面板。`40hxGen3` 源码与完整说明已归档：[`Docs/archive/40hxGen3/`](Docs/archive/40hxGen3/) · [`Docs/archive/40hxGen3-v0.1-完整说明存档.md`](Docs/archive/40hxGen3-v0.1-完整说明存档.md)。

**下载**（Release [`controlpanel-v1.05`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/controlpanel-v1.05)）：[`CMP40HX-ControlPanel-1.05.dmg`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/download/controlpanel-v1.05/CMP40HX-ControlPanel-1.05.dmg) + [`.sha256`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/download/controlpanel-v1.05/CMP40HX-ControlPanel-1.05.dmg.sha256) · 源码 [`Tools/CMP40HX-ControlPanel/`](Tools/CMP40HX-ControlPanel/)

- 安装：挂载 DMG → 把 App 拖入「应用程序」→ 首次右键「打开」再确认（ad-hoc 签名，未公证；可自行源码构建）。写入驱动配置、调 PCIe/风扇时会弹管理员授权。
- 构建：`cd Tools/CMP40HX-ControlPanel && bash build-control-panel.sh`（产出 App 与 DMG）；测试：`bash Tests/run-smoke.sh`。

#### 功能详细介绍

##### 功能 1 · 启动宣传首图页

每次启动软件时，在左侧栏右侧的功能区域展示 CMP40HX Gen3 主题首图（完整 16:9 原图）与亮点文字（GSP 加载、三类计算适配、Gen3 x16 解锁），下方内置 **「前往项目 GitHub」** 按钮，点击即在默认浏览器打开本仓库。点击左侧边栏任意功能后该页立即消失，本次运行内不再出现，下次启动再现。

##### 功能 2 · 通过预览调整图像设置（3D 设置 分组）

- 左侧实时生成「**性能**」「**质量**」两张离屏缩略图；右侧大窗口预览**强制指定 40HX Metal 设备**渲染（非核显，左下角标注 `✓ 在 40HX GPU 上渲染` 与实时 FPS；场景为天空渐变 + 斜纹地面纹理 + 高光扭转环，实测约 150 FPS）。
- 提供 `暂停 (P)` 按钮与三个单选：`由 3D 应用程序决定` / `使用“高级 3D 图像”设置`（带「通过高级设置」跳转按钮）/ `使用我的优先选择` 的 `性能 ↔ 质量` 滑块。
- 拖滑块实时改变画面在 1x–8x MSAA、AlphaToCoverage、各向异性/三线性/最近邻采样、Gamma 与锐度之间的变化；点「应用」可把当前预览画质同步回全局 3D 设置档案。

##### 功能 3 · 管理 3D 设置 —— 全局设置（3D 设置 分组）

按经典控制面板「功能 / 设置」双列表格呈现 **29 项设置**，点击任意行底部显示「**说明：**」「**典型的使用情形：**」，支持单项恢复默认、右上角「恢复默认设置」与底部 `应用 / 仅保存档案 / 放弃未写入更改`。29 项中 **26 项绿点真实生效 / 3 项灰点如实标灰**（不设假开关），每项说明区顶部均带 **⚙ 实现：非 Windows 原生接口** 标注：

**（A）驱动 / 硬件级生效（8 项）** — 写入 `/Library/GPUBundles/nvmtl/nvrm610.conf` 用户块或发送 RM 命令，对之后新启动的进程生效：

| 设置项 | 底层实现与实测 |
|---|---|
| 最大帧速率 | `NVMTL_FPS_LIMIT`（驱动原生 Max Frame Rate）。实测设 30 输出 29.99–30.00 FPS、设 60 输出 59.98 FPS、不限速 120.22 FPS，驱动日志输出 `frame-rate limit N fps` |
| 低延时模式 | `NVMTL_GSUB_INFLIGHT`（16/2/1）+ `NVMTL_COMMIT_AHEAD`；实测 `1` 时驱动日志回执 `at most 1 parts in flight` |
| 着色器缓存大小 | `NVMTL_SPVCACHE_OFF` / `NVMTL_SPVCACHE_MAX_MB`（禁用 / 512MB / 1GB / 4GB / 无限制） |
| 线程优化 | `NVMTL_PIPELINE_THREADS` + `NVMTL_PRETRANSLATE_THREADS` |
| 现行方法 | `NVMTL_PRESENT_INLINE` |
| VR 预渲染帧数 | `NVMTL_GSUB_INFLIGHT`（与低延时取较小值合并写入） |
| MetalFX 超分（驱动钩子） | `NVMTL_DLSS` / `NVMTL_DLSS_FG` / `NVMTL_DLSS_RR`；本机未安装 `/Library/NullMoth/dlss` 运行时，界面如实提示 |
| 电源管理模式 | RM `NV2080_CTRL_PERF_BOOST` 硬件升频保持：「最高性能优先」启动 `cmp40hx-power-helper` 守护，实测 BOOST 与 CLEAR 均返回 `status=0x0`；切回自适应自动释放 |

**（B）Metal 全局覆盖层（18 项）** — 顶部「Metal 全局覆盖层」总开关安装的用户态注入库 `/Library/NullMoth/libcmp40hx3d.dylib`（`DYLD_INSERT_LIBRARIES` 经 LaunchAgent `com.cmp40hx.3denv` 全局注入，配置在 `/Library/NullMoth/cmp40hx-3d-override.plist`；可按程序名单独覆盖）：

| 子层 | 项与机制 |
|---|---|
| 采样器层（5 项） | 各向异性过滤、纹理过滤 - 质量 / 三线性优化 / 各向异性采样优化 / 负 LOD 偏移 —— 拦截 `newSamplerStateWithDescriptor:` 改写 `MTLSamplerDescriptor`；负 LOD 偏移用 `lodMinClamp`：「允许」放宽到 -4.0（保留应用更低值）、「锁定」把负值钳到 0 |
| 呈现层（3 项） | 垂直同步、三重缓冲、后台应用程序最大帧速率 —— 强制 `CAMetalLayer` 的 `displaySyncEnabled` / `maximumDrawableCount`，并拦截 `nextDrawable` 节流 |
| 屏幕空间后处理（6 项） | 图像锐化、FXAA、环境光吸收、灰度纠正、MFAA、虚拟现实 - 可变速率超级取样 —— 在 `present` 前对 drawable 做临时纹理后处理（AO / 锐化 / MFAA / VRSS 为屏幕空间近似；VRSS 因原生 `MTLRasterizationRateMap` 本机不支持，用中心注视点 1:1 + 边缘 2×2 邻域平均模拟，「自动」仅 drawable ≥1920×1080 启用） |
| 强制 MSAA（3 项） | 平滑处理 - 模式 / 设置 / 透明度 —— 拦截管线创建与 render pass，使用真实 MSAA 纹理并 resolve |
| OpenGL 渲染 GPU（1 项） | 拦截 SkyLight `SLSAcceleratorForDisplayAlias` 把显示别名加速器替换为 NVAccel，配合 NVAccel kext `IOGLBundleName=AppleMetalOpenGLRenderer`；新启动的 OpenGL 进程落在 40HX：实测 `GL_VENDOR=NVIDIA`、`GL_RENDERER=NVIDIA CMP 40HX (NVMTL over NVIDIA CMP 40HX (NVK TU106-A))`、`GL_VERSION=4.1 Metal - 90.5`，离屏 FBO 读回正确 |

**（C）灰点 · 本机不支持（3 项）**：CUDA - GPUs、CUDA - 系统内存回退策略（本机无 CUDA 后端）、OpenGL GDI 兼容性（Windows 专属）—— 明确标灰禁用并写明原因，不设假开关、不冒称生效。

**实测验证面板**：设置页底部自带三个探针按钮（测试当前面板未写入的选择 / 测试已写入 `nvrm610.conf` 的配置 / 验证电源模式对频率与功耗的影响），在 40HX Metal 设备上跑真实呈现帧并抓取驱动自身输出日志作为回执。

##### 功能 4 · 管理 3D 设置 —— 程序设置（即开启 40HX 独立渲染）

- 顶部以绿色横幅标注 **「程序设置即开启 40HX 独立渲染」**：为每个指定程序建立独立的 40HX 渲染 / 计算参数档案。
- **添加程序**：支持选择 `.app` 应用或命令行可执行文件；逐项设置「跟随全局」或单独覆盖，右侧显示当前全局值。
- **程序专属生效通道**：
  1. **最大帧速率按程序名生效**：NVMTL 原生支持 `程序名=帧率,*=默认` 语法（实测给探针配置 `程序名=25,*=0` 时恰好为 **25.00 FPS**），点「应用程序配置到驱动」后正常启动该程序即命中限速。
  2. **带档案启动**：点「以此程序配置启动」把合并后的全局 + 程序环境变量注入目标进程（带 `NVMTL_PROCESS_ENV=1` 确保驱动读取），之后点「读取该程序的驱动日志回执」可核验驱动真实加载的参数。
- **集成 40HX 全权渲染模块**：
  - **40HX 专属渲染管线**：场景 100% 在 40HX Metal 设备着色，输出至 `IOSurface` 再由核显上屏（附跨 GPU 像素一致性自检，实测误差为 0；支持独立大窗口与 1–5 档负载档位）。
  - **指定程序负载实测**：把程序同步到实测列表后，可分别「常规启动」「带环境变量启动」，实时读取 40HX 利用率与温度，客观核实该程序是否把负载交给 40HX（受 macOS SIP 与核显合成架构限制，闭源第三方 App 是否选择 40HX 由其自身/环境变量决定，面板不做虚假注入）。

##### 功能 5 · 系统信息与体检（系统 分组）

- **驱动 / GSP 状态**：NVRM、NVAccel、NVRMFB、NVRMAGDC、GSP 加载状态与版本一眼查看。
- **ESP 7 项体检与一键修复**：读取 EFI 分区 config 与文件；修复只改 `config.plist`（先备份为 `config-before-repair-*.plist`）并创建 `LOGS` 目录，不改动 `NVRM.kext` 与 `40HXUNLK.EFI`。
- **扩展驱动体检与补全（v1.05 新增）**：
  - 「扫描扩展驱动」列出 `/Library/Extensions` 全部扩展（名称 / 版本 / 修改时间 / **是否已载入**），并补列 AuxKC / EFI 注入的第三方扩展（如 NVMeFix、`com.cmp40hx.nvrm7` 等）。
  - **NVAccel / NVRMFB / NVRMAGDC** 缺失时，可从面板内置源（`Resources/KextRepo/`）**一键补全**（管理员授权后写入 `/Library/Extensions`）。
  - **「重建 AuxKC（管理员）」**：以绝对路径调用 `kmutil create -n aux` 重建 `/Library/KernelCollections/AuxiliaryKernelExtensions.kc`，旧文件先备份为 `AuxiliaryKernelExtensions.kc.bak-*`，重启后生效。

##### 功能 6 · 显示与信号输出（显示 分组 · 实验性，默认隐藏）

- 标注 **`实验性功能 · 非技术人员不要使用`**，**默认不出现在侧栏**；需在 `设置 → 实验性功能` 打开开关才浮现（带橙色徽标与警示横幅），关闭立即收回。
- 通过显示器 **DDC/CI** 通道切换物理输入源（核显默认 `0x11`、J5 DVI `0x03`、J1 DP `0x0F`，支持「记当前」自学习；已按硬件实况移除 HDMI 按钮）；试切默认 **30 秒自动切回核显**（可输入 3–600 秒），支持 CoreGraphics 切换 macOS 主桌面。

##### 功能 7 · 性能监控（RUSD）（性能 分组）

**非 root** 直读 40HX 的 RUSD 遥测：功耗、核心频率、GPU 利用率、显存、PCIe 链路状态；实时曲线与数值卡片，是控制面板所有硬件页与超分基准的遥测来源。

##### 功能 8 · 温度与风扇（性能 分组）

实时温度、风扇 RPM；温度保护阈值；手动风扇档位与**可拖拽自定义风扇曲线**；守护看门狗（租约机制，面板退出自动恢复驱动默认策略）。

##### 功能 9 · Gen2 → Gen3 切换（PCIe 链路 分组）

实时读取并显示 `LCAP / LNKSTA / GEN_INFO`（解码出能力代 / 当前代 / 宽度 / GPU 代号），一键下发 `SET_PCIE_SPEED`（Gen1 / Gen2 / Gen3）并回读确认；底层即 `NV2080_CTRL_CMD_BUS_SET_PCIE_SPEED`。

##### 功能 10 · 开机自动 Gen3（PCIe 链路 分组）

安装 / 卸载 LaunchDaemon（`gen3auto`）在开机后自动下发 Gen3 调速；内置 NVRM 未就绪时的自动重试与失败原因落盘。

##### 功能 11 · MetalFX 超分（3D / 计算设置 分组）

- **能力探测（真机实时查询）**：`MTLFXSpatialScalerDescriptor` / `MTLFXTemporalScalerDescriptor` 的 `supportsDevice` 在 40HX 上均为**支持**（Temporal 输入缩放 1.0×–2.0×）；`Frame Interpolator` 与 `Denoised Scaler` 原生不支持，界面如实标注，并提供**转译近似**模式（实验）：帧插值 = Temporal 输出与上一帧 50% 混合、隔帧交替呈现近似 2× 帧率；时域降噪 = Temporal 时域累积 + 3×3 亮度双边降噪。
- **实时预览**：40HX 离屏渲染 960×540 → MetalFX 2× → 1920×1080 → 呈现到页面；六档切换（原生 / 低分辨率直出 / Spatial / Temporal / 帧插值（转译）/ 时域降噪（转译））与实时 FPS。Temporal 管线带 MRT 运动矢量 + 深度 + Halton 2/3 亚像素 jitter。
- **基准与证据**：四组（原生 / 直出 / Spatial / Temporal）各 ≥3 秒、上限 1500 帧，输出 FPS、GPU ms/帧、相对倍数、PSNR，并同步用 RUSD 采功耗 / 频率 / 利用率 / 温度；证据写入 `~/Library/Application Support/CMP40HX-ControlPanel/metalfx-evidence/`（PNG + `report.txt`）。
- **本机实测（`work=1024`）**：原生 1920×1080 **193.1 FPS**；直出 662.0 FPS；**Spatial 2× 481.0 FPS（2.49×，PSNR 29.30 dB）**；**Temporal 2× 217.2 FPS（1.13×，PSNR 30.41 dB）**；峰值 163.9 W / 99% / 1950 MHz。着色负载 512 时 Temporal 仅 0.66×（每帧固定开销 ≈3 ms）。证据见 [`Docs/evidence/metalfx-20261231/`](Docs/evidence/metalfx-20261231/README.md)。

##### 功能 12 · FSR 超分（3D / 计算设置 分组）

从 AMD GPUOpen 官方 `ffx_fsr1.h`（MIT 许可）把 **FSR 空间超分 EASU（12-tap 各向异性上采样）+ RCAS（鲁棒对比度自适应锐化，含降噪权重）** 移植为 Metal Shading Language：

- 三档预览（原生 1080p / 低分辨率直出 / FSR 空间超分）+ RCAS 锐度滑条（0 = 最强锐化，越大越柔）+「离屏自测」（12 帧回读像素统计，非黑像素 100%）。
- 如实标注边界：**FSR 4（最新版）为 AMD RDNA4 独占 ML 硬件路径、本机不可用；FSR 2/3 时域管线官方无 Metal 移植**；本页落地的是 FSR 1.x 空间超分算法。

##### 功能 13 · 显卡主控 / 计算日志（3D / 计算设置 分组）

NVRM / RM 控制入口、计算后端（Metal / Vulkan / OpenCL）状态速览与实时日志；面板内部驱动日志回执也在此查看。

##### 功能 14 · 带宽基准（诊断与压力测试 分组）

Gen1 / Gen2 / Gen3 实时链路下的 H2D / D2H / D2D 带宽对比，验证 Gen3 提速收益。

##### 功能 15 · 烤机与稳定性（诊断与压力测试 分组）

GPU 满载烤机与稳定性报告，带遥测曲线（温度 / 功耗 / 频率 / 利用率），用于验证散热与长期稳定性。

##### 功能 16 · 设置中心（`⌘,`）、多语言与检查更新

- 右上角常驻 **设置** 按钮：**通用**（外观模式 跟随系统/浅色/深色、侧栏底部实时状态显隐、硬件刷新间隔 1s/2s/5s、登录 macOS 自动启动 `SMAppService`、打开配置与日志目录、恢复界面默认偏好）；**语言**（简体中文 / English / 繁體中文 即时切换，覆盖侧栏、3D 设置项/选项/说明、预览页、宣传页与弹窗）；**实验性功能**（显示与信号输出开关与警告）；**关于**（版本、硬件状态、Windows 8.1.969.0 → macOS 功能对照、免责说明）。
- **检查更新**：真实请求本仓库 GitHub Releases API 显示最新发布版本与日期，可一键在浏览器打开发布页。

##### 功能 17 · CLI `cmp40hx-ctl` 与带注释驱动配置

- 命令行工具（源码 [`Tools/CMP40HX-ControlPanel/cmp40hx-ctl.swift`](Tools/CMP40HX-ControlPanel/cmp40hx-ctl.swift)）：`list / status / get / set / unset / reset / diff / backup / restore`，直接读写 `nvrm610.conf` 用户块，标记格式与面板「应用」完全兼容。
- 配套文档：[`NVMTL-DRIVER-KEYS.md`](Tools/CMP40HX-ControlPanel/NVMTL-DRIVER-KEYS.md)（键含义 / 合法值 / Windows 对应 / 实测结论）与 [`nvrm610-user-example.conf`](Tools/CMP40HX-ControlPanel/nvrm610-user-example.conf)（带注释示例）。

#### 版本变更（v1.01 → v1.05）

| 版本 | 主要变化 |
|---|---|
| **v1.05** | 负 LOD 偏移、VR 可变速率超级取样转绿；系统体检新增扩展驱动补全与重建 AuxKC；新增 FSR 超分页；新增 `cmp40hx-ctl` CLI 与带注释驱动键文档；绿项统一「非 Windows 原生接口」实现标注 |
| v1.04 | 修复 OpenGL 渲染 GPU：NVAccel `IOGLBundleName` + SkyLight 拦截，OpenGL 进程落在 40HX（GL 4.1 Metal - 90.5） |
| v1.03 | Metal 全局覆盖层新增屏幕空间后处理（FXAA / 锐化 / AO 近似 / 灰度纠正 / MFAA）与强制 MSAA；新增各向异性采样优化、VR 预渲染帧数 |
| v1.02 | 新增「Metal 全局覆盖层」总开关（DYLD 注入 `libcmp40hx3d.dylib`），各向异性 / 后台帧率 / 垂直同步 / 三重缓冲 / 三线性 / 纹理过滤质量全局生效 |
| v1.01 | 新增 MetalFX 超分页（Spatial / Temporal 实测与证据导出）与 MetalFX 驱动钩子项 |

#### 已知边界（如实说明）

- 视频输出（DP/DVI 点亮显示器）未完成，显示仍由核显负责；OpenCL 须经 CLVK 的 `libOpenCL` 调用。
- Metal 全局覆盖层中 AO / 锐化 / MFAA / VRSS 为屏幕空间近似实现（原生 `MTLRasterizationRateMap` 本机不支持）；负 LOD 偏移在当前 NVMTL 上已真实写入采样器，但后端把负 LOD 归一化到 mip0，画面差异暂不可观察。
- MetalFX `Frame Interpolator` / `Denoised Scaler` 原生路径在本机不可用（仅转译近似）；`/Library/NullMoth/dlss` 运行时未安装。

### 许可与免责声明

项目内容采用 **CC BY-NC-SA 4.0**（Attribution-NonCommercial-ShareAlike 4.0 International，[LICENSE](LICENSE)；官方全文 <https://creativecommons.org/licenses/by-nc-sa/4.0/legalcode.txt>）；随包分发的第三方组件适用各自许可，见 [NOTICE](NOTICE)。

**免责声明**：本项目为独立技术研究，与 NVIDIA Corporation 无隶属关系；不包含、不分发 Windows 控制面板二进制或 NVIDIA 商标图标。EFI / kext / 驱动注入涉及内核与固件层，可能造成无法开机、数据丢失或硬件异常；**视频输出与显示解锁尚未完成**。所有操作（含 `nvrm610.conf`、DYLD 注入、kext 替换与 AuxKC 重建）请自行备份并评估风险，使用者自行承担后果。

---

## English

**CMP 40HX macOS driver adaptation project** — three deliverables: **EFI v3.5** (stable), **EFI v3.55Beta** (experimental) and **CMP40HX Control Panel v1.05** (self-developed driver panel, latest). History, research and evidence are archived in [`Docs/`](Docs/README.md).

### 1. EFI v3.5 (stable, recommended)

PCIe Gen2 → Gen3 x16 unlock: on cold boot pick `CMP40HX Gen3 Unlock (EFI)` in the OpenCore picker (volatile fuse shadow, **no OTP write**), then request the speed change as root in macOS → link trains to **Gen3 x16 (8.0 GT/s)**; Gen2 x16 also works.

| Item | Measured (L4, real machine) |
|---|---|
| EFI unlock | `CMPUNLOCKER-GEN3: RESULT Ok(()) LCAP=00453d03 … gpu_tls=true port_tls=true`, `HANDOFF_READY` |
| Capability / link | `LCAP=0x00454d03` (max Gen3 x16) · `LNKSTA=0x11030140` = **Gen3 x16 · 8.0 GT/s** · `genInfo=0x00022000` |
| Compute on Gen3 | Metal compute **1024/1024 PASS**, link stays Gen3 when idle |
| Compute backends | **Metal (NVMTL)**, **Vulkan (NVK, PhysicalStorageBuffer recommended)**, **OpenCL (CLVK + clspv on NVK)**, **MetalFX Spatial / Temporal** — all adapted and measured |
| Display | iGPU (UHD P630) drives the display; the 40HX has no display head |

Files: [`EFI-v3.5-GEN2-GEN3-VERIFIED/`](EFI-v3.5-GEN2-GEN3-VERIFIED/) · [notes](EFI-v3.5-GEN2-GEN3-VERIFIED-README.md) · [zip](EFI-v3.5-GEN2-GEN3-VERIFIED.zip) · [SHA list](Docs/archive/checksums/CMP40HX-v3.5-20261226-files.sha256). Install via [`Tools/CMP40HX-install-gen3-efi.command`](Tools/CMP40HX-install-gen3-efi.command) or copy `OC/` to the ESP (`PlatformInfo` serials are cleared — generate your own); after boot run `sudo Tools/CMP40HX-gen3-pcie-tool.command gen3` or use the panel's *PCIe Link › Gen2 → Gen3 Switch*. The fuse shadow is volatile: repeat the unlock + speed change after every full power-off (the panel can install a LaunchDaemon for auto Gen3). Report: [`Docs/PCIe-Gen3/`](Docs/PCIe-Gen3/README.md).

### 2. EFI v3.55Beta (experimental, technicians only)

An **experimental video-output unlock** beta plus `40hxGen3 v0.15Beta`. Video output over DP/DVI is **still incomplete**; not for daily use — use EFI v3.5. Audit: [`Docs/40HX-DISPLAY-EFI-AUDIT.md`](Docs/40HX-DISPLAY-EFI-AUDIT.md). Assets (Release [`v3.55Beta`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/v3.55Beta)): `CMP40HX-EFI-v3.55Beta.zip` (`195de87a…`) and `40hxGen3-v0.15Beta.dmg` (`23a555f6…`). Archive: [`Docs/archive/v3.55Beta-详细说明存档.md`](Docs/archive/v3.55Beta-详细说明存档.md).

### 3. CMP40HX Control Panel v1.05 (self-developed driver panel, latest)

**A native macOS SwiftUI driver panel built by this project** (open source). It is **not** NVIDIA software and **not** a port/repack of the Windows panel (that panel ships only PE binaries without source and depends on WinRT/DXGI/NVAPI); no Windows binaries or NVIDIA trademark icons are included. **`40hxGen3` (v0.1 / v0.15Beta) is the predecessor of this panel** — its features were merged and upgraded into the panel; its source and docs are archived in [`Docs/archive/40hxGen3/`](Docs/archive/40hxGen3/).

Download (Release [`controlpanel-v1.05`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/controlpanel-v1.05)): [`CMP40HX-ControlPanel-1.05.dmg`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/download/controlpanel-v1.05/CMP40HX-ControlPanel-1.05.dmg) + `.sha256`. Source: [`Tools/CMP40HX-ControlPanel/`](Tools/CMP40HX-ControlPanel/) (build: `bash build-control-panel.sh`, tests: `bash Tests/run-smoke.sh`).

Features:

1. **Welcome splash** — shown once per launch with highlights and a GitHub button; disappears after picking any sidebar item.
2. **Adjust image settings with preview** — performance/quality thumbnails, live 3D preview pinned to the 40HX, pause (P), three radio modes and a performance ↔ quality slider (MSAA 1x–8x, alpha-to-coverage, filtering, gamma, sharpness) that can be written back to the global profile.
3. **Manage 3D settings — Global (29 items: 26 effective, 3 greyed truthfully)** — classic two-column table with per-item description/typical usage and an "⚙ implementation: non-Windows native interface" note. (A) 8 driver/hardware items: max frame rate (`NVMTL_FPS_LIMIT`, measured 30→29.99–30.00, 60→59.98, unlimited 120.22 FPS), low latency (`NVMTL_GSUB_INFLIGHT` + `NVMTL_COMMIT_AHEAD`), shader cache (`NVMTL_SPVCACHE_*`), thread optimization (`NVMTL_PIPELINE_THREADS` / `NVMTL_PRETRANSLATE_THREADS`), present method (`NVMTL_PRESENT_INLINE`), VR pre-rendered frames (`NVMTL_GSUB_INFLIGHT`), MetalFX driver hooks (`NVMTL_DLSS` / `_FG` / `_RR`, truthful hint without a DLSS runtime), power management (RM `NV2080_CTRL_PERF_BOOST` boost hold). (B) 18 items via the **Metal global override layer** (`libcmp40hx3d.dylib` DYLD injection, `cmp40hx-3d-override.plist`, per-program override): sampler layer 5 (anisotropic filtering, texture quality / trilinear / anisotropic sampling optimization, negative LOD bias via `lodMinClamp`), present layer 3 (vsync, triple buffering, background max FPS via `CAMetalLayer` + `nextDrawable` throttling), screen-space post 6 (sharpen, FXAA, ambient occlusion, gamma correction, MFAA, VR variable-rate supersampling — approximations), forced MSAA 3 (mode / samples / transparency with real resolve), OpenGL rendering GPU 1 (SkyLight `SLSAcceleratorForDisplayAlias` interception + NVAccel `IOGLBundleName=AppleMetalOpenGLRenderer`; verified `GL_VENDOR=NVIDIA`, `GL_VERSION=4.1 Metal - 90.5`). (C) 3 greyed items: CUDA - GPUs, CUDA - sysmem fallback, OpenGL GDI compatibility. Plus three built-in verification probes.
4. **Manage 3D settings — Program settings (= enable dedicated 40HX rendering)** — per-app profiles with follow-global or override; per-program frame rate via the native `name=fps,*=default` syntax (measured 25.00 FPS); launch-with-profile injecting merged env vars (`NVMTL_PROCESS_ENV=1`) with driver-log receipt; embedded 40HX-only render pipeline (IOSurface presentation, cross-GPU pixel self-check with 0 error) and per-program 40HX load measurement.
5. **System information & checkup** — driver/GSP status; ESP 7-item checkup and repair; **extension kext checkup & repair (new in v1.05)**: scans `/Library/Extensions` (version, mtime, loaded), lists AuxKC/EFI-injected third-party kexts, one-click install of missing NVAccel / NVRMFB / NVRMAGDC from the bundled repo, and **Rebuild AuxKC (admin)** via `kmutil` with backup.
6. **Display & signal output (experimental, hidden by default)** — DDC/CI input switching (iGPU `0x11`, J5 DVI `0x03`, J1 DP `0x0F`), learn-current, auto switch back (default 30 s, 3–600 s), CoreGraphics main display switching.
7. **Performance monitor (RUSD)** — rootless power / clock / utilization / VRAM / PCIe telemetry.
8. **Temperature & fans** — live temps, RPM, protection thresholds, manual steps and draggable custom fan curves with a daemon watchdog.
9. **Gen2 → Gen3 switch** — live `LCAP / LNKSTA / GEN_INFO` decode and `SET_PCIE_SPEED` down/up with readback.
10. **Auto Gen3 at boot** — install/uninstall the `gen3auto` LaunchDaemon (with NVRM-not-ready retry and failure logging).
11. **MetalFX upscaling** — live capability probe (Spatial / Temporal supported: measured 193.1 → 481.0 FPS = 2.49×, PSNR 29.30 dB; Temporal 217.2 FPS = 1.13×, PSNR 30.41 dB), four native presets + two translated approximation modes (frame interpolation, temporal denoise) for the unsupported Frame Interpolator / Denoised Scaler, benchmark with RUSD telemetry and PNG/report evidence export.
12. **FSR upscaling** — EASU + RCAS ported from AMD GPUOpen `ffx_fsr1.h` (MIT) to Metal; three preview modes, RCAS sharpness slider, offscreen self-test. FSR 4 requires RDNA4 and is marked unavailable; FSR 2/3 temporal has no official Metal port.
13. **GPU control / compute logs** — NVRM/RM control, compute backend status, live logs.
14. **PCIe bandwidth benchmark** — Gen1 / Gen2 / Gen3 H2D / D2H / D2D comparison.
15. **Stress & stability** — full-load burn-in with telemetry curves and a stability report.
16. **Settings center (⌘,) + tri-language UI + update check** — appearance, refresh interval, login item, folders, language (简体中文 / English / 繁體中文), experimental toggle, about window, and a real GitHub Releases update check.
17. **`cmp40hx-ctl` CLI + annotated driver config** — `list/status/get/set/unset/reset/diff/backup/restore` for the `nvrm610.conf` user block, plus [`NVMTL-DRIVER-KEYS.md`](Tools/CMP40HX-ControlPanel/NVMTL-DRIVER-KEYS.md) and [`nvrm610-user-example.conf`](Tools/CMP40HX-ControlPanel/nvrm610-user-example.conf).

**Limits (truthfully stated)**: video output (DP/DVI) is not done and the iGPU drives the display; OpenCL requires CLVK's `libOpenCL`; AO / sharpen / MFAA / VRSS in the override layer are screen-space approximations (`MTLRasterizationRateMap` unsupported); negative LOD is written to the sampler but the current NVMTL backend normalizes negative LOD to mip0; MetalFX Frame Interpolator / Denoised Scaler native paths are unavailable (translated approximations only); no `/Library/NullMoth/dlss` runtime installed.

**License**: CC BY-NC-SA 4.0 ([LICENSE](LICENSE)); third-party components keep their own licenses ([NOTICE](NOTICE)). Independent research project, not affiliated with NVIDIA Corporation; EFI/kext/injection changes carry risk — back up and evaluate before use.

---

## 繁體中文（中国台湾省）

**CMP 40HX macOS 驅動適配工程** — 目前三個交付物：**EFI v3.5**（穩定）、**EFI v3.55Beta**（實驗性）、**CMP40HX 控制面板 v1.05**（自研驅動面板 · 最新）；歷史版本、舊軟體、原理與證據全部收納於 [`Docs/`](Docs/README.md)。

### 一、EFI v3.5（穩定推薦）

PCIe Gen2 → Gen3 x16 解鎖：冷啟動在 OpenCore 選單選 `CMP40HX Gen3 Unlock (EFI)`（易失熔絲 shadow，**不寫 OTP**），進入 macOS 後以管理員下發調速指令，鏈路訓練到 **Gen3 x16（8.0 GT/s）**；Gen2 x16 中間檔同樣可用。實測：`LCAP=0x00454d03`、`LNKSTA=0x11030140`、`genInfo=0x00022000`，Gen3 下 Metal 計算 1024/1024 PASS；**Metal（NVMTL）、Vulkan（NVK，建議 PhysicalStorageBuffer 尋址）、OpenCL（CLVK + clspv on NVK）、MetalFX Spatial / Temporal** 均已適配驗證；顯示輸出由核顯 UHD P630 負責。檔案：[`EFI-v3.5-GEN2-GEN3-VERIFIED/`](EFI-v3.5-GEN2-GEN3-VERIFIED/) · [版本說明](EFI-v3.5-GEN2-GEN3-VERIFIED-README.md) · [zip](EFI-v3.5-GEN2-GEN3-VERIFIED.zip)。熔絲 shadow 為易失狀態：每次完全關機後需重新 EFI 解鎖 + 調速（面板可安裝 LaunchDaemon 自動 Gen3）。報告：[`Docs/PCIe-Gen3/`](Docs/PCIe-Gen3/README.md)。

### 二、EFI v3.55Beta（實驗性發行，僅供技術人員）

實驗性**視頻輸出解鎖** Beta + `40hxGen3 v0.15Beta`。**視頻全鏈路當時未完成**（接 DP/DVI 不保證出畫面），不建議日常使用，日常請用 EFI v3.5。審計：[`Docs/40HX-DISPLAY-EFI-AUDIT.md`](Docs/40HX-DISPLAY-EFI-AUDIT.md)。下載（Release [`v3.55Beta`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/v3.55Beta)）：`CMP40HX-EFI-v3.55Beta.zip`（`195de87a…`）、`40hxGen3-v0.15Beta.dmg`（`23a555f6…`）。

### 三、CMP40HX 控制面板 v1.05（自研驅動面板 · 最新）

**本專案自研的 macOS 原生驅動面板**（SwiftUI 編寫、源碼開源）；不是 NVIDIA 官方軟體，也不是 Windows 控制面板的移植或重打包（Windows 官方包僅有 PE 二進制、無源碼且依賴 WinRT/DXGI/NVAPI），不含 Windows 二進制與 NVIDIA 商標圖示。**`40hxGen3`（v0.1 / v0.15Beta）為本控制面板的前身**，功能已併入並升級；舊源碼與說明歸檔於 [`Docs/archive/40hxGen3/`](Docs/archive/40hxGen3/)。

下載（Release [`controlpanel-v1.05`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/controlpanel-v1.05)）：[`CMP40HX-ControlPanel-1.05.dmg`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/download/controlpanel-v1.05/CMP40HX-ControlPanel-1.05.dmg) + `.sha256`；源碼 [`Tools/CMP40HX-ControlPanel/`](Tools/CMP40HX-ControlPanel/)。

功能：

1. **啟動宣傳首圖頁** — 每次啟動顯示一次，含亮點與 GitHub 按鈕；點選側欄任一功能即關閉。
2. **透過預覽調整影像設定** — 效能 / 品質縮圖 + 強制綁定 40HX 的即時 3D 預覽、暫停（P）、三個單選與效能↔品質滑桿（MSAA 1x–8x、AlphaToCoverage、濾波、Gamma、銳度），可一鍵寫回全域檔案。
3. **管理 3D 設定 —— 全域設定（29 項：26 項綠點真實生效 / 3 項灰點如實標灰）** — 經典雙列表格 + 逐項「說明 / 典型使用情形」，每項說明區標註「⚙ 實現：非 Windows 原生介面」。（A）**驅動 / 硬體級生效 8 項**：最大畫面速率（`NVMTL_FPS_LIMIT`，實測 30→29.99–30.00、60→59.98、不限速 120.22 FPS）、低延遲模式（`NVMTL_GSUB_INFLIGHT` + `NVMTL_COMMIT_AHEAD`）、著色器快取（`NVMTL_SPVCACHE_*`）、執行緒最佳化（`NVMTL_PIPELINE_THREADS` / `NVMTL_PRETRANSLATE_THREADS`）、現行方法（`NVMTL_PRESENT_INLINE`）、VR 預渲染影格數（`NVMTL_GSUB_INFLIGHT`）、MetalFX 超分驅動鉤子（`NVMTL_DLSS` / `_FG` / `_RR`，無執行時期如實提示）、電源管理模式（RM `NV2080_CTRL_PERF_BOOST` 硬體升頻保持）。（B）**Metal 全域覆蓋層 18 項**（`libcmp40hx3d.dylib` DYLD 注入、`cmp40hx-3d-override.plist`，可按程式名覆蓋）：取樣器層 5 項（各向異性過濾、紋理過濾-品質 / 三線性最佳化 / 各向異性取樣最佳化 / 負 LOD 偏移以 `lodMinClamp` 實作）、呈現層 3 項（垂直同步、三重緩衝、背景最大畫面速率，強制 `CAMetalLayer` 屬性 + `nextDrawable` 節流）、螢幕空間後處理 6 項（銳化、FXAA、環境光遮蔽、灰度糾正、MFAA、VR 可變速率超級取樣，皆為近似）、強制 MSAA 3 項（模式 / 設定 / 透明度，真實 resolve）、OpenGL 渲染 GPU 1 項（攔截 SkyLight `SLSAcceleratorForDisplayAlias` + NVAccel `IOGLBundleName=AppleMetalOpenGLRenderer`；實測 `GL_VENDOR=NVIDIA`、`GL_VERSION=4.1 Metal - 90.5`）。（C）**灰點 3 項**：CUDA - GPUs、CUDA - 系統記憶體回退策略、OpenGL GDI 相容性。另含三個實測驗證探針。
4. **管理 3D 設定 —— 程式設定（即開啟 40HX 獨立渲染）** — 逐程式檔案（跟隨全域或單獨覆蓋）；最大畫面速率支援 NVMTL 原生「程式名=幀率」語法（實測 25.00 FPS）；「以此程式設定啟動」注入合併環境變數（`NVMTL_PROCESS_ENV=1`）並可讀驅動日誌回執；內嵌 40HX 專屬渲染管線（IOSurface 跨 GPU 上屏、像素一致性自檢誤差 0）與指定程式負載實測。
5. **系統資訊與體檢** — 驅動 / GSP 狀態；ESP 7 項體檢與修復；**擴展驅動體檢與補全（v1.05 新增）**：掃描 `/Library/Extensions`（版本 / 修改時間 / 是否已載入）、列出 AuxKC / EFI 注入的第三方擴展，NVAccel / NVRMFB / NVRMAGDC 缺失可從內建源一鍵補全，並提供「重建 AuxKC（管理員）」。
6. **顯示與信號輸出（實驗性，預設隱藏）** — DDC/CI 輸入源切換（核顯 `0x11`、J5 DVI `0x03`、J1 DP `0x0F`）、「記目前」自學習、預設 30 秒自動切回（3–600 秒）、CoreGraphics 切換主桌面。
7. **效能監控（RUSD）** — 非 root 直讀功耗 / 頻率 / 利用率 / 視訊記憶體 / PCIe。
8. **溫度與風扇** — 即時溫度、RPM、溫度保護、手動檔位與可拖曳自訂風扇曲線、守護看門狗。
9. **Gen2 → Gen3 切換** — 即時讀取並解碼 `LCAP / LNKSTA / GEN_INFO`，一鍵 `SET_PCIE_SPEED` 並回讀確認。
10. **開機自動 Gen3** — 安裝 / 卸載 `gen3auto` LaunchDaemon（含 NVRM 未就緒重試與失敗原因落盤）。
11. **MetalFX 超分** — 真機能力探測（Spatial / Temporal 支援：實測 193.1 → 481.0 FPS = 2.49×、PSNR 29.30 dB；Temporal 217.2 FPS = 1.13×、PSNR 30.41 dB），四檔原生預設 + 兩個轉譯近似模式（影格插值、時域降噪，對應原生不支援的 Frame Interpolator / Denoised Scaler），基準含 RUSD 遙測與 PNG / 報告證據匯出。
12. **FSR 超分** — 由 AMD GPUOpen `ffx_fsr1.h`（MIT）移植 **EASU + RCAS** 至 Metal；三檔預覽、RCAS 銳度滑桿、離屏自測。**FSR 4 為 AMD RDNA4 專屬、本機不可用；FSR 2/3 時域管線無官方 Metal 移植**，頁面如實標註。
13. **顯示卡主控 / 計算日誌** — NVRM / RM 控制、計算後端狀態與即時日誌。
14. **頻寬基準** — Gen1 / Gen2 / Gen3 下 H2D / D2H / D2D 頻寬對比。
15. **烤機與穩定性** — 滿載烤機、遙測曲線與穩定性報告。
16. **設定中心（⌘,）+ 三語介面 + 檢查更新** — 外觀、刷新間隔、登入自動啟動、目錄、語言（简体中文 / English / 繁體中文）、實驗性功能、關於視窗與真實 GitHub Releases 檢查更新。
17. **`cmp40hx-ctl` CLI 與帶註解驅動設定** — `list / status / get / set / unset / reset / diff / backup / restore` 直接讀寫 `nvrm610.conf` 使用者區塊，附 [`NVMTL-DRIVER-KEYS.md`](Tools/CMP40HX-ControlPanel/NVMTL-DRIVER-KEYS.md) 與 [`nvrm610-user-example.conf`](Tools/CMP40HX-ControlPanel/nvrm610-user-example.conf)。

**已知邊界（如實說明）**：視頻輸出（DP/DVI）未完成、顯示由核顯負責；OpenCL 需經 CLVK 的 `libOpenCL`；AO / 銳化 / MFAA / VRSS 為螢幕空間近似（`MTLRasterizationRateMap` 本機不支援）；負 LOD 已寫入取樣器但目前 NVMTL 後端把負 LOD 歸一化到 mip0；MetalFX Frame Interpolator / Denoised Scaler 原生路徑不可用（僅轉譯近似）；未安裝 `/Library/NullMoth/dlss` 執行時期。

**授權**：CC BY-NC-SA 4.0（[LICENSE](LICENSE)）；第三方元件適用各自授權（[NOTICE](NOTICE)）。本專案為獨立技術研究，與 NVIDIA Corporation 無隸屬關係；EFI / kext / 注入操作具風險，請自行備份評估。

---

## 功能索引

按控制面板侧栏分组逐项索引（每项含详细介绍链接）：

| # | 功能 | 一句介绍 | 详解 |
|---|---|---|---|
| 1 | 启动宣传首图页 | 每次启动显示一次的主题首图 + GitHub 入口 | [功能 1](#功能-1--启动宣传首图页) |
| 2 | 通过预览调整图像设置 | 40HX 实时 3D 预览 + 性能↔质量滑块，可回写档案 | [功能 2](#功能-2--通过预览调整图像设置3d-设置-分组) |
| 3 | 管理 3D 设置 · 全局设置 | 29 项（8 驱动键 + 18 Metal 全局覆盖层 + 3 灰），说明区带实现标注 | [功能 3](#功能-3--管理-3d-设置--全局设置3d-设置-分组) |
| 4 | 管理 3D 设置 · 程序设置 | 逐程序档案 + 40HX 独立渲染管线 + 按程序名限帧 | [功能 4](#功能-4--管理-3d-设置--程序设置即开启-40hx-独立渲染) |
| 5 | 系统信息与体检 | 驱动/GSP 状态、ESP 7 项体检、扩展驱动补全、重建 AuxKC | [功能 5](#功能-5--系统信息与体检系统-分组) |
| 6 | 显示与信号输出（实验性） | DDC/CI 输入源切换（默认隐藏） | [功能 6](#功能-6--显示与信号输出显示-分组--实验性默认隐藏) |
| 7 | 性能监控（RUSD） | 非 root 直读功耗/频率/利用率/显存/PCIe | [功能 7](#功能-7--性能监控rusd性能-分组) |
| 8 | 温度与风扇 | 温度保护、自定义风扇曲线与守护看门狗 | [功能 8](#功能-8--温度与风扇性能-分组) |
| 9 | Gen2 → Gen3 切换 | 实时链路解码 + `SET_PCIE_SPEED` | [功能 9](#功能-9--gen2--gen3-切换pcie-链路-分组) |
| 10 | 开机自动 Gen3 | 安装/卸载 `gen3auto` LaunchDaemon | [功能 10](#功能-10--开机自动-gen3pcie-链路-分组) |
| 11 | MetalFX 超分 | Spatial 2.49× / Temporal 1.13× 实测 + 转译近似模式 | [功能 11](#功能-11--metalfx-超分3d--计算设置-分组) |
| 12 | FSR 超分 | EASU + RCAS 的 Metal 移植（FSR 4 不可用如实标注） | [功能 12](#功能-12--fsr-超分3d--计算设置-分组) |
| 13 | 显卡主控 / 计算日志 | NVRM/RM 控制、计算后端状态与日志 | [功能 13](#功能-13--显卡主控--计算日志3d--计算设置-分组) |
| 14 | 带宽基准 | Gen1/Gen2/Gen3 H2D/D2H/D2D 对比 | [功能 14](#功能-14--带宽基准诊断与压力测试-分组) |
| 15 | 烤机与稳定性 | 满载烤机 + 遥测曲线 + 稳定性报告 | [功能 15](#功能-15--烤机与稳定性诊断与压力测试-分组) |
| 16 | 设置中心与三语界面 | 外观/刷新/登录项/语言/关于/检查更新 | [功能 16](#功能-16--设置中心-多语言与检查更新) |
| 17 | CLI `cmp40hx-ctl` | 命令行读写 `nvrm610.conf` 用户块 + 带注释配置 | [功能 17](#功能-17--cli-cmp40hx-ctl-与带注释驱动配置) |

配置文件位置：驱动键 `nvrm610.conf`（`/Library/GPUBundles/nvmtl/nvrm610.conf`）· 全局覆盖层配置 `/Library/NullMoth/cmp40hx-3d-override.plist` · 注入库 `/Library/NullMoth/libcmp40hx3d.dylib` · 面板档案 `~/Library/Application Support/CMP40HX-ControlPanel/`。

## 文档索引

### 一、归档（历史版本、旧软件、旧文档）

全量清单见 **[`Docs/archive/README.md`](Docs/archive/README.md)**：

| 分类 | 内容 | 入口 |
|---|---|---|
| 历史 EFI | v3.0（首个 Metal 版本）· v2.0（RM 门禁 `NV_OK` + GSP）· v1.2（本地验证基线）· v1.1-beta（未测试）· v1.0（最早模板） | [`Docs/archive/`](Docs/archive/README.md) |
| 旧软件 | `40hxGen3` 源码（v0.1 九页签 GUI，控制面板前身）、v0.1 完整说明存档、v0.15Beta 说明存档 | [`Docs/archive/40hxGen3/`](Docs/archive/40hxGen3/) |
| 旧 README | 简化前主 README 全文（含全部开发过程、Bug 记录、RM 研究、实验日志、英文与繁体全文） | [`README-历史完整版.md`](Docs/archive/README-历史完整版.md) |
| 工作底稿 | 历次审计、探针源码、NVRM 备份、12 份脱敏 `config.plist` 快照、旧截图、归档 zip | [`Docs/archive/workdrafts/`](Docs/archive/workdrafts/README.md) |
| 日志 | 构建 / 部署 / 验证 / 七层审计 / Metal 计算日志 | [`Docs/archive/logs/`](Docs/archive/logs/) |
| 校验和 | 各版本文件与 zip 的 SHA-256 清单（含 v3.5） | [`Docs/archive/checksums/`](Docs/archive/checksums/) |

### 二、证据（实测日志、截图、复现脚本）

| 证据 | 内容 |
|---|---|
| [`Docs/evidence/metalfx-20261231/`](Docs/evidence/metalfx-20261231/README.md) | MetalFX 四档截图、`report.txt`、harness 与探针输出（Spatial 2.49× / Temporal 1.13×） |
| [`Docs/evidence/v3.55Beta-gsp-gpu-compute-20261227/`](Docs/evidence/v3.55Beta-gsp-gpu-compute-20261227/README.md) | GSP 固件加载、GPU 初始化、Metal 计算日志、RUSD 遥测图、复现脚本 |
| [`Docs/evidence/v3.55Beta-vulkan-opencl-compute-20261227/`](Docs/evidence/v3.55Beta-vulkan-opencl-compute-20261227/README.md) | Vulkan（NVK）与 OpenCL（CLVK + clspv）计算日志、RUSD 曲线、源码与复现脚本 |
| [`Docs/PCIe-Gen3/`](Docs/PCIe-Gen3/README.md) | EFI v3.5 Gen2 / Gen3 x16 实测报告与分段证据 |

### 三、原理研究

| 文档 | 主题 |
|---|---|
| [`Docs/research/11-RM-GATE-CORRECTION.md`](Docs/research/11-RM-GATE-CORRECTION.md) | RM 门禁纠错：`0xF` 是「GPU 无响应」而非「不支持」 |
| [`Docs/research/16-RM-GATE-3B-PLAN.md`](Docs/research/16-RM-GATE-3B-PLAN.md) | RM 设备门禁 3b 主线计划 |
| [`Docs/research/17-L6-METAL-JOURNEY.md`](Docs/research/17-L6-METAL-JOURNEY.md) | L6 Metal 打通全程复盘 |
| [`Docs/research/15-BINARY-LEVEL-BUG-AUDIT.md`](Docs/research/15-BINARY-LEVEL-BUG-AUDIT.md) | 二进制级 Bug 审计与全项目 Bug 史 |
| [`Docs/research/`](Docs/research/) | 其余 9 篇（Windows 硬件审计、NullMoth 源码审计、适配分析、Metal 计划、EFI 溯源、OpenCore picker、探针 10 方案、预启动审计、RM 补丁 100 项审查） |
| [`Docs/RM-DEVICE-ADMISSION.md`](Docs/RM-DEVICE-ADMISSION.md) · [`GPU-INITIALIZATION.md`](Docs/GPU-INITIALIZATION.md) · [`GSP-FIRMWARE-LOADING.md`](Docs/GSP-FIRMWARE-LOADING.md) | RM 准入 / GPU 初始化 / GSP 固件加载 |
| [`Docs/METAL-COMPUTE-SUPPORT.md`](Docs/METAL-COMPUTE-SUPPORT.md) · [`VULKAN-COMPUTE-SUPPORT.md`](Docs/VULKAN-COMPUTE-SUPPORT.md) · [`OPENCL-COMPUTE-SUPPORT.md`](Docs/OPENCL-COMPUTE-SUPPORT.md) · [`GPU-COMPUTE-VALIDATION.md`](Docs/GPU-COMPUTE-VALIDATION.md) | 三类计算后端与端到端验证总表 |
| [`Docs/40HX-DISPLAY-EFI-AUDIT.md`](Docs/40HX-DISPLAY-EFI-AUDIT.md) | v3.55Beta 显示解锁 EFI 审计 |
| [`Docs/BUG-DETECTION-MATRIX.md`](Docs/BUG-DETECTION-MATRIX.md) · [`BUG-FIX-LOG.md`](Docs/BUG-FIX-LOG.md) · [`UNIT-TEST-REPORT.md`](Docs/UNIT-TEST-REPORT.md) · [`REGRESSION-TEST-REPORT.md`](Docs/REGRESSION-TEST-REPORT.md) · [`REMAINING-RISKS.md`](Docs/REMAINING-RISKS.md) | Bug 矩阵、修复日志、单测、回归与遗留风险 |
| [`Docs/INSTALL-LOG.md`](Docs/INSTALL-LOG.md) · [`RESEARCH-LOG-NVRM-GATE.md`](Docs/RESEARCH-LOG-NVRM-GATE.md) · [`ROADMAP-PHASE2.md`](Docs/ROADMAP-PHASE2.md) · [`pci-path-verification.md`](Docs/pci-path-verification.md) | 安装记录、门禁研究日志、路线图、PCI 路径复核 |

### 四、工具、代码与驱动键

| 入口 | 内容 |
|---|---|
| [`Docs/README.md`](Docs/README.md) | Docs 总索引（本表超集） |
| [`Tools/README.md`](Tools/README.md) | 全部脚本 / 工具说明（EFI 部署、Gen3 调速、AuxKC、NVRM 补丁等） |
| [`Tools/CMP40HX-ControlPanel/`](Tools/CMP40HX-ControlPanel/) | 控制面板 v1.05 源码、测试与构建脚本 |
| [`Tools/CMP40HX-ControlPanel/README.md`](Tools/CMP40HX-ControlPanel/README.md) | 控制面板功能、目录结构与构建说明 |
| [`NVMTL-DRIVER-KEYS.md`](Tools/CMP40HX-ControlPanel/NVMTL-DRIVER-KEYS.md) · [`nvrm610-user-example.conf`](Tools/CMP40HX-ControlPanel/nvrm610-user-example.conf) | `NVMTL_*` 驱动键速查 + 带注释配置示例 |
| [`HARDWARE.md`](HARDWARE.md) | 测试平台硬件明细 |
| [`LICENSE`](LICENSE) · [`NOTICE`](NOTICE) | CC BY-NC-SA 4.0 声明与第三方组件许可 |
