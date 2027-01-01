# CMP40HX 控制面板 v1.05（macOS 原生显卡控制台）

面向 CMP 40HX（`10DE:1F0B`）在 macOS 上的原生 SwiftUI 图形控制台，采用经典显卡控制面板的左侧分类树 + 右侧功能页布局，并深度集成 3D 设置（全局/程序）、40HX 独立渲染与 RUSD/RM 硬件监控。

> **计算后端已适配**：在本控制面板配合开启 GSP 的正式 EFI（v3.5 `CMP40HX Gen3 Unlock (EFI)`）环境下，**Metal（NVMTL）、Vulkan（NVK，推荐物理地址 BDA 寻址）、OpenCL（CLVK + clspv on NVK）均已实机适配验证通过**。

## 下载与安装
- 成品 DMG（ad-hoc 签名）：GitHub Release **`controlpanel-v1.05`** → `CMP40HX-ControlPanel-1.05.dmg`（附 `.sha256` 校验文件）。
- **v1.05 变更摘要**（详见下文「版本历史」）：
  - **v1.05**：「显卡主控 / 计算日志」页新增 ROCm 兼容性探测卡（如实标注 ROCm 不适用于本机，给出 Metal/Vulkan/OpenCL 等价后端）；「纹理过滤 - 负 LOD 偏移」「虚拟现实 - 可变速率超级取样」转由 Metal 全局覆盖层真实生效（采样器 lodMinClamp 放行/钳制；呈现前固定注视点半速率近似）；系统体检新增「扩展驱动体检与补全」（/Library/Extensions 扫描 + AuxKC/EFI 注入扩展列出 + NVAccel/NVRMFB/NVRMAGDC 内置源一键补全 + 重建 AuxKC）；侧栏 3D / 计算设置新增 **FSR 超分** 页（AMD FidelityFX FSR 空间超分 EASU+RCAS Metal 移植，FSR 4 为 AMD RDNA4 专属如实标注不可用）；CLI `cmp40hx-ctl`（nvrm610.conf 用户块驱动控制 + 带注释配置）。
  - **v1.04**：修复「OpenGL 渲染 GPU」——NVAccel kext 发布 `IOGLBundleName=AppleMetalOpenGLRenderer` + shim 拦截 SkyLight 显示别名→加速器映射（openglGpu=nv），新启动的 OpenGL 进程默认落在 40HX（GL 4.1 Metal - 90.5）。
  - **v1.03**：Metal 全局覆盖层新增屏幕空间后处理（FXAA/锐化/环境光遮蔽近似/灰度纠正/MFAA）与强制 MSAA（管线与 render pass 拦截、真实 resolve）、各向异性采样优化、VR 预渲染帧数。
  - **v1.02**：新增「Metal 全局覆盖层」（libcmp40hx3d.dylib DYLD 注入）：各向异性过滤、后台帧率、垂直同步、三重缓冲、三线性优化、纹理过滤-质量 6 项全局生效。
  - **v1.01**：新增「MetalFX 超分」页（Spatial/Temporal 真机实测 2.49×/1.13×）与 MetalFX 超分（驱动钩子）项（NVMTL_DLSS/_FG/_RR）。
- 首次打开若提示无法验证开发者：右键 `CMP40HX-ControlPanel.app` → **打开** → 再点一次**打开**（未做 Apple 公证，源码完全公开可自行构建）。
- **强烈建议先把 App 拷入「应用程序」（`/Applications`）再启动**，不要直接从 DMG 窗口里双击运行：直接跑 DMG 内 App 会触发 macOS App Translocation（隔离到临时路径运行）。
- **v1.05 新增**：「FSR 超分」页（EASU+RCAS Metal 移植）；系统体检「扩展驱动体检与补全」（含重建 AuxKC）；`cmp40hx-ctl` CLI 与带注释驱动键文档；负 LOD 偏移 / VR 可变速率超级取样转绿。
- **稳定性**：启动宣传首图预解码 PNG；链路/传感器后台轮询限频并 `.utility` 优先级，RUSD 高频采样仅监控页开启；开机自启 `gen3auto` 在 NVRM 未就绪时自动重试并落盘失败原因。
- 源码构建（只需 Xcode Command Line Tools，macOS 15+ / x86_64）：
  ```bash
  cd Tools/CMP40HX-ControlPanel
  bash build-control-panel.sh   # 产出 dist/CMP40HX-ControlPanel.app 与 dist/CMP40HX-ControlPanel-1.05.dmg
  bash Tests/run-smoke.sh       # 运行逻辑断言 + 真实 GitHub 更新检查 + 离屏渲染冒烟测试
  ```

## 功能总览

### 1. 启动宣传首图页（每次启动仅显示一次）
- 每次启动软件时在侧栏右侧功能区展示 CMP40HX Gen3 宣传首图、亮点与 GitHub 跳转按钮（`https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI`，默认浏览器打开）。
- 点击左侧边栏任意功能后该页立即关闭，本次运行内不再回来。

### 2. 管理 3D 设置（默认核心功能）
- **全局设置**：完整收录经典控制面板 29 项 3D 参数（26 项绿点真实生效 / 3 项灰点如实标灰），双列「功能/设置」表 + 选中行「说明 / 典型使用情形」+ 行内与全局恢复默认 + 每项说明区带「⚙ 实现：非 Windows 原生接口」标注：
  - **绿点 · 驱动/硬件级（8 项）**：最大帧速率 → `NVMTL_FPS_LIMIT`；低延时 → `NVMTL_GSUB_INFLIGHT`（16/2/1）与 `NVMTL_COMMIT_AHEAD`；着色器缓存大小 → `NVMTL_SPVCACHE_OFF`/`NVMTL_SPVCACHE_MAX_MB`；线程优化 → `NVMTL_PIPELINE_THREADS`/`NVMTL_PRETRANSLATE_THREADS`；现行方法 → `NVMTL_PRESENT_INLINE`；VR 预渲染帧数 → `NVMTL_GSUB_INFLIGHT`；MetalFX 超分（驱动钩子）→ `NVMTL_DLSS`/`_FG`/`_RR`；电源管理模式（最高性能优先）→ 守护保持 RM `NV2080_CTRL_PERF_BOOST` `BOOST_TO_MAX`。
  - **绿点 · Metal 全局覆盖层（18 项，注入库 `libcmp40hx3d.dylib`）**：采样器层 5（各向异性过滤、纹理过滤-质量/三线性/各向异性采样优化/负 LOD 偏移）、呈现层 3（垂直同步/三重缓冲/后台最大帧率）、屏幕空间后处理 6（锐化/FXAA/环境光吸收/灰度纠正/MFAA/VR 可变速率超级取样）、强制 MSAA 3（模式/设置/透明度）、OpenGL 渲染 GPU 1。
  - **灰点（3 项，本机不支持）**：CUDA - GPUs、CUDA - 系统内存回退策略、OpenGL GDI 兼容性（如实说明原因，不伪造生效）。
- **程序设置（即开启 40HX 独立渲染）**：
  - 添加 `.app` 或命令行程序，逐项设置「跟随全局」或独立覆盖值。
  - 「最大帧速率」支持 NVMTL 原生按程序名语法（`程序名=帧率,*=默认`）写入 `nvrm610.conf`，正常启动该程序即生效。
  - 「以此程序配置启动」把合并后的驱动参数注入目标进程环境（`NVMTL_PROCESS_ENV=1`），并支持读取驱动日志回执。
  - 内嵌完整 **40HX 专属渲染管线**（40HX 直接渲染、跨 GPU 像素自检、独立大窗口、1–5 档负载）与**指定程序 40HX 负载实测**（观测目标程序是否把负载交给 40HX），一键把程序同步到实测列表。

### 3. 通过预览调整图像设置
- 左侧「性能 / 质量」两张离屏缩略图；右侧强制绑定 **40HX Metal 设备**的实时 3D 预览（天空渐变 + 斜纹地面纹理 + 高光扭转环，实测约 150 FPS）。
- 支持暂停/继续（P）、三个单选（由应用决定 / 高级 3D 图像设置 / 我的优先选择滑块）与性能↔质量滑块实时改变 MSAA、AlphaToCoverage、纹理过滤、Gamma 与锐度；可一键同步回全局 3D 设置档案。

### 4. 实验性「显示与信号输出」（默认收纳隐藏）
- 默认不出现在侧栏；在 `右上角 设置 → 实验性功能` 打开开关后才浮现，并带有醒目的 `实验性功能 · 非技术人员不要使用` 警示。
- 经显示器 DDC/CI 通道切换物理输入源（核显默认 `0x11`、J5 DVI `0x03`、J1 DP `0x0F`，支持「记当前」自学习，无 HDMI 按钮），默认 **30 秒自动切回核显**（可输入 3–600 秒）。

### 5. 硬件监控、链路、温控与烤机模块
- 继承 `40hxGen3` 全部原生硬件模块：PCIe Gen2→Gen3 实时切换与开机自动 Gen3（LaunchDaemon）、带宽基准、7 项 ESP/环境体检、实时温度与手动/自定义曲线风扇控制（带温度保护、租约看门狗、退出自动恢复）、RUSD 功耗/频率/利用率/温度直读监控、显卡主控与日志、烤机压力测试。
- **`PCIe 链路`、`诊断与压力测试`、`性能` 分组固定保留在侧栏**，不会被误隐藏。

### 6. 右上角「设置」中心（`⌘,`）
- **通用**：外观（跟随系统/浅色/深色）、侧栏底部实时状态显隐、硬件刷新间隔（1s/2s/5s）、登录自动启动（`SMAppService`）、打开配置与日志目录、恢复面板默认显示设置。
- **语言**：简体中文 / English / 繁體中文 即时切换（覆盖 3D 设置项、选项、说明、侧栏与弹窗）。
- **实验性功能**：「显示与信号输出」开关与风险说明。
- **关于与版本更新**：显示当前版本 **v1.05**；**检查更新**按钮真实请求本项目 GitHub Releases API 返回最新发布信息并可在浏览器打开发布页；点击「关于」弹出独立窗口展示 Windows 版功能对照与免责说明。

### 7. MetalFX 超分（3D / 计算设置 分组）
- **能力探测**：真机实时查询 `supportsDevice`——Spatial / Temporal 为支持（Temporal 输入缩放 1.0×–2.0×），Frame Interpolator / Denoised Scaler 为不支持并如实置灰。
- **实时预览**：40HX 离屏渲染 960×540 → MetalFX 2× → 1920×1080，四档切换（原生 / 低分辨率直出 / Spatial / Temporal）与实时 FPS；Temporal 带 MRT 运动矢量、深度与 Halton 亚像素 jitter。
- **基准**：原生 / 低分辨率直出 / Spatial 2× / Temporal 2× 四组实测（FPS、GPU ms/帧、相对原生倍数、PSNR），RUSD 同步采功耗/频率/利用率；证据导出到 `~/Library/Application Support/CMP40HX-ControlPanel/metalfx-evidence/`（同名 PNG 覆盖 + `report.txt`）。
- 本机实测（`work=1024`）：Spatial 481 FPS（2.49× 原生，PSNR 29.30 dB）、Temporal 217 FPS（1.13×，PSNR 30.41 dB）。详见仓库 `Docs/evidence/metalfx-20261231/`。

### 8. 系统体检 · 扩展驱动体检与补全（v1.05）
- 「扫描扩展驱动」列出 `/Library/Extensions` 全部扩展（名称 / 版本 / 修改时间 / 是否已载入），并补列 AuxKC / EFI 注入的第三方扩展。
- NVAccel / NVRMFB / NVRMAGDC 缺失时可从内置源（`Resources/KextRepo/`）一键补全；另提供「重建 AuxKC（管理员）」（`kmutil create -n aux`，旧文件先备份）。

### 9. FSR 超分（3D / 计算设置 分组，v1.05）
- 由 AMD GPUOpen `ffx_fsr1.h`（MIT）移植的 **EASU + RCAS**（FSR 1.x 空间超分）Metal 实现；三档预览（原生 / 低分辨率直出 / FSR）、RCAS 锐度滑条、离屏自测。
- 如实标注：FSR 4 为 AMD RDNA4 独占、本机不可用；FSR 2/3 时域管线无官方 Metal 移植。

### 10. CLI `cmp40hx-ctl` 与带注释驱动配置（v1.05）
- `list / status / get / set / unset / reset / diff / backup / restore`，直接读写 `nvrm610.conf` 用户块；配套 `NVMTL-DRIVER-KEYS.md` 与 `nvrm610-user-example.conf`。

## 目录结构
- `Sources/ControlPanelMain.swift`：主窗口外壳、侧栏分类与可见性规则、设置入口。
- `Sources/AppSettings.swift`：全局偏好持久化、三语字符串表 `L10n`。
- `Sources/MetalFXEngine.swift`、`MetalFXViews.swift`：MetalFX 超分引擎（场景渲染器、能力探测、实时预览、基准与证据导出）与页面视图。
- `Sources/ThreeDSettings*.swift`、`ThreeDPreviewMetal.swift`、`SpecTextTranslations.swift`：3D 设置模型、40HX Metal 预览器、三语视图与说明翻译。
- `Sources/ControlPanelSettingsViews.swift`：设置弹窗（通用/语言/实验性/关于）、独立关于窗口与 `UpdateChecker`。
- `Sources/WelcomePromoView.swift`：启动宣传首图页。
- `Sources/cmp40hx-driver-probe.m`、`cmp40hx-power-helper.c`、`cmp40hx-gen3-helper.c`：内置 Metal 帧率/驱动回执探针与 RM 电源升频辅助。
- 其余硬件模块源码继承自前身 `40hxGen3`（RUSD、风扇曲线、跨 GPU 渲染、烤机、PCIe 调速、信号输出）；`40hxGen3` 源码与说明已归档至 [`Docs/archive/40hxGen3/`](../../Docs/archive/40hxGen3/)。

### 11. ROCm 兼容性探测（显卡主控 / 计算日志 页，如实标注）
- 实时探测：ROCm 安装目录（`/opt/rocm*`、`/usr/local/rocm*`）、CLI 工具（`hipcc` / `hipconfig` / `rocm-smi` / `rocminfo`）、IOKit PCI vendor `0x1002` 的 AMD GPU、Metal AMD 设备。
- 结论如实标注：ROCm 是 AMD gfx 架构专属计算栈，仅提供 Linux 发行版与 Windows HIP SDK，**macOS 无 ROCm 运行时**；本机为 NVIDIA CMP 40HX（TU106）不在 ROCm 支持范围，且 HIP/CUDA 后端在 macOS 均不可用。
- 给出等价已适配后端：Metal（NVMTL）、Vulkan（NVK）、OpenCL（CLVK on NVK）；HIP/CUDA 源码迁移路径为改写为 MSL 或 Vulkan compute。
- 源码：`Sources/ROCmProbe.swift`；冒烟断言位于 `Tests/SmokeMain.swift` 第 5b 节。
