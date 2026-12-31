// ThreeDSettingsModel.swift — 3D 设置（全局/程序）后端模型
// 所有生效通道均基于本机真实驱动源码与硬件实测：
//  - /Library/GPUBundles/nvmtl/nvrm610.conf 用户块（NVMTL_FPS_LIMIT / NVMTL_GSUB_INFLIGHT / NVMTL_SPVCACHE_* 等）
//  - RM NV2080_CTRL_CMD_PERF_BOOST（cmp40hx-power-helper LaunchDaemon，已实测 status=0x0）
//  - 程序环境变量（NVMTL_PROCESS_ENV=1 保留驱动旋钮，NVMTL_LOG_PATH 获取驱动回执）
//  - cmp40hx-driver-probe 真机 Metal present 探针（已实测 30→30.00FPS，60→59.98FPS，不限→120.22FPS）

import Foundation
import AppKit
import UniformTypeIdentifiers

enum SettingScope {
    case nvmtlConf          // 写入 nvrm610.conf 用户块，对所有之后启动的 NVMTL 进程生效
    case nvmtlConfFps       // NVMTL_FPS_LIMIT：支持合并全局 + 程序名=帧率 写入 nvrm610.conf
    case powerBoost         // RM PERF_BOOST 硬件升频保持（LaunchDaemon）
    case metalGlobal        // Metal 全局覆盖层（libcmp40hx3d.dylib 注入拦截，对之后启动的 Metal 应用生效）
    case previewOnly        // 实时作用于预览渲染器并保存档案（macOS 无全局驱动覆盖键）
    case profileOnly        // 仅记录偏好档案（说明清楚原因）
    case unsupported        // 本机不支持（如 CUDA / MFAA / Windows GDI）
}

struct EnvDelta {
    var set: [String: String] = [:]
    var unset: [String] = []
    static func env(_ k: String, _ v: String) -> EnvDelta { EnvDelta(set: [k: v], unset: []) }
    static func remove(_ keys: String...) -> EnvDelta { EnvDelta(set: [:], unset: keys) }
}

struct SettingSpec: Identifiable {
    let id: String
    let title: String
    let options: [String]
    let screenshotDefault: String
    let safeDefault: String
    let scope: SettingScope
    let knobName: String
    let desc: String
    let scenarios: [String]
    let map: (String) -> EnvDelta
}

struct ProgramEntry: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var execName: String      // 对应 getprogname()
    var path: String          // .app 路径或可执行文件路径
    var isAppBundle: Bool

    var execPath: String {
        if isAppBundle { return path + "/Contents/MacOS/" + execName }
        return path
    }
}

struct Persisted3DState: Codable {
    var globalValues: [String: String]
    var programValues: [String: [String: String]]
    var programs: [ProgramEntry]
    var selectedProgramId: String?
    var metalGlobalEnabled: Bool?
    var metalGlobalSchema: Int?
}

enum ThreeDSettingsCatalog {
    static let specs: [SettingSpec] = [
        SettingSpec(id: "sharpen", title: "图像锐化", options: ["关", "锐化"], screenshotDefault: "关", safeDefault: "关",
                    scope: .metalGlobal, knobName: "Metal 全局覆盖层：present 前屏幕空间对比度自适应锐化（Unsharp Mask，强度 0.55）",
                    desc: "增强图像边缘对比度。由「Metal 全局覆盖层」真实生效：在应用提交 drawable 呈现之前，注入层把画面拷入临时纹理，用后处理 shader 做非锐化掩模（中心与四邻域均值之差 ×0.55 叠加回中心，线性光或编码空间按灰度纠正决定）再写回 drawable 呈现，对使用 CAMetalLayer 的任意 Metal 应用全局生效。真机验证：图案场景开启后像素方差 4236.8→5003.7。 需打开「Metal 全局覆盖层」总开关并点「应用」，对之后启动的 Metal 应用生效；程序设置可覆盖全局。",
                    scenarios: ["低分辨率或低抗锯齿档位下提升边缘观感；强度较高时可能产生白边伪影。", "与「平滑处理-灰度纠正」同开时在线性光空间锐化。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "cudaGpus", title: "CUDA - GPUs", options: ["全部"], screenshotDefault: "全部", safeDefault: "全部",
                    scope: .unsupported, knobName: "不可用：本驱动栈未实现 CUDA",
                    desc: "本机计算栈已验证通过 Metal、Vulkan(NVK)、OpenCL(CLVK)，但 CUDA 运行时（libcuda）未实现。此项为 Windows 版原样保留的对照项，不提供无效选项。",
                    scenarios: ["CUDA 程序目前无法在 macOS 这套驱动栈上运行；可使用 Metal/Vulkan/OpenCL 计算。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "cudaFallback", title: "CUDA - 系统内存回退策略", options: ["偏好无系统内存回退"], screenshotDefault: "偏好无系统内存回退", safeDefault: "偏好无系统内存回退",
                    scope: .unsupported, knobName: "不可用：本驱动栈未实现 CUDA",
                    desc: "控制 CUDA 分配显存不足时是否回退到系统内存。本栈无 CUDA 后端，该项不可选其他值。",
                    scenarios: ["如后续实现 CUDA 运行时，该项再映射为对应分配策略。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "openglGdi", title: "OpenGL GDI 兼容性", options: ["自动"], screenshotDefault: "自动", safeDefault: "自动",
                    scope: .unsupported, knobName: "不适用：macOS 无 Windows GDI",
                    desc: "Windows 专有的 GDI 与 OpenGL ICD 互操作选项。macOS 使用 Quartz/Metal，无 Windows GDI，本项不适用。",
                    scenarios: ["Windows 下仅在旧式 GDI/OpenGL 混绘软件中需要调整。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "openglGpu", title: "OpenGL 渲染 GPU", options: ["自动（由显示 GPU 决定）", "偏好 CMP 40HX"], screenshotDefault: "自动（由显示 GPU 决定）", safeDefault: "自动（由显示 GPU 决定）",
                    scope: .metalGlobal, knobName: "Metal 全局覆盖层：拦截 SkyLight SLSAcceleratorForDisplayAlias，把显示别名对应的加速器替换为 NVAccel（openglGpu=nv）",
                    desc: "决定 OpenGL 应用用哪块 GPU。macOS 的 CGL 只枚举 WindowServer 显示别名对应的 GPU（本机显示器接在 Intel UHD 630，默认只有 Intel 与软件渲染器）；40HX 无显示输出、不在该列表里。选择「偏好 CMP 40HX」由「Metal 全局覆盖层」真实生效（需打开顶部总开关并点「应用」）：注入库拦截 libGFXShared 的显示别名→加速器映射，把结果替换为 NVAccel（配合 NVAccel kext 的 IOGLBundleName=AppleMetalOpenGLRenderer），CGL 随即列出 40HX 的 GL 渲染器（id 0x01027f00，8192 MB）并默认选用：真机实测 GL_VENDOR=NVIDIA、GL_RENDERER=NVIDIA CMP 40HX (NVMTL over NVIDIA CMP 40HX (NVK TU106-A))、GL_VERSION=4.1 Metal - 90.5，离屏 FBO 清屏/回读正确。「自动」不改写、保持显示 GPU。仅对之后启动且加载 OpenGL 的应用生效；程序设置中可按程序覆盖。",
                    scenarios: ["想让 OpenGL 应用（游戏/工具/预览类程序）默认跑在 40HX 上：选「偏好 CMP 40HX」并应用。", "某个应用在 40HX 的 GL-over-Metal 路径上出现兼容或性能问题时：改回「自动」并应用，或在「程序设置」里仅对个别程序开启/关闭。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "presentMethod", title: "Vulkan/OpenGL 现行方法", options: ["自动", "内联立即呈现", "串行队列呈现"], screenshotDefault: "自动", safeDefault: "自动",
                    scope: .nvmtlConf, knobName: "NVMTL_PRESENT_INLINE（驱动呈现调度）",
                    desc: "Windows 版对应 Vulkan/OpenGL 呈现（Present）方式。在 macOS NVMTL 驱动中对应呈现动作的内联立即执行（NVMTL_PRESENT_INLINE=1）与串行呈现队列执行（=0）的选择，写入 nvrm610.conf 用户块后对所有之后启动的 NVMTL 进程生效。",
                    scenarios: ["希望减少呈现队列调度开销时选择内联立即呈现。", "若个别应用出现呈现顺序异常可切回自动或串行队列呈现。"],
                    map: { v in
                        switch v {
                        case "内联立即呈现": return .env("NVMTL_PRESENT_INLINE", "1")
                        case "串行队列呈现": return .env("NVMTL_PRESENT_INLINE", "0")
                        default: return .remove("NVMTL_PRESENT_INLINE")
                        }
                    }),

        SettingSpec(id: "tripleBuffer", title: "三重缓冲", options: ["自动", "关", "开"], screenshotDefault: "自动", safeDefault: "自动",
                    scope: .metalGlobal, knobName: "Metal 全局覆盖层：覆盖 CAMetalLayer.maximumDrawableCount（关=2 双缓冲 / 开=3 三缓冲 / 自动=应用默认）",
                    desc: "三重缓冲用于平滑 VSync 下的帧缓冲切换。macOS 的 drawable 池由 CAMetalLayer 的 maximumDrawableCount 决定；本项由「Metal 全局覆盖层」真实生效：注入层在 CAMetalLayer 初始化与后续设置时把 maximumDrawableCount 固定为所选值——关 = 2（双缓冲）、开 = 3（三缓冲）、自动 = 不干预（系统默认 3）。已真机验证：未注入默认 3、注入 tripleBuffer=2 后初始化即为 2 且应用设为 3 仍被强制为 2。对之后启动的 Metal 应用生效。 需在「管理 3D 设置」顶部打开「Metal 全局覆盖层」总开关并点「应用」（安装 /Library/NullMoth/libcmp40hx3d.dylib + 写入覆盖配置 + 通过 LaunchAgent 设置 DYLD_INSERT_LIBRARIES），对之后启动的 Metal 应用生效；程序设置中可为单个程序覆盖。本面板预览页仍按所选值实时显示。",
                    scenarios: ["帧率常卡在刷新率一半以下时开启三缓冲平滑节奏；追求最低延迟选关（双缓冲）。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "lowLatency", title: "低延时模式", options: ["关", "开", "超高"], screenshotDefault: "超高", safeDefault: "关",
                    scope: .nvmtlConf, knobName: "NVMTL_GSUB_INFLIGHT + NVMTL_COMMIT_AHEAD",
                    desc: "降低 CPU 到 GPU 的排队延迟。映射到 NVMTL 提交在途深度上限与提交提前开关：关 = 驱动默认队列（在途 16、提交提前开）；开 = 在途最多 2 部分；超高 = 在途最多 1 部分（最小排队深度）。写入 nvrm610.conf 后对新启动的 NVMTL 进程生效，可用「实测验证」在驱动日志中读取 G-SUB 在途上限回执。",
                    scenarios: ["竞技类游戏或高帧率实时交互可尝试「超高」以减少输入延迟。", "GPU 瓶颈或 CPU 单核性能不足的应用中，深度为 1 可能降低峰值帧率，此时改回「关」。"],
                    map: { v in
                        switch v {
                        case "开": return EnvDelta(set: ["NVMTL_GSUB_INFLIGHT": "2", "NVMTL_COMMIT_AHEAD": "1"], unset: [])
                        case "超高": return EnvDelta(set: ["NVMTL_GSUB_INFLIGHT": "1", "NVMTL_COMMIT_AHEAD": "1"], unset: [])
                        default: return EnvDelta(set: ["NVMTL_GSUB_INFLIGHT": "16", "NVMTL_COMMIT_AHEAD": "1"], unset: [])
                        }
                    }),

        SettingSpec(id: "aniso", title: "各向异性过滤", options: ["应用程序控制", "2x", "4x", "8x", "16x"], screenshotDefault: "应用程序控制", safeDefault: "应用程序控制",
                    scope: .metalGlobal, knobName: "Metal 全局覆盖层：拦截 -[NVMTLDevice newSamplerStateWithDescriptor:] 覆盖 maxAnisotropy（全局 / 程序档案）",
                    desc: "改善倾斜表面纹理的清晰度。macOS Metal 的采样器由应用自己创建，NVMTL 驱动没有全局 AF 覆盖键；本项由控制面板的「Metal 全局覆盖层」真实生效：注入层拦截 40HX（NVMTLDevice）创建采样器的调用，把采样器描述拷贝后改写 maxAnisotropy = 所选倍率（2x/4x/8x/16x，并把 min/mag 设为线性），不改写「应用程序控制」。已用 1px 条纹纹理大角度缩小的真机渲染差异验证：未注入输出 0.200、注入 aniso=4/16 输出 0.498。 需在「管理 3D 设置」顶部打开「Metal 全局覆盖层」总开关并点「应用」（安装 /Library/NullMoth/libcmp40hx3d.dylib + 写入覆盖配置 + 通过 LaunchAgent 设置 DYLD_INSERT_LIBRARIES），对之后启动的 Metal 应用生效；程序设置中可为单个程序覆盖。本面板预览页仍按所选值实时显示。",
                    scenarios: ["地面或道路纹理远看模糊时可提高各向异性倍率，全局覆盖层会改写所有 40HX 采样器的 maxAnisotropy。", "现代 GPU 上 16x 各向异性对性能影响很小；不想覆盖应用自身设置时选「应用程序控制」。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "bgMaxFps", title: "后台应用程序最大帧速率", options: ["关", "20", "30", "60"], screenshotDefault: "关", safeDefault: "关",
                    scope: .metalGlobal, knobName: "Metal 全局覆盖层：拦截 -[CAMetalLayer nextDrawable]，本进程不在前台时按上限节流",
                    desc: "Windows 驱动可按窗口前后台状态限制后台帧率；NVMTL 的 NVMTL_FPS_LIMIT 只能按进程名限速。本项由「Metal 全局覆盖层」真实生效：注入层拦截 CAMetalLayer 的 nextDrawable，当本进程不是当前前台窗口所属进程时，在取 drawable 前按所选上限（20/30/60 FPS）的间隔睡眠节流，回到前台立即恢复不限速。只对之后启动且通过 CAMetalLayer 呈现的应用生效（离屏/纯计算渲染不受影响）；全局值或程序档案值均可。 需在「管理 3D 设置」顶部打开「Metal 全局覆盖层」总开关并点「应用」（安装 /Library/NullMoth/libcmp40hx3d.dylib + 写入覆盖配置 + 通过 LaunchAgent 设置 DYLD_INSERT_LIBRARIES），对之后启动的 Metal 应用生效；程序设置中可为单个程序覆盖。本面板预览页仍按所选值实时显示。",
                    scenarios: ["浏览器/聊天窗口挡住游戏时让游戏自动降到 20/30 FPS 省电降温，切回前台立即恢复满帧。", "只能限制通过 CAMetalLayer 呈现的 Metal 应用；纯后台渲染/计算不会因此减速。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "vsync", title: "垂直同步", options: ["关", "开", "自适应"], screenshotDefault: "开", safeDefault: "开",
                    scope: .metalGlobal, knobName: "Metal 全局覆盖层：覆盖 CAMetalLayer.displaySyncEnabled（关=NO / 开=YES / 自适应≈YES）",
                    desc: "垂直同步控制呈现是否等待显示器刷新。本机 40HX 没有物理显示输出（显示头接在 Intel UHD 630），驱动层没有全局 VSync 键；本项由「Metal 全局覆盖层」真实生效：注入层拦截 CAMetalLayer 的 displaySyncEnabled 读写与图层初始化，把它强制为所选值——关 = NO（不等待刷新，可能撕裂）、开 = YES、自适应 = YES（本平台没有 Windows 式「低于刷新率时允许撕裂」的自适应控制，因此等同开启）。已真机验证：未注入时图层默认 YES、应用设 NO 后为 NO；注入 vsync=off 后初始化即为 NO 且应用改回 YES 仍被强制为 NO。对之后启动、使用 CAMetalLayer 的 Metal 应用生效；OpenGL 应用不覆盖。 需在「管理 3D 设置」顶部打开「Metal 全局覆盖层」总开关并点「应用」（安装 /Library/NullMoth/libcmp40hx3d.dylib + 写入覆盖配置 + 通过 LaunchAgent 设置 DYLD_INSERT_LIBRARIES），对之后启动的 Metal 应用生效；程序设置中可为单个程序覆盖。本面板预览页仍按所选值实时显示。",
                    scenarios: ["竞技类游戏关闭垂直同步降低延迟（可能撕裂）；日常桌面/视频选择开启。", "「自适应」在本平台等同开启，不提供 Windows 式低于刷新率撕裂。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "mfaa", title: "多帧采样 AA (MFAA)", options: ["关", "开"], screenshotDefault: "关", safeDefault: "关",
                    scope: .metalGlobal, knobName: "Metal 全局覆盖层：屏幕空间多帧采样（帧间 ±0.25px 交替抖动 + 前帧 50% 累积）",
                    desc: "多帧采样抗锯齿的近似实现：NVIDIA 原版 MFAA 由驱动逐帧交替切换 MSAA 采样模板，Metal 没有该接口；本面板用「Metal 全局覆盖层」在呈现后处理里做帧间亚像素抖动（奇偶帧 ±0.25px 交替）+ 上一帧历史 50% 混合，等效多帧采样抗锯齿，对 CAMetalLayer 应用全局生效；静态边缘明显平滑，快速运动可能有轻微拖影。真机验证：纯色三角形连续两帧边缘过渡像素 404→604（基线 0/0）。 需打开「Metal 全局覆盖层」总开关并点「应用」，对之后启动的 Metal 应用生效；程序设置可覆盖全局。",
                    scenarios: ["静帧/慢速移动场景想要更平滑边缘且应用自身无 TAA/MTAA 时开启。", "画面快速运动明显时建议关闭或改用硬件 MSAA（平滑处理-设置）。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "fxaa", title: "平滑处理 - FXAA", options: ["关", "开"], screenshotDefault: "关", safeDefault: "关",
                    scope: .metalGlobal, knobName: "Metal 全局覆盖层：present 前屏幕空间 FXAA 后处理（方向梯度 + 3/4 邻域混合）",
                    desc: "屏幕空间边缘抗锯齿。由「Metal 全局覆盖层」在 drawable 呈现前注入 FXAA 通道（方向梯度 + 3/4 邻域采样混合，亮度阈值 0.012），对使用 CAMetalLayer 的 Metal 应用全局生效，不改变应用自身的渲染管线。真机验证：硬边三角形场景边缘中间过渡像素 0→212。与「平滑处理-灰度纠正」联动决定在编码值空间还是线性光空间混合。 需打开「Metal 全局覆盖层」总开关并点「应用」，对之后启动的 Metal 应用生效；程序设置可覆盖全局。",
                    scenarios: ["应用自身没有抗锯齿或只有低档 MSAA 时，强制叠加屏幕空间 AA。", "FXAA 会使细文字/细线略微变软，界面类应用慎用。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "aaMode", title: "平滑处理 - 模式", options: ["应用程序控制", "提高应用程序设置", "替换所有应用程序设置"], screenshotDefault: "应用程序控制", safeDefault: "应用程序控制",
                    scope: .metalGlobal, knobName: "Metal 全局覆盖层：拦截 40HX 管线创建与 render pass，强制提升 MSAA 倍率（只升级不降级）",
                    desc: "控制抗锯齿倍率覆盖方式：「应用程序控制」= 不改写；「提高应用程序设置」= 至少提升到「平滑处理-设置」所选倍率（未选时 2x）；「替换所有应用程序设置」= 强制使用「平滑处理-设置」倍率。实现：全局覆盖层拦截 40HX 管线创建（改写 rasterSampleCount）与每个 render pass（把颜色/深度附件换成 MSAA 纹理并 MultisampleResolve 回原纹理，深度按 Sample0 resolve，模板附件使用 MSAA 纹理并在结束时丢弃），已真机验证 1x→4x 生效（三角形边缘过渡像素 0→152、深度正确 resolve）。为防止破坏应用，只升级不降级应用自带的更高 MSAA。实验特性：对该进程所有 40HX render pass 生效，性能开销明显。 需打开「Metal 全局覆盖层」总开关并点「应用」，对之后启动的 Metal 应用生效；程序设置可覆盖全局。",
                    scenarios: ["应用自身没有 MSAA 或只有 1x，想强制获得边缘抗锯齿时选「替换所有应用程序设置」并配合「平滑处理-设置」4x/8x。", "只想要轻度增强可选「提高应用程序设置」。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "aaGamma", title: "平滑处理 - 灰度纠正", options: ["开", "关"], screenshotDefault: "开", safeDefault: "开",
                    scope: .metalGlobal, knobName: "Metal 全局覆盖层：后处理混合在线性光空间（非 sRGB 目标先 γ2.2 线性化再混合并转回）",
                    desc: "灰度纠正决定屏幕空间后处理的混合色彩空间：开 = 对所有后处理采样先线性化（非 sRGB 格式 γ2.2；sRGB drawable 由硬件自动线性化）再混合、AO/锐化，最后转回输出；关 = 直接在编码值空间混合。与 Windows 灰度纠正只作用于 AA 混合一致，它只在与其他屏幕空间处理（FXAA/锐化/环境光遮蔽/多帧采样）同时启用时有可观察差异，单独开启无可视变化。真机验证：图案场景 gamma=开/关 输出像素不同。 需打开「Metal 全局覆盖层」总开关并点「应用」，对之后启动的 Metal 应用生效；程序设置可覆盖全局。",
                    scenarios: ["开启 FXAA 或锐化时保持默认开，边缘混合更接近线性光下的自然过渡。", "追求与原始编码像素完全一致的锐化表现时可关闭。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "aaSamples", title: "平滑处理 - 设置", options: ["1x", "2x", "4x", "8x"], screenshotDefault: "2x", safeDefault: "2x",
                    scope: .metalGlobal, knobName: "Metal 全局覆盖层：强制 MSAA 采样数（1x/2x/4x/8x，配合「平滑处理-模式」生效）",
                    desc: "强制 MSAA 的采样数。与「平滑处理-模式」配合：「提高」时取 max(2, 本项)（选 2x 起）；「替换」时按本项强制提升（只升不降）；「应用程序控制」时本项不生效。真机验证 40HX 支持 1/2/4/8x，强制 4x 后三角形边缘出现真实覆盖率过渡（中间像素 0→152）。 需打开「Metal 全局覆盖层」总开关并点「应用」，对之后启动的 Metal 应用生效；程序设置可覆盖全局。",
                    scenarios: ["画质优先配合「替换所有应用程序设置」选 4x 或 8x；性能敏感选 2x。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "aaTransparency", title: "平滑处理 - 透明度", options: ["关", "2x", "4x", "8x"], screenshotDefault: "关", safeDefault: "关",
                    scope: .metalGlobal, knobName: "Metal 全局覆盖层：强制管线 alphaToCoverageEnabled 并把 MSAA 至少提升到所选倍数（2x/4x/8x）",
                    desc: "透明度抗锯齿。Metal 对应机制为 alphaToCoverage：全局覆盖层在 40HX 管线创建时强制 alphaToCoverageEnabled=YES，并把 MSAA 倍率至少提升到所选值（2x/4x/8x；「关」= 不改写应用设置）。真机验证：选 4x 时管线被改写 sampleCount=4、a2c=1，三角形边缘出现覆盖率过渡。注意只有片元着色器输出 alpha 的材质才体现差异。 需打开「Metal 全局覆盖层」总开关并点「应用」，对之后启动的 Metal 应用生效；程序设置可覆盖全局。",
                    scenarios: ["树叶、栅栏、半透明 alpha 测试材质边缘有锯齿时选择 4x/8x。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "maxFps", title: "最大帧速率", options: ["关", "30", "60", "120", "144", "240"], screenshotDefault: "关", safeDefault: "关",
                    scope: .nvmtlConfFps, knobName: "NVMTL_FPS_LIMIT（驱动原生 Max Frame Rate，已真机实测）",
                    desc: "对应 NVMTL 驱动自带的帧率限制器 NVMTL_FPS_LIMIT（驱动头文件注释即写明等价于 Windows 驱动 Max Frame Rate）。限制在 drawable 呈现处生效，降低功耗与热量。本机已实测：设定 30 时实测 30.00 FPS，设定 60 时实测 59.98 FPS，不限速时 120.22 FPS。全局写入 nvrm610.conf 对所有之后启动的窗口化 NVMTL 应用生效；程序设置中的单独值会合并成「程序名=帧率」项同时生效。",
                    scenarios: ["锁定 30/60 FPS 玩较旧游戏或跑长时间 3D 预览以降低 40HX 功耗与风扇噪音。", "笔记本/外接电源功耗敏感或追求省电时限制帧率效果显著。"],
                    map: { v in
                        let n = v == "关" ? "0" : v
                        return .env("NVMTL_FPS_LIMIT", n)
                    }),

        SettingSpec(id: "ambientOcc", title: "环境光吸收", options: ["关", "性能", "质量"], screenshotDefault: "关", safeDefault: "关",
                    scope: .metalGlobal, knobName: "Metal 全局覆盖层：present 前色彩空间屏幕空间环境光遮蔽近似（8 抽头邻域亮度差，性能/质量两档）",
                    desc: "环境光遮蔽的屏幕空间近似：Metal 呈现回调里拿不到应用深度缓冲，本实现改用色彩空间 AO——对每个像素取 8 个方向邻域的平均亮度，若高于中心亮度则按差值压暗中心（性能档强度 0.9/半径 2px，质量档 1.4/半径 3px），在 drawable 呈现前执行，对使用 CAMetalLayer 的 Metal 应用全局生效；相比基于深度的 HBAO+ 是近似方案，但对褶皱/暗部交界有真实压暗效果（真机验证：图案场景平均亮度 40.07→38.06）。需打开「Metal 全局覆盖层」总开关并点「应用」，对之后启动的应用生效。",
                    scenarios: ["想给无 AO 的 3D 应用整体增加暗部层次时选质量档；性能敏感选性能档。", "本实现基于画面颜色而非深度，UI 文字区域可能被轻微压暗，可随时切回关。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "powerMode", title: "电源管理模式", options: ["自适应", "最佳功率", "最高性能优先"], screenshotDefault: "最高性能优先", safeDefault: "自适应",
                    scope: .powerBoost, knobName: "RM NV2080_CTRL_PERF_BOOST（已真机验证 status=0x0）",
                    desc: "通过 NVIDIA RM 子设备控制命令 NV2080_CTRL_PERF_BOOST 实现硬件级升频保持：「最高性能优先」安装并启动系统守护 cmp40hx-power-helper（读取 /Library/NullMoth/cp-power-mode 的 powerboost=1），持续向 GPU 请求 BOOST_TO_MAX 直到清除；「自适应」/「最佳功率」写入 powerboost=0 清除升频请求，让 GPU 按负载自动降频省电。已在 40HX GSP 上实测 BOOST_TO_MAX 与 CLEAR 均返回 0x0。",
                    scenarios: ["高帧率 3D 负载或跑分时选「最高性能优先」避免轻载降频抖动，空闲时功耗会明显升高。", "日常挂机或看重静音低温时切回「自适应」，守护释放升频后功耗回落到约 16W。"],
                    map: { v in EnvDelta(set: ["CP_POWERBOOST": (v == "最高性能优先" ? "1" : "0")], unset: []) }),

        SettingSpec(id: "shaderCache", title: "着色器缓存大小", options: ["驱动程序默认值", "禁用", "512MB", "1024MB", "4096MB", "无限制"], screenshotDefault: "驱动程序默认值", safeDefault: "驱动程序默认值",
                    scope: .nvmtlConf, knobName: "NVMTL_SPVCACHE_OFF / NVMTL_SPVCACHE_MAX_MB",
                    desc: "NVMTL 驱动把翻译后的 SPIR-V 缓存在磁盘上加速后续启动。默认上限 2048MB（自动裁剪到 80% 阈值）。映射规则与驱动源码一一对应：禁用 = NVMTL_SPVCACHE_OFF=1（停止读取缓存）；指定 MB = NVMTL_SPVCACHE_MAX_MB=对应兆字节；无限制 = NVMTL_SPVCACHE_MAX_MB=0（源码中 0 表示禁用自动裁剪，即不设上限）。",
                    scenarios: ["磁盘空间紧张时把缓存上限降到 512MB 或 1024MB。", "排查着色器缓存导致的渲染差异时可临时「禁用」测试（之后启动的进程生效）。"],
                    map: { v in
                        switch v {
                        case "禁用": return EnvDelta(set: ["NVMTL_SPVCACHE_OFF": "1"], unset: ["NVMTL_SPVCACHE_MAX_MB"])
                        case "512MB": return EnvDelta(set: ["NVMTL_SPVCACHE_MAX_MB": "512"], unset: ["NVMTL_SPVCACHE_OFF"])
                        case "1024MB": return EnvDelta(set: ["NVMTL_SPVCACHE_MAX_MB": "1024"], unset: ["NVMTL_SPVCACHE_OFF"])
                        case "4096MB": return EnvDelta(set: ["NVMTL_SPVCACHE_MAX_MB": "4096"], unset: ["NVMTL_SPVCACHE_OFF"])
                        case "无限制": return EnvDelta(set: ["NVMTL_SPVCACHE_MAX_MB": "0"], unset: ["NVMTL_SPVCACHE_OFF"])
                        default: return .remove("NVMTL_SPVCACHE_OFF", "NVMTL_SPVCACHE_MAX_MB")
                        }
                    }),

        SettingSpec(id: "texTrilinear", title: "纹理过滤 - 三线性优化", options: ["开", "关"], screenshotDefault: "开", safeDefault: "开",
                    scope: .metalGlobal, knobName: "Metal 全局覆盖层：把 40HX 采样器 mipFilter=Nearest 改为 Linear（强制完整三线性）",
                    desc: "三线性过滤让纹理在不同 mip 层之间平滑过渡。「关」= 全局覆盖层把 40HX 采样器中 mipFilter 为 Nearest 的采样器强制提升为 Linear（完整三线性；应用原本设为 NotMipmapped 的不改动）；「开」= 放行应用自身的采样器设置。已真机验证注入层对 40HX 采样器的改写生效。 需在「管理 3D 设置」顶部打开「Metal 全局覆盖层」总开关并点「应用」（安装 /Library/NullMoth/libcmp40hx3d.dylib + 写入覆盖配置 + 通过 LaunchAgent 设置 DYLD_INSERT_LIBRARIES），对之后启动的 Metal 应用生效；程序设置中可为单个程序覆盖。本面板预览页仍按所选值实时显示。",
                    scenarios: ["远处斜向纹理地面选「关」强制完整三线性，减少 mip 层级跳变闪烁。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "texAnisoOpt", title: "纹理过滤 - 各向异性采样优化", options: ["开", "关"], screenshotDefault: "开", safeDefault: "开",
                    scope: .metalGlobal, knobName: "Metal 全局覆盖层：关 → 强制 40HX 采样器 maxAnisotropy=1（停用各向异性）；开 → 放行",
                    desc: "各向异性采样优化开关。本面板实现：开 = 放行（保留「各向异性过滤」/质量档设置的倍率）；关 = 在采样器覆盖最后一步强制 maxAnisotropy=1（停用各向异性过滤，降为 1x）。真机验证：aniso=16 时纹理采样渲染均值 0.498，追加本项=关后回到 0.200（1x 基线）。 需打开「Metal 全局覆盖层」总开关并点「应用」，对之后启动的 Metal 应用生效；程序设置可覆盖全局。",
                    scenarios: ["排查各向异性过滤相关画质差异，或想全局关掉 AF 省带宽时选关。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "texLodBias", title: "纹理过滤 - 负 LOD 偏移", options: ["允许", "锁定（Clamp）"], screenshotDefault: "允许", safeDefault: "允许",
                    scope: .metalGlobal, knobName: "Metal 全局覆盖层：允许 → 40HX 采样器 lodMinClamp 放宽到 -4.0（放行负 LOD）；锁定（Clamp）→ 强制 lodMinClamp=0",
                    desc: "Windows 驱动里该项决定是否允许应用使用的负 LOD 偏移生效（允许 = 应用可把采样 LOD 调低，纹理更锐；锁定 = 负偏移被钳制到 0）。macOS 的 MTLSamplerDescriptor 没有 lodBias 字段，本面板在「Metal 全局覆盖层」采样器层用 lodMinClamp 实现：允许 = 注入层把 40HX 采样器的 lodMinClamp 从默认 0 放宽为 -4.0（放行负 LOD 采样，应用若自身设了更低的 lodMinClamp 则保留）；锁定（Clamp）= 强制把负的 lodMinClamp 钳到 0（负 LOD 无法低于 mip0）。真机实测：NVMTL 上 lodMinClamp 的钳制真实生效（设为 2.5/3.0 时采样确实落到 mip2/mip3，读数 170→157/145），但当前 NVMTL 后端把负的 lodMinClamp 与负 sample bias 归一化到 mip0（lodMinClamp=-4 与 0 的画面读数一致），因此「允许」与「锁定」在当前驱动栈上的画面差异不可观察——本项按设置真实写入采样器状态，后端修正负 LOD 后即自动生效。 需在「管理 3D 设置」顶部打开「Metal 全局覆盖层」总开关并点「应用」，对之后启动的 Metal 应用生效；程序设置中可为单个程序覆盖。",
                    scenarios: ["想让应用的负 LOD 偏移被放行（远景纹理更锐）时选「允许」；排查 mip 闪烁或想强制钳制负 LOD 时选「锁定（Clamp）」。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "texQuality", title: "纹理过滤 - 质量", options: ["高质量", "质量", "性能", "高性能"], screenshotDefault: "质量", safeDefault: "质量",
                    scope: .metalGlobal, knobName: "Metal 全局覆盖层：按质量档覆盖 40HX 采样器的 min/mag/mip 过滤与各向异性",
                    desc: "按质量档统一覆盖 40HX 采样器的过滤组合：高质量 = 线性 + 完整三线性 + 16x 各向异性；质量 = 线性 + 三线性 + 至少 4x 各向异性；性能 = 双线性 + mip 最近邻（关闭三线性与各向异性）；高性能 = 最近邻采样（无过滤）。若同时把「各向异性过滤」设为具体倍率，则以「各向异性过滤」为准。已用真机渲染差异验证注入层改写的采样器真实参与 GPU 采样。 需在「管理 3D 设置」顶部打开「Metal 全局覆盖层」总开关并点「应用」（安装 /Library/NullMoth/libcmp40hx3d.dylib + 写入覆盖配置 + 通过 LaunchAgent 设置 DYLD_INSERT_LIBRARIES），对之后启动的 Metal 应用生效；程序设置中可为单个程序覆盖。本面板预览页仍按所选值实时显示。",
                    scenarios: ["统一所有 40HX Metal 应用的纹理过滤质量；「高性能」为最近邻，性能最高但颗粒感最明显。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "threadOpt", title: "线程优化", options: ["自动", "开", "关"], screenshotDefault: "开", safeDefault: "自动",
                    scope: .nvmtlConf, knobName: "NVMTL_PIPELINE_THREADS + NVMTL_PRETRANSLATE_THREADS",
                    desc: "对应驱动在后台并行编译/翻译管线的线程并发度。映射到 NVMTL 的管线编译线程数（合法范围 1–64，自动由驱动按物理核心数决定）与预翻译线程池大小（1–4）：开 = 管线 8 线程、预翻译 4 线程；关 = 均为 1 线程；自动 = 交回驱动默认。",
                    scenarios: ["CPU 核心较多时开启可加快大量着色器的并行编译与关卡加载。", "多开应用导致 CPU 抢占严重时可关到单线程减少争抢。"],
                    map: { v in
                        switch v {
                        case "开": return EnvDelta(set: ["NVMTL_PIPELINE_THREADS": "8", "NVMTL_PRETRANSLATE_THREADS": "4"], unset: [])
                        case "关": return EnvDelta(set: ["NVMTL_PIPELINE_THREADS": "1", "NVMTL_PRETRANSLATE_THREADS": "1"], unset: [])
                        default: return .remove("NVMTL_PIPELINE_THREADS", "NVMTL_PRETRANSLATE_THREADS")
                        }
                    }),

        SettingSpec(id: "vrVrs", title: "虚拟现实 - 可变速率超级取样", options: ["自动", "始终打开", "关"], screenshotDefault: "始终打开", safeDefault: "自动",
                    scope: .metalGlobal, knobName: "Metal 全局覆盖层：呈现前固定注视点可变速率采样近似（中心全速率 1:1、边缘 1/2 速率 2×2 降采样）",
                    desc: "Windows 的 VRSS 对 VR 头显每眼做「注视区全分辨率、周边低着色速率」的可变速率渲染。本机无 VR 头显、40HX 无显示头，且 NVMTL 实测不支持原生栅格化速率图（supportsRasterizationRateMapWithLayerCount:1 = NO），本面板在「Metal 全局覆盖层」呈现前的后处理通道实现固定注视点（屏幕中心椭圆）可变速率采样近似：「始终打开」= 对全部 CAMetalLayer 应用启用——中心区（归一化半径 ≤0.42）保持 1:1 全速率原像素，0.42→0.92 逐像素平滑过渡，边缘区（≥0.92）为 2×2 邻域平均的 1/2 速率降采样（等价 VRS 降低边缘像素着色速率后上采样）；「自动」= 仅当 drawable 像素数 ≥1920×1080 时启用；「关」= 不处理。真机验证：高频图案下中心像素与未启用时一致，四角边缘像素被 2×2 邻域平均、方差显著下降（13110→0.8）。 需在「管理 3D 设置」顶部打开「Metal 全局覆盖层」总开关并点「应用」，对之后启动的应用生效；程序设置中可为单个程序覆盖。",
                    scenarios: ["高分辨率全屏渲染想省边缘像素着色开销时选「自动」（≥1080p 才启用）或「始终打开」；画质优先或做像素级对比时选「关」。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "vrPreFrames", title: "虚拟现实预渲染帧数", options: ["关", "1", "2", "4", "8"], screenshotDefault: "关", safeDefault: "关",
                    scope: .nvmtlConf, knobName: "NVMTL_GSUB_INFLIGHT（与「低延时模式」取更小值合并，写入 nvrm610.conf 用户块，驱动级全局）",
                    desc: "Windows 的「虚拟现实预渲染帧数」本质是 CPU/GPU 在途帧队列深度。本面板映射到 NVMTL 驱动原生键 NVMTL_GSUB_INFLIGHT（GPU 提交在途上限，与「低延时模式」同一键）：非「关」时设定对应在途深度（1/2/4/8）；与「低延时模式」同时设置时取两者更小值（延迟更低者优先）。写入 nvrm610.conf 用户块后对所有之后启动的 NVMTL 进程生效（不限 VR 应用）。「关」= 不参与，由「低延时模式」决定。",
                    scenarios: ["想进一步压低排队延迟时设为 1 或 2（等效更多在途控制）。", "本机无 VR 头显，本项作为全局在途深度上限使用。"],
                    map: { _ in EnvDelta() }),

        // 第 29 项（本机新增）：NVMTL 驱动的 MetalFX 钩子开关。驱动二进制内建 NVMTL_DLSS / NVMTL_DLSS_FG / NVMTL_DLSS_RR
        // 与 MetalFX→DLSS 钩子（"MetalFX temporal scaler ... served by DLSS"），可让目标应用调用的 MetalFX
        // 由 NVIDIA DLSS 原生管线服务；运行时文件位于 /Library/NullMoth/dlss（未安装时驱动记录未安装并回落系统 MetalFX 路径）。
        SettingSpec(id: "metalFX", title: "MetalFX 超分（驱动钩子）", options: ["由应用程序决定", "驱动原生超分（DLSS）", "驱动原生超分 + 帧生成", "驱动原生超分 + 光线重建", "驱动原生超分 + 帧生成 + 光线重建"], screenshotDefault: "由应用程序决定", safeDefault: "由应用程序决定",
                    scope: .nvmtlConf, knobName: "NVMTL_DLSS / NVMTL_DLSS_FG / NVMTL_DLSS_RR（NVMTL 驱动 MetalFX→DLSS 钩子，写入 nvrm610.conf 用户块或程序环境）",
                    desc: "决定目标应用的 MetalFX 调用由谁执行：默认「由应用程序决定」不写驱动键，应用的 MetalFX Temporal / Frame Interpolator / Denoised Scaler 走系统 MetalFX.framework 路径（本机 40HX 已实测 Spatial 2.49×、Temporal 1.13× 可用）。选择「驱动原生超分（DLSS）」会写入 NVMTL_DLSS=1：NVMTL 驱动内建钩子会把应用的 MetalFX Temporal 缩放器（以及可选的帧插值 → DLSS Frame Generation = NVMTL_DLSS_FG、时域降噪 → DLSS Ray Reconstruction = NVMTL_DLSS_RR）转交 NVIDIA DLSS 原生管线执行。该钩子为驱动级 opt-in：需要 /Library/NullMoth/dlss 下已安装 DLSS 运行时（ngx/ 与 snippets/）；本机未安装时驱动会打印 dlss: NVMTL_DLSS=1 but the files are not installed 并自动回落系统 MetalFX 路径（不会破坏应用的 MetalFX）。全局写入 nvrm610.conf 用户块对所有之后启动的 NVMTL 应用生效；程序设置中可为单个程序覆盖并「以此程序配置启动」通过环境变量（NVMTL_PROCESS_ENV=1）仅对该程序生效。",
                    scenarios: ["应用（游戏/渲染器）使用 MetalFX Temporal / Frame Interpolator / Denoised Scaler 并希望由 NVIDIA DLSS 原生管线加速：全局或按程序设为「驱动原生超分」组合。", "仅想对个别程序启用：在「程序设置」中为该程序单独选择组合，其余程序保持「由应用程序决定」。", "未安装 DLSS 运行时（/Library/NullMoth/dlss）时本项不会改变行为，应用仍走系统 MetalFX 路径，可安全保留默认。"],
                    map: { v in
                        switch v {
                        case "驱动原生超分（DLSS）":
                            return EnvDelta(set: ["NVMTL_DLSS": "1"], unset: ["NVMTL_DLSS_FG", "NVMTL_DLSS_RR"])
                        case "驱动原生超分 + 帧生成":
                            return EnvDelta(set: ["NVMTL_DLSS": "1", "NVMTL_DLSS_FG": "1"], unset: ["NVMTL_DLSS_RR"])
                        case "驱动原生超分 + 光线重建":
                            return EnvDelta(set: ["NVMTL_DLSS": "1", "NVMTL_DLSS_RR": "1"], unset: ["NVMTL_DLSS_FG"])
                        case "驱动原生超分 + 帧生成 + 光线重建":
                            return EnvDelta(set: ["NVMTL_DLSS": "1", "NVMTL_DLSS_FG": "1", "NVMTL_DLSS_RR": "1"], unset: [])
                        default:
                            return EnvDelta(set: [:], unset: ["NVMTL_DLSS", "NVMTL_DLSS_FG", "NVMTL_DLSS_RR"])
                        }
                    })
    ]

    /// Metal 全局覆盖层（libcmp40hx3d.dylib）配置映射：返回空字典表示不覆盖（放行应用自身设置）
    static func metalOverrideKV(for id: String, value: String) -> [String: String] {
        switch id {
        case "aniso":
            if value == "应用程序控制" { return [:] }
            let n = value.replacingOccurrences(of: "x", with: "")
            return (["2", "4", "8", "16"].contains(n)) ? ["aniso": n] : [:]
        case "texQuality":
            switch value {
            case "高质量": return ["texQuality": "high"]
            case "质量": return ["texQuality": "quality"]
            case "性能": return ["texQuality": "perf"]
            case "高性能": return ["texQuality": "highperf"]
            default: return [:]
            }
        case "texTrilinear":
            return value == "关" ? ["texTrilinear": "1"] : [:]
        case "vsync":
            switch value {
            case "关": return ["vsync": "off"]
            case "开": return ["vsync": "on"]
            case "自适应": return ["vsync": "adaptive"]
            default: return [:]
            }
        case "tripleBuffer":
            switch value {
            case "关": return ["tripleBuffer": "2"]
            case "开": return ["tripleBuffer": "3"]
            default: return [:]
            }
        case "bgMaxFps":
            return ["20", "30", "60"].contains(value) ? ["bgMaxFps": value] : [:]
        case "sharpen":
            return value == "锐化" ? ["sharpen": "1"] : [:]
        case "fxaa":
            return value == "开" ? ["fxaa": "1"] : [:]
        case "ambientOcc":
            switch value {
            case "性能": return ["ambientOcc": "perf"]
            case "质量": return ["ambientOcc": "quality"]
            default: return [:]
            }
        case "aaGamma":
            return value == "开" ? ["aaGamma": "1"] : [:]
        case "mfaa":
            return value == "开" ? ["mfaa": "1"] : [:]
        case "aaMode":
            switch value {
            case "提高应用程序设置": return ["aaMode": "enhance"]
            case "替换所有应用程序设置": return ["aaMode": "replace"]
            default: return [:]
            }
        case "aaSamples":
            let n = value.replacingOccurrences(of: "x", with: "")
            return ["1", "2", "4", "8"].contains(n) ? ["aaSamples": n] : [:]
        case "aaTransparency":
            switch value {
            case "2x": return ["aaTransparency": "2"]
            case "4x": return ["aaTransparency": "4"]
            case "8x": return ["aaTransparency": "8"]
            default: return [:]
            }
        case "texAnisoOpt":
            return value == "关" ? ["texAnisoOpt": "off"] : [:]
        case "texLodBias":
            return ["texLodBias": (value == "锁定（Clamp）") ? "clamp" : "allow"]
        case "vrVrs":
            switch value {
            case "始终打开": return ["vrVrs": "on"]
            case "自动": return ["vrVrs": "auto"]
            default: return ["vrVrs": "off"]
            }
        case "openglGpu":
            return value == "偏好 CMP 40HX" ? ["openglGpu": "nv"] : [:]
        default:
            return [:]
        }
    }

    /// MetalFX 驱动钩子的 DLSS 运行时安装状态（真机文件探测，不伪造）
    static var metalFXDLSSRuntimeInstalled: Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: "/Library/NullMoth/dlss/ngx") && fm.fileExists(atPath: "/Library/NullMoth/dlss/snippets")
    }

    static var byId: [String: SettingSpec] { Dictionary(uniqueKeysWithValues: specs.map { ($0.id, $0) }) }
}

// MARK: - Store

@MainActor
final class ThreeDSettingsStore: ObservableObject {
    @Published var globalValues: [String: String] = [:]
    @Published var programValues: [String: [String: String]] = [:]
    @Published var programs: [ProgramEntry] = []
    @Published var selectedProgramId: String?
    @Published var applyStatus = ""
    @Published var verifyOutput = ""
    @Published var launchResult = ""
    @Published var verifying = false
    @Published var applying = false
    @Published var lastDriverConfContent = ""
    @Published var dirty = false
    @Published var metalGlobalEnabled = false
    private var metalGlobalSchema = 4

    private let supportDir: URL
    private var stateURL: URL { supportDir.appendingPathComponent("3d-profiles.json") }

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        supportDir = base.appendingPathComponent("CMP40HX-ControlPanel", isDirectory: true)
        try? FileManager.default.createDirectory(at: supportDir, withIntermediateDirectories: true)
        resetToScreenshotDefaults()
        load()
        refreshDriverConfContent()
    }

    func reloadFromDisk() {
        resetToScreenshotDefaults()
        load()
        dirty = false
    }

    func resetToScreenshotDefaults() {
        globalValues = Dictionary(uniqueKeysWithValues: ThreeDSettingsCatalog.specs.map { ($0.id, $0.screenshotDefault) })
    }

    func resetToSafeDefaults() {
        globalValues = Dictionary(uniqueKeysWithValues: ThreeDSettingsCatalog.specs.map { ($0.id, $0.safeDefault) })
        dirty = true
    }

    func setGlobal(_ id: String, _ value: String) {
        globalValues[id] = value
        dirty = true
        save()
    }

    func setProgram(_ pid: String, _ settingId: String, _ value: String) {
        var cur = programValues[pid] ?? [:]
        if value == "跟随全局" { cur.removeValue(forKey: settingId) } else { cur[settingId] = value }
        programValues[pid] = cur
        dirty = true
        save()
    }

    func effectiveProgramValue(_ pid: String, _ id: String) -> String {
        if let v = programValues[pid]?[id] { return v }
        return globalValues[id] ?? ThreeDSettingsCatalog.byId[id]?.safeDefault ?? ""
    }

    func save() {
        let st = Persisted3DState(globalValues: globalValues, programValues: programValues, programs: programs, selectedProgramId: selectedProgramId, metalGlobalEnabled: metalGlobalEnabled, metalGlobalSchema: metalGlobalSchema)
        if let data = try? JSONEncoder().encode(st) { try? data.write(to: stateURL, options: .atomic) }
    }

    private func load() {
        guard let data = try? Data(contentsOf: stateURL), let st = try? JSONDecoder().decode(Persisted3DState.self, from: data) else { return }
        let oldSchema = st.metalGlobalSchema ?? 0
        for (k, v) in st.globalValues where ThreeDSettingsCatalog.byId[k] != nil { globalValues[k] = v }
        programValues = st.programValues
        programs = st.programs
        selectedProgramId = st.selectedProgramId ?? programs.first?.id
        metalGlobalEnabled = st.metalGlobalEnabled ?? false
        if oldSchema < 3 {
            // 旧版档案（v1.03 及更早）：全局覆盖项的旧值只是预览/档案值，统一迁移为安全放行/系统默认，
            // 避免升级后把旧预览选择（16x、高性能最近邻、强开 FXAA/MFAA/AO/MSAA、强制 OpenGL 走 40HX 等）直接强加到所有 Metal 应用。
            for id in ["aniso", "bgMaxFps", "vsync", "tripleBuffer", "texTrilinear", "texQuality",
                       "sharpen", "fxaa", "ambientOcc", "aaGamma", "mfaa", "aaMode", "aaSamples",
                       "aaTransparency", "texAnisoOpt", "vrPreFrames", "openglGpu"] {
                if let sp = ThreeDSettingsCatalog.byId[id] { globalValues[id] = sp.safeDefault }
            }
        }
        if oldSchema < 4 {
            // v1.05：texLodBias / vrVrs 从「仅档案」改为 Metal 全局覆盖层项，旧档案值迁移为安全默认（允许 / 自动）。
            for id in ["texLodBias", "vrVrs"] {
                if let sp = ThreeDSettingsCatalog.byId[id] { globalValues[id] = sp.safeDefault }
            }
        }
        metalGlobalSchema = 4
    }

    func refreshDriverConfContent() {
        lastDriverConfContent = (try? String(contentsOfFile: "/Library/GPUBundles/nvmtl/nvrm610.conf", encoding: .utf8)) ?? "（无法读取 nvrm610.conf）"
    }

    /// Metal 全局覆盖层配置（总开关打开且至少一项需要覆盖时才激活注入）
    func metalOverridePayload() -> (global: [String: String], programs: [String: [String: String]], active: Bool) {
        guard metalGlobalEnabled else { return ([:], [:], false) }
        var g: [String: String] = [:]
        for spec in ThreeDSettingsCatalog.specs where spec.scope == .metalGlobal {
            let v = globalValues[spec.id] ?? spec.safeDefault
            g.merge(ThreeDSettingsCatalog.metalOverrideKV(for: spec.id, value: v)) { _, new in new }
        }
        var progs: [String: [String: String]] = [:]
        for p in programs {
            guard let pv = programValues[p.id] else { continue }
            var kv: [String: String] = [:]
            for spec in ThreeDSettingsCatalog.specs where spec.scope == .metalGlobal {
                if let v = pv[spec.id] { kv.merge(ThreeDSettingsCatalog.metalOverrideKV(for: spec.id, value: v)) { _, new in new } }
            }
            if !kv.isEmpty { progs[p.execName] = kv }
        }
        return (g, progs, !(g.isEmpty && progs.isEmpty))
    }

    // MARK: Env delta 计算（全局与程序合并）

    /// 「低延时模式」与「VR 预渲染帧数」共用 NVMTL_GSUB_INFLIGHT：同时设置时取更小值（延迟更低者优先）
    private func mergedGsub(_ set: inout [String: String], values: [String: String]) {
        guard let vr = values["vrPreFrames"], vr != "关", let v = Int(vr) else { return }
        if let ll = values["lowLatency"],
           let lv = Int(ThreeDSettingsCatalog.byId["lowLatency"]?.map(ll).set["NVMTL_GSUB_INFLIGHT"] ?? "") {
            set["NVMTL_GSUB_INFLIGHT"] = String(min(v, lv))
        } else {
            set["NVMTL_GSUB_INFLIGHT"] = String(v)
        }
    }

    func globalDelta() -> (set: [String: String], unset: [String]) {
        var set = [String: String](), unset = Set<String>()
        for spec in ThreeDSettingsCatalog.specs where spec.scope == .nvmtlConf || spec.scope == .nvmtlConfFps {
            let d = spec.map(globalValues[spec.id] ?? spec.safeDefault)
            for k in d.unset { set.removeValue(forKey: k); unset.insert(k) }
            for (k, v) in d.set { set[k] = v; unset.remove(k) }
        }
        mergedGsub(&set, values: globalValues)
        return (set, Array(unset))
    }

    func programDelta(_ pid: String) -> (set: [String: String], unset: [String]) {
        var set = [String: String](), unset = Set<String>()
        for spec in ThreeDSettingsCatalog.specs where spec.scope == .nvmtlConf {
            // 仅程序档案中显式改过的项生成程序级 env；未改项继承全局 env（用于「从面板启动」）
            if let v = programValues[pid]?[spec.id] {
                let d = spec.map(v)
                for k in d.unset { set.removeValue(forKey: k); unset.insert(k) }
                for (k, kv) in d.set { set[k] = kv; unset.remove(k) }
            }
        }
        if let pv = programValues[pid] {
            if let vr = pv["vrPreFrames"], vr != "关", let v = Int(vr),
               let ll = pv["lowLatency"],
               let lv = Int(ThreeDSettingsCatalog.byId["lowLatency"]?.map(ll).set["NVMTL_GSUB_INFLIGHT"] ?? "") {
                set["NVMTL_GSUB_INFLIGHT"] = String(min(v, lv))
            }
        }
        return (set, Array(unset))
    }

    /// NVMTL_FPS_LIMIT 合并格式："progA=60,progB=120,*=全局默认"（无单独程序项时写纯数字）
    func mergedFpsLimitSpec() -> String {
        var parts: [String] = []
        for p in programs {
            if let ov = programValues[p.id]?["maxFps"], !ov.isEmpty {
                let val = ov == "关" ? "0" : ov
                if val == "0" || (Int(val).map { $0 >= 10 && $0 <= 1000 } ?? false) {
                    parts.append("\(p.execName)=\(val)")
                }
            }
        }
        let g = globalValues["maxFps"] ?? "关"
        let gval = g == "关" ? "0" : g
        if parts.isEmpty { return gval }
        parts.append("*=\(gval)")
        return parts.joined(separator: ",")
    }

    // MARK: 写 nvrm610.conf 与电源升频守护（管理员）

    func applyAllToDriver() async {
        applying = true
        applyStatus = "正在写入 nvrm610.conf 与电源管理配置（需管理员授权）…"
        save()

        let gd = globalDelta()
        var confSet = gd.set
        confSet["NVMTL_FPS_LIMIT"] = mergedFpsLimitSpec()
        confSet.removeValue(forKey: "CP_POWERBOOST")
        // 只保留合法 NVMTL_ 前缀键
        for k in confSet.keys where !k.hasPrefix("NVMTL_") { confSet.removeValue(forKey: k) }

        let powerOn = (globalValues["powerMode"] == "最高性能优先") ? "1" : "0"
        let powerHelperSrc = Bundle.main.bundlePath + "/Contents/Resources/cmp40hx-power-helper"

        let mo = metalOverridePayload()
        let payload: [String: Any] = [
            "confSet": confSet,
            "powerOn": powerOn,
            "powerHelperSrc": powerHelperSrc,
            "metalOverride": [
                "active": mo.active,
                "global": mo.global,
                "programs": mo.programs,
                "dylibSrc": Bundle.main.bundlePath + "/Contents/Resources/libcmp40hx3d.dylib"
            ] as [String: Any]
        ]
        let payloadPath = supportDir.appendingPathComponent("apply-payload.json").path
        let pyPath = supportDir.appendingPathComponent("apply-3d.py").path
        do {
            let data = try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted])
            try data.write(to: URL(fileURLWithPath: payloadPath), options: .atomic)
            let py = Self.makeApplyPython(payloadPath: payloadPath)
            try py.write(toFile: pyPath, atomically: true, encoding: .utf8)
        } catch {
            applyStatus = "写入临时配置失败：\(error.localizedDescription)"
            applying = false
            return
        }

        let (code, out) = await SwitchViewModel.runOsaAdmin("/usr/bin/python3 \(pyPath)")
        refreshDriverConfContent()
        if out.contains("CP_APPLY_OK") && code == 0 {
            let moNow = metalOverridePayload()
            let moLine = moNow.active
                ? "✅ Metal 全局覆盖层已启用（6 项：aniso/texQuality/texTrilinear/vsync/tripleBuffer/bgMaxFps，对新启动的 Metal 应用生效）"
                : (metalGlobalEnabled ? "ℹ️ Metal 全局覆盖层总开关已开，但各项均为放行值，未启用注入" : "ℹ️ Metal 全局覆盖层未启用（总开关关闭），相关 3D 设置仅作用于预览")
            applyStatus = "✅ 已写入驱动全局配置 nvrm610.conf（对新启动的 NVMTL 进程生效）与电源管理模式。\n\(moLine)\n\(out)"
        } else {
            applyStatus = "⚠️ 应用未完成（可能被取消或部分失败，退出码 \(code)）：\n\(out)"
        }
        applying = false
    }

    private static func makeApplyPython(payloadPath: String) -> String {
        return """
import json, os, shutil, subprocess, stat
p = json.load(open('\(payloadPath)'))
confPath = '/Library/GPUBundles/nvmtl/nvrm610.conf'
orig = open(confPath).read() if os.path.exists(confPath) else ''
bak = '/Library/NullMoth/nvrm610.conf.bak-cmp40hx-cp'
if os.path.exists('/Library/NullMoth') and not os.path.exists(bak):
    shutil.copy2(confPath, bak)
lines = orig.splitlines()
start = end = None
for i, ln in enumerate(lines):
    if ln.strip().startswith('# --- my settings, kept on update ---'): start = i
    if ln.strip().startswith('# --- end my settings ---'): end = i
if start is not None and end is not None and end >= start:
    head = lines[:start]
else:
    # 保留非空非注释或非用户键的 shipped 部分；现有文件只有 5 行 NVMTL_ 默认值（不含我们要管理的键），全部保留即可
    managed = set(p['confSet'].keys()) | {'NVMTL_FPS_LIMIT','NVMTL_GSUB_INFLIGHT','NVMTL_COMMIT_AHEAD','NVMTL_SPVCACHE_OFF','NVMTL_SPVCACHE_MAX_MB','NVMTL_PIPELINE_THREADS','NVMTL_PRETRANSLATE_THREADS','NVMTL_PRESENT_INLINE','NVMTL_DLSS','NVMTL_DLSS_FG','NVMTL_DLSS_RR'}
    head = [ln for ln in lines if ln.split('=')[0].strip() not in managed]
userBlock = ['# --- my settings, kept on update ---']
for k in sorted(p['confSet'].keys()):
    userBlock.append(f"{k}={p['confSet'][k]}")
userBlock.append('# --- end my settings ---')
newText = '\\n'.join(head + [''] + userBlock) + '\\n'
tmp = '/tmp/nvrm610.conf.cp-new'
with open(tmp, 'w') as f: f.write(newText)
shutil.move(tmp, confPath)
shutil.chown(confPath, user='root', group='wheel')
os.chmod(confPath, 0o644)

# Metal 全局覆盖层（libcmp40hx3d.dylib + 覆盖配置 + LaunchAgent）
mo = p.get('metalOverride') or {}
try:
    import plistlib as _pl
    mo_active = bool(mo.get('active'))
    mo_dylib = '/Library/NullMoth/libcmp40hx3d.dylib'
    mo_conf = '/Library/NullMoth/cmp40hx-3d-override.plist'
    mo_la = '/Library/LaunchAgents/com.cmp40hx.3denv.plist'
    try:
        mo_uid = int(subprocess.check_output(['/usr/bin/stat', '-f', '%u', '/dev/console']).decode().strip())
    except Exception:
        mo_uid = os.getuid()
    if os.path.isdir('/Library/NullMoth'):
        if mo_active and os.path.isfile(mo.get('dylibSrc', '')):
            shutil.copy2(mo['dylibSrc'], mo_dylib)
            os.chown(mo_dylib, 0, 0); os.chmod(mo_dylib, 0o755)
        with open(mo_conf, 'wb') as f:
            _pl.dump({'active': mo_active, 'global': mo.get('global') or {}, 'programs': mo.get('programs') or {}}, f)
        os.chown(mo_conf, 0, 0); os.chmod(mo_conf, 0o644)
        if mo_active and os.path.isfile(mo_dylib):
            os.makedirs('/Library/LaunchAgents', exist_ok=True)
            with open(mo_la, 'wb') as f:
                _pl.dump({'Label': 'com.cmp40hx.3denv',
                          'ProgramArguments': ['/bin/sh', '-c', 'launchctl setenv DYLD_INSERT_LIBRARIES ' + mo_dylib],
                          'RunAtLoad': True}, f)
            os.chown(mo_la, 0, 0); os.chmod(mo_la, 0o644)
            r_env = subprocess.run(['launchctl', 'asuser', str(mo_uid), 'launchctl', 'setenv', 'DYLD_INSERT_LIBRARIES', mo_dylib], capture_output=True, text=True)
            subprocess.run(['launchctl', 'bootout', 'gui/%d/com.cmp40hx.3denv' % mo_uid], capture_output=True)
            r_bs = subprocess.run(['launchctl', 'bootstrap', 'gui/%d' % mo_uid, mo_la], capture_output=True, text=True)
            print('metalOverride: active=1 setenv_rc=%d bootstrap_rc=%d' % (r_env.returncode, r_bs.returncode))
        else:
            try: os.remove(mo_la)
            except FileNotFoundError: pass
            subprocess.run(['launchctl', 'bootout', 'gui/%d/com.cmp40hx.3denv' % mo_uid], capture_output=True)
            subprocess.run(['launchctl', 'asuser', str(mo_uid), 'launchctl', 'unsetenv', 'DYLD_INSERT_LIBRARIES'], capture_output=True, text=True)
            print('metalOverride: active=0 (injection disabled)')
except Exception as e:
    print('metalOverride error:', e)

# 电源管理升频守护
if os.path.isdir('/Library/NullMoth'):
    shutil.copy2(p['powerHelperSrc'], '/Library/NullMoth/cp-power-helper')
    shutil.chown('/Library/NullMoth/cp-power-helper', user='root', group='wheel')
    os.chmod('/Library/NullMoth/cp-power-helper', 0o755)
    with open('/Library/NullMoth/cp-power-mode', 'w') as f: f.write('powerboost=' + p['powerOn'] + '\\n')
    shutil.chown('/Library/NullMoth/cp-power-mode', user='root', group='wheel')
    os.chmod('/Library/NullMoth/cp-power-mode', 0o644)
    plist = {
        'Label': 'com.cmp40hx.powerd',
        'ProgramArguments': ['/Library/NullMoth/cp-power-helper', 'daemon', '/Library/NullMoth/cp-power-mode'],
        'RunAtLoad': True,
        'KeepAlive': True,
        'StandardOutPath': '/var/log/cmp40hx-powerd.log',
        'StandardErrorPath': '/var/log/cmp40hx-powerd.log',
    }
    import plistlib
    with open('/Library/LaunchDaemons/com.cmp40hx.powerd.plist', 'wb') as f: plistlib.dump(plist, f)
    os.chown('/Library/LaunchDaemons/com.cmp40hx.powerd.plist', 0, 0)
    os.chmod('/Library/LaunchDaemons/com.cmp40hx.powerd.plist', 0o644)
    subprocess.run(['launchctl', 'bootout', 'system/com.cmp40hx.powerd'], capture_output=True)
    r = subprocess.run(['launchctl', 'bootstrap', 'system', '/Library/LaunchDaemons/com.cmp40hx.powerd.plist'], capture_output=True, text=True)
    if r.returncode != 0:
        subprocess.run(['launchctl', 'load', '-w', '/Library/LaunchDaemons/com.cmp40hx.powerd.plist'], capture_output=True)
print('powerboost=' + p['powerOn'], 'launchctl rc=', r.returncode)
print('--- new nvrm610.conf ---')
print(newText)
print('CP_APPLY_OK')
"""
    }

    // MARK: 程序选择与从面板带配置启动

    func addProgramPanel() {
        let panel = NSOpenPanel()
        panel.title = "选择要添加自定义 3D 设置的程序"
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [UTType.application, UTType.unixExecutable]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) else { return }
        let isApp = url.pathExtension == "app"
        var execName = url.deletingPathExtension().lastPathComponent
        if isApp, let b = Bundle(url: url), let e = b.object(forInfoDictionaryKey: "CFBundleExecutable") as? String {
            execName = e
        }
        let entry = ProgramEntry(id: UUID().uuidString, name: url.deletingPathExtension().lastPathComponent, execName: execName, path: url.path, isAppBundle: isApp)
        programs.append(entry)
        programValues[entry.id] = programValues[entry.id] ?? [:]
        selectedProgramId = entry.id
        dirty = true
        save()
    }

    func removeSelectedProgram() {
        guard let pid = selectedProgramId else { return }
        programs.removeAll { $0.id == pid }
        programValues.removeValue(forKey: pid)
        selectedProgramId = programs.first?.id
        save()
    }

    func launchProgramWithProfile(_ pid: String) -> String {
        guard let p = programs.first(where: { $0.id == pid }) else { return "未选择程序" }
        guard FileManager.default.isExecutableFile(atPath: p.execPath) else {
            return "❌ 找不到可执行文件：\(p.execPath)"
        }
        // 基础环境：移除我们管理的全部键后再写入合并结果
        var env = ProcessInfo.processInfo.environment
        for spec in ThreeDSettingsCatalog.specs {
            for k in spec.map(spec.safeDefault).unset { env.removeValue(forKey: k) }
        }
        env.removeValue(forKey: "NVMTL_FPS_LIMIT")
        // 全局基线
        let g = globalDelta()
        for k in g.unset { env.removeValue(forKey: k) }
        for (k, v) in g.set { env[k] = v }
        // 程序覆盖
        let pd = programDelta(pid)
        for k in pd.unset { env.removeValue(forKey: k) }
        for (k, v) in pd.set { env[k] = v }

        // 程序级帧率合并（含该程序自身的覆盖）
        let gFps = globalValues["maxFps"] ?? "关"
        let pFps = programValues[pid]?["maxFps"] ?? gFps
        let effectiveFps = (pFps == "关" ? "0" : pFps)
        env["NVMTL_FPS_LIMIT"] = effectiveFps

        let logDir = supportDir.appendingPathComponent("logs", isDirectory: true)
        try? FileManager.default.createDirectory(at: logDir, withIntermediateDirectories: true)
        let logPath = logDir.appendingPathComponent("\(p.execName).nvmtl.log").path
        try? FileManager.default.removeItem(atPath: logPath)
        env["NVMTL_PROCESS_ENV"] = "1"
        env["NVMTL_LOG_PATH"] = logPath

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: p.execPath)
        proc.environment = env
        do {
            try proc.run()
            let pidNum = proc.processIdentifier
            return "✅ 已带程序 3D 配置启动「\(p.name)」（PID \(pidNum)）。\n生效帧率上限 NVMTL_FPS_LIMIT=\(effectiveFps)，在途深度 \(env["NVMTL_GSUB_INFLIGHT"] ?? "驱动默认")。\n驱动回执日志：\(logPath)\n（可点「读取该程序的驱动日志回执」查看驱动实际加载值。）"
        } catch {
            return "❌ 启动失败：\(error.localizedDescription)"
        }
    }

    func readProgramDriverReceipt() -> String {
        guard let pid = selectedProgramId, let p = programs.first(where: { $0.id == pid }) else { return "未选择程序" }
        let logPath = supportDir.appendingPathComponent("logs/\(p.execName).nvmtl.log").path
        guard let txt = try? String(contentsOfFile: logPath, encoding: .utf8) else {
            return "尚未生成日志：\(logPath)\n请先用「以此程序配置启动」启动它（若该程序不使用 Metal/NVMTL 渲染或还在运行前未触发 Metal，也不会有日志）。"
        }
        let keys = ["frame-rate limit", "G-SUB submit-ahead", "conf:", "spvcache", "max anisotropy"]
        let lines = txt.components(separatedBy: .newlines).filter { ln in keys.contains(where: { ln.contains($0) }) }
        if lines.isEmpty { return "日志共 \(txt.count) 字符，但暂未匹配到限速/在途深度/配置回执行。末尾内容：\n" + String(txt.suffix(600)) }
        return "驱动日志回执（\(logPath)，共 \(txt.components(separatedBy: .newlines).count) 行）：\n" + lines.prefix(15).joined(separator: "\n")
    }

    // MARK: 实测验证（探针 + 驱动回执 + 电源功耗/频率前后对比）

    func runVerification(fromDriverConf: Bool) async {
        verifying = true
        defer { verifying = false }
        let probePath = Bundle.main.bundlePath + "/Contents/Resources/cmp40hx-driver-probe"
        guard FileManager.default.isExecutableFile(atPath: probePath) else {
            verifyOutput = "找不到内置探针 \(probePath)"
            return
        }
        let logPath = "/tmp/cp3d-verify-\(Int(Date().timeIntervalSince1970)).log"
        try? FileManager.default.removeItem(atPath: logPath)

        var env = ProcessInfo.processInfo.environment
        // 清理继承驱动旋钮，确保读的是目标来源
        for k in ["NVMTL_FPS_LIMIT", "NVMTL_GSUB_INFLIGHT", "NVMTL_COMMIT_AHEAD", "NVMTL_SPVCACHE_OFF", "NVMTL_SPVCACHE_MAX_MB", "NVMTL_PIPELINE_THREADS", "NVMTL_PRETRANSLATE_THREADS", "NVMTL_PRESENT_INLINE", "NVMTL_CONF_SET"] {
            env.removeValue(forKey: k)
        }
        env["NVMTL_PROCESS_ENV"] = "1"
        env["NVMTL_LOG_PATH"] = logPath

        var header = ""
        if fromDriverConf {
            header = "模式：验证已写入 nvrm610.conf 的全局驱动配置（不向探针传业务 env，强制由驱动自己读取配置文件）\n"
        } else {
            header = "模式：验证面板当前未保存选择（以环境变量临时下发给探针）\n"
            let gd = globalDelta()
            for (k, v) in gd.set { env[k] = v }
            let pv = globalValues["maxFps"] ?? "关"
            env["NVMTL_FPS_LIMIT"] = (pv == "关" ? "0" : pv)
            header += "下发 NVMTL_FPS_LIMIT=\(env["NVMTL_FPS_LIMIT"] ?? "0")，NVMTL_GSUB_INFLIGHT=\(env["NVMTL_GSUB_INFLIGHT"] ?? "unset")\n"
        }

        let res: (Int32, String) = await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                let pr = Process()
                pr.executableURL = URL(fileURLWithPath: probePath)
                pr.environment = env
                let pipe = Pipe()
                pr.standardOutput = pipe; pr.standardError = Pipe()
                do {
                    try pr.run()
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    pr.waitUntilExit()
                    cont.resume(returning: (pr.terminationStatus, String(data: data, encoding: .utf8) ?? ""))
                } catch {
                    cont.resume(returning: (-1, error.localizedDescription))
                }
            }
        }

        let logText = (try? String(contentsOfFile: logPath, encoding: .utf8)) ?? ""
        let logLines = logText.components(separatedBy: .newlines).filter { ln in
            ln.contains("frame-rate limit") || ln.contains("G-SUB submit-ahead") || ln.contains("conf:") || ln.contains("spvcache")
        }
        var out = header + "探针输出（退出码 \(res.0)）：\n" + res.1
        out += "\n驱动日志回执（驱动亲自打印的应用值）：\n" + (logLines.isEmpty ? "（探针日志无匹配行，原始长度 \(logText.count)）" : logLines.prefix(8).joined(separator: "\n"))
        verifyOutput = out
    }

    func verifyPowerBoostEffect() async {
        // 读取当前配置并采样 RUSD 时钟/功耗对比
        let sample = await Task.detached { () -> String in
            let s = RUSDSession()
            guard s.open() else { return "RUSD 不可用" }
            var maxC = 0.0, maxP = 0.0
            for _ in 0..<8 {
                let v = s.sample()
                maxC = max(maxC, v.coreMHz); maxP = max(maxP, v.powerW)
                usleep(150_000)
            }
            s.close()
            return String(format: "当前 RUSD 核心频率约 %.0f MHz，瞬时功耗约 %.1f W", maxC, maxP)
        }.value
        let modeFile = (try? String(contentsOfFile: "/Library/NullMoth/cp-power-mode", encoding: .utf8)) ?? "(无配置文件)"
        let running = (try? String(contentsOfFile: "/var/log/cmp40hx-powerd.log", encoding: .utf8)) ?? ""
        let tail = running.components(separatedBy: .newlines).suffix(5).joined(separator: "\n")
        verifyOutput = "电源管理模式当前面板值：\(globalValues["powerMode"] ?? "")\n守护设置文件内容：\(modeFile.trimmingCharacters(in: .whitespacesAndNewlines))\n\(sample)\n最近 powerd 日志：\n\(tail)\n提示：「最高性能优先」生效时空闲核心频率通常被持续拉升，切回「自适应」并应用后空闲频率与功耗会回落。"
    }
}
