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
}

enum ThreeDSettingsCatalog {
    static let specs: [SettingSpec] = [
        SettingSpec(id: "sharpen", title: "图像锐化", options: ["关", "锐化"], screenshotDefault: "锐化", safeDefault: "关",
                    scope: .previewOnly, knobName: "预览渲染器局部对比度增强（档案保留）",
                    desc: "增强图像边缘对比度使细节更清晰。macOS Metal/NVMTL 驱动不提供 Windows DRS 的驱动级图像锐化注入接口，本项保存在档案中并实时作用于「通过预览调整图像设置」页的 3D 预览画面（对比度/锐度增强 uniform）。",
                    scenarios: ["较低分辨率或低抗锯齿档位下，锐化可提升文字与边缘观感。", "锐化过高可能产生边缘白边伪影，一般建议关闭或轻度使用。"],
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

        SettingSpec(id: "openglGpu", title: "OpenGL 渲染 GPU", options: ["自动（由显示 GPU 决定）", "偏好 CMP 40HX"], screenshotDefault: "偏好 CMP 40HX", safeDefault: "自动（由显示 GPU 决定）",
                    scope: .previewOnly, knobName: "预览渲染器设备绑定 / 档案记录",
                    desc: "macOS 的 OpenGL 窗口上下文绑定到屏幕所在的 IOFramebuffer（本机显示器接在 Intel UHD 630 核显上），无法像 Windows Optimus 那样为桌面 OpenGL 窗口强制指定副显卡。本面板「通过预览调整图像设置」的 Metal 3D 预览器会显式绑定 40HX 设备渲染（已通过探针验证像素在 40HX 上真实绘制），其他应用该项仅记录偏好。",
                    scenarios: ["核显桌面下运行 3D 应用需要明确知道它跑在核显还是 40HX 上时，可查看预览器显示的渲染设备名。"],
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

        SettingSpec(id: "tripleBuffer", title: "三重缓冲", options: ["自动", "关", "开"], screenshotDefault: "关", safeDefault: "自动",
                    scope: .previewOnly, knobName: "档案记录（drawable 池由 Metal 应用决定）",
                    desc: "三重缓冲用于平滑 VSync 下的帧缓冲切换。macOS 的 CAMetalLayer drawable 池大小由应用及系统 compositor 管理，NVMTL 没有独立的三重缓冲开关。此项保留在档案中，预览器采用默认 drawable 池。",
                    scenarios: ["开启 VSync 但帧率经常跌到刷新率一半以下时，三重缓冲可减少卡顿（仅对受支持显示链路有效）。"],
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

        SettingSpec(id: "aniso", title: "各向异性过滤", options: ["应用程序控制", "2x", "4x", "8x", "16x"], screenshotDefault: "16x", safeDefault: "应用程序控制",
                    scope: .previewOnly, knobName: "预览渲染器 MTLSamplerDescriptor.maxAnisotropy",
                    desc: "改善倾斜表面纹理的清晰度。macOS Metal/Vulkan 由应用内采样器控制各向异性倍率，驱动不提供全局强制 AF 覆盖。本项实时控制预览页地面纹理的各向异性采样（2x–16x），预览画面可直接观察边缘清晰度变化。",
                    scenarios: ["地面或道路纹理远看模糊时可提高各向异性倍率。", "现代 GPU 上 16x 各向异性对性能影响很小，一般无需降到低倍率。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "bgMaxFps", title: "后台应用程序最大帧速率", options: ["关", "20", "30", "60"], screenshotDefault: "关", safeDefault: "关",
                    scope: .profileOnly, knobName: "档案保留（驱动 FPS_LIMIT 按进程而非按前后台匹配）",
                    desc: "Windows 驱动可按窗口前后台状态限制后台帧率；NVMTL 的 NVMTL_FPS_LIMIT 按可执行文件名（getprogname）匹配，无法仅对「后台状态」限速而不影响前台同程序。因此本项保存在档案中供参考，实际限速请使用「最大帧速率」。",
                    scenarios: ["如需限制某个窗口化应用帧率，请直接使用最大帧速率或程序设置中的按程序帧率上限。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "vsync", title: "垂直同步", options: ["关", "开", "自适应"], screenshotDefault: "关", safeDefault: "关",
                    scope: .previewOnly, knobName: "预览器 CAMetalLayer.displaySyncEnabled / 全局不适用",
                    desc: "垂直同步是一组控制 GPU 渲染速率如何与显示器刷新率相互作用的设置。此设置仅适用于显示器连接至 NVIDIA GPU 时。本机显示器接在 Intel UHD 630 核显上，40HX 显示头为 0，因此无法对物理屏幕施加全局 VSync；本项实时作用于本面板预览页的 CAMetalLayer.displaySyncEnabled。",
                    scenarios: ["允许垂直同步关闭时画面撕裂但延迟最低，可在此预览不同同步状态的差异。", "若 40HX 未来驱动显示头输出画面，需由 macOS Quartz/WindowServer 的显示链路同步控制。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "mfaa", title: "多帧采样 AA (MFAA)", options: ["关", "开"], screenshotDefault: "开", safeDefault: "关",
                    scope: .profileOnly, knobName: "不支持：NVMTL/NVK 无 MFAA 算法",
                    desc: "MFAA（Multi-Frame Sampled Anti-Aliasing）是 NVIDIA Windows 驱动专有跨帧抖动采样算法，需要驱动逐帧交替采样模板并与 MSAA 混合。macOS 的 NVMTL/NVK 没有 MFAA 实现。本项只保存在档案中作为对照，抗锯齿预览请用「平滑处理 - 设置」的真实硬件 MSAA。",
                    scenarios: ["Windows 下与 MSAA 搭配使用；在 macOS 请使用硬件 MSAA（1x/2x/4x/8x）。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "fxaa", title: "平滑处理 - FXAA", options: ["关", "开"], screenshotDefault: "开", safeDefault: "关",
                    scope: .profileOnly, knobName: "档案保留（驱动级 FXAA 后处理无全局注入）",
                    desc: "FXAA 是屏幕空间边缘平滑后处理算法。macOS 驱动无法向任意 Metal/Vulkan 应用的后处理管线注入全局 FXAA pass。本项保留在档案中，预览画面的真实抗锯齿由硬件 MSAA（平滑处理 - 设置）提供。",
                    scenarios: ["Windows 下可在不支持抗锯齿的游戏中强制开启 FXAA；macOS 上建议在应用自身画质设置中开启抗锯齿。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "aaMode", title: "平滑处理 - 模式", options: ["应用程序控制", "提高应用程序设置", "替换所有应用程序设置"], screenshotDefault: "提高应用程序设置", safeDefault: "应用程序控制",
                    scope: .previewOnly, knobName: "预览渲染器 MSAA 策略",
                    desc: "决定使用应用自身的抗锯齿设置还是由驱动覆盖抗锯齿倍数。预览页中：「应用程序控制」使用 1x（无 MSAA），「提高应用程序设置」使用 2x 或 4x 混合，「替换所有应用程序设置」直接使用「平滑处理 - 设置」指定的倍率。macOS 其他应用由应用内部设置决定。",
                    scenarios: ["希望统一体验不同倍率 MSAA 的画质差异时切换预览模式。", "日常其他游戏请在其画质选项中开启 MSAA/TAA。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "aaGamma", title: "平滑处理 - 灰度纠正", options: ["开", "关"], screenshotDefault: "开", safeDefault: "开",
                    scope: .previewOnly, knobName: "预览 shader Gamma 校正",
                    desc: "在计算抗锯齿混合时使用感知亮度（gamma）校正，使边缘过渡自然。本项直接作用于预览器 fragment shader 中的输出 gamma/sRGB 转换开关；全局驱动级 Gamma 纠正对 macOS 应用不适用。",
                    scenarios: ["高对比度明暗交界边缘出现锯齿闪烁感时开启灰度纠正能改善过渡。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "aaSamples", title: "平滑处理 - 设置", options: ["1x", "2x", "4x", "8x"], screenshotDefault: "8x", safeDefault: "2x",
                    scope: .previewOnly, knobName: "预览渲染器 MTKRastSampleCount (硬件 MSAA)",
                    desc: "硬件多重采样抗锯齿倍率。已实测本机 40HX NVMTL 设备支持 1x / 2x / 4x / 8x MSAA，本项直接改变预览器渲染目标 sampleCount，预览画面中的 3D 旋转标志边缘平滑度会真实改变。",
                    scenarios: ["画质优先选 4x 或 8x；性能优先或极限帧率测试选 2x 或 1x。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "aaTransparency", title: "平滑处理 - 透明度", options: ["关", "2x", "4x", "8x"], screenshotDefault: "8x", safeDefault: "关",
                    scope: .previewOnly, knobName: "预览管线 alphaToCoverage",
                    desc: "改善带半透明 alpha 边缘材质的平滑度。本项直接控制预览管线的 isAlphaToCoverageEnabled（开启时半透明边缘参与 MSAA 采样覆盖）。",
                    scenarios: ["模拟树叶、栅栏、透明材质边缘的抗锯齿效果。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "maxFps", title: "最大帧速率", options: ["关", "30", "60", "120", "144", "240"], screenshotDefault: "关", safeDefault: "关",
                    scope: .nvmtlConfFps, knobName: "NVMTL_FPS_LIMIT（驱动原生 Max Frame Rate，已真机实测）",
                    desc: "对应 NVMTL 驱动自带的帧率限制器 NVMTL_FPS_LIMIT（驱动头文件注释即写明等价于 Windows 驱动 Max Frame Rate）。限制在 drawable 呈现处生效，降低功耗与热量。本机已实测：设定 30 时实测 30.00 FPS，设定 60 时实测 59.98 FPS，不限速时 120.22 FPS。全局写入 nvrm610.conf 对所有之后启动的窗口化 NVMTL 应用生效；程序设置中的单独值会合并成「程序名=帧率」项同时生效。",
                    scenarios: ["锁定 30/60 FPS 玩较旧游戏或跑长时间 3D 预览以降低 40HX 功耗与风扇噪音。", "笔记本/外接电源功耗敏感或追求省电时限制帧率效果显著。"],
                    map: { v in
                        let n = v == "关" ? "0" : v
                        return .env("NVMTL_FPS_LIMIT", n)
                    }),

        SettingSpec(id: "ambientOcc", title: "环境光吸收", options: ["关", "性能", "质量"], screenshotDefault: "性能", safeDefault: "关",
                    scope: .profileOnly, knobName: "档案保留（无驱动级 HBAO 强制注入）",
                    desc: "Windows 驱动可为支持的应用强制叠加环境光遮蔽（HBAO+）。macOS Metal 渲染管线无法从外部向任意应用注入屏幕空间 AO pass，本项仅记录档案。",
                    scenarios: ["增强环境细节需要在游戏/应用自身的图形设置中开启环境光遮蔽。"],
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
                    scope: .previewOnly, knobName: "预览渲染器 mipFilter（linear / nearest）",
                    desc: "三线性过滤让纹理在不同 mip 层之间平滑过渡。macOS 无驱动全局强制三线性开关，本项直接切换预览器纹理采样器的 mipFilter（开 = linear 三线性过渡，关 = nearest 不做 mip 插值），在预览地面纹理上可立即看到远处闪烁或平滑效果。",
                    scenarios: ["距离摄像机较远的斜向纹理地面开启三线性过渡可减少层级跳变闪烁。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "texAnisoOpt", title: "纹理过滤 - 各向异性采样优化", options: ["开", "关"], screenshotDefault: "开", safeDefault: "开",
                    scope: .previewOnly, knobName: "预览渲染器各向异性倍率是否启用",
                    desc: "开启时使用「各向异性过滤」指定的倍率（若被此项关闭则降为 1x 各向异性），在预览器地面采样器上实时生效。macOS 无驱动全局强制覆盖。",
                    scenarios: ["观察开启/关闭各向异性对掠射角地面纹理清晰度的影响。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "texLodBias", title: "纹理过滤 - 负 LOD 偏移", options: ["允许", "锁定（Clamp）"], screenshotDefault: "允许", safeDefault: "允许",
                    scope: .profileOnly, knobName: "档案保留（Metal 采样器无负 LOD bias 接口）",
                    desc: "Windows 驱动可允许应用设置负 LOD 偏移来让纹理更锐利（代价是可能闪烁）。Metal 的 MTLSamplerDescriptor 只有 lodMinClamp/lodMaxClamp，不支持全局负 LOD bias 设置，本项仅存档。",
                    scenarios: ["偏好锐利远景纹理的 Windows 配置习惯记录。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "texQuality", title: "纹理过滤 - 质量", options: ["高质量", "质量", "性能", "高性能"], screenshotDefault: "高性能", safeDefault: "质量",
                    scope: .previewOnly, knobName: "预览渲染器采样过滤组合（直观可见）",
                    desc: "在预览页实时切换纹理过滤组合：高质量 = 16x 各向异性 + 三线性；质量 = 4x 各向异性 + 三线性；性能 = 双线性（无 mip 平滑）；高性能 = 最近邻采样（像素颗粒感最明显）。切到「性能/高性能」时预览地面的颗粒/条纹与「高质量」对比非常明显。",
                    scenarios: ["对比性能优先与质量优先两种取向下地面纹理细节的差异。", "截图 3「性能/质量」滑块联动的就是这一套预览参数与全局档案。"],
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
                    scope: .profileOnly, knobName: "档案保留（本机无 VR 头显输出链路）",
                    desc: "Windows 驱动针对 VR 头显镜片的可变速率着色（VRS）/超级取样开关。本机未连接 VR 头显，40HX 也没有显示头输出，本项仅保存档案供对照。",
                    scenarios: ["仅在 VR 头盔渲染场景中有意义。"],
                    map: { _ in EnvDelta() }),

        SettingSpec(id: "vrPreFrames", title: "虚拟现实预渲染帧数", options: ["4", "1", "2", "8"], screenshotDefault: "4", safeDefault: "4",
                    scope: .profileOnly, knobName: "档案保留（非 VR 场景请在「低延时模式」调在途深度）",
                    desc: "虚拟现实应用中 CPU 提前准备但允许排队等待 GPU 的帧数。由于本机没有 VR 显示链路，此项仅存档；普通 3D 应用的在途提交深度请使用「低延时模式」（映射 NVMTL_GSUB_INFLIGHT）。",
                    scenarios: ["截图注释原文：虚拟实境实际渲染帧数可限制 GPU 处理帧之前可由 CPU 准备的帧数目，较低的延时对于虚拟实境头戴显示器更好。"],
                    map: { _ in EnvDelta() })
    ]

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
        let st = Persisted3DState(globalValues: globalValues, programValues: programValues, programs: programs, selectedProgramId: selectedProgramId)
        if let data = try? JSONEncoder().encode(st) { try? data.write(to: stateURL, options: .atomic) }
    }

    private func load() {
        guard let data = try? Data(contentsOf: stateURL), let st = try? JSONDecoder().decode(Persisted3DState.self, from: data) else { return }
        for (k, v) in st.globalValues where ThreeDSettingsCatalog.byId[k] != nil { globalValues[k] = v }
        programValues = st.programValues
        programs = st.programs
        selectedProgramId = st.selectedProgramId ?? programs.first?.id
    }

    func refreshDriverConfContent() {
        lastDriverConfContent = (try? String(contentsOfFile: "/Library/GPUBundles/nvmtl/nvrm610.conf", encoding: .utf8)) ?? "（无法读取 nvrm610.conf）"
    }

    // MARK: Env delta 计算（全局与程序合并）

    func globalDelta() -> (set: [String: String], unset: [String]) {
        var set = [String: String](), unset = Set<String>()
        for spec in ThreeDSettingsCatalog.specs where spec.scope == .nvmtlConf || spec.scope == .nvmtlConfFps {
            let d = spec.map(globalValues[spec.id] ?? spec.safeDefault)
            for k in d.unset { set.removeValue(forKey: k); unset.insert(k) }
            for (k, v) in d.set { set[k] = v; unset.remove(k) }
        }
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

        let payload: [String: Any] = [
            "confSet": confSet,
            "powerOn": powerOn,
            "powerHelperSrc": powerHelperSrc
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
            applyStatus = "✅ 已写入驱动全局配置 nvrm610.conf（对新启动的 NVMTL 进程生效）与电源管理模式。\n\(out)"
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
    managed = set(p['confSet'].keys()) | {'NVMTL_FPS_LIMIT','NVMTL_GSUB_INFLIGHT','NVMTL_COMMIT_AHEAD','NVMTL_SPVCACHE_OFF','NVMTL_SPVCACHE_MAX_MB','NVMTL_PIPELINE_THREADS','NVMTL_PRETRANSLATE_THREADS','NVMTL_PRESENT_INLINE'}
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
