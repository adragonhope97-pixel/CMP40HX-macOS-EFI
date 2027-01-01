// SmokeMain.swift — CMP40HX 控制面板 v1.2 逻辑断言 + 离屏多语言界面渲染测试
// 测试内容：
//  1. 侧栏中不再存在「40 系跨 GPU 渲染」与「关于 · Windows 版对照」枚举项；
//  2. 「显示与信号输出」默认隐藏、实验性开关开启后浮现、关闭后收回；
//  3. 「PCIe 链路」「诊断与压力测试」「性能」分组无论实验性开关如何始终保留；
//  4. 简体中文 / English / 繁體中文 三种语言字符串、选项显示与说明翻译正确，且不破坏驱动 map 映射；
//  5. 离屏渲染关键页面为 PNG 供视觉核对。

import SwiftUI
import AppKit
import Metal

@main
struct ControlPanelSmokeTest {
    @MainActor
    static func renderPNG<V: View>(_ view: V, size: NSSize, to path: String) -> Bool {
        let host = NSHostingView(rootView: AnyView(view.frame(width: size.width, height: size.height).preferredColorScheme(.dark)))
        host.frame = NSRect(origin: .zero, size: size)
        let win = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        win.isReleasedWhenClosed = false
        win.backgroundColor = .windowBackgroundColor
        win.contentView = host
        win.orderBack(nil) // 从不抢前台焦点
        for _ in 0..<24 { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05)) }
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { win.close(); return false }
        rep.size = size
        host.cacheDisplay(in: host.bounds, to: rep)
        let ok = (try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))) != nil
        win.orderOut(nil)
        win.close()
        return ok
    }

    static func check(_ cond: Bool, _ name: String) {
        print("\(cond ? "PASS" : "FAIL")  \(name)")
        if !cond { exit(1) }
    }

    @MainActor
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)

        let settings = AppSettings.shared
        settings.experimentalSignal = false
        settings.language = .zhHans
        settings.appearance = "dark"
        settings.startupCategory = "manage3D"

        print("=== 1. 侧栏结构断言 ===")
        check(ControlPanelCategory(rawValue: "render40") == nil, "render40 已不在侧栏分类枚举中（并入程序设置）")
        check(ControlPanelCategory(rawValue: "about") == nil, "about 已不在侧栏分类枚举中（移入设置-关于弹窗）")

        let visOff = ControlPanelCategory.visibleList(experimentalSignal: false)
        let visOn = ControlPanelCategory.visibleList(experimentalSignal: true)
        check(!visOff.contains(.display), "实验性开关关闭时侧栏不含「显示与信号输出」")
        check(visOn.contains(.display), "实验性开关开启时侧栏浮现「显示与信号输出」")

        for list in [visOff, visOn] {
            let secs = Set(list.map { $0.section })
            check(secs.contains("PCIe 链路"), "PCIe 链路分组始终保留")
            check(secs.contains("诊断与压力测试"), "诊断与压力测试分组始终保留")
            check(secs.contains("性能"), "性能分组始终保留")
        }

        print("\n=== 2. 三语字符串与驱动映射一致性断言 ===")
        check(L10n.ui("progIndepTitle", .zhHans) == "程序设置即开启 40HX 独立渲染", "简体横幅文案正确")
        check(L10n.ui("progIndepTitle", .zhHant) == "程式設定即開啟 40HX 獨立渲染", "繁体横幅文案正确")
        check(L10n.catTitle("manage3D", .en) == "Manage 3D Settings", "英文分类标题正确")
        check(L10n.catTitle("manage3D", .zhHant) == "管理 3D 設定", "繁体分类标题正确")
        check(L10n.specTitle("powerMode", fallback: "电源管理模式", .en) == "Power Management Mode", "英文设置项标题正确")
        check(L10n.optionDisplay("最高性能优先", .en) == "Prefer Maximum Performance", "英文下拉项显示正确")
        check(L10n.optionDisplay("最高性能优先", .zhHant) == "最高效能優先", "繁体下拉项显示正确")
        check(!SpecTextTranslations.desc("lowLatency", fallback: "", .en).isEmpty, "英文说明翻译非空")

        // 存储值与 map 函数仍是原中文键，不受语言切换影响
        settings.language = .en
        let powerSpec = ThreeDSettingsCatalog.byId["powerMode"]!
        let d = powerSpec.map("最高性能优先")
        check(d.set["CP_POWERBOOST"] == "1", "英文界面下底层 powerMode=最高性能优先 仍映射到 CP_POWERBOOST=1")
        let fpsSpec = ThreeDSettingsCatalog.byId["maxFps"]!
        check(fpsSpec.map("60").set["NVMTL_FPS_LIMIT"] == "60", "maxFps=60 映射 NVMTL_FPS_LIMIT=60")

        // MetalFX 驱动钩子 3D 设置项（管理 3D 设置）
        let mfxSpecOpt = ThreeDSettingsCatalog.byId["metalFX"]
        check(mfxSpecOpt != nil, "管理 3D 设置目录包含 metalFX 项")
        if let mfxSpec = mfxSpecOpt {
            check(mfxSpec.scope == .nvmtlConf, "metalFX 为驱动级项（写入 nvrm610.conf 用户块 / 程序环境）")
            let d0 = mfxSpec.map("由应用程序决定")
            check(d0.set.isEmpty && Set(d0.unset) == ["NVMTL_DLSS", "NVMTL_DLSS_FG", "NVMTL_DLSS_RR"], "默认档不写键且清掉 NVMTL_DLSS*")
            let d1 = mfxSpec.map("驱动原生超分（DLSS）")
            check(d1.set == ["NVMTL_DLSS": "1"] && Set(d1.unset) == ["NVMTL_DLSS_FG", "NVMTL_DLSS_RR"], "DLSS 档映射 NVMTL_DLSS=1 并清 FG/RR")
            let d2 = mfxSpec.map("驱动原生超分 + 帧生成")
            check(d2.set == ["NVMTL_DLSS": "1", "NVMTL_DLSS_FG": "1"], "DLSS+FG 档映射 NVMTL_DLSS=1 NVMTL_DLSS_FG=1")
            let d3 = mfxSpec.map("驱动原生超分 + 光线重建")
            check(d3.set == ["NVMTL_DLSS": "1", "NVMTL_DLSS_RR": "1"], "DLSS+RR 档映射 NVMTL_DLSS=1 NVMTL_DLSS_RR=1")
            let d4 = mfxSpec.map("驱动原生超分 + 帧生成 + 光线重建")
            check(d4.set == ["NVMTL_DLSS": "1", "NVMTL_DLSS_FG": "1", "NVMTL_DLSS_RR": "1"], "DLSS+FG+RR 档三项全写")
            check(L10n.specTitle("metalFX", fallback: "MetalFX 超分（驱动钩子）", .en) == "MetalFX Upscaling (driver hooks)", "metalFX 英文标题正确")
            check(L10n.optionDisplay("驱动原生超分（DLSS）", .en) == "Driver-native upscaling (DLSS)", "metalFX 选项英文显示正确")
            check(!SpecTextTranslations.desc("metalFX", fallback: "", .en).isEmpty, "metalFX 英文说明非空")
        }
        print("MetalFX 3D 设置：DLSS 运行时已安装=\(ThreeDSettingsCatalog.metalFXDLSSRuntimeInstalled)（/Library/NullMoth/dlss）")

        print("\n=== 3. 离屏渲染页面截图 ===")
        let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Tests/output"
        try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

        let vm = SwitchViewModel()
        let store = ThreeDSettingsStore()

        // Store 级：全局增量确实把 MetalFX 键并入 nvrm610.conf confSet（内存态验证，不写盘/不弹密码）
        let prevMFX = store.globalValues["metalFX"]
        store.globalValues["metalFX"] = "驱动原生超分 + 帧生成"
        let gdMFX = store.globalDelta()
        check(gdMFX.set["NVMTL_DLSS"] == "1" && gdMFX.set["NVMTL_DLSS_FG"] == "1" && !gdMFX.set.keys.contains("NVMTL_DLSS_RR"), "globalDelta: MetalFX 档写入 NVMTL_DLSS + NVMTL_DLSS_FG，不含未选 RR")
        store.globalValues["metalFX"] = "由应用程序决定"
        let gdMFX0 = store.globalDelta()
        check(!gdMFX0.set.keys.contains("NVMTL_DLSS") && !gdMFX0.set.keys.contains("NVMTL_DLSS_FG"), "globalDelta: 默认档不写 NVMTL_DLSS*")
        if let pv = prevMFX { store.globalValues["metalFX"] = pv } else { store.globalValues["metalFX"] = "由应用程序决定" }

        settings.language = .zhHans
        settings.experimentalSignal = false
        check(renderPNG(ControlPanelShell(app: settings), size: NSSize(width: 1280, height: 840), to: "\(outDir)/01-shell-default-zhHans.png"), "渲染 01 默认简体界面")

        settings.experimentalSignal = true
        check(renderPNG(ControlPanelShell(app: settings), size: NSSize(width: 1280, height: 840), to: "\(outDir)/02-shell-expVisible-zhHans.png"), "渲染 02 实验性开启后侧栏浮现")

        check(renderPNG(Manage3DSettingsView(store: store, vm: vm, initialSubTab: 1), size: NSSize(width: 1140, height: 2050), to: "\(outDir)/03-program-40hx-zhHans.png"), "渲染 03 程序设置（含 40HX 独立渲染）")

        check(renderPNG(ControlPanelSettingsView(app: settings, vm: vm, initialTab: .general, onClose: {}), size: NSSize(width: 760, height: 540), to: "\(outDir)/04-settings-general.png"), "渲染 04 设置-通用")

        check(renderPNG(ControlPanelSettingsView(app: settings, vm: vm, initialTab: .experimental, onClose: {}), size: NSSize(width: 760, height: 540), to: "\(outDir)/05-settings-experimental.png"), "渲染 05 设置-实验性功能")

        settings.language = .en
        check(renderPNG(AboutDialogContent(vm: vm, app: settings, onClose: {}), size: NSSize(width: 720, height: 600), to: "\(outDir)/06-about-dialog-en.png"), "渲染 06 英文关于弹窗")

        check(renderPNG(Manage3DSettingsView(store: store, vm: vm, initialSubTab: 1), size: NSSize(width: 1140, height: 1500), to: "\(outDir)/07-program-40hx-en.png"), "渲染 07 英文程序设置")

        settings.language = .zhHant
        settings.experimentalSignal = true
        check(renderPNG(ControlPanelShell(app: settings), size: NSSize(width: 1280, height: 840), to: "\(outDir)/08-shell-zhHant-expVisible.png"), "渲染 08 繁体界面")

        // 4. 启动宣传页渲染（注入真实素材，验证宣传图与 GitHub 按钮布局）
        let projRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().path
        let heroImg = NSImage(contentsOfFile: "\(projRoot)/Resources/WelcomeBanner.png")
        check(heroImg != nil, "WelcomeBanner.png 素材可正常读取")
        settings.language = .zhHans
        check(renderPNG(WelcomePromoView(app: settings, imageOverride: heroImg), size: NSSize(width: 1140, height: 1060), to: "\(outDir)/09-welcome-promo-zhHans.png"), "渲染 09 启动宣传首图页（简体）")
        settings.language = .en
        check(renderPNG(WelcomePromoView(app: settings, imageOverride: heroImg), size: NSSize(width: 1140, height: 1060), to: "\(outDir)/10-welcome-promo-en.png"), "渲染 10 启动宣传首图页（英文）")

        // 5. 真实网络请求检查更新（GitHub Releases API）
        print("\n=== 4. 真实 GitHub 检查更新网络测试 ===")
        settings.language = .zhHans
        let checker = UpdateChecker.shared
        checker.check(language: .zhHans)
        let deadline = Date(timeIntervalSinceNow: 25)
        while checker.checking && Date() < deadline {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        }
        print("UpdateChecker resultText: \(checker.resultText)")
        check(!checker.checking, "检查更新请求在超时前完成")
        let netOK = checker.resultText.contains("项目最新发布") && checker.releaseURL != nil
        if netOK {
            check(true, "成功从 GitHub API 获取最新 Release（非模拟）")
        } else {
            // 网络依赖项：GitHub API 偶发 403/SSL 抖动（代理与匿名限额），降级为警告不中止其余测试
            print("WARN  GitHub API 不可达/非 200（网络或匿名限额抖动）——跳过该网络项，其余测试继续")
        }
        // 再渲染通用设置页，应带有刚查到的真实更新结果与 v1.04 版本号
        check(renderPNG(ControlPanelSettingsView(app: settings, vm: vm, initialTab: .general, onClose: {}), size: NSSize(width: 760, height: 540), to: "\(outDir)/11-settings-general-update-real.png"), "渲染 11 设置-通用（含真实检查更新结果）")

        // 6. MetalFX 超分页：能力真机查询 + 三语字符串 + 离屏界面渲染
        print("\n=== 5. MetalFX 超分页断言（真机 supportsDevice） ===")
        check(ControlPanelCategory.allCases.contains(.metalfx), "侧栏分类包含 MetalFX 超分（metalfx）")
        check(ControlPanelCategory.metalfx.section == "3D / 计算设置", "MetalFX 归类在「3D / 计算设置」分组")
        check(visOff.contains(.metalfx), "MetalFX 入口不受实验性开关影响，始终可见")
        check(L10n.catTitle("metalfx", .en) == "MetalFX Upscaling", "MetalFX 英文分类标题正确")
        check(L10n.catTitle("metalfx", .zhHant) == "MetalFX 超分", "MetalFX 繁体分类标题正确")
        check(L10n.ui("mfxTitle", .zhHans).contains("MetalFX"), "MetalFX 页面标题本地化非空")
        check(!L10n.ui("mfxNotesBody", .en).isEmpty, "MetalFX 英文说明非空")
        check(L10n.ui("verHistoryTitle", .zhHans) == "v1.05 更新说明", "v1.05 更新说明标题正确")
        check(L10n.ui("verHistoryBody", .zhHans).contains("MetalFX"), "v1.05 更新说明正文包含 MetalFX")
        check(L10n.ui("verHistoryBody", .zhHans).contains("Metal 全局覆盖层"), "v1.05 更新说明正文包含 Metal 全局覆盖层")
        check(L10n.ui("verHistoryBody", .zhHans).contains("v1.05"), "v1.05 更新说明正文包含 v1.05 段")
        check(L10n.ui("verHistoryBody", .zhHans).contains("v1.04"), "v1.05 更新说明正文包含 v1.04 段")
        check(L10n.ui("verHistoryBody", .zhHans).contains("OpenGL 渲染 GPU"), "v1.05 更新说明正文包含 OpenGL 渲染 GPU")
        check(L10n.ui("verHistoryBody", .zhHans).contains("负 LOD 偏移"), "v1.05 更新说明正文包含 负 LOD 偏移")
        check(L10n.ui("verHistoryBody", .zhHans).contains("可变速率超级取样"), "v1.05 更新说明正文包含 可变速率超级取样")
        check(L10n.ui("verHistoryBody", .en).contains("OpenGL Rendering GPU"), "v1.05 英文更新说明包含 OpenGL Rendering GPU")
        check(L10n.ui("verHistoryBody", .en).contains("Negative LOD Bias"), "v1.05 英文更新说明包含 Negative LOD Bias")
        check(L10n.ui("verHistoryBody", .en).contains("Variable Rate Supersampling"), "v1.05 英文更新说明包含 Variable Rate Supersampling")
        check(L10n.ui("mfxSummary", .en).contains("2.49×"), "MetalFX 实测摘要（英文）包含实测倍数")
        let mfxCaps = MetalFXCapabilities.probe()
        print("MetalFX probe: device=\(mfxCaps.deviceName) registryID=\(mfxCaps.registryID) spatial=\(mfxCaps.spatial) temporal=\(mfxCaps.temporal) frameInterp=\(mfxCaps.frameInterpolator) denoised=\(mfxCaps.denoised) scale=\(mfxCaps.minInputScale)..\(mfxCaps.maxInputScale) error=\(mfxCaps.error ?? "nil")")
        check(mfxCaps.error == nil, "定位到 CMP 40HX Metal 设备（NVMTL）")
        check(mfxCaps.spatial, "40HX：MTLFXSpatialScalerDescriptor.supportsDevice == true（真机查询）")
        check(mfxCaps.temporal, "40HX：MTLFXTemporalScalerDescriptor.supportsDevice == true（真机查询）")

        if let dev = MTLCopyAllDevices().first(where: { $0.name.contains("40HX") || $0.name.contains("NVIDIA") }), let live = try? MetalFXLiveRenderer(device: dev) {
            check(MetalFXPreviewMode.allCases.count == 6, "MetalFX 预览模式 6 档（含帧插值/时域降噪转译近似）")
            check(L10n.ui("mfxTranslated", .zhHans).contains("转译近似"), "mfxTranslated 转译近似文案存在")
            // FSR 空间超分（EASU+RCAS Metal 移植）离屏自测
            if let fr = try? FSRRenderer(device: dev) {
                check(FSRPreviewMode.allCases.count == 3, "FSR 预览模式 3 档")
                for m in FSRPreviewMode.allCases {
                    let r = fr.renderOffscreenTest(mode: m, sharpness: 0.3, frames: 12)
                    check(r.ok && r.nonBlackRatio > 0.5, "FSR 渲染器 \(m.rawValue) 模式 12 帧离屏自测通过（非黑像素 \(String(format: "%.0f", r.nonBlackRatio * 100))%）")
                }
                let fsrOut = fr.renderOffscreenTest(mode: .fsr, sharpness: 0.3, frames: 8)
                let natOut = fr.renderOffscreenTest(mode: .native, sharpness: 0.3, frames: 8)
                check(fsrOut.ok && natOut.ok && fsrOut.nonBlackRatio > 0.9 && natOut.nonBlackRatio > 0.9, "FSR 与原生输出均为有效画面")
            }
            for m in MetalFXPreviewMode.allCases {
                let r = live.renderOffscreenTest(mode: m, frames: 24)
                print("MetalFX live \(m.rawValue): ok=\(r.ok) nonBlack=\(String(format: "%.2f", r.nonBlackRatio))")
                check(r.ok && r.nonBlackRatio > 0.5, "实时渲染器 \(m.rawValue) 模式 24 帧离屏自测通过（非黑像素 \(String(format: "%.0f", r.nonBlackRatio * 100))%）")
            }
        } else {
            check(false, "MetalFXLiveRenderer 初始化失败")
        }

        // 6b. ROCm 兼容性探测（真机：无 AMD GPU、无 ROCm → 如实置灰）
        print("\n=== 5b. ROCm 兼容性探测 ===")
        do {
            let r = ROCmProbe.run()
            print("ROCm probe: roots=\(r.rocmRoots.count) amdPCI=\(r.amdGPUs.count) metalAMD=\(r.metalAMD.count) rows=\(r.rows.count)")
            check(r.rocmRoots.isEmpty, "本机无 ROCm 安装目录（macOS 无 ROCm 发行版，属预期）")
            check(r.amdGPUs.isEmpty && r.metalAMD.isEmpty, "无 AMD GPU（NVIDIA TU106 不在 ROCm 支持范围）")
            check(r.rows.count >= 7, "ROCm 探测含 7 行检查项")
            check(r.verdict.contains("ROCm 不适用于本机") && r.verdict.contains("Metal / Vulkan / OpenCL"), "ROCm 结论如实标注并给出等价后端")
            let toolsHit = r.rows.contains { $0.title.contains("CLI 工具") && ($0.detail.contains("找到") == false) }
            check(toolsHit, "ROCm CLI 工具未找到（属预期）")
        }

        // 7. Metal 全局覆盖层：6 项转绿 + 配置映射 + 程序覆盖 + 总开关
        print("\n=== 6. Metal 全局覆盖层断言 ===")
        let mgIds = ["aniso", "bgMaxFps", "vsync", "tripleBuffer", "texTrilinear", "texQuality"]
        for id in mgIds {
            check(ThreeDSettingsCatalog.byId[id]?.scope == .metalGlobal, "\(id) 作用域为 Metal 全局覆盖层（绿色）")
        }
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "aniso", value: "16x")["aniso"] == "16", "aniso 16x 映射 aniso=16")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "aniso", value: "应用程序控制").isEmpty, "aniso 应用程序控制 = 放行")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "vsync", value: "关")["vsync"] == "off", "vsync 关 映射 off")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "vsync", value: "自适应")["vsync"] == "adaptive", "vsync 自适应 映射 adaptive")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "tripleBuffer", value: "关")["tripleBuffer"] == "2", "三重缓冲 关 = 2")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "tripleBuffer", value: "自动").isEmpty, "三重缓冲 自动 = 放行")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "texTrilinear", value: "关")["texTrilinear"] == "1", "三线性优化 关 = 1")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "texQuality", value: "高质量")["texQuality"] == "high", "纹理过滤 高质量 = high")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "bgMaxFps", value: "30")["bgMaxFps"] == "30", "后台帧率 30 映射")
        // 7b. 扩展全局覆盖 10 项：作用域 + 映射 + 与低延时模式合并
        let mgNew = ["sharpen", "fxaa", "ambientOcc", "aaGamma", "mfaa", "aaMode", "aaSamples", "aaTransparency", "texAnisoOpt", "texLodBias", "vrVrs"]
        for id in mgNew { check(ThreeDSettingsCatalog.byId[id]?.scope == .metalGlobal, "\(id) 作用域为 Metal 全局覆盖层（绿色）") }
        check(ThreeDSettingsCatalog.byId["vrPreFrames"]?.scope == .nvmtlConf, "vrPreFrames 走驱动键 NVMTL_GSUB_INFLIGHT（绿色）")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "sharpen", value: "锐化")["sharpen"] == "1", "sharpen 锐化 → sharpen=1")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "fxaa", value: "开")["fxaa"] == "1", "fxaa 开 → fxaa=1")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "ambientOcc", value: "质量")["ambientOcc"] == "quality", "ambientOcc 质量 → quality")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "aaGamma", value: "开")["aaGamma"] == "1", "aaGamma 开 → aaGamma=1")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "mfaa", value: "开")["mfaa"] == "1", "mfaa 开 → mfaa=1")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "aaMode", value: "替换所有应用程序设置")["aaMode"] == "replace", "aaMode 替换 → replace")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "aaMode", value: "提高应用程序设置")["aaMode"] == "enhance", "aaMode 提高 → enhance")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "aaMode", value: "应用程序控制").isEmpty, "aaMode 应用控制 = 放行")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "aaSamples", value: "4x")["aaSamples"] == "4", "aaSamples 4x → 4")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "aaTransparency", value: "8x")["aaTransparency"] == "8", "aaTransparency 8x → 8")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "texAnisoOpt", value: "关")["texAnisoOpt"] == "off", "texAnisoOpt 关 → off")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "texAnisoOpt", value: "开").isEmpty, "texAnisoOpt 开 = 放行")
        check(ThreeDSettingsCatalog.byId["openglGpu"]?.scope == .metalGlobal, "openglGpu 作用域为 Metal 全局覆盖层（绿色）")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "openglGpu", value: "偏好 CMP 40HX")["openglGpu"] == "nv", "openglGpu 偏好 40HX → openglGpu=nv")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "openglGpu", value: "自动（由显示 GPU 决定）").isEmpty, "openglGpu 自动 = 放行")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "texLodBias", value: "允许")["texLodBias"] == "allow", "texLodBias 允许 → allow（lodMinClamp 放宽 -4）")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "texLodBias", value: "锁定（Clamp）")["texLodBias"] == "clamp", "texLodBias 锁定 → clamp（负值钳 0）")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "vrVrs", value: "始终打开")["vrVrs"] == "on", "vrVrs 始终打开 → on")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "vrVrs", value: "自动")["vrVrs"] == "auto", "vrVrs 自动 → auto")
        check(ThreeDSettingsCatalog.metalOverrideKV(for: "vrVrs", value: "关")["vrVrs"] == "off", "vrVrs 关 → off")
        check(ThreeDImplBadge.text("texLodBias", .zhHans).contains("非 Windows 原生接口"), "texLodBias 标注实现方式与非 Windows 原生接口（采样器层）")
        check(ThreeDImplBadge.text("vrVrs", .zhHans).contains("非 Windows 原生接口"), "vrVrs 标注实现方式与非 Windows 原生接口（注视点后处理）")
        check(ThreeDImplBadge.text("maxFps", .en).contains("not a native Windows API"), "英文实现标注含 not a native Windows API")
        check(ThreeDImplBadge.text("openglGpu", .zhHant).contains("非 Windows 原生介面"), "繁体实现标注含 非 Windows 原生介面")
        check(ThreeDImplBadge.text("cudaGpus", .zhHans).isEmpty, "unsupported 项不加实现标注")
        let noBadge = ThreeDSettingsCatalog.specs.filter { s in
            let green = s.scope == .metalGlobal || s.scope == .nvmtlConf || s.scope == .nvmtlConfFps || s.scope == .powerBoost
            return green && ThreeDImplBadge.text(s.id, .zhHans).isEmpty
        }
        check(noBadge.isEmpty, "全部绿项均有实现/非原生接口标注（缺：\(noBadge.map { $0.id }.joined(separator: ","))）")
        let savedLL = store.globalValues["lowLatency"], savedVR = store.globalValues["vrPreFrames"]
        store.globalValues["lowLatency"] = "关"; store.globalValues["vrPreFrames"] = "4"
        check(store.globalDelta().set["NVMTL_GSUB_INFLIGHT"] == "4", "低延时=关(16) + VR预渲染=4 → 取小 4")
        store.globalValues["lowLatency"] = "超高"; store.globalValues["vrPreFrames"] = "4"
        check(store.globalDelta().set["NVMTL_GSUB_INFLIGHT"] == "1", "低延时=超高(1) + VR预渲染=4 → 取小 1")
        store.globalValues["lowLatency"] = "关"; store.globalValues["vrPreFrames"] = "关"
        check(store.globalDelta().set["NVMTL_GSUB_INFLIGHT"] == "16", "VR预渲染=关 时不干扰低延时(16)")
        store.globalValues["lowLatency"] = savedLL; store.globalValues["vrPreFrames"] = savedVR
        let prevMG = store.metalGlobalEnabled
        store.metalGlobalEnabled = false
        check(store.metalOverridePayload().active == false, "总开关关闭 → 不启用注入")
        store.metalGlobalEnabled = true
        store.globalValues["aniso"] = "16x"; store.globalValues["vsync"] = "关"; store.globalValues["tripleBuffer"] = "关"
        let mp = store.metalOverridePayload()
        check(mp.active && mp.global["aniso"] == "16" && mp.global["vsync"] == "off" && mp.global["tripleBuffer"] == "2", "总开关打开 → 配置包含 aniso/vsync/tripleBuffer 强制值")
        let pe = ProgramEntry(id: "T-1", name: "Test", execName: "shimprobe", path: "/tmp/shimprobe", isAppBundle: false)
        store.programs.append(pe); store.programValues[pe.id] = ["aniso": "4x"]
        let mp2 = store.metalOverridePayload()
        check(mp2.programs["shimprobe"]?["aniso"] == "4", "程序档案覆盖写入 programs[execName]")
        store.programs.removeAll { $0.id == "T-1" }; store.programValues.removeValue(forKey: "T-1")
        check(L10n.ui("metalGlobalTitle", .en).contains("Metal global override"), "Metal 全局覆盖层英文标题非空")
        store.metalGlobalEnabled = true
        check(renderPNG(Manage3DSettingsView(store: store, vm: vm, initialSubTab: 0, initialSpecId: "aniso"), size: NSSize(width: 1140, height: 1300), to: "\(outDir)/15-3d-metalglobal-zhHans.png"), "渲染 15 管理 3D 设置-Metal 全局覆盖层（简体）")
        store.metalGlobalEnabled = prevMG

        settings.language = .zhHans
        check(renderPNG(Manage3DSettingsView(store: store, vm: vm, initialSubTab: 0, initialSpecId: "metalFX"), size: NSSize(width: 1140, height: 1250), to: "\(outDir)/14-3d-metalfx-setting-zhHans.png"), "渲染 14 管理 3D 设置-MetalFX 超分项（简体）")
        settings.language = .zhHans
        check(renderPNG(MetalFXSettingsView(app: settings, liveEnabled: false), size: NSSize(width: 1140, height: 1450), to: "\(outDir)/12-metalfx-zhHans.png"), "渲染 12 MetalFX 超分页（简体）")
        settings.language = .en
        check(renderPNG(MetalFXSettingsView(app: settings, liveEnabled: false), size: NSSize(width: 1140, height: 1450), to: "\(outDir)/13-metalfx-en.png"), "渲染 13 MetalFX 超分页（英文）")

        // 复原用户默认偏好
        settings.language = .zhHans
        settings.experimentalSignal = false
        settings.appearance = "system"

        print("\nALL_SMOKE_TESTS_PASSED")
    }
}
