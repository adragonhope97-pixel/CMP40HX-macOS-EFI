// ControlPanelMain.swift — CMP40HX 控制面板（macOS 原生版）
// v1.2 变更：
//  1. 右上角新增「设置」按钮（⌘,），弹出设置窗口（通用 / 语言 / 实验性功能 / 关于）。
//  2. 「显示与信号输出」标注实验性·非技术人员不要使用，默认收纳隐藏；在设置-实验性功能开启后浮现于侧栏。
//  3. 「40 系跨 GPU 渲染」（40HX 全权渲染）并入「管理 3D 设置 › 程序设置」，标注「程序设置即开启 40HX 独立渲染」。
//  4. 移除侧栏「关于 · Windows 版对照」，收纳进「设置 → 关于」选项并以独立弹窗显示。
//  5. 设置新增 English / 繁体中文（即时切换），并新增外观、启动页、刷新间隔、开机自启、侧栏分组显隐等设置。

import SwiftUI
import AppKit

// MARK: - 侧栏分类（section 为稳定内部键，展示标题经 L10n 翻译）

enum ControlPanelCategory: String, CaseIterable, Hashable, Identifiable {
    case imagePreview
    case manage3D
    case system
    case display
    case performance
    case thermal
    case pcie
    case autoGen3
    case metalfx
    case fsr
    case compute
    case benchmark
    case burn

    var id: String { rawValue }

    var section: String {
        switch self {
        case .imagePreview, .manage3D: return "3D 设置"
        case .system: return "系统"
        case .display: return "显示"
        case .performance, .thermal: return "性能"
        case .pcie, .autoGen3: return "PCIe 链路"
        case .metalfx, .fsr, .compute: return "3D / 计算设置"
        case .benchmark, .burn: return "诊断与压力测试"
        }
    }

    func title(_ lang: AppLanguage) -> String { L10n.catTitle(rawValue, lang) }
    func subtitle(_ lang: AppLanguage) -> String { L10n.catSub(rawValue, lang) }

    var icon: String {
        switch self {
        case .imagePreview: return "slider.horizontal.3"
        case .manage3D: return "square.3.layers.3d.down.right"
        case .system: return "info.circle"
        case .display: return "display"
        case .performance: return "gauge.high"
        case .thermal: return "thermometer.medium"
        case .pcie: return "bolt.horizontal.fill"
        case .autoGen3: return "arrow.triangle.2.circlepath"
        case .metalfx: return "wand.and.stars"
        case .fsr: return "arrow.up.left.and.arrow.down.right"
        case .compute: return "cpu"
        case .benchmark: return "speedometer"
        case .burn: return "flame"
        }
    }

    var tab: Int {
        switch self {
        case .imagePreview, .manage3D, .compute: return 6
        case .system: return 3
        case .display: return 9
        case .performance: return 7
        case .thermal: return 4
        case .pcie: return 0
        case .autoGen3: return 1
        case .metalfx: return 6
        case .fsr: return 6
        case .benchmark: return 2
        case .burn: return 8
        }
    }
}

// MARK: - 外壳

@main
struct CMP40HXControlPanelApp: App {
    @StateObject private var app = AppSettings.shared

    var body: some Scene {
        WindowGroup("CMP40HX 控制面板") {
            ControlPanelShell(app: app)
                .frame(minWidth: 1120, minHeight: 720)
        }
        .defaultSize(width: 1280, height: 820)
    }
}

struct ControlPanelShell: View {
    @ObservedObject var app: AppSettings
    @StateObject private var vm: SwitchViewModel
    @StateObject private var store3D: ThreeDSettingsStore
    @State private var selected: ControlPanelCategory? = nil   // nil = 启动宣传首图页（每次启动初始显示一次）
    @State private var showSettings = false

    private let allSections = ["3D 设置", "系统", "显示", "性能", "PCIe 链路", "3D / 计算设置", "诊断与压力测试"]

    init(app: AppSettings = .shared) {
        self.app = app
        _vm = StateObject(wrappedValue: SwitchViewModel())
        _store3D = StateObject(wrappedValue: ThreeDSettingsStore())
    }

    private var colorSchemeValue: ColorScheme? {
        switch app.appearance {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    private var visibleCategories: [ControlPanelCategory] {
        ControlPanelCategory.visibleList(experimentalSignal: app.experimentalSignal)
    }

    private var visibleSections: [String] {
        allSections.filter { sec in !categories(in: sec).isEmpty }
    }

    private func categories(in section: String) -> [ControlPanelCategory] {
        visibleCategories.filter { $0.section == section }
    }

    @ViewBuilder private var detailContent: some View {
        if let sel = selected {
            if sel == .imagePreview {
                ImagePreviewSettingsView(store: store3D, onGoAdvanced: { selected = .manage3D })
            } else if sel == .manage3D {
                Manage3DSettingsView(store: store3D, vm: vm)
            } else if sel == .metalfx {
                MetalFXSettingsView(app: app)
            } else if sel == .fsr {
                FSRSettingsView()
            } else {
                ContentView(vm: vm, controlPanelMode: true, refreshInterval: app.refreshSeconds)
            }
        } else {
            WelcomePromoView(app: app)
        }
    }

    var body: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            VStack(alignment: .leading, spacing: 0) {
                breadcrumb
                Divider()
                detailContent
            }
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .preferredColorScheme(colorSchemeValue)
        .sheet(isPresented: $showSettings) {
            ControlPanelSettingsView(app: app, vm: vm, onClose: { showSettings = false })
        }
        .onAppear {
            ensureSelectionVisible()
        }
        .onChange(of: selected) { _, newValue in
            // 用户点击侧栏任意功能后，selected 变为非空，宣传首图页永久关闭（直到下次启动）
            if let cat = newValue {
                vm.tab = cat.tab
                if cat == .autoGen3 { vm.refreshAutoStatus() }
                if cat != .manage3D && vm.renderPreviewOn { vm.stopRenderPreview() }
            }
        }
        .onChange(of: app.experimentalSignal) { _, on in
            if !on {
                if selected == .display { selected = .manage3D }
                SignalOutputView.sharedVM.cancelAutoReturn()
            }
            ensureSelectionVisible()
        }
        .onChange(of: app.showPerformanceGroup) { _, _ in ensureSelectionVisible() }
        .onChange(of: app.showPCIeGroup) { _, _ in ensureSelectionVisible() }
        .onChange(of: app.showDiagGroup) { _, _ in ensureSelectionVisible() }
    }

    private func ensureSelectionVisible() {
        if let sel = selected, !visibleCategories.contains(sel) {
            selected = .manage3D
            vm.tab = ControlPanelCategory.manage3D.tab
        }
    }

    // MARK: 左侧分类树

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 38, height: 38)
                    .clipShape(RoundedRectangle(cornerRadius: 8.5, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8.5, style: .continuous).strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
                VStack(alignment: .leading, spacing: 1) {
                    Text(app.t("appTitle")).font(.system(size: 15, weight: .bold))
                    Text(app.t("appSub")).font(.system(size: 10)).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 12)

            Divider()

            List(selection: $selected) {
                ForEach(visibleSections, id: \.self) { sec in
                    Section(L10n.sectionTitle(sec, app.language)) {
                        ForEach(categories(in: sec)) { cat in
                            NavigationLink(value: cat) {
                                sidebarRow(cat)
                            }
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .frame(minWidth: 220)

            Divider()
            if app.showSidebarFooterStatus { statusFooter }
        }
        .frame(minWidth: 230)
    }

    private func sidebarRow(_ cat: ControlPanelCategory) -> some View {
        HStack(spacing: 6) {
            Image(systemName: cat.icon).font(.system(size: 12))
            Text(cat.title(app.language)).font(.system(size: 12.5)).lineLimit(1)
            if cat == .display {
                Text(app.t("expBadge"))
                    .font(.system(size: 9, weight: .bold))
                    .padding(.horizontal, 4).padding(.vertical, 1)
                    .background(Capsule().fill(Color.orange.opacity(0.22)))
                    .foregroundStyle(.orange)
            }
        }
    }

    private var statusFooter: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("NVIDIA CMP 40HX").font(.system(size: 11.5, weight: .semibold))
            HStack(spacing: 6) {
                Circle().fill(vm.snapshot.ok ? (vm.snapshot.isGen3 ? Color.green : Color.orange) : Color.red)
                    .frame(width: 7, height: 7)
                Text(vm.snapshot.ok ? "PCIe Gen\(vm.snapshot.curGen) x\(vm.snapshot.curWidth)" : app.t("linkNotReady"))
                    .font(.system(size: 10.5, design: .monospaced))
            }
            if vm.thermal.tempOk || vm.thermal.fanOk {
                Text("\(vm.thermal.tempOk ? "\(vm.thermal.tempC)°C" : "—°C")  ·  \(vm.thermal.fanOk ? "\(vm.thermal.rpm) RPM" : "— RPM")")
                    .font(.system(size: 10.5, design: .monospaced)).foregroundStyle(.secondary)
            }
            Text(vm.driverOK ? app.t("driverReady") : app.t("driverChecking"))
                .font(.system(size: 10)).foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var breadcrumb: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().frame(width: 24, height: 24)
                .clipShape(RoundedRectangle(cornerRadius: 5.5, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                if let sel = selected {
                    HStack(spacing: 6) {
                        Text("\(L10n.sectionTitle(sel.section, app.language))  ›  \(sel.title(app.language))")
                            .font(.system(size: 14, weight: .semibold))
                        if sel == .display {
                            Text(app.t("expWarnShort"))
                                .font(.system(size: 10, weight: .bold)).foregroundStyle(.orange)
                        }
                    }
                    Text(sel.subtitle(app.language))
                        .font(.system(size: 10.5)).foregroundStyle(.secondary)
                } else {
                    Text(app.t("welcomeCrumbTitle")).font(.system(size: 14, weight: .semibold))
                    Text(app.t("welcomeCrumbSub")).font(.system(size: 10.5)).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text(vm.osVersion).font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)

            // 右上角「设置」按钮
            Button {
                showSettings = true
            } label: {
                Label(app.t("settings"), systemImage: "gearshape.fill")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.bordered)
            .keyboardShortcut(",", modifiers: .command)
            .help(app.t("settings") + " (⌘,)")
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .background(Color(nsColor: .controlBackgroundColor))
    }
}

extension ControlPanelCategory {
    /// 侧栏可见项规则：「显示与信号输出」仅在实验性开关开启时浮现；PCIe 链路 / 压力诊断 / 性能分组固定保留。
    static func visibleList(experimentalSignal: Bool) -> [ControlPanelCategory] {
        allCases.filter { cat in
            if cat == .display { return experimentalSignal }
            return true
        }
    }
}
