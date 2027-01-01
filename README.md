# CMP 40HX macOS 驱动适配工程

简体中文 | [English](#english) | [繁體中文（中国台湾省）](#繁體中文中国台湾省)

面向 **NVIDIA CMP 40HX（`10DE:1F0B`）** 的 macOS / OpenCore EFI 与**自研驱动面板**工程。

本 README 只展示当前三个交付物：**EFI v3.5**、**EFI v3.55Beta**、**CMP40HX 控制面板 v1.05**；历史版本、旧软件、原理研究与全部测试证据归档在 [`Docs/`](Docs/README.md)。**功能索引内附于三个语言区块各自末尾**，文档总览见文末**[文档索引](#文档索引)**。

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

NVRM / RM 控制入口、计算后端（Metal / Vulkan / OpenCL）状态速览与实时日志；面板内部驱动日志回执也在此查看。另含 **ROCm 兼容性探测卡**（如实标注）：实时探测 ROCm 安装目录、CLI 工具、AMD GPU（PCI vendor 0x1002）与 Metal AMD 设备——ROCm 为 AMD gfx 架构专属且仅提供 Linux 发行版 / Windows HIP SDK，macOS 无 ROCm 运行时，本机 NVIDIA TU106 不适用；并列出等价已适配后端 Metal / Vulkan / OpenCL，绝不冒称支持。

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

### 功能索引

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
| 13 | 显卡主控 / 计算日志 | NVRM/RM 控制、计算后端状态与 ROCm 兼容性探测 | [功能 13](#功能-13--显卡主控--计算日志3d--计算设置-分组) |
| 14 | 带宽基准 | Gen1/Gen2/Gen3 H2D/D2H/D2D 对比 | [功能 14](#功能-14--带宽基准诊断与压力测试-分组) |
| 15 | 烤机与稳定性 | 满载烤机 + 遥测曲线 + 稳定性报告 | [功能 15](#功能-15--烤机与稳定性诊断与压力测试-分组) |
| 16 | 设置中心与三语界面 | 外观/刷新/登录项/语言/关于/检查更新 | [功能 16](#功能-16--设置中心多语言与检查更新) |
| 17 | CLI `cmp40hx-ctl` | 命令行读写 `nvrm610.conf` 用户块 + 带注释配置 | [功能 17](#功能-17--cli-cmp40hx-ctl-与带注释驱动配置) |

配置文件位置：驱动键 `nvrm610.conf`（`/Library/GPUBundles/nvmtl/nvrm610.conf`）· 全局覆盖层配置 `/Library/NullMoth/cmp40hx-3d-override.plist` · 注入库 `/Library/NullMoth/libcmp40hx3d.dylib` · 面板档案 `~/Library/Application Support/CMP40HX-ControlPanel/`。



---

## English

### 1. EFI v3.5 (stable, recommended)

**PCIe Gen2 → Gen3 x16 unlock** stable release: on cold boot run `CMP40HX Gen3 Unlock (EFI)` from the OpenCore picker (volatile fuse shadow unlock, **no OTP write**); after entering macOS issue the speed-change command as administrator and the link trains to **Gen3 x16 (8.0 GT/s)**; the intermediate Gen2 step also works.

| Item | Measured result (L4, real machine) |
|---|---|
| EFI unlock | `CMPUNLOCKER-GEN3: RESULT Ok(()) LCAP=00453d03 … gpu_tls=true port_tls=true`, `HANDOFF_READY` |
| Link capability / current link | `LCAP=0x00454d03` (max Gen3 x16) · `LNKSTA=0x11030140` = **Gen3 x16 · 8.0 GT/s** · `genInfo=0x00022000` (cap=Gen3 cur=Gen3) |
| Compute on Gen3 | Metal compute **1024/1024 PASS**; stays Gen3 when idle |
| Compute backends | **Metal (NVMTL)**, **Vulkan (NVK, PhysicalStorageBuffer addressing recommended)**, **OpenCL (CLVK + clspv on NVK)**, **MetalFX Spatial / Temporal** — all adapted and measured |
| Display | driven normally with acceleration by the iGPU (UHD P630); this card has no display head |

- **Directory and files**: [`EFI-v3.5-GEN2-GEN3-VERIFIED/`](EFI-v3.5-GEN2-GEN3-VERIFIED/) · [release notes](EFI-v3.5-GEN2-GEN3-VERIFIED-README.md) · [`EFI-v3.5-GEN2-GEN3-VERIFIED.zip`](EFI-v3.5-GEN2-GEN3-VERIFIED.zip) · [SHA list](Docs/archive/checksums/CMP40HX-v3.5-20261226-files.sha256)
- **Install and speed change**: run [`Tools/CMP40HX-install-gen3-efi.command`](Tools/CMP40HX-install-gen3-efi.command) or copy `OC/` manually into the ESP's `EFI/` (`PlatformInfo` Serial/MLB/UUID/ROM are cleared — generate your own) → on cold boot choose `CMP40HX Gen3 Unlock (EFI)` in the OpenCore picker → after boot run `sudo Tools/CMP40HX-gen3-pcie-tool.command gen3` (or use the control panel's "PCIe Link › Gen2 → Gen3 Switch"). All tools: [`Tools/README.md`](Tools/README.md).
- **Usage boundary**: the fuse shadow is volatile, so **after every full power-off you must repeat the EFI unlock + speed change**; the control panel's "Auto Gen3 at boot" (LaunchDaemon) can automate it.
- **Measured report**: [`Docs/PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md`](Docs/PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md); **compute evidence**: [`Docs/evidence/`](Docs/evidence/).

### 2. EFI v3.55Beta (experimental release, technicians only)

> This is a Beta release for **experimental video-output unlock** plus the last-generation `40hxGen3 v0.15Beta`, for technicians to study DP/DVI display unlock and modify further; **not recommended for daily use by ordinary users** — use EFI v3.5 for daily use.

- **EFI `40HXDISP.EFI` (experimental video unlock)**: based on the upstream cmpunlocker `40HXUNLK.EFI`, attempts PDISP front-end fuse/clock/UPHY initialisation; **the full video path was incomplete at that time** and DP/DVI output is not guaranteed. Audit: [`Docs/40HX-DISPLAY-EFI-AUDIT.md`](Docs/40HX-DISPLAY-EFI-AUDIT.md).
- **Picker choice**: for daily compute choose `CMP40HX Gen3 Unlock (EFI)`; the display test entry `CMP40HX Display Unlock Test (EFI)` is for technician cold-boot testing only — do not chain several unlock EFIs in the same power cycle.
- **Directory and archive**: [`EFI-v3.55Beta-VIDEO-UNLOCK-BETA/`](EFI-v3.55Beta-VIDEO-UNLOCK-BETA/) · [detailed notes archive](Docs/archive/v3.55Beta-详细说明存档.md)
- Downloads (Release [`v3.55Beta`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/v3.55Beta)):

| Asset | Description | SHA-256 |
|---|---|---|
| [`CMP40HX-EFI-v3.55Beta.zip`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/download/v3.55Beta/CMP40HX-EFI-v3.55Beta.zip) | Experimental display EFI + original Gen3 EFI and config | `195de87aa1bedba985fb7b82218a40871f033f4b41748e6fe1b665a7401b14fc` |
| [`40hxGen3-v0.15Beta.dmg`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/download/v3.55Beta/40hxGen3-v0.15Beta.dmg) | `40hxGen3` toolbox v0.15Beta (predecessor of the control panel, includes the signal-switch page) | `23a555f62fe41d86fb090d13a03b44c7c623da0de7d4f5dc11f54a4e6ca3141e` |

### 3. CMP40HX Control Panel v1.05 (self-developed driver panel · latest)

**CMP40HX Control Panel is the macOS native driver panel developed by this project itself** (written in SwiftUI, fully open source): following the classic graphics control panel layout of "category tree on the left + feature page on the right", it is **implemented from scratch** with native SwiftUI + IOKit / RUSD / RM channels. It is not NVIDIA official software, and not a port or repack of the Windows control panel (the Windows package ships only PE binaries without source and depends on WinRT/DXGI/NVAPI and the Windows driver); it contains no Windows binaries and no NVIDIA trademark icons.

> **Predecessor statement**: the `40hxGen3` GUI toolbox (v0.1 / v0.15Beta) is the **predecessor** of this control panel — its speed control, monitoring, thermal control, burn-in, dedicated 40HX rendering and signal switching features have all been merged into and upgraded as the control panel. The `40hxGen3` source and full documentation are archived at: [`Docs/archive/40hxGen3/`](Docs/archive/40hxGen3/) · [`Docs/archive/40hxGen3-v0.1-完整说明存档.md`](Docs/archive/40hxGen3-v0.1-完整说明存档.md).

**Download** (Release [`controlpanel-v1.05`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/controlpanel-v1.05)): [`CMP40HX-ControlPanel-1.05.dmg`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/download/controlpanel-v1.05/CMP40HX-ControlPanel-1.05.dmg) + [`.sha256`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/download/controlpanel-v1.05/CMP40HX-ControlPanel-1.05.dmg.sha256) · source [`Tools/CMP40HX-ControlPanel/`](Tools/CMP40HX-ControlPanel/)

- Install: mount the DMG → drag the app into "Applications" → first launch right-click "Open" and confirm once more (ad-hoc signed, not notarised; you can build from source yourself). Administrator authorisation is requested when writing driver configuration, changing PCIe link or fan settings.
- Build: `cd Tools/CMP40HX-ControlPanel && bash build-control-panel.sh` (produces the app and DMG); tests: `bash Tests/run-smoke.sh`.

#### Detailed feature documentation

##### Feature 1 · Welcome splash page

On every launch, the area right of the sidebar shows the CMP40HX Gen3 theme splash (full 16:9 original image) with highlight text (GSP loading, three compute backends adapted, Gen3 x16 unlock); a prominent **"Go to project GitHub"** button below opens this repository in the default browser. Clicking any sidebar item dismisses the page immediately for the rest of this run; it reappears on next launch.

##### Feature 2 · Adjust image settings with preview (3D Settings group)

- On the left, two offscreen thumbnails "**Performance**" and "**Quality**" are generated in real time; on the right, the large preview is **forced to render on the 40HX Metal device** (not the iGPU; bottom-left badge `✓ rendered on the 40HX GPU` plus live FPS; the scene is a sky gradient + striped ground texture + glossy twisted ring, measured about 150 FPS).
- Provides a `Pause (P)` button and three radio options: `Let the 3D application decide` / `Use the advanced 3D image settings` (with a "via advanced settings" jump button) / `Use my preference emphasizing` a `Performance ↔ Quality` slider.
- Dragging the slider changes the picture in real time across 1x–8x MSAA, AlphaToCoverage, anisotropic / trilinear / nearest sampling, Gamma and sharpness; clicking "Apply" writes the current preview quality back to the global 3D settings profile.

##### Feature 3 · Manage 3D settings — Global settings (3D Settings group)

Presents **29 settings** in the classic control panel "Feature / Setting" two-column table; clicking any row shows "**Description:**" and "**Typical usage scenarios:**" at the bottom, with per-row restore-default, top-right "Restore default settings" and bottom `Apply / Save profile only / Discard unwritten changes`. Of the 29 items, **26 green dots take effect for real / 3 grey dots are honestly greyed out** (no fake toggles); every item's description starts with a **⚙ Implementation: non-Windows native interface** note:

**(A) Driver / hardware-level effective (8 items)** — written to the `/Library/GPUBundles/nvmtl/nvrm610.conf` user block or sent as RM commands; effective for processes launched afterwards:

| Setting | Underlying implementation and measurement |
|---|---|
| Max frame rate | `NVMTL_FPS_LIMIT` (driver native Max Frame Rate). Measured: set 30 → 29.99–30.00 FPS, set 60 → 59.98 FPS, unlimited → 120.22 FPS; the driver log prints `frame-rate limit N fps` |
| Low latency mode | `NVMTL_GSUB_INFLIGHT` (16/2/1) + `NVMTL_COMMIT_AHEAD`; measured with `1` the driver log returns `at most 1 parts in flight` |
| Shader cache size | `NVMTL_SPVCACHE_OFF` / `NVMTL_SPVCACHE_MAX_MB` (disabled / 512MB / 1GB / 4GB / unlimited) |
| Threaded optimization | `NVMTL_PIPELINE_THREADS` + `NVMTL_PRETRANSLATE_THREADS` |
| Present method | `NVMTL_PRESENT_INLINE` |
| VR pre-rendered frames | `NVMTL_GSUB_INFLIGHT` (merged with low latency using the smaller value) |
| MetalFX upscaling (driver hooks) | `NVMTL_DLSS` / `NVMTL_DLSS_FG` / `NVMTL_DLSS_RR`; this machine has no `/Library/NullMoth/dlss` runtime, and the UI states so truthfully |
| Power management mode | RM `NV2080_CTRL_PERF_BOOST` hardware boost hold: "Prefer maximum performance" starts the `cmp40hx-power-helper` daemon, measured BOOST and CLEAR both return `status=0x0`; switching back to adaptive releases it automatically |

**(B) Metal global override layer (18 items)** — the user-space injection library `/Library/NullMoth/libcmp40hx3d.dylib` installed by the "Metal global override layer" master switch at the top (`DYLD_INSERT_LIBRARIES` injected globally via LaunchAgent `com.cmp40hx.3denv`, configured in `/Library/NullMoth/cmp40hx-3d-override.plist`; per-program override supported):

| Sub-layer | Items and mechanism |
|---|---|
| Sampler layer (5 items) | Anisotropic filtering, Texture filtering - Quality / Trilinear optimization / Anisotropic sample optimization / Negative LOD bias — intercepts `newSamplerStateWithDescriptor:` and rewrites `MTLSamplerDescriptor`; negative LOD bias uses `lodMinClamp`: "Allow" widens it to -4.0 (a lower app value is kept), "Clamp" forces negative values to 0 |
| Present layer (3 items) | Vertical sync, Triple buffering, Background application max frame rate — forces `CAMetalLayer`'s `displaySyncEnabled` / `maximumDrawableCount` and throttles `nextDrawable` |
| Screen-space post-processing (6 items) | Image sharpening, FXAA, Ambient occlusion, Gamma correction, MFAA, Virtual Reality - Variable Rate Super Sampling — temporary-texture post-processing on the drawable before `present` (AO / sharpen / MFAA / VRSS are screen-space approximations; because native `MTLRasterizationRateMap` is unsupported here, VRSS is simulated with 1:1 at the central fovea + 2×2 neighbourhood average at the edges, and "Auto" only enables it when the drawable is ≥1920×1080) |
| Forced MSAA (3 items) | Antialiasing - Mode / Settings / Transparency — intercepts pipeline creation and the render pass, uses real MSAA textures and resolves them |
| OpenGL rendering GPU (1 item) | Intercepts SkyLight `SLSAcceleratorForDisplayAlias` to replace the display-alias accelerator with NVAccel, together with the NVAccel kext `IOGLBundleName=AppleMetalOpenGLRenderer`; newly launched OpenGL processes land on the 40HX: measured `GL_VENDOR=NVIDIA`, `GL_RENDERER=NVIDIA CMP 40HX (NVMTL over NVIDIA CMP 40HX (NVK TU106-A))`, `GL_VERSION=4.1 Metal - 90.5`, offscreen FBO readback correct |

**(C) Grey dots · unsupported on this machine (3 items)**: CUDA - GPUs, CUDA - Sysmem Fallback Policy (no CUDA backend here), OpenGL GDI compatibility (Windows only) — explicitly greyed out and disabled with the reason written out; no fake toggles, never claimed to take effect.

**Measured verification panel**: at the bottom of the settings page there are three probe buttons (test the panel's current unwritten choices / test the configuration already written to `nvrm610.conf` / verify the effect of power mode on clocks and power consumption); they render real presentation frames on the 40HX Metal device and capture the driver's own log output as receipt.

##### Feature 4 · Manage 3D settings — Program settings (i.e. enable dedicated 40HX rendering)

- A green banner at the top states **"Program settings = enable dedicated 40HX rendering"**: create an independent 40HX rendering / compute parameter profile for each specified program.
- **Add program**: choose a `.app` application or a command-line executable; set each item to "Follow global" or override individually, with the current global value shown on the right.
- **Program-specific effective channels**:
  1. **Max frame rate per program name**: NVMTL natively supports the `program=fps,*=default` syntax (measured: configuring the probe as `program=25,*=0` gives exactly **25.00 FPS**); after clicking "Write program configuration to driver", launching that program normally hits the limit.
  2. **Launch with profile**: clicking "Launch with this program's configuration" injects the merged global + program environment variables into the target process (with `NVMTL_PROCESS_ENV=1` so the driver reads them); later "Read driver log receipt for this program" verifies the parameters the driver actually loaded.
- **Integrated dedicated-40HX rendering module**:
  - **Dedicated 40HX rendering pipeline**: the scene is 100% shaded on the 40HX Metal device, output to an `IOSurface` and then presented by the iGPU (with a cross-GPU pixel consistency self-check, measured error 0; supports a standalone large window and 1–5 load levels).
  - **Per-program load measurement**: after syncing a program to the measurement list, you can "Launch normally" and "Launch with environment variables", reading 40HX utilisation and temperature in real time to objectively verify whether the program hands its load to the 40HX (limited by macOS SIP and the iGPU compositing architecture, whether a closed-source third-party app chooses the 40HX is up to the app itself / environment variables; the panel does no fake injection).

##### Feature 5 · System information and checkup (System group)

- **Driver / GSP status**: NVRM, NVAccel, NVRMFB, NVRMAGDC and GSP load state and versions at a glance.
- **ESP 7-item checkup and one-click repair**: reads the EFI partition config and files; repair only changes `config.plist` (backed up first as `config-before-repair-*.plist`) and creates the `LOGS` directory; it does not touch `NVRM.kext` or `40HXUNLK.EFI`.
- **Extension kext checkup and repair (new in v1.05)**:
  - "Scan extension kexts" lists all kexts in `/Library/Extensions` (name / version / modification time / **whether loaded**), and additionally lists third-party kexts injected via AuxKC / EFI (such as NVMeFix, `com.cmp40hx.nvrm7`, etc.).
  - When **NVAccel / NVRMFB / NVRMAGDC** are missing, they can be **installed in one click** from the panel's built-in source (`Resources/KextRepo/`) (written to `/Library/Extensions` after administrator authorisation).
  - **"Rebuild AuxKC (administrator)"**: calls `kmutil create -n aux` with absolute paths to rebuild `/Library/KernelCollections/AuxiliaryKernelExtensions.kc`; the old file is backed up first as `AuxiliaryKernelExtensions.kc.bak-*`; effective after reboot.

##### Feature 6 · Display and signal output (Display group · experimental, hidden by default)

- Labelled **`Experimental feature · not for non-technical users`** and **absent from the sidebar by default**; it appears only after enabling the switch in `Settings → Experimental features` (with an orange badge and warning banner), and is withdrawn immediately when turned off.
- Switches the physical input source through the monitor's **DDC/CI** channel (iGPU default `0x11`, J5 DVI `0x03`, J1 DP `0x0F`; supports "Remember current" self-learning; the HDMI button has been removed per actual hardware); trial switching defaults to **auto switch back to the iGPU after 30 seconds** (configurable 3–600 seconds), and supports switching the macOS main desktop via CoreGraphics.

##### Feature 7 · Performance monitor (RUSD) (Performance group)

**Non-root** direct reading of 40HX RUSD telemetry: power, core clock, GPU utilisation, VRAM, PCIe link state; real-time curves and numeric cards — the telemetry source for all hardware pages and upscaling benchmarks in the control panel.

##### Feature 8 · Temperature and fans (Performance group)

Real-time temperature, fan RPM; temperature protection threshold; manual fan levels and **draggable custom fan curves**; daemon watchdog (lease mechanism; when the panel exits the driver default policy is restored automatically).

##### Feature 9 · Gen2 → Gen3 switch (PCIe Link group)

Reads and displays `LCAP / LNKSTA / GEN_INFO` in real time (decoded into capability generation / current generation / width / GPU ID), one-click issues `SET_PCIE_SPEED` (Gen1 / Gen2 / Gen3) and reads back to confirm; underneath it is `NV2080_CTRL_CMD_BUS_SET_PCIE_SPEED`.

##### Feature 10 · Auto Gen3 at boot (PCIe Link group)

Installs / uninstalls a LaunchDaemon (`gen3auto`) that issues the Gen3 speed change automatically after boot; includes automatic retry when NVRM is not ready yet and logs failure reasons.

##### Feature 11 · MetalFX upscaling (3D / Compute group)

- **Capability probe (real-time query on device)**: `MTLFXSpatialScalerDescriptor` / `MTLFXTemporalScalerDescriptor` `supportsDevice` both report **supported** on the 40HX (Temporal input scale 1.0×–2.0×); `Frame Interpolator` and `Denoised Scaler` are natively unsupported and labelled truthfully in the UI, with **translated approximation** modes provided (experimental): frame interpolation = Temporal output blended 50% with the previous frame, presented on alternating frames to approximate 2× frame rate; temporal denoise = Temporal temporal accumulation + 3×3 luminance bilateral denoise.
- **Live preview**: 40HX offscreen 960×540 → MetalFX 2× → 1920×1080 → presented on the page; six presets (Native / Low direct / Spatial / Temporal / Frame interpolation (translated) / Temporal denoise (translated)) with live FPS. The Temporal pipeline carries MRT motion vectors + depth + Halton 2/3 sub-pixel jitter.
- **Benchmark and evidence**: four groups (Native / Low direct / Spatial / Temporal), each ≥3 s, capped at 1500 frames, reporting FPS, GPU ms/frame, relative speed-up, PSNR, while sampling power / clock / utilisation / temperature via RUSD; evidence is written to `~/Library/Application Support/CMP40HX-ControlPanel/metalfx-evidence/` (PNG + `report.txt`).
- **Measured on this machine (`work=1024`)**: native 1920×1080 **193.1 FPS**; direct 662.0 FPS; **Spatial 2× 481.0 FPS (2.49×, PSNR 29.30 dB)**; **Temporal 2× 217.2 FPS (1.13×, PSNR 30.41 dB)**; peaks 163.9 W / 99% / 1950 MHz. At shading load 512, Temporal is only 0.66× (fixed cost ≈3 ms per frame). Evidence: [`Docs/evidence/metalfx-20261231/`](Docs/evidence/metalfx-20261231/README.md).

##### Feature 12 · FSR upscaling (3D / Compute group)

Ports **FSR spatial upscaling EASU (12-tap anisotropic upsampling) + RCAS (robust contrast-adaptive sharpening with a denoise weight)** from AMD GPUOpen's official `ffx_fsr1.h` (MIT licence) to Metal Shading Language:

- Three preview modes (native 1080p / low direct / FSR spatial) + RCAS sharpness slider (0 = strongest sharpening, larger = softer) + "Offscreen self-test" (12 frames read back for pixel statistics, non-black pixels 100%).
- Boundaries stated truthfully: **FSR 4 (latest) is an AMD RDNA4-exclusive ML hardware path and unavailable on this machine; FSR 2/3 temporal pipelines have no official Metal port**; this page implements the FSR 1.x spatial upscaling algorithm.

##### Feature 13 · GPU control / compute logs (3D / Compute group)

NVRM / RM control entry, a status overview of the compute backends (Metal / Vulkan / OpenCL) and live logs; the panel's internal driver log receipts are also viewed here. Also includes a **ROCm compatibility probe card** (truthfully labelled): probes ROCm install roots, CLI tools, AMD GPUs (PCI vendor 0x1002) and Metal AMD devices in real time — ROCm is exclusive to AMD gfx architectures and ships only for Linux / Windows HIP SDK, macOS has no ROCm runtime, so the NVIDIA TU106 here is not applicable; the equivalent adapted backends Metal / Vulkan / OpenCL are listed instead, never claiming ROCm support.

##### Feature 14 · Bandwidth benchmark (Diagnostics & stress tests group)

H2D / D2H / D2D bandwidth comparison under the current Gen1 / Gen2 / Gen3 link, verifying the benefit of the Gen3 speed-up.

##### Feature 15 · Burn-in and stability (Diagnostics & stress tests group)

GPU full-load burn-in and stability report with telemetry curves (temperature / power / clock / utilisation), used to verify cooling and long-term stability.

##### Feature 16 · Settings centre (`⌘,`), languages and update check

- A permanent **Settings** button at the top right: **General** (appearance mode: follow system / light / dark; show-hide real-time status at the bottom of the sidebar; hardware refresh interval 1s/2s/5s; launch at login via `SMAppService`; open config and log folders; restore default UI preferences); **Language** (instant switching among 简体中文 / English / 繁體中文, covering sidebar, 3D setting names/options/descriptions, preview page, splash page and dialogs); **Experimental features** (display & signal output switch and warning); **About** (version, hardware status, Windows 8.1.969.0 → macOS feature comparison, disclaimer).
- **Check for updates**: really queries this repository's GitHub Releases API, shows the latest release version and date, and opens the release page in the browser with one click.

##### Feature 17 · `cmp40hx-ctl` CLI and annotated driver configuration

- Command-line tool (source [`Tools/CMP40HX-ControlPanel/cmp40hx-ctl.swift`](Tools/CMP40HX-ControlPanel/cmp40hx-ctl.swift)): `list / status / get / set / unset / reset / diff / backup / restore`, reading and writing the `nvrm610.conf` user block directly, with the same marker format the panel's "Apply" uses.
- Companion docs: [`NVMTL-DRIVER-KEYS.md`](Tools/CMP40HX-ControlPanel/NVMTL-DRIVER-KEYS.md) (key meaning / legal values / Windows equivalent / measured conclusions) and [`nvrm610-user-example.conf`](Tools/CMP40HX-ControlPanel/nvrm610-user-example.conf) (annotated example).

#### Version changes (v1.01 → v1.05)

| Version | Main changes |
|---|---|
| **v1.05** | Negative LOD bias and VR variable-rate supersampling turned green; system checkup adds extension kext repair and AuxKC rebuild; new FSR upscaling page; new `cmp40hx-ctl` CLI and annotated driver-key docs; unified "non-Windows native interface" implementation notes on green items |
| v1.04 | Fixed OpenGL rendering GPU: NVAccel `IOGLBundleName` + SkyLight interception, OpenGL processes land on the 40HX (GL 4.1 Metal - 90.5) |
| v1.03 | Metal global override layer adds screen-space post-processing (FXAA / sharpen / AO approximation / gamma correction / MFAA) and forced MSAA; new anisotropic sample optimisation and VR pre-rendered frames |
| v1.02 | New "Metal global override layer" master switch (DYLD injection of `libcmp40hx3d.dylib`); anisotropic filtering / background frame rate / vsync / triple buffering / trilinear / texture filtering quality take effect globally |
| v1.01 | New MetalFX upscaling page (Spatial / Temporal measurement and evidence export) and MetalFX driver hook items |

#### Known boundaries (stated truthfully)

- Video output (lighting a monitor over DP/DVI) is not finished; the display is still driven by the iGPU; OpenCL must be called through CLVK's `libOpenCL`.
- In the Metal global override layer, AO / sharpen / MFAA / VRSS are screen-space approximations (native `MTLRasterizationRateMap` is unsupported on this machine); negative LOD bias is genuinely written to the sampler on this NVMTL, but the backend normalises negative LOD to mip0, so picture differences are not yet observable.
- MetalFX `Frame Interpolator` / `Denoised Scaler` native paths are unavailable on this machine (translated approximations only); no `/Library/NullMoth/dlss` runtime is installed.

### Licence and disclaimer

Project content is licensed under **CC BY-NC-SA 4.0** (Attribution-NonCommercial-ShareAlike 4.0 International, [LICENSE](LICENSE); official legal text <https://creativecommons.org/licenses/by-nc-sa/4.0/legalcode.txt>); third-party components distributed with it remain under their own licences, see [NOTICE](NOTICE).

**Disclaimer**: this project is independent technical research and is not affiliated with NVIDIA Corporation; it does not contain or distribute Windows control panel binaries or NVIDIA trademark icons. EFI / kext / driver injection touches the kernel and firmware layers and may cause failure to boot, data loss or hardware anomalies; **video output and display unlock are still unfinished**. For all operations (including `nvrm610.conf`, DYLD injection, kext replacement and AuxKC rebuild), back up and evaluate the risk yourself; users bear the consequences.

### Feature index

Indexed per sidebar group (each row links to its detailed section):

| # | Feature | One-line description | Details |
|---|---|---|---|
| 1 | Welcome splash page | Theme splash shown once per launch + GitHub entry | [Feature 1](#feature-1--welcome-splash-page) |
| 2 | Adjust image settings with preview | Live 3D preview on the 40HX + performance↔quality slider, writes back to the profile | [Feature 2](#feature-2--adjust-image-settings-with-preview-3d-settings-group) |
| 3 | Manage 3D settings · Global | 29 items (8 driver keys + 18 Metal global override + 3 grey), implementation notes in descriptions | [Feature 3](#feature-3--manage-3d-settings--global-settings-3d-settings-group) |
| 4 | Manage 3D settings · Program settings | Per-program profiles + dedicated 40HX render pipeline + per-program frame caps | [Feature 4](#feature-4--manage-3d-settings--program-settings-ie-enable-dedicated-40hx-rendering) |
| 5 | System information and checkup | Driver/GSP status, ESP 7-item checkup, kext repair, AuxKC rebuild | [Feature 5](#feature-5--system-information-and-checkup-system-group) |
| 6 | Display and signal output (experimental) | DDC/CI input switching (hidden by default) | [Feature 6](#feature-6--display-and-signal-output-display-group--experimental-hidden-by-default) |
| 7 | Performance monitor (RUSD) | Rootless power / clock / utilisation / VRAM / PCIe | [Feature 7](#feature-7--performance-monitor-rusd-performance-group) |
| 8 | Temperature and fans | Temperature protection, custom fan curves, daemon watchdog | [Feature 8](#feature-8--temperature-and-fans-performance-group) |
| 9 | Gen2 → Gen3 switch | Live link decode + `SET_PCIE_SPEED` | [Feature 9](#feature-9--gen2--gen3-switch-pcie-link-group) |
| 10 | Auto Gen3 at boot | Install/uninstall the `gen3auto` LaunchDaemon | [Feature 10](#feature-10--auto-gen3-at-boot-pcie-link-group) |
| 11 | MetalFX upscaling | Measured Spatial 2.49× / Temporal 1.13× + translated approximation modes | [Feature 11](#feature-11--metalfx-upscaling-3d--compute-group) |
| 12 | FSR upscaling | Metal port of EASU + RCAS (FSR 4 honestly marked unavailable) | [Feature 12](#feature-12--fsr-upscaling-3d--compute-group) |
| 13 | GPU control / compute logs | NVRM/RM control, compute backend status and ROCm compatibility probe | [Feature 13](#feature-13--gpu-control--compute-logs-3d--compute-group) |
| 14 | Bandwidth benchmark | Gen1/2/3 H2D/D2H/D2D comparison | [Feature 14](#feature-14--bandwidth-benchmark-diagnostics--stress-tests-group) |
| 15 | Burn-in and stability | Full-load burn-in + telemetry curves + stability report | [Feature 15](#feature-15--burn-in-and-stability-diagnostics--stress-tests-group) |
| 16 | Settings centre and tri-language UI | Appearance / refresh / login item / language / about / update check | [Feature 16](#feature-16--settings-centre--languages-and-update-check) |
| 17 | CLI `cmp40hx-ctl` | CLI read/write of the `nvrm610.conf` user block + annotated config | [Feature 17](#feature-17--cmp40hx-ctl-cli-and-annotated-driver-configuration) |

Configuration file locations: driver keys `nvrm610.conf` (`/Library/GPUBundles/nvmtl/nvrm610.conf`) · global override layer config `/Library/NullMoth/cmp40hx-3d-override.plist` · injection library `/Library/NullMoth/libcmp40hx3d.dylib` · panel profiles `~/Library/Application Support/CMP40HX-ControlPanel/`.



---

## 繁體中文（中国台湾省）

### 一、EFI v3.5（穩定推薦）

**PCIe Gen2 → Gen3 x16 解鎖**正式版：冷啟動在 OpenCore 選單執行 `CMP40HX Gen3 Unlock (EFI)`（易失熔絲 shadow 解鎖，**不寫 OTP**），進入 macOS 後以管理員下發調速指令，鏈路訓練到 **Gen3 x16（8.0 GT/s）**；Gen2 中間檔同樣可用。

| 項目 | 實測結果（L4 實機） |
|---|---|
| EFI 解鎖 | `CMPUNLOCKER-GEN3: RESULT Ok(()) LCAP=00453d03 … gpu_tls=true port_tls=true`、`HANDOFF_READY` |
| 鏈路能力 / 目前鏈路 | `LCAP=0x00454d03`（max Gen3 x16）· `LNKSTA=0x11030140` = **Gen3 x16 · 8.0 GT/s** · `genInfo=0x00022000`（cap=Gen3 cur=Gen3） |
| Gen3 下計算 | Metal compute **1024/1024 PASS**，閒置後維持 Gen3 |
| 計算後端 | **Metal（NVMTL）**、**Vulkan（NVK，建議 PhysicalStorageBuffer 定址）**、**OpenCL（CLVK + clspv on NVK）**、**MetalFX Spatial / Temporal** 均已適配並實測通過 |
| 顯示 | 由主機板核顯（UHD P630）正常加速輸出；本卡無顯示頭 |

- **目錄與檔案**：[`EFI-v3.5-GEN2-GEN3-VERIFIED/`](EFI-v3.5-GEN2-GEN3-VERIFIED/) · [版本說明](EFI-v3.5-GEN2-GEN3-VERIFIED-README.md) · [`EFI-v3.5-GEN2-GEN3-VERIFIED.zip`](EFI-v3.5-GEN2-GEN3-VERIFIED.zip) · [SHA 清單](Docs/archive/checksums/CMP40HX-v3.5-20261226-files.sha256)
- **安裝與調速**：執行 [`Tools/CMP40HX-install-gen3-efi.command`](Tools/CMP40HX-install-gen3-efi.command) 或手動把 `OC/` 複製到 ESP 的 `EFI/`（`PlatformInfo` 的 Serial/MLB/UUID/ROM 已清空，需自行產生）→ 冷啟動在 OpenCore 選單選 `CMP40HX Gen3 Unlock (EFI)` → 進系統後 `sudo Tools/CMP40HX-gen3-pcie-tool.command gen3`（或用控制面板「PCIe 鏈路 › Gen2 → Gen3 切換」）。全部工具見 [`Tools/README.md`](Tools/README.md)。
- **使用邊界**：熔絲 shadow 為易失狀態，**每次完全關機後需重新走一次 EFI 解鎖 + 調速**；可用控制面板「開機自動 Gen3」（LaunchDaemon）自動完成。
- **實測報告**：[`Docs/PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md`](Docs/PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md)；**計算證據**：[`Docs/evidence/`](Docs/evidence/)。

### 二、EFI v3.55Beta（實驗性發行，僅供技術人員）

> 這是一次**實驗性視頻輸出解鎖**的 Beta 發行 + 最後一代 `40hxGen3 v0.15Beta`，供技術人員研究 DP/DVI 顯示解鎖並二次修改；**不建議一般使用者日常使用**，日常請用 EFI v3.5。

- **EFI `40HXDISP.EFI`（實驗視頻解鎖）**：基於上游 cmpunlocker `40HXUNLK.EFI` 嘗試 PDISP 前端熔絲/時脈/UPHY 初始化；**視頻全鏈路當時未完成**，接 DP/DVI 不保證出畫面。審計見 [`Docs/40HX-DISPLAY-EFI-AUDIT.md`](Docs/40HX-DISPLAY-EFI-AUDIT.md)。
- **選單選擇**：日常算力請選 `CMP40HX Gen3 Unlock (EFI)`；顯示測試項 `CMP40HX Display Unlock Test (EFI)` 僅供技術人員冷啟動測試，同一上電週期不要連按多個解鎖 EFI。
- **目錄與存檔**：[`EFI-v3.55Beta-VIDEO-UNLOCK-BETA/`](EFI-v3.55Beta-VIDEO-UNLOCK-BETA/) · [詳細說明存檔](Docs/archive/v3.55Beta-详细说明存档.md)
- 下載（Release [`v3.55Beta`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/v3.55Beta)）：

| 資產 | 說明 | SHA-256 |
|---|---|---|
| [`CMP40HX-EFI-v3.55Beta.zip`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/download/v3.55Beta/CMP40HX-EFI-v3.55Beta.zip) | 實驗顯示 EFI + 原 Gen3 EFI 與設定 | `195de87aa1bedba985fb7b82218a40871f033f4b41748e6fe1b665a7401b14fc` |
| [`40hxGen3-v0.15Beta.dmg`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/download/v3.55Beta/40hxGen3-v0.15Beta.dmg) | `40hxGen3` 工具箱 v0.15Beta（控制面板前身，含信號切換頁） | `23a555f62fe41d86fb090d13a03b44c7c623da0de7d4f5dc11f54a4e6ca3141e` |

### 三、CMP40HX 控制面板 v1.05（自研驅動面板 · 最新）

**CMP40HX 控制面板是本專案自研的 macOS 原生驅動面板**（SwiftUI 撰寫，原始碼完全開放）：參照經典顯示卡控制面板的「左側分類樹 + 右側功能頁」版面，以原生 SwiftUI + IOKit / RUSD / RM 通道**自行實作**。它不是 NVIDIA 官方軟體，也不是 Windows 控制面板的移植或重新封裝（Windows 官方包僅有 PE 二進制、無原始碼且依賴 WinRT/DXGI/NVAPI 與 Windows 驅動），不含 Windows 二進制與 NVIDIA 商標圖示。

> **前身聲明**：`40hxGen3` 圖形介面工具箱（v0.1 / v0.15Beta）是本控制面板的**前身**——其調速、監控、溫控、烤機、40HX 獨立渲染與信號切換等功能均已併入並升級為控制面板。`40hxGen3` 原始碼與完整說明已歸檔：[`Docs/archive/40hxGen3/`](Docs/archive/40hxGen3/) · [`Docs/archive/40hxGen3-v0.1-完整说明存档.md`](Docs/archive/40hxGen3-v0.1-完整说明存档.md)。

**下載**（Release [`controlpanel-v1.05`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/controlpanel-v1.05)）：[`CMP40HX-ControlPanel-1.05.dmg`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/download/controlpanel-v1.05/CMP40HX-ControlPanel-1.05.dmg) + [`.sha256`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/download/controlpanel-v1.05/CMP40HX-ControlPanel-1.05.dmg.sha256) · 原始碼 [`Tools/CMP40HX-ControlPanel/`](Tools/CMP40HX-ControlPanel/)

- 安裝：掛載 DMG → 把 App 拖入「應用程式」→ 首次按右鍵「打開」再確認（ad-hoc 簽章，未公證；可自行由原始碼建置）。寫入驅動設定、調整 PCIe/風扇時會彈出管理員授權。
- 建置：`cd Tools/CMP40HX-ControlPanel && bash build-control-panel.sh`（產出 App 與 DMG）；測試：`bash Tests/run-smoke.sh`。

#### 功能詳細介紹

##### 功能 1 · 啟動宣傳首圖頁

每次啟動軟體時，在左側欄右側的功能區域展示 CMP40HX Gen3 主題首圖（完整 16:9 原圖）與亮點文字（GSP 載入、三類計算適配、Gen3 x16 解鎖），下方內建 **「前往專案 GitHub」** 按鈕，點擊即在預設瀏覽器開啟本儲存庫。點選左側邊欄任一功能後該頁立即消失，本次執行內不再出現，下次啟動再現。

##### 功能 2 · 透過預覽調整影像設定（3D 設定 分組）

- 左側即時產生「**效能**」「**品質**」兩張離屏縮圖；右側大視窗預覽**強制指定 40HX Metal 裝置**渲染（非核顯，左下角標註 `✓ 在 40HX GPU 上渲染` 與即時 FPS；場景為天空漸層 + 斜紋地面貼圖 + 高光扭轉環，實測約 150 FPS）。
- 提供 `暫停 (P)` 按鈕與三個單選：`由 3D 應用程式決定` / `使用「進階 3D 影像」設定`（附「透過進階設定」跳轉按鈕）/ `使用我的優先選擇` 的 `效能 ↔ 品質` 滑桿。
- 拖動滑桿即時改變畫面在 1x–8x MSAA、AlphaToCoverage、各向異性/三線性/最近鄰取樣、Gamma 與銳度之間的變化；點「套用」可把目前預覽畫質同步回全域 3D 設定設定檔。

##### 功能 3 · 管理 3D 設定 —— 全域設定（3D 設定 分組）

以經典控制面板「功能 / 設定」雙欄表格呈現 **29 項設定**，點擊任一列底部顯示「**說明：**」「**典型使用情形：**」，支援單項還原預設、右上角「還原預設設定」與底部 `套用 / 僅儲存設定檔 / 放棄未寫入變更`。29 項中 **26 項綠點真實生效 / 3 項灰點如實標灰**（不設假開關），每項說明區頂部均帶 **⚙ 實現：非 Windows 原生介面** 標註：

**（A）驅動 / 硬體級生效（8 項）** — 寫入 `/Library/GPUBundles/nvmtl/nvrm610.conf` 使用者區塊或送出 RM 命令，對之後新啟動的行程生效：

| 設定項 | 底層實現與實測 |
|---|---|
| 最大畫面速率 | `NVMTL_FPS_LIMIT`（驅動原生 Max Frame Rate）。實測設 30 輸出 29.99–30.00 FPS、設 60 輸出 59.98 FPS、不限速 120.22 FPS，驅動日誌輸出 `frame-rate limit N fps` |
| 低延遲模式 | `NVMTL_GSUB_INFLIGHT`（16/2/1）+ `NVMTL_COMMIT_AHEAD`；實測 `1` 時驅動日誌回執 `at most 1 parts in flight` |
| 著色器快取大小 | `NVMTL_SPVCACHE_OFF` / `NVMTL_SPVCACHE_MAX_MB`（停用 / 512MB / 1GB / 4GB / 無限制） |
| 執行緒最佳化 | `NVMTL_PIPELINE_THREADS` + `NVMTL_PRETRANSLATE_THREADS` |
| 現行方法 | `NVMTL_PRESENT_INLINE` |
| VR 預渲染影格數 | `NVMTL_GSUB_INFLIGHT`（與低延遲取較小值合併寫入） |
| MetalFX 超分（驅動鉤子） | `NVMTL_DLSS` / `NVMTL_DLSS_FG` / `NVMTL_DLSS_RR`；本機未安裝 `/Library/NullMoth/dlss` 執行時期，介面如實提示 |
| 電源管理模式 | RM `NV2080_CTRL_PERF_BOOST` 硬體升頻保持：「最高效能優先」啟動 `cmp40hx-power-helper` 守護，實測 BOOST 與 CLEAR 均回傳 `status=0x0`；切回自適應自動釋放 |

**（B）Metal 全域覆蓋層（18 項）** — 頂部「Metal 全域覆蓋層」總開關安裝的使用者態注入庫 `/Library/NullMoth/libcmp40hx3d.dylib`（`DYLD_INSERT_LIBRARIES` 經 LaunchAgent `com.cmp40hx.3denv` 全域注入，設定在 `/Library/NullMoth/cmp40hx-3d-override.plist`；可按程式名稱單獨覆蓋）：

| 子層 | 項目與機制 |
|---|---|
| 取樣器層（5 項） | 各向異性過濾、紋理過濾 - 品質 / 三線性最佳化 / 各向異性取樣最佳化 / 負 LOD 偏移 —— 攔截 `newSamplerStateWithDescriptor:` 改寫 `MTLSamplerDescriptor`；負 LOD 偏移用 `lodMinClamp`：「允許」放寬到 -4.0（保留應用更低值）、「鎖定」把負值鉗到 0 |
| 呈現層（3 項） | 垂直同步、三重緩衝、背景應用程式最大畫面速率 —— 強制 `CAMetalLayer` 的 `displaySyncEnabled` / `maximumDrawableCount`，並攔截 `nextDrawable` 節流 |
| 螢幕空間後處理（6 項） | 影像銳化、FXAA、環境光遮蔽、灰度糾正、MFAA、虛擬實境 - 可變速率超級取樣 —— 在 `present` 前對 drawable 做暫存紋理後處理（AO / 銳化 / MFAA / VRSS 為螢幕空間近似；VRSS 因原生 `MTLRasterizationRateMap` 本機不支援，以中心注視點 1:1 + 邊緣 2×2 鄰域平均模擬，「自動」僅 drawable ≥1920×1080 啟用） |
| 強制 MSAA（3 項） | 平滑處理 - 模式 / 設定 / 透明度 —— 攔截繪圖管線建立與 render pass，使用真實 MSAA 紋理並 resolve |
| OpenGL 渲染 GPU（1 項） | 攔截 SkyLight `SLSAcceleratorForDisplayAlias` 把顯示別名加速器替換為 NVAccel，搭配 NVAccel kext `IOGLBundleName=AppleMetalOpenGLRenderer`；新啟動的 OpenGL 行程落在 40HX：實測 `GL_VENDOR=NVIDIA`、`GL_RENDERER=NVIDIA CMP 40HX (NVMTL over NVIDIA CMP 40HX (NVK TU106-A))`、`GL_VERSION=4.1 Metal - 90.5`，離屏 FBO 讀回正確 |

**（C）灰點 · 本機不支援（3 項）**：CUDA - GPUs、CUDA - 系統記憶體回退策略（本機無 CUDA 後端）、OpenGL GDI 相容性（Windows 專屬）—— 明確標灰停用並寫明原因，不設假開關、不冒稱生效。

**實測驗證面板**：設定頁底部內建三個探針按鈕（測試目前面板未寫入的選擇 / 測試已寫入 `nvrm610.conf` 的設定 / 驗證電源模式對時脈與功耗的影響），在 40HX Metal 裝置上跑真實呈現影格並擷取驅動自身輸出日誌作為回執。

##### 功能 4 · 管理 3D 設定 —— 程式設定（即開啟 40HX 獨立渲染）

- 頂部以綠色橫幅標註 **「程式設定即開啟 40HX 獨立渲染」**：為每個指定程式建立獨立的 40HX 渲染 / 計算參數設定檔。
- **新增程式**：支援選擇 `.app` 應用程式或命令列執行檔；逐項設定「跟隨全域」或單獨覆蓋，右側顯示目前全域值。
- **程式專屬生效通道**：
  1. **最大畫面速率依程式名稱生效**：NVMTL 原生支援 `程式名=幀率,*=預設` 語法（實測給探針設定 `程式名=25,*=0` 時恰好為 **25.00 FPS**），點「寫入程式設定到驅動」後正常啟動該程式即命中限速。
  2. **帶設定檔啟動**：點「以此程式設定啟動」把合併後的全域 + 程式環境變數注入目標行程（帶 `NVMTL_PROCESS_ENV=1` 確保驅動讀取），之後點「讀取該程式的驅動日誌回執」可核驗驅動真實載入的參數。
- **整合 40HX 全權渲染模組**：
  - **40HX 專屬渲染管線**：場景 100% 在 40HX Metal 裝置著色，輸出至 `IOSurface` 再由核顯上屏（附跨 GPU 像素一致性自檢，實測誤差為 0；支援獨立大視窗與 1–5 檔負載檔位）。
  - **指定程式負載實測**：把程式同步到實測清單後，可分別「一般啟動」「帶環境變數啟動」，即時讀取 40HX 利用率與溫度，客觀核實該程式是否把負載交給 40HX（受 macOS SIP 與核顯合成架構限制，閉源第三方 App 是否選擇 40HX 由其自身/環境變數決定，面板不做虛假注入）。

##### 功能 5 · 系統資訊與體檢（系統 分組）

- **驅動 / GSP 狀態**：NVRM、NVAccel、NVRMFB、NVRMAGDC、GSP 載入狀態與版本一眼檢視。
- **ESP 7 項體檢與一鍵修復**：讀取 EFI 分割區設定與檔案；修復只改 `config.plist`（先備份為 `config-before-repair-*.plist`）並建立 `LOGS` 目錄，不改動 `NVRM.kext` 與 `40HXUNLK.EFI`。
- **擴展驅動體檢與補全（v1.05 新增）**：
  - 「掃描擴展驅動」列出 `/Library/Extensions` 全部擴展（名稱 / 版本 / 修改時間 / **是否已載入**），並補列 AuxKC / EFI 注入的第三方擴展（如 NVMeFix、`com.cmp40hx.nvrm7` 等）。
  - **NVAccel / NVRMFB / NVRMAGDC** 缺失時，可從面板內建來源（`Resources/KextRepo/`）**一鍵補全**（管理員授權後寫入 `/Library/Extensions`）。
  - **「重建 AuxKC（管理員）」**：以絕對路徑呼叫 `kmutil create -n aux` 重建 `/Library/KernelCollections/AuxiliaryKernelExtensions.kc`，舊檔先備份為 `AuxiliaryKernelExtensions.kc.bak-*`，重新啟動後生效。

##### 功能 6 · 顯示與信號輸出（顯示 分組 · 實驗性，預設隱藏）

- 標註 **`實驗性功能 · 非技術人員不要使用`**，**預設不出現在側欄**；需在 `設定 → 實驗性功能` 開啟開關才浮現（帶橙色徽標與警示橫幅），關閉立即收回。
- 透過顯示器 **DDC/CI** 通道切換實體輸入來源（核顯預設 `0x11`、J5 DVI `0x03`、J1 DP `0x0F`，支援「記目前」自學習；已依硬體實況移除 HDMI 按鈕）；試切預設 **30 秒自動切回核顯**（可輸入 3–600 秒），支援 CoreGraphics 切換 macOS 主桌面。

##### 功能 7 · 效能監控（RUSD）（效能 分組）

**非 root** 直讀 40HX 的 RUSD 遙測：功耗、核心時脈、GPU 利用率、視訊記憶體、PCIe 鏈路狀態；即時曲線與數值卡片，是控制面板所有硬體頁與超分基準的遙測來源。

##### 功能 8 · 溫度與風扇（效能 分組）

即時溫度、風扇 RPM；溫度保護門檻；手動風扇檔位與**可拖曳自訂風扇曲線**；守護看門狗（租約機制，面板結束時自動還原驅動預設策略）。

##### 功能 9 · Gen2 → Gen3 切換（PCIe 鏈路 分組）

即時讀取並顯示 `LCAP / LNKSTA / GEN_INFO`（解碼出能力代 / 目前代 / 寬度 / GPU 代號），一鍵下發 `SET_PCIE_SPEED`（Gen1 / Gen2 / Gen3）並回讀確認；底層即 `NV2080_CTRL_CMD_BUS_SET_PCIE_SPEED`。

##### 功能 10 · 開機自動 Gen3（PCIe 鏈路 分組）

安裝 / 移除 LaunchDaemon（`gen3auto`）在開機後自動下發 Gen3 調速；內建 NVRM 未就緒時的自動重試與失敗原因落盤。

##### 功能 11 · MetalFX 超分（3D / 計算設定 分組）

- **能力探測（實機即時查詢）**：`MTLFXSpatialScalerDescriptor` / `MTLFXTemporalScalerDescriptor` 的 `supportsDevice` 在 40HX 上均為**支援**（Temporal 輸入縮放 1.0×–2.0×）；`Frame Interpolator` 與 `Denoised Scaler` 原生不支援，介面如實標註，並提供**轉譯近似**模式（實驗）：影格插值 = Temporal 輸出與上一影格 50% 混合、隔格交替呈現近似 2× 影格率；時域降噪 = Temporal 時域累積 + 3×3 亮度雙邊降噪。
- **即時預覽**：40HX 離屏渲染 960×540 → MetalFX 2× → 1920×1080 → 呈現到頁面；六檔切換（原生 / 低解析度直出 / Spatial / Temporal / 影格插值（轉譯）/ 時域降噪（轉譯））與即時 FPS。Temporal 管線帶 MRT 運動向量 + 深度 + Halton 2/3 次像素 jitter。
- **基準與證據**：四組（原生 / 直出 / Spatial / Temporal）各 ≥3 秒、上限 1500 影格，輸出 FPS、GPU ms/影格、相對倍數、PSNR，並同步用 RUSD 取樣功耗 / 時脈 / 利用率 / 溫度；證據寫入 `~/Library/Application Support/CMP40HX-ControlPanel/metalfx-evidence/`（PNG + `report.txt`）。
- **本機實測（`work=1024`）**：原生 1920×1080 **193.1 FPS**；直出 662.0 FPS；**Spatial 2× 481.0 FPS（2.49×，PSNR 29.30 dB）**；**Temporal 2× 217.2 FPS（1.13×，PSNR 30.41 dB）**；峰值 163.9 W / 99% / 1950 MHz。著色負載 512 時 Temporal 僅 0.66×（每影格固定開銷 ≈3 ms）。證據見 [`Docs/evidence/metalfx-20261231/`](Docs/evidence/metalfx-20261231/README.md)。

##### 功能 12 · FSR 超分（3D / 計算設定 分組）

從 AMD GPUOpen 官方 `ffx_fsr1.h`（MIT 授權）把 **FSR 空間超分 EASU（12-tap 各向異性上取樣）+ RCAS（強健對比自適應銳化，含降噪權重）** 移植為 Metal Shading Language：

- 三檔預覽（原生 1080p / 低解析度直出 / FSR 空間超分）+ RCAS 銳度滑桿（0 = 最強銳化，越大越柔）+「離屏自測」（12 影格回讀像素統計，非黑像素 100%）。
- 如實標註邊界：**FSR 4（最新版）為 AMD RDNA4 獨佔 ML 硬體路徑、本機不可用；FSR 2/3 時域管線官方無 Metal 移植**；本頁落地的是 FSR 1.x 空間超分演算法。

##### 功能 13 · 顯示卡主控 / 計算日誌（3D / 計算設定 分組）

NVRM / RM 控制入口、計算後端（Metal / Vulkan / OpenCL）狀態速覽與即時日誌；面板內部驅動日誌回執也在此檢視。另含 **ROCm 相容性探測卡**（如實標註）：即時探測 ROCm 安裝目錄、CLI 工具、AMD GPU（PCI vendor 0x1002）與 Metal AMD 裝置——ROCm 為 AMD gfx 架構專屬且僅提供 Linux 發行版 / Windows HIP SDK，macOS 無 ROCm 執行時期，本機 NVIDIA TU106 不適用；並列出等價已適配後端 Metal / Vulkan / OpenCL，絕不冒稱支援。

##### 功能 14 · 頻寬基準（診斷與壓力測試 分組）

Gen1 / Gen2 / Gen3 即時鏈路下的 H2D / D2H / D2D 頻寬對比，驗證 Gen3 提速效益。

##### 功能 15 · 烤機與穩定性（診斷與壓力測試 分組）

GPU 滿載烤機與穩定性報告，帶遙測曲線（溫度 / 功耗 / 時脈 / 利用率），用於驗證散熱與長期穩定性。

##### 功能 16 · 設定中心（`⌘,`）、多國語系與檢查更新

- 右上角常駐 **設定** 按鈕：**一般**（外觀模式 跟隨系統/淺色/深色、側欄底部即時狀態顯示/隱藏、硬體更新間隔 1s/2s/5s、登入 macOS 自動啟動 `SMAppService`、開啟設定與日誌目錄、還原介面預設偏好）；**語言**（简体中文 / English / 繁體中文 即時切換，涵蓋側欄、3D 設定項/選項/說明、預覽頁、宣傳頁與對話框）；**實驗性功能**（顯示與信號輸出開關與警告）；**關於**（版本、硬體狀態、Windows 8.1.969.0 → macOS 功能對照、免責說明）。
- **檢查更新**：實際請求本儲存庫 GitHub Releases API 顯示最新發行版本與日期，可一鍵在瀏覽器開啟發行頁。

##### 功能 17 · CLI `cmp40hx-ctl` 與帶註解驅動設定

- 命令列工具（原始碼 [`Tools/CMP40HX-ControlPanel/cmp40hx-ctl.swift`](Tools/CMP40HX-ControlPanel/cmp40hx-ctl.swift)）：`list / status / get / set / unset / reset / diff / backup / restore`，直接讀寫 `nvrm610.conf` 使用者區塊，標記格式與面板「套用」完全相容。
- 配套文件：[`NVMTL-DRIVER-KEYS.md`](Tools/CMP40HX-ControlPanel/NVMTL-DRIVER-KEYS.md)（鍵含義 / 合法值 / Windows 對應 / 實測結論）與 [`nvrm610-user-example.conf`](Tools/CMP40HX-ControlPanel/nvrm610-user-example.conf)（帶註解範例）。

#### 版本變更（v1.01 → v1.05）

| 版本 | 主要變化 |
|---|---|
| **v1.05** | 負 LOD 偏移、VR 可變速率超級取樣轉綠；系統體檢新增擴展驅動補全與重建 AuxKC；新增 FSR 超分頁；新增 `cmp40hx-ctl` CLI 與帶註解驅動鍵文件；綠項統一「非 Windows 原生介面」實現標註 |
| v1.04 | 修復 OpenGL 渲染 GPU：NVAccel `IOGLBundleName` + SkyLight 攔截，OpenGL 行程落在 40HX（GL 4.1 Metal - 90.5） |
| v1.03 | Metal 全域覆蓋層新增螢幕空間後處理（FXAA / 銳化 / AO 近似 / 灰度糾正 / MFAA）與強制 MSAA；新增各向異性取樣最佳化、VR 預渲染影格數 |
| v1.02 | 新增「Metal 全域覆蓋層」總開關（DYLD 注入 `libcmp40hx3d.dylib`），各向異性 / 背景影格率 / 垂直同步 / 三重緩衝 / 三線性 / 紋理過濾品質全域生效 |
| v1.01 | 新增 MetalFX 超分頁（Spatial / Temporal 實測與證據匯出）與 MetalFX 驅動鉤子項 |

#### 已知邊界（如實說明）

- 視頻輸出（DP/DVI 點亮顯示器）未完成，顯示仍由核顯負責；OpenCL 須經 CLVK 的 `libOpenCL` 呼叫。
- Metal 全域覆蓋層中 AO / 銳化 / MFAA / VRSS 為螢幕空間近似實現（原生 `MTLRasterizationRateMap` 本機不支援）；負 LOD 偏移在目前 NVMTL 上已真實寫入取樣器，但後端把負 LOD 歸一化到 mip0，畫面差異暫不可觀察。
- MetalFX `Frame Interpolator` / `Denoised Scaler` 原生路徑在本機不可用（僅轉譯近似）；`/Library/NullMoth/dlss` 執行時期未安裝。

### 授權與免責聲明

專案內容採用 **CC BY-NC-SA 4.0**（Attribution-NonCommercial-ShareAlike 4.0 International，[LICENSE](LICENSE)；官方全文 <https://creativecommons.org/licenses/by-nc-sa/4.0/legalcode.txt>）；隨包分發的第三方元件適用各自授權，見 [NOTICE](NOTICE)。

**免責聲明**：本專案為獨立技術研究，與 NVIDIA Corporation 無隸屬關係；不包含、不分發 Windows 控制面板二進制或 NVIDIA 商標圖示。EFI / kext / 驅動注入涉及核心與韌體層，可能造成無法開機、資料遺失或硬體異常；**視頻輸出與顯示解鎖尚未完成**。所有操作（含 `nvrm610.conf`、DYLD 注入、kext 替換與 AuxKC 重建）請自行備份並評估風險，使用者自行承擔後果。

### 功能索引

按控制面板側欄分組逐項索引（每項含詳細介紹連結）：

| # | 功能 | 一句介紹 | 詳解 |
|---|---|---|---|
| 1 | 啟動宣傳首圖頁 | 每次啟動顯示一次的主題首圖 + GitHub 入口 | [功能 1](#功能-1--啟動宣傳首圖頁) |
| 2 | 透過預覽調整影像設定 | 40HX 即時 3D 預覽 + 效能↔品質滑桿，可寫回設定檔 | [功能 2](#功能-2--透過預覽調整影像設定3d-設定-分組) |
| 3 | 管理 3D 設定 · 全域設定 | 29 項（8 驅動鍵 + 18 Metal 全域覆蓋層 + 3 灰），說明區帶實現標註 | [功能 3](#功能-3--管理-3d-設定--全域設定3d-設定-分組) |
| 4 | 管理 3D 設定 · 程式設定 | 逐程式設定檔 + 40HX 獨立渲染管線 + 按程式名限速 | [功能 4](#功能-4--管理-3d-設定--程式設定即開啟-40hx-獨立渲染) |
| 5 | 系統資訊與體檢 | 驅動/GSP 狀態、ESP 7 項體檢、擴展驅動補全、重建 AuxKC | [功能 5](#功能-5--系統資訊與體檢系統-分組) |
| 6 | 顯示與信號輸出（實驗性） | DDC/CI 輸入源切換（預設隱藏） | [功能 6](#功能-6--顯示與信號輸出顯示-分組--實驗性預設隱藏) |
| 7 | 效能監控（RUSD） | 非 root 直讀功耗/時脈/利用率/視訊記憶體/PCIe | [功能 7](#功能-7--效能監控rusd效能-分組) |
| 8 | 溫度與風扇 | 溫度保護、自訂風扇曲線與守護看門狗 | [功能 8](#功能-8--溫度與風扇效能-分組) |
| 9 | Gen2 → Gen3 切換 | 即時鏈路解碼 + `SET_PCIE_SPEED` | [功能 9](#功能-9--gen2--gen3-切換pcie-鏈路-分組) |
| 10 | 開機自動 Gen3 | 安裝/移除 `gen3auto` LaunchDaemon | [功能 10](#功能-10--開機自動-gen3pcie-鏈路-分組) |
| 11 | MetalFX 超分 | 實測 Spatial 2.49× / Temporal 1.13× + 轉譯近似模式 | [功能 11](#功能-11--metalfx-超分3d--計算設定-分組) |
| 12 | FSR 超分 | EASU + RCAS 的 Metal 移植（FSR 4 不可用如實標註） | [功能 12](#功能-12--fsr-超分3d--計算設定-分組) |
| 13 | 顯示卡主控 / 計算日誌 | NVRM/RM 控制、計算後端狀態與 ROCm 相容性探測 | [功能 13](#功能-13--顯示卡主控--計算日誌3d--計算設定-分組) |
| 14 | 頻寬基準 | Gen1/2/3 H2D/D2H/D2D 對比 | [功能 14](#功能-14--頻寬基準診斷與壓力測試-分組) |
| 15 | 烤機與穩定性 | 滿載烤機 + 遙測曲線 + 穩定性報告 | [功能 15](#功能-15--烤機與穩定性診斷與壓力測試-分組) |
| 16 | 設定中心與三語介面 | 外觀/更新間隔/登入項/語言/關於/檢查更新 | [功能 16](#功能-16--設定中心多國語系與檢查更新) |
| 17 | CLI `cmp40hx-ctl` | 命令列讀寫 `nvrm610.conf` 使用者區塊 + 帶註解設定 | [功能 17](#功能-17--cli-cmp40hx-ctl-與帶註解驅動設定) |

設定檔位置：驅動鍵 `nvrm610.conf`（`/Library/GPUBundles/nvmtl/nvrm610.conf`）· 全域覆蓋層設定 `/Library/NullMoth/cmp40hx-3d-override.plist` · 注入庫 `/Library/NullMoth/libcmp40hx3d.dylib` · 面板設定檔 `~/Library/Application Support/CMP40HX-ControlPanel/`。



---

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
