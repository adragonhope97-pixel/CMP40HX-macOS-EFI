// ControlPanelSettingsViews.swift — 右上角「设置」弹窗（通用/语言/实验性功能/关于）与独立「关于」弹窗

import SwiftUI
import AppKit

// MARK: - GitHub 检查更新器（真实请求 GitHub Releases API）

@MainActor
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()
    static let releasesPageURL = URL(string: "https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases")!
    static let apiURL = URL(string: "https://api.github.com/repos/adragonhope97-pixel/CMP40HX-macOS-EFI/releases?per_page=10")!

    @Published var checking = false
    @Published var resultText = ""
    @Published var releaseURL: URL? = nil
    private var task: URLSessionDataTask?

    func check(language: AppLanguage) {
        guard !checking else { return }
        checking = true
        resultText = L10n.ui("updateChecking", language)
        releaseURL = nil

        var req = URLRequest(url: Self.apiURL, timeoutInterval: 15)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("CMP40HX-ControlPanel/1.05", forHTTPHeaderField: "User-Agent")

        task = URLSession.shared.dataTask(with: req) { [weak self] data, resp, err in
            DispatchQueue.main.async {
                guard let self else { return }
                self.checking = false
                if let err = err {
                    self.resultText = (language == .en ? "Check failed (network): " : (language == .zhHant ? "檢查失敗（網路）：" : "检查失败（网络原因）：")) + err.localizedDescription
                    self.releaseURL = Self.releasesPageURL
                    return
                }
                guard let http = resp as? HTTPURLResponse, http.statusCode == 200, let data = data else {
                    self.resultText = (language == .en ? "GitHub API returned non-200 status." : "GitHub API 返回非 200 状态码，请稍后重试或打开发布页查看。")
                    self.releaseURL = Self.releasesPageURL
                    return
                }
                guard let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else {
                    self.resultText = (language == .en ? "Unable to parse GitHub response." : "无法解析 GitHub 返回数据。")
                    return
                }
                let releases = arr.filter { !($0["draft"] as? Bool ?? false) }
                guard let latest = releases.first, let tag = latest["tag_name"] as? String else {
                    self.resultText = (language == .en ? "No published releases found." : "仓库暂未查询到已发布 Release。")
                    return
                }
                let htmlURL = (latest["html_url"] as? String).flatMap { URL(string: $0) } ?? Self.releasesPageURL
                self.releaseURL = htmlURL
                let name = latest["name"] as? String ?? ""
                let published = (latest["published_at"] as? String ?? "").prefix(10)
                let tagVer = tag.hasPrefix("v") ? tag : "v" + tag
                if tagVer.contains("v1.05") {
                    self.resultText = (language == .en ? "You are on the latest version (\(tag)). " : (language == .zhHant ? "目前已是最新版本（\(tag)）。" : "当前已是最新版本（\(tag)）。"))
                } else if language == .en {
                    self.resultText = "Latest repo release: \(tag) \(name) (\(published)) · Panel version v1.05"
                } else if language == .zhHant {
                    self.resultText = "專案最新發布：\(tag) \(name)（\(published)）· 控制面板版本 v1.05"
                } else {
                    self.resultText = "项目最新发布：\(tag) \(name)（\(published)）· 当前控制面板版本 v1.05"
                }
            }
        }
        task?.resume()
    }
}

struct UpdateCheckRow: View {
    @ObservedObject var app: AppSettings
    @ObservedObject var checker = UpdateChecker.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text("\(app.t("currentVersion"))：v1.05").font(.system(size: 12, weight: .semibold))
                Button(app.t("checkUpdate")) {
                    checker.check(language: app.language)
                }
                .disabled(checker.checking)
                if checker.checking { ProgressView().controlSize(.small) }
                Spacer()
            }
            if !checker.resultText.isEmpty {
                Text(checker.resultText).font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            Text(app.t("updateRepoNote")).font(.system(size: 10)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let url = checker.releaseURL {
                Button(app.t("openReleasesPage")) { NSWorkspace.shared.open(url) }
                    .buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(Color.accentColor)
            }
        }
    }
}


// MARK: - 独立关于弹窗管理器（NSWindow 弹窗，可在设置弹窗之上独立显示与关闭）

@MainActor
final class AboutWindowPresenter {
    static let shared = AboutWindowPresenter()
    private var win: NSWindow?
    private var hosting: NSHostingController<AnyView>?

    func show(vm: SwitchViewModel, app: AppSettings) {
        let content = AboutDialogContent(vm: vm, app: app, onClose: { [weak self] in self?.close() })
        if win == nil {
            let w = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 720, height: 620),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            w.isReleasedWhenClosed = false
            w.center()
            win = w
        }
        if let host = hosting {
            host.rootView = AnyView(content)
        } else {
            let h = NSHostingController(rootView: AnyView(content))
            hosting = h
            win?.contentViewController = h
        }
        win?.title = app.t("aboutWindowTitle")
        win?.center()
        win?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        win?.orderOut(nil)
    }
}

// MARK: - 设置弹窗

struct ControlPanelSettingsView: View {
    @ObservedObject var app: AppSettings
    @ObservedObject var vm: SwitchViewModel
    var onClose: () -> Void

    enum Tab: String, CaseIterable, Identifiable {
        case general, language, experimental, about
        var id: String { rawValue }
        func title(_ app: AppSettings) -> String {
            switch self {
            case .general: return app.t("stGeneral")
            case .language: return app.t("stLanguage")
            case .experimental: return app.t("stExperimental")
            case .about: return app.t("stAbout")
            }
        }
        var icon: String {
            switch self {
            case .general: return "gearshape"
            case .language: return "globe"
            case .experimental: return "flask"
            case .about: return "info.circle"
            }
        }
    }

    @State private var tab: Tab
    @State private var previousTab: Tab

    init(app: AppSettings, vm: SwitchViewModel, initialTab: Tab = .general, onClose: @escaping () -> Void) {
        self.app = app
        self.vm = vm
        self.onClose = onClose
        self._tab = State(initialValue: initialTab)
        self._previousTab = State(initialValue: initialTab)
    }

    private var colorSchemeValue: ColorScheme? {
        switch app.appearance {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            // 左侧选项
            VStack(alignment: .leading, spacing: 4) {
                Text(app.t("settings"))
                    .font(.system(size: 15, weight: .bold))
                    .padding(.horizontal, 12).padding(.top, 14).padding(.bottom, 6)
                ForEach(Tab.allCases) { t in
                    Button {
                        selectTab(t)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: t.icon).frame(width: 18)
                            Text(t.title(app)).font(.system(size: 12.5))
                            Spacer()
                            if t == .experimental && app.experimentalSignal {
                                Circle().fill(Color.orange).frame(width: 6, height: 6)
                            }
                        }
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .background(tab == t ? Color.accentColor.opacity(0.2) : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 8)
                }
                Spacer()
            }
            .frame(width: 178)
            .background(Color(nsColor: .underPageBackgroundColor))

            Divider()

            // 右侧内容
            VStack(alignment: .leading, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        switch tab {
                        case .general: generalPane
                        case .language: languagePane
                        case .experimental: experimentalPane
                        case .about: aboutPane
                        }
                    }
                    .padding(18)
                }
                Divider()
                HStack {
                    if !app.settingsStatusNote.isEmpty {
                        Text(app.settingsStatusNote).font(.system(size: 10.5)).foregroundStyle(.secondary)
                            .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Button(app.t("done")) { onClose() }
                        .keyboardShortcut(.defaultAction)
                        .frame(minWidth: 72)
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 760, height: 540)
        .preferredColorScheme(colorSchemeValue)
    }

    private func selectTab(_ t: Tab) {
        if t == .about {
            // 点击「关于」选项 → 直接弹出独立关于弹窗
            previousTab = (tab == .about ? previousTab : tab)
            tab = .about
            AboutWindowPresenter.shared.show(vm: vm, app: app)
            return
        }
        previousTab = t
        tab = t
    }

    // MARK: 通用

    private var generalPane: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(app.t("stGeneral")).font(.system(size: 16, weight: .bold))

            GroupBox {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(app.t("appearance")).frame(width: 130, alignment: .leading)
                        Picker("", selection: $app.appearance) {
                            Text(app.t("appSystem")).tag("system")
                            Text(app.t("appLight")).tag("light")
                            Text(app.t("appDark")).tag("dark")
                        }
                        .pickerStyle(.segmented).labelsHidden().frame(width: 270)
                    }
                    HStack {
                        Text(app.t("refreshInterval")).frame(width: 130, alignment: .leading)
                        Picker("", selection: $app.refreshSeconds) {
                            Text(app.t("refresh1s")).tag(1.0)
                            Text(app.t("refresh2s")).tag(2.0)
                            Text(app.t("refresh5s")).tag(5.0)
                        }
                        .labelsHidden().frame(width: 270, alignment: .leading)
                    }
                    Toggle(app.t("footerStatus"), isOn: $app.showSidebarFooterStatus)
                }
                .padding(6)
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle(app.t("launchAtLogin"), isOn: $app.launchAtLogin)
                }
                .padding(6)
            }

            GroupBox {
                UpdateCheckRow(app: app)
                    .padding(6)
            }

            HStack(spacing: 12) {
                Button(app.t("openSupportDir")) {
                    let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                        .appendingPathComponent("CMP40HX-ControlPanel", isDirectory: true)
                    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(dir)
                }
                Button(app.t("resetPanel")) { app.resetPanelDefaults() }
            }
        }
    }

    // MARK: 语言

    private var languagePane: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(app.t("langTitle")).font(.system(size: 16, weight: .bold))
            Text(app.t("langDesc")).font(.system(size: 11.5)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 10) {
                ForEach(AppLanguage.allCases) { lang in
                    let selected = app.language == lang
                    Button {
                        app.language = lang
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                                .font(.system(size: 16))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(lang.nativeName).font(.system(size: 14, weight: .semibold))
                                Text(sampleText(for: lang)).font(.system(size: 11)).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if selected {
                                Text("Active").font(.system(size: 10, weight: .medium)).foregroundStyle(Color.accentColor)
                            }
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 10).fill(selected ? Color.accentColor.opacity(0.12) : Color(nsColor: .textBackgroundColor)))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(selected ? Color.accentColor : Color.gray.opacity(0.25), lineWidth: selected ? 1.5 : 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func sampleText(for lang: AppLanguage) -> String {
        switch lang {
        case .zhHans: return "管理 3D 设置 · 程序设置即开启 40HX 独立渲染 · 设置"
        case .en: return "Manage 3D Settings · Program Settings enable 40HX rendering · Settings"
        case .zhHant: return "管理 3D 設定 · 程式設定即開啟 40HX 獨立渲染 · 設定"
        }
    }

    // MARK: 实验性功能

    private var experimentalPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(app.t("stExperimental")).font(.system(size: 16, weight: .bold))

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(.system(size: 16))
                    Text(app.t("expWarnShort")).font(.system(size: 13, weight: .bold)).foregroundStyle(.orange)
                }

                HStack(spacing: 8) {
                    Text(app.t("expSignalTitle")).font(.system(size: 12.5, weight: .semibold))
                    Text(app.t("expBadge"))
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(Color.orange.opacity(0.22)))
                        .foregroundStyle(.orange)
                    Spacer()
                }

                Toggle(app.t("expEnableSwitch"), isOn: $app.experimentalSignal)
                    .toggleStyle(.switch)

                Text(app.t("expWarnDetail"))
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 6) {
                    Circle().fill(app.experimentalSignal ? Color.orange : Color.green).frame(width: 7, height: 7)
                    Text(app.experimentalSignal
                         ? (app.language == .en ? "Status: visible in sidebar now" : (app.language == .zhHant ? "目前狀態：已開啟（已浮現在側邊欄）" : "当前状态：已开启（入口已浮现在左侧边栏）"))
                         : (app.language == .en ? "Status: hidden (not in sidebar)" : (app.language == .zhHant ? "目前狀態：已收納隱藏（不在側邊欄）" : "当前状态：已收纳隐藏（不在左侧边栏）")))
                        .font(.system(size: 11, weight: .medium))
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.orange.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.orange.opacity(0.45), lineWidth: 1))

            Text(app.t("expOtherNote"))
                .font(.system(size: 11)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: 关于

    private var aboutPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(app.t("stAbout")).font(.system(size: 16, weight: .bold))
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable().frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 11.5, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(app.t("appTitle")).font(.system(size: 17, weight: .bold))
                    Text("\(app.t("aboutVersion")) v1.05 · macOS Native SwiftUI")
                        .font(.system(size: 11.5)).foregroundStyle(.secondary)
                    Text("NVIDIA CMP 40HX · " + (vm.snapshot.ok ? "PCIe Gen\(vm.snapshot.curGen) x\(vm.snapshot.curWidth)" : app.t("linkNotReady")))
                        .font(.system(size: 11, design: .monospaced)).foregroundStyle(.green)
                }
            }
            UpdateCheckRow(app: app)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .textBackgroundColor)))
            VStack(alignment: .leading, spacing: 4) {
                Text(app.t("verHistoryTitle")).font(.system(size: 12, weight: .semibold))
                Text(app.t("verHistoryBody")).font(.system(size: 10.5)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .textBackgroundColor)))
            Text(app.t("aboutBtnInTab")).font(.system(size: 11.5)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button(app.t("openAboutWindow")) {
                    AboutWindowPresenter.shared.show(vm: vm, app: app)
                }
                .buttonStyle(.borderedProminent)
                Spacer()
            }
        }
    }
}

// MARK: - 独立关于弹窗内容（包含原「关于 · Windows 版对照」全部内容）

struct AboutDialogContent: View {
    @ObservedObject var vm: SwitchViewModel
    @ObservedObject var app: AppSettings
    var onClose: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable().frame(width: 54, height: 54)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(app.t("appTitle")).font(.system(size: 20, weight: .bold))
                        Text("\(app.t("aboutVersion")) v1.05 · macOS 原生 · SwiftUI")
                            .font(.system(size: 11.5)).foregroundStyle(.secondary)
                        Text("NVIDIA CMP 40HX · " + (vm.snapshot.ok ? "PCIe Gen\(vm.snapshot.curGen) x\(vm.snapshot.curWidth)" : app.t("linkNotReady")) + (vm.thermal.tempOk ? " · \(vm.thermal.tempC)°C" : ""))
                            .font(.system(size: 11, design: .monospaced)).foregroundStyle(.green)
                    }
                    Spacer()
                    Button(app.t("close")) { onClose() }
                        .keyboardShortcut(.cancelAction)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(app.t("verHistoryTitle")).font(.system(size: 14, weight: .bold))
                    Text(app.t("verHistoryBody"))
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))

                VStack(alignment: .leading, spacing: 6) {
                    Text(app.t("whyNotRecompile")).font(.system(size: 14, weight: .bold))
                    Text(app.t("whyBody"))
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text(app.t("mappingTitle")).font(.system(size: 13.5, weight: .semibold))
                VStack(alignment: .leading, spacing: 0) {
                    let rows = AboutMappingHolder.rows(for: app.language)
                    ForEach(Array(rows.enumerated()), id: \.offset) { idx, row in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(row.0).font(.system(size: 11.5, weight: .semibold))
                            Text("Windows: \(row.1)").font(.system(size: 10.5)).foregroundStyle(.secondary)
                            Text("macOS: \(row.2)").font(.system(size: 10.5)).foregroundStyle(.green)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 8)
                        if idx < rows.count - 1 { Divider() }
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))

                Text(app.t("disclaimer"))
                    .font(.system(size: 10.5)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
        }
        .frame(width: 720, height: 600)
        .preferredColorScheme(app.appearance == "light" ? .light : (app.appearance == "dark" ? .dark : nil))
    }
}
