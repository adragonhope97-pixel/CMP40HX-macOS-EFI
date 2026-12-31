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

        print("\n=== 3. 离屏渲染页面截图 ===")
        let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Tests/output"
        try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

        let vm = SwitchViewModel()
        let store = ThreeDSettingsStore()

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
        check(!checker.resultText.isEmpty && checker.resultText.contains("项目最新发布") && checker.releaseURL != nil, "成功从 GitHub API 获取最新 Release（非模拟）")
        // 再渲染通用设置页，应带有刚查到的真实更新结果与 v1.0 版本号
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
        let mfxCaps = MetalFXCapabilities.probe()
        print("MetalFX probe: device=\(mfxCaps.deviceName) registryID=\(mfxCaps.registryID) spatial=\(mfxCaps.spatial) temporal=\(mfxCaps.temporal) frameInterp=\(mfxCaps.frameInterpolator) denoised=\(mfxCaps.denoised) scale=\(mfxCaps.minInputScale)..\(mfxCaps.maxInputScale) error=\(mfxCaps.error ?? "nil")")
        check(mfxCaps.error == nil, "定位到 CMP 40HX Metal 设备（NVMTL）")
        check(mfxCaps.spatial, "40HX：MTLFXSpatialScalerDescriptor.supportsDevice == true（真机查询）")
        check(mfxCaps.temporal, "40HX：MTLFXTemporalScalerDescriptor.supportsDevice == true（真机查询）")

        if let dev = MTLCopyAllDevices().first(where: { $0.name.contains("40HX") || $0.name.contains("NVIDIA") }), let live = try? MetalFXLiveRenderer(device: dev) {
            for m in MetalFXPreviewMode.allCases {
                let r = live.renderOffscreenTest(mode: m, frames: 24)
                print("MetalFX live \(m.rawValue): ok=\(r.ok) nonBlack=\(String(format: "%.2f", r.nonBlackRatio))")
                check(r.ok && r.nonBlackRatio > 0.5, "实时渲染器 \(m.rawValue) 模式 24 帧离屏自测通过（非黑像素 \(String(format: "%.0f", r.nonBlackRatio * 100))%）")
            }
        } else {
            check(false, "MetalFXLiveRenderer 初始化失败")
        }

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
