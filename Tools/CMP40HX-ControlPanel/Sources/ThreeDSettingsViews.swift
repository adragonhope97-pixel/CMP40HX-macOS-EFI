// ThreeDSettingsViews.swift — 「管理 3D 设置（全局/程序）」与「通过预览调整图像设置」页面
// 版式对齐用户提供的 Windows NVIDIA Control Panel 截图（功能/设置双列、恢复默认、说明与典型用例、
// 预览页性能/质量缩略图 + 实时 3D 预览 + 三个单选 + 性能↔质量滑块）。

import SwiftUI

// MARK: - 共享 NVCP 标题条

private struct NvcpHeaderBar: View {
    let title: String
    let onResetDefault: () -> Void
    @ObservedObject private var app = AppSettings.shared

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "square.3.layers.3d.down.right")
                .font(.system(size: 22)).foregroundStyle(Color(red: 0.15, green: 0.45, blue: 0.12))
            Text(title).font(.system(size: 19, weight: .semibold)).foregroundStyle(Color.black)
            Spacer()
            Button(app.t("restoreDefaults")) { onResetDefault() }
                .buttonStyle(.plain)
                .foregroundStyle(Color(red: 0.1, green: 0.25, blue: 0.65))
                .font(.system(size: 11.5))
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(
            LinearGradient(colors: [Color(red: 0.80, green: 0.87, blue: 0.95), Color(red: 0.70, green: 0.80, blue: 0.90)], startPoint: .leading, endPoint: .trailing)
        )
    }
}

// MARK: - 功能/设置 双列表格

private struct SettingTable: View {
    let specs: [SettingSpec]
    let selection: Binding<String>
    let valueFor: (SettingSpec) -> String
    let onSelectOption: (SettingSpec, String) -> Void
    let isProgramMode: Bool
    var globalValueFor: ((String) -> String)? = nil
    @ObservedObject private var app = AppSettings.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(app.t("tableLabel")).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.primary)
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Text(app.t("colFeature")).frame(width: 210, alignment: .leading).padding(.leading, 8)
                    Text(app.t("colSetting")).frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(.system(size: 11, weight: .medium)).foregroundStyle(.primary)
                .padding(.vertical, 5)
                .background(Color(nsColor: .underPageBackgroundColor))

                Divider()

                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(specs) { spec in
                            row(spec)
                            Divider().opacity(0.35)
                        }
                    }
                }
                .frame(minHeight: 310, maxHeight: 380)
            }
            .background(Color(nsColor: .textBackgroundColor))
            .overlay(Rectangle().stroke(Color.gray.opacity(0.4), lineWidth: 1))

            HStack(spacing: 12) {
                HStack(spacing: 3) { Circle().fill(Color.green).frame(width: 7, height: 7); Text(app.t("legendGreen")) }
                HStack(spacing: 3) { Circle().fill(Color.orange).frame(width: 7, height: 7); Text(app.t("legendOrange")) }
                HStack(spacing: 3) { Circle().fill(Color(red: 0.85, green: 0.6, blue: 0.1)).frame(width: 7, height: 7); Text(app.t("legendGold")) }
                HStack(spacing: 3) { Circle().fill(Color.gray).frame(width: 7, height: 7); Text(app.t("legendGray")) }
            }
            .font(.system(size: 10)).foregroundStyle(.secondary)
            .padding(.top, 2)
        }
    }

    private func dotColor(_ spec: SettingSpec) -> Color {
        switch spec.scope {
        case .nvmtlConf, .nvmtlConfFps, .powerBoost, .metalGlobal: return .green
        case .previewOnly: return .orange
        case .profileOnly: return Color(red: 0.85, green: 0.6, blue: 0.1)
        case .unsupported: return .gray
        }
    }

    private func row(_ spec: SettingSpec) -> some View {
        let isSel = selection.wrappedValue == spec.id
        return HStack(spacing: 8) {
            Circle().fill(dotColor(spec)).frame(width: 7, height: 7).padding(.leading, 6)
            Text(L10n.specTitle(spec.id, fallback: spec.title, app.language))
                .font(.system(size: 11.5))
                .foregroundStyle(spec.scope == .unsupported ? .secondary : Color.primary)
                .lineLimit(1)
                .frame(width: 195, alignment: .leading)
            if isProgramMode {
                programPicker(spec)
            } else {
                globalPicker(spec)
            }
            Spacer(minLength: 4)
        }
        .padding(.vertical, 2)
        .background(isSel ? Color.accentColor.opacity(0.20) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture { selection.wrappedValue = spec.id }
    }

    private func globalPicker(_ spec: SettingSpec) -> some View {
        let cur = valueFor(spec)
        return Picker("", selection: Binding(
            get: { cur },
            set: { newVal in onSelectOption(spec, newVal) }
        )) {
            ForEach(spec.options, id: \.self) { opt in
                Text(L10n.optionDisplay(opt, app.language)).tag(opt)
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .frame(width: 205, alignment: .leading)
        .disabled(spec.scope == .unsupported)
    }

    private func programPicker(_ spec: SettingSpec) -> some View {
        let cur = valueFor(spec)
        return HStack(spacing: 6) {
            Picker("", selection: Binding(
                get: { cur },
                set: { newVal in onSelectOption(spec, newVal) }
            )) {
                Text(app.t("followGlobal")).tag("跟随全局")
                ForEach(spec.options, id: \.self) { opt in Text(L10n.optionDisplay(opt, app.language)).tag(opt) }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .frame(width: 128, alignment: .leading)
            .disabled(spec.scope == .unsupported)

            if cur == "跟随全局", let gf = globalValueFor {
                Text("(" + app.t("globalPrefix") + L10n.optionDisplay(gf(spec.id), app.language) + ")").font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(width: 205, alignment: .leading)
    }
}

private func scopeBadge(_ scope: SettingScope) -> (String, Color) {
    switch scope {
    case .nvmtlConf: return ("● 驱动级全局生效（写入 nvrm610.conf 用户块，对新启动的 NVMTL 进程生效）", .green)
    case .nvmtlConfFps: return ("● 驱动级帧率限制（NVMTL_FPS_LIMIT 原生支持全局值及「程序名=帧率」按程序项，新启动进程生效）", .green)
    case .powerBoost: return ("● RM 硬件级升频保持（NV2080_CTRL_PERF_BOOST，已真机验证 status=0x0；通过管理员守护生效）", .green)
    case .metalGlobal: return ("● Metal 全局覆盖层（libcmp40hx3d.dylib 注入拦截：打开上方总开关并应用后，对之后启动的 Metal 应用生效）", .green)
    case .previewOnly: return ("● 预览实时生效并保存档案（macOS 无对应的全局驱动强制覆盖键，本项直接作用于预览页画面）", .orange)
    case .profileOnly: return ("● 仅保存档案（本驱动栈无对应全局覆盖键；请查看说明中的原因）", Color(red: 0.8, green: 0.55, blue: 0.05))
    case .unsupported: return ("● 本机不支持（macOS / 当前驱动栈无此功能，保留以对照 Windows 原界面）", .gray)
    }
}

/// 实现 / 非 Windows 原生接口统一标注：每个真实生效项的说明区顶部按类别显示（三语）
enum ThreeDImplBadge {
    static func text(_ id: String, _ lang: AppLanguage) -> String {
        guard let key = implKey(for: id) else { return "" }
        let zh: [String: String] = [
            "sampler": "⚙ 实现：非 Windows 原生接口 — Metal 全局覆盖层（libcmp40hx3d.dylib DYLD 注入）拦截 -[NVMTLDevice newSamplerStateWithDescriptor:]，改写 MTLSamplerDescriptor（各向异性 / 过滤组合 / lodMinClamp）后交给 NVMTL 真实采样",
            "layer": "⚙ 实现：非 Windows 原生接口 — Metal 全局覆盖层（DYLD 注入）强制 CAMetalLayer 的 displaySyncEnabled / maximumDrawableCount，并在 nextDrawable 按前后台状态节流",
            "post": "⚙ 实现：非 Windows 原生接口 — Metal 全局覆盖层在 present 前把 drawable 拷入临时纹理做屏幕空间后处理（近似实现）再写回呈现",
            "msaa": "⚙ 实现：非 Windows 原生接口 — 拦截 NVMTL 管线创建与 render pass，把颜色/深度附件换成 MSAA 纹理并真实 resolve",
            "gl": "⚙ 实现：非 Windows 原生接口 — 拦截 SkyLight SLSAcceleratorForDisplayAlias 把显示别名加速器替换为 NVAccel，配合 NVAccel kext 的 IOGLBundleName=AppleMetalOpenGLRenderer（GL on Metal 4.1）",
            "driver": "⚙ 实现：非 Windows 原生接口 — NVMTL 驱动原生环境键（NVMTL_*，写入 nvrm610.conf 用户块；Windows 对应项走注册表 / NVAPI）",
            "rm": "⚙ 实现：非 Windows 原生接口 — NVIDIA RM 控制命令 NV2080_CTRL_PERF_BOOST（管理员守护持续请求 BOOST_TO_MAX）",
        ]
        let en: [String: String] = [
            "sampler": "⚙ Implementation: not a native Windows API — the Metal global override layer (libcmp40hx3d.dylib DYLD injection) intercepts -[NVMTLDevice newSamplerStateWithDescriptor:] and rewrites MTLSamplerDescriptor (AF / filter combo / lodMinClamp) before NVMTL samples for real",
            "layer": "⚙ Implementation: not a native Windows API — the override layer (DYLD injection) forces CAMetalLayer displaySyncEnabled / maximumDrawableCount and throttles nextDrawable by frontmost-app state",
            "post": "⚙ Implementation: not a native Windows API — pre-present screen-space post pass on a copied temp texture, then written back to the drawable (approximation)",
            "msaa": "⚙ Implementation: not a native Windows API — NVMTL pipeline creation & render-pass interception, swapping color/depth attachments for MSAA textures with a real resolve",
            "gl": "⚙ Implementation: not a native Windows API — intercepts SkyLight SLSAcceleratorForDisplayAlias and swaps the display-alias accelerator for NVAccel, paired with the NVAccel kext IOGLBundleName=AppleMetalOpenGLRenderer (GL on Metal 4.1)",
            "driver": "⚙ Implementation: not a native Windows API — native NVMTL driver env keys (NVMTL_*, written to the nvrm610.conf user block; the Windows counterpart uses registry / NVAPI)",
            "rm": "⚙ Implementation: not a native Windows API — NVIDIA RM control command NV2080_CTRL_PERF_BOOST (a root daemon holds BOOST_TO_MAX)",
        ]
        let tc: [String: String] = [
            "sampler": "⚙ 實現：非 Windows 原生介面 — Metal 全域覆蓋層（libcmp40hx3d.dylib DYLD 注入）攔截 -[NVMTLDevice newSamplerStateWithDescriptor:]，改寫 MTLSamplerDescriptor（各向異性 / 過濾組合 / lodMinClamp）後交給 NVMTL 真實取樣",
            "layer": "⚙ 實現：非 Windows 原生介面 — Metal 全域覆蓋層（DYLD 注入）強制 CAMetalLayer 的 displaySyncEnabled / maximumDrawableCount，並在 nextDrawable 按前後台狀態節流",
            "post": "⚙ 實現：非 Windows 原生介面 — Metal 全域覆蓋層在 present 前把 drawable 拷入暫存紋理做螢幕空間後處理（近似實現）再寫回呈現",
            "msaa": "⚙ 實現：非 Windows 原生介面 — 攔截 NVMTL 管線建立與 render pass，把顏色/深度附件換成 MSAA 紋理並真實 resolve",
            "gl": "⚙ 實現：非 Windows 原生介面 — 攔截 SkyLight SLSAcceleratorForDisplayAlias 把顯示別名加速器替換為 NVAccel，配合 NVAccel kext 的 IOGLBundleName=AppleMetalOpenGLRenderer（GL on Metal 4.1）",
            "driver": "⚙ 實現：非 Windows 原生介面 — NVMTL 驅動原生環境鍵（NVMTL_*，寫入 nvrm610.conf 使用者區塊；Windows 對應項走登錄檔 / NVAPI）",
            "rm": "⚙ 實現：非 Windows 原生介面 — NVIDIA RM 控制命令 NV2080_CTRL_PERF_BOOST（管理員守護持續請求 BOOST_TO_MAX）",
        ]
        switch lang {
        case .zhHans: return zh[key] ?? ""
        case .en: return en[key] ?? ""
        case .zhHant: return tc[key] ?? ""
        }
    }

    private static func implKey(for id: String) -> String? {
        switch id {
        case "aniso", "texTrilinear", "texAnisoOpt", "texLodBias", "texQuality": return "sampler"
        case "tripleBuffer", "bgMaxFps", "vsync": return "layer"
        case "sharpen", "mfaa", "fxaa", "aaGamma", "ambientOcc", "vrVrs": return "post"
        case "aaMode", "aaSamples", "aaTransparency": return "msaa"
        case "openglGpu": return "gl"
        case "presentMethod", "lowLatency", "threadOpt", "shaderCache", "vrPreFrames", "metalFX", "maxFps": return "driver"
        case "powerMode": return "rm"
        default: return nil
        }
    }
}

private struct SpecDescriptionBlock: View {
    let spec: SettingSpec
    @ObservedObject private var app = AppSettings.shared
    private var scopeColor: Color {
        switch spec.scope {
        case .nvmtlConf, .nvmtlConfFps, .powerBoost, .metalGlobal: return .green
        case .previewOnly: return .orange
        case .profileOnly: return Color(red: 0.8, green: 0.55, blue: 0.05)
        case .unsupported: return .gray
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 10) {
                Text(app.t("descLabel")).font(.system(size: 12, weight: .semibold))
                Text(ThreeDScopeBadge.text(spec.scope, app.language)).font(.system(size: 10.5, weight: .medium)).foregroundStyle(scopeColor)
            }
            if !ThreeDImplBadge.text(spec.id, app.language).isEmpty {
                Text(ThreeDImplBadge.text(spec.id, app.language))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.primary.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(SpecTextTranslations.desc(spec.id, fallback: spec.desc, app.language)).font(.system(size: 11)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if spec.id == "metalFX" {
                let installed = ThreeDSettingsCatalog.metalFXDLSSRuntimeInstalled
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: installed ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(installed ? Color.green : Color.orange)
                    Text(app.t(installed ? "mfx3dRuntimeOK" : "mfx3dRuntimeMissing"))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(installed ? Color.green : Color.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 2)
            }

            Text(app.t("scenLabel")).font(.system(size: 11.5, weight: .semibold)).padding(.top, 3)
            ForEach(SpecTextTranslations.scenarios(spec.id, fallback: spec.scenarios, app.language), id: \.self) { s in
                HStack(alignment: .top, spacing: 4) {
                    Text("•").font(.system(size: 10.5))
                    Text(s).font(.system(size: 10.5)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .textBackgroundColor).opacity(0.6)))
    }
}

// MARK: - 页 1：管理 3D 设置（全局设置 / 程序设置）

struct Manage3DSettingsView: View {
    @ObservedObject var store: ThreeDSettingsStore
    let vm: SwitchViewModel
    @ObservedObject private var app = AppSettings.shared
    @State private var subTab: Int  // 0=全局设置 1=程序设置
    @State private var selectedSpecId = "lowLatency"
    @State private var showProgramResult = false

    init(store: ThreeDSettingsStore, vm: SwitchViewModel, initialSubTab: Int = 0, initialSpecId: String = "lowLatency") {
        self.store = store
        self.vm = vm
        self._subTab = State(initialValue: initialSubTab)
        self._selectedSpecId = State(initialValue: initialSpecId)
    }

    private var currentProgramLabel: String {
        if let pid = store.selectedProgramId, let p = store.programs.first(where: { $0.id == pid }) { return p.name }
        return app.t("noProg")
    }

    private var currentSpec: SettingSpec {
        ThreeDSettingsCatalog.byId[selectedSpecId] ?? ThreeDSettingsCatalog.specs[0]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                NvcpHeaderBar(title: app.t("manage3DTitle")) {
                    store.resetToSafeDefaults()
                    store.applyStatus = "已恢复为默认设置值（当前未自动写入驱动），确认后点「应用」写入 nvrm610.conf。"
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text(app.t("manageIntro"))
                        .font(.system(size: 11)).foregroundStyle(.secondary)

                    // 子页签（全局设置 / 程序设置）
                    HStack(spacing: 20) {
                        subTabButton(app.t("subGlobal"), idx: 0)
                        subTabButton(app.t("subProgram"), idx: 1)
                        Spacer()
                        if store.dirty {
                            Text(app.t("dirtyHint")).font(.system(size: 10.5)).foregroundStyle(.orange)
                        }
                    }
                    .padding(.top, 2)

                    metalGlobalToggle

                    if subTab == 0 {
                        globalSection
                    } else {
                        programSection
                    }

                    SpecDescriptionBlock(spec: currentSpec)

                    verificationPanel

                    if !store.applyStatus.isEmpty {
                        Text(store.applyStatus).font(.system(size: 10.5)).foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(16)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: subTab) { _, newTab in
            if newTab != 1 && vm.renderPreviewOn { vm.stopRenderPreview() }
        }
    }

    private func subTabButton(_ title: String, idx: Int) -> some View {
        let active = subTab == idx
        return VStack(spacing: 3) {
            Text(title).font(.system(size: 12.5, weight: active ? .semibold : .regular))
                .foregroundStyle(active ? Color.accentColor : Color.primary)
            Rectangle().fill(active ? Color.accentColor : Color.clear).frame(height: 2)
        }
        .onTapGesture { subTab = idx }
    }

    private var metalGlobalToggle: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle(isOn: Binding(
                get: { store.metalGlobalEnabled },
                set: { newVal in
                    store.metalGlobalEnabled = newVal
                    store.dirty = true
                    store.save()
                }
            )) {
                Text(app.t("metalGlobalTitle")).font(.system(size: 12, weight: .semibold))
            }
            .toggleStyle(.switch)
            Text(app.t("metalGlobalHint")).font(.system(size: 10.5)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .textBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
    }

    private var globalSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(app.t("useFollowing")).font(.system(size: 12.5, weight: .semibold))
            SettingTable(
                specs: ThreeDSettingsCatalog.specs,
                selection: $selectedSpecId,
                valueFor: { spec in store.globalValues[spec.id] ?? spec.safeDefault },
                onSelectOption: { spec, val in store.setGlobal(spec.id, val) },
                isProgramMode: false
            )

            HStack(spacing: 10) {
                Button(app.t("apply")) {
                    Task { await store.applyAllToDriver() }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(store.applying)

                Button(app.t("applyOnlyProfile")) {
                    store.save(); store.dirty = false
                    store.applyStatus = "档案已保存到本地 JSON（未写入 nvrm610.conf）。"
                }
                Button(app.t("discardChanges")) {
                    store.reloadFromDisk()
                    store.applyStatus = "已重新载入上次保存的档案。"
                }
                Spacer()
                Text(app.t("applyFootnote"))
                    .font(.system(size: 10)).foregroundStyle(.secondary)
            }

            verifyButtons
        }
    }

    private var progHowDetailText: String {
        let spec = store.mergedFpsLimitSpec()
        switch app.language {
        case .zhHans:
            return "1. 「最大帧速率」：NVMTL 驱动原生支持按程序名限速（NVMTL_FPS_LIMIT=\"\(spec)\" 这类格式），点「应用程序配置到驱动」即可对之后正常启动的该程序生效，无需从面板启动。\n2. 其余标绿圆点的驱动参数（在途深度、着色器缓存、线程数、呈现方式）：程序专属值在点「以此程序配置启动」时由面板注入该进程环境（带 NVMTL_PROCESS_ENV=1），并可通过驱动日志回执核验。\n3. 下方「40HX 专属渲染管线」与「指定程序负载实测」100% 在 40HX GPU 上执行并实时观测目标程序是否把负载交给 40HX。"
        case .en:
            return "1. Max Frame Rate: NVMTL natively supports per-program entries (NVMTL_FPS_LIMIT=\"\(spec)\"). Click Apply Program Profile to Driver so normal launches of that app honor it.\n2. Other green-dot driver knobs (in-flight depth, shader cache, threads, present): injected into the process environment via Launch with This Profile (NVMTL_PROCESS_ENV=1) and verified from the driver log receipt.\n3. The 40HX dedicated render pipeline and per-app load tests below run 100% on the 40HX GPU and observe whether target apps offload work to it."
        case .zhHant:
            return "1. 「最大幀速率」：NVMTL 驅動原生支援按程式名限速（NVMTL_FPS_LIMIT=\"\(spec)\"），點「套用程式設定到驅動」即可對之後正常啟動的該程式生效。\n2. 其餘標綠圓點驅動參數：程式專屬值在點「以此程式設定啟動」時由面板注入該處理程序環境（帶 NVMTL_PROCESS_ENV=1），並可透過驅動日誌回執核驗。\n3. 下方 40HX 專屬渲染管線與指定程式負載實測 100% 在 40HX GPU 上執行，並即時觀測目標程式是否把負載交給 40HX。"
        }
    }

    private var programSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 「程序设置即开启 40HX 独立渲染」醒目标注（合并原 40 系跨 GPU 渲染）
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: "bolt.horizontal.circle.fill").foregroundStyle(.green).font(.system(size: 18))
                    Text(app.t("progIndepTitle")).font(.system(size: 14, weight: .bold)).foregroundStyle(.green)
                    Text(app.t("expBadge")).font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(Color.orange.opacity(0.2))).foregroundStyle(.orange)
                    Spacer()
                }
                Text(app.t("progIndepBody")).font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.green.opacity(0.08)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.green.opacity(0.35), lineWidth: 1))

            HStack(spacing: 10) {
                Text(app.t("selectProg")).font(.system(size: 12, weight: .semibold))
                Menu {
                    if store.programs.isEmpty {
                        Text(app.t("noProg"))
                    } else {
                        ForEach(store.programs) { p in
                            Button(p.name) { store.selectedProgramId = p.id; store.save() }
                        }
                    }
                } label: {
                    HStack {
                        Text(currentProgramLabel).lineLimit(1)
                        Spacer()
                        Image(systemName: "chevron.down").font(.system(size: 9))
                    }
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .frame(width: 220)
                    .background(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.4)))
                }
                .menuStyle(.borderlessButton)
                .frame(width: 220)
                Button(app.t("addProg")) { store.addProgramPanel() }
                Button(app.t("removeProg")) { store.removeSelectedProgram() }.disabled(store.selectedProgramId == nil)
                Spacer()
            }

            if let pid = store.selectedProgramId, let p = store.programs.first(where: { $0.id == pid }) {
                Text(app.t("execNameLabel") + "\(p.execName)   ·   " + app.t("pathLabel") + "\(p.path)")
                    .font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
                    .textSelection(.enabled)

                SettingTable(
                    specs: ThreeDSettingsCatalog.specs,
                    selection: $selectedSpecId,
                    valueFor: { spec in store.programValues[pid]?[spec.id] ?? "跟随全局" },
                    onSelectOption: { spec, val in store.setProgram(pid, spec.id, val) },
                    isProgramMode: true,
                    globalValueFor: { id in store.globalValues[id] ?? "" }
                )

                VStack(alignment: .leading, spacing: 6) {
                    Text(app.t("progHowTitle")).font(.system(size: 11.5, weight: .semibold))
                    Text(progHowDetailText)
                        .font(.system(size: 10.5)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 10) {
                        Button(app.t("applyProgConf")) {
                            Task { await store.applyAllToDriver() }
                        }
                        Button(app.t("launchWithProfile")) {
                            store.launchResult = store.launchProgramWithProfile(pid)
                            showProgramResult = true
                        }
                        .buttonStyle(.borderedProminent).tint(.green)
                        Button(app.t("syncTo40List")) {
                            vm.addRenderProgramEntry(name: p.name, path: p.path)
                            store.launchResult = "✅ 已将「\(p.name)」同步到下方 40HX 负载实测列表（若原已在列表则不重复添加）。"
                            showProgramResult = true
                        }
                        Button(app.t("readReceipt")) {
                            store.launchResult = store.readProgramDriverReceipt()
                            showProgramResult = true
                        }
                    }
                    if showProgramResult && !store.launchResult.isEmpty {
                        Text(store.launchResult).font(.system(size: 10.5, design: .monospaced))
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .textBackgroundColor)))
                    }
                }
            } else {
                Text(app.t("emptyProgHint"))
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                    .padding(.vertical, 10)
            }

            Divider().padding(.vertical, 6)

            // 原「40 系跨 GPU 渲染」完整功能并入程序设置
            Render40PanelView(vm: vm, embedded: true)
        }
    }

    private var verifyButtons: some View {
        HStack(spacing: 10) {
            Button(app.t("verifyBtn1")) {
                Task { await store.runVerification(fromDriverConf: false) }
            }
            Button(app.t("verifyBtn2")) {
                Task { await store.runVerification(fromDriverConf: true) }
            }
            Button(app.t("verifyBtn3")) {
                Task { await store.verifyPowerBoostEffect() }
            }
            if store.verifying || store.applying { ProgressView().controlSize(.small) }
        }
        .disabled(store.verifying || store.applying)
    }

    private var verificationPanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(app.t("verifyTitle")).font(.system(size: 12, weight: .semibold))
                Spacer()
                Button(app.t("clear")) { store.verifyOutput = "" }.buttonStyle(.plain).font(.system(size: 10.5)).foregroundStyle(.secondary)
            }
            if store.verifyOutput.isEmpty {
                Text(app.t("verifyIdleHint"))
                    .font(.system(size: 10.5)).foregroundStyle(.secondary)
            } else {
                ScrollView {
                    Text(store.verifyOutput).font(.system(size: 10.5, design: .monospaced)).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: 110, maxHeight: 210)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .textBackgroundColor)))
            }
        }
    }
}

// MARK: - 页 2：通过预览调整图像设置

struct ImagePreviewSettingsView: View {
    @ObservedObject var store: ThreeDSettingsStore
    @ObservedObject private var app = AppSettings.shared
    var onGoAdvanced: () -> Void

    @StateObject private var live = LivePreviewState()
    @State private var mode = 2   // 0=由应用决定 1=高级3D图像设置 2=我的优先选择
    @State private var slider: Double = 0.32
    @State private var note = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                NvcpHeaderBar(title: app.t("previewPageTitle")) {
                    mode = 0; slider = 0.32
                    applyMappingToPreview(syncStore: false)
                    note = "已恢复默认（由 3D 应用程序决定）。"
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text(app.t("previewIntro"))
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(alignment: .top, spacing: 18) {
                        // 左：性能/质量 缩略预览
                        VStack(alignment: .leading, spacing: 10) {
                            thumbCard(title: app.t("perfThumb"), img: live.perfThumb)
                            thumbCard(title: app.t("qualThumb"), img: live.qualThumb)
                            Button(app.t("refreshThumbs")) { live.renderThumbnails() }
                                .font(.system(size: 10))
                        }
                        .frame(width: 156)

                        // 右：大预览 + 单选
                        VStack(alignment: .leading, spacing: 8) {
                            Text(app.t("previewLabel")).font(.system(size: 11.5, weight: .semibold))
                            ZStack(alignment: .bottomLeading) {
                                PreviewMetalView(controller: live)
                                    .frame(height: 280)
                                HStack(spacing: 10) {
                                    Text(String(format: "实时 FPS: %.1f", live.measuredFPS))
                                        .foregroundStyle(.green)
                                    Text(live.drawInfo).foregroundStyle(.white)
                                    Spacer()
                                    Text(live.deviceName.contains("40HX") ? app.t("renderingOn40") : "Device: \(live.deviceName)")
                                        .foregroundStyle(live.deviceName.contains("40HX") ? Color.green : Color.orange)
                                }
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Color.black.opacity(0.55))
                            }
                            .overlay(Rectangle().stroke(Color.gray.opacity(0.45), lineWidth: 1))

                            HStack(spacing: 10) {
                                Spacer()
                                Button(live.paused ? app.t("resume") : app.t("pause")) {
                                    live.paused.toggle()
                                }
                                .frame(width: 80)
                            }

                            HStack(alignment: .top, spacing: 12) {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(app.t("whatDoINeed")).font(.system(size: 11.5, weight: .semibold))
                                    Text(app.t("sliderHelp"))
                                        .font(.system(size: 10)).foregroundStyle(.secondary)
                                }
                                .frame(width: 175, alignment: .leading)

                                VStack(alignment: .leading, spacing: 8) {
                                    radioRow(0, text: app.t("radioApp"))
                                    HStack(spacing: 8) {
                                        radioRow(1, text: app.t("radioAdv"))
                                        Button(app.t("viaAdvanced")) { onGoAdvanced() }
                                            .buttonStyle(.plain).font(.system(size: 10.5, weight: .medium))
                                            .foregroundStyle(Color.accentColor)
                                    }
                                    VStack(alignment: .leading, spacing: 4) {
                                        radioRow(2, text: app.t("radioPref"))
                                        VStack(spacing: 2) {
                                            HStack(spacing: 8) {
                                                Text(app.t("perf")).font(.system(size: 10.5))
                                                Slider(value: $slider, in: 0...1) { editing in
                                                    if !editing { applyMappingToPreview(syncStore: false) }
                                                }
                                                Text(app.t("quality")).font(.system(size: 10.5))
                                            }
                                            Text(sliderLabel)
                                                .font(.system(size: 10.5, weight: .semibold))
                                                .foregroundStyle(.secondary)
                                        }
                                        .padding(.leading, 22)
                                        .disabled(mode != 2)
                                        .opacity(mode == 2 ? 1.0 : 0.45)
                                    }
                                }
                            }
                            .padding(.top, 4)

                            HStack(spacing: 10) {
                                Button(app.t("apply")) {
                                    applyMappingToPreview(syncStore: true)
                                    note = "已把当前预览选择同步到全局 3D 设置档案（平滑处理、各向异性、纹理过滤质量等）并保存。若要让驱动级项对新进程全局生效，可点右侧「写入驱动配置」。"
                                }
                                .keyboardShortcut(.defaultAction)
                                Button(app.t("writeDriverAdmin")) {
                                    applyMappingToPreview(syncStore: true)
                                    Task { await store.applyAllToDriver() }
                                    note = store.applyStatus
                                }
                                Spacer()
                            }
                            .padding(.top, 2)

                            if !note.isEmpty {
                                Text(note).font(.system(size: 10.5)).foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }

                    Divider().padding(.vertical, 4)
                    previewExplanation
                }
                .padding(16)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            if live.perfThumb == nil { live.renderThumbnails() }
            applyMappingToPreview(syncStore: false)
        }
        .onChange(of: mode) { _, _ in applyMappingToPreview(syncStore: false) }
        .onChange(of: slider) { _, _ in applyMappingToPreview(syncStore: false) }
        .onChange(of: store.globalValues) { _, _ in
            if mode == 1 { applyMappingToPreview(syncStore: false) }
        }
    }

    private var sliderLabel: String {
        if slider < 0.25 { return app.t("perf") }
        if slider < 0.45 { return app.t("prefPerf") }
        if slider < 0.62 { return app.t("balanced") }
        if slider < 0.85 { return app.t("prefQual") }
        return app.t("quality")
    }

    private func thumbCard(title: String, img: NSImage?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 11))
            if let img = img {
                Image(nsImage: img).resizable().aspectRatio(contentMode: .fit)
                    .frame(height: 72)
                    .overlay(Rectangle().stroke(Color.gray.opacity(0.35), lineWidth: 1))
            } else {
                RoundedRectangle(cornerRadius: 3).fill(Color.gray.opacity(0.2)).frame(height: 72)
                    .overlay(Text("渲染中…").font(.system(size: 10)).foregroundStyle(.secondary))
            }
        }
    }

    private func radioRow(_ m: Int, text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: mode == m ? "largecircle.fill.circle" : "circle")
                .font(.system(size: 13))
                .foregroundStyle(mode == m ? Color.accentColor : Color.secondary)
            Text(text).font(.system(size: 11.5))
        }
        .contentShape(Rectangle())
        .onTapGesture { mode = m }
    }

    private var previewExplanation: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("说明：").font(.system(size: 12, weight: .semibold))
            Text("预览器是一个真实的 Metal 渲染器，渲染设备被强制指定为 CMP 40HX（NVMTL over NVK），而不是默认核显；画面左下角与右上角显示实时 FPS 和设备名。MSAA 倍率（1x–8x）、AlphaToCoverage、地面纹理的各向异性与 mip 过滤模式、Gamma 校正与锐度均直接作用于这里的渲染参数，因此移动滑块或切换模式时预览画面会立刻改变。")
                .font(.system(size: 11)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("典型的使用情形：")
                .font(.system(size: 11.5, weight: .semibold)).padding(.top, 2)
            Text("• 提高画面质量可以显著改善边缘平滑与远景纹理清晰度，代价是性能下降、GPU 功耗升高。\n• 高级设置中不支持 macOS 驱动级强制覆盖的选项（如 MFAA）只保留在档案里，不会假称已在全局生效。")
                .font(.system(size: 10.5)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .textBackgroundColor).opacity(0.6)))
    }

    // MARK: 预览参数映射

    private func applyMappingToPreview(syncStore: Bool) {
        var p = PreviewParams()
        switch mode {
        case 0:
            // 由 3D 应用程序决定：无强制 MSAA，基础采样
            p.sampleCount = 1; p.aniso = 1; p.trilinear = true; p.nearestFilter = false
            p.alphaToCoverage = false; p.gammaCorrect = true; p.sharpen = 0; p.vsync = false
        case 1:
            // 高级 3D 图像设置：读取管理 3D 设置页的全局值
            let g = store.globalValues
            let aaMode = g["aaMode"] ?? "应用程序控制"
            if aaMode == "应用程序控制" {
                p.sampleCount = 1
            } else {
                p.sampleCount = Int((g["aaSamples"] ?? "8x").prefix { $0.isNumber }) ?? 8
                if aaMode == "提高应用程序设置" { p.sampleCount = min(p.sampleCount, 4) }
            }
            let a = g["aniso"] ?? "应用程序控制"
            p.aniso = a == "应用程序控制" ? 1 : (Int(a.prefix { $0.isNumber }) ?? 4)
            p.trilinear = (g["texTrilinear"] ?? "开") == "开"
            p.nearestFilter = (g["texQuality"] ?? "") == "高性能"
            let aq = g["texQuality"] ?? "质量"
            if aq == "高质量" { p.aniso = max(p.aniso, 16) }
            else if aq == "质量" { p.aniso = max(p.aniso, 4) }
            p.alphaToCoverage = (g["aaTransparency"] ?? "关") != "关"
            p.gammaCorrect = (g["aaGamma"] ?? "开") == "开"
            p.sharpen = (g["sharpen"] ?? "关") == "锐化" ? 0.6 : 0.0
            p.vsync = (g["vsync"] ?? "关") == "开"
        default:
            // 我的优先选择：性能 ↔ 质量 连续映射
            let s = slider
            p.sampleCount = s < 0.25 ? 1 : (s < 0.48 ? 2 : (s < 0.78 ? 4 : 8))
            p.aniso = s < 0.2 ? 1 : (s < 0.4 ? 2 : (s < 0.65 ? 4 : (s < 0.88 ? 8 : 16)))
            p.nearestFilter = s < 0.22
            p.trilinear = s >= 0.3
            p.alphaToCoverage = s >= 0.6
            p.gammaCorrect = s >= 0.15
            p.sharpen = s < 0.3 ? 0.5 : 0.0
            p.vsync = false
        }
        live.params = p
        if syncStore {
            store.setGlobal("aaSamples", "\(p.sampleCount)x")
            store.setGlobal("aaMode", p.sampleCount > 1 ? "替换所有应用程序设置" : "应用程序控制")
            store.setGlobal("aniso", "\(p.aniso)x")
            store.setGlobal("texTrilinear", p.trilinear ? "开" : "关")
            store.setGlobal("texQuality", p.nearestFilter ? "高性能" : (p.aniso >= 16 ? "高质量" : (p.aniso >= 4 ? "质量" : "性能")))
            store.setGlobal("aaTransparency", p.alphaToCoverage ? "\(p.sampleCount)x" : "关")
            store.setGlobal("aaGamma", p.gammaCorrect ? "开" : "关")
            store.setGlobal("sharpen", p.sharpen > 0.01 ? "锐化" : "关")
            store.setGlobal("vsync", p.vsync ? "开" : "关")
            store.save()
        }
    }
}


    enum ThreeDScopeBadge {
    static func text(_ scope: SettingScope, _ lang: AppLanguage) -> String {
        if lang == .zhHans {
            switch scope {
            case .nvmtlConf: return "● 驱动级全局生效（写入 nvrm610.conf 用户块，对新启动的 NVMTL 进程生效）"
            case .nvmtlConfFps: return "● 驱动级帧率限制（NVMTL_FPS_LIMIT 原生支持全局值及「程序名=帧率」按程序项，新启动进程生效）"
            case .powerBoost: return "● RM 硬件级升频保持（NV2080_CTRL_PERF_BOOST，已真机验证 status=0x0；通过管理员守护生效）"
            case .metalGlobal: return "● Metal 全局覆盖层（libcmp40hx3d.dylib 注入拦截：打开总开关并应用后，对之后启动的 Metal 应用生效）"
            case .previewOnly: return "● 预览实时生效并保存档案（macOS 无对应的全局驱动强制覆盖键，本项直接作用于预览页画面）"
            case .profileOnly: return "● 仅保存档案（本驱动栈无对应全局覆盖键；请查看说明中的原因）"
            case .unsupported: return "● 本机不支持（macOS / 当前驱动栈无此功能，保留以对照 Windows 原界面）"
            }
        }
        let en: [String: String] = [
            "nvmtlConf": "● Driver-global (writes nvrm610.conf user block; applies to newly launched NVMTL processes)",
            "nvmtlConfFps": "● Driver FPS limit (NVMTL_FPS_LIMIT supports global and prog=fps entries; new processes)",
            "powerBoost": "● RM hardware boost hold (NV2080_CTRL_PERF_BOOST verified status=0x0 via root daemon)",
            "metalGlobal": "● Metal global override layer (libcmp40hx3d.dylib injection; applies to newly launched Metal apps after the toggle is on and Apply is pressed)",
            "previewOnly": "● Live in 3D Preview & saved in profile (no global macOS driver override for this knob)",
            "profileOnly": "● Stored in profile only (no global override in this driver stack; see description)",
            "unsupported": "● Unsupported on this Mac / driver stack (kept for parity with Windows layout)"
        ]
        let tc: [String: String] = [
            "nvmtlConf": "● 驅動級全域生效（寫入 nvrm610.conf 使用者區塊，對新啟動的 NVMTL 處理程序生效）",
            "nvmtlConfFps": "● 驅動級幀率限制（NVMTL_FPS_LIMIT 原生支援全域值與「程式名=幀率」項）",
            "powerBoost": "● RM 硬體級升頻保持（NV2080_CTRL_PERF_BOOST 已驗證 status=0x0，由管理員守護生效）",
            "metalGlobal": "● Metal 全域覆蓋層（libcmp40hx3d.dylib 注入攔截：開啟總開關並套用後，對之後啟動的 Metal 應用生效）",
            "previewOnly": "● 預覽即時生效並儲存檔案（macOS 無對應全域驅動強制鍵，直接作用於預覽畫面）",
            "profileOnly": "● 僅儲存檔案（本驅動堆疊無對應全域覆寫鍵；詳見說明）",
            "unsupported": "● 本機不支援（macOS / 目前驅動堆疊無此功能，保留以對照 Windows 介面）"
        ]
        let key = scopeKey(scope)
        return (lang == .en ? en : tc)[key] ?? ""
    }

    private static func scopeKey(_ s: SettingScope) -> String {
        switch s {
        case .nvmtlConf: return "nvmtlConf"
        case .nvmtlConfFps: return "nvmtlConfFps"
        case .powerBoost: return "powerBoost"
        case .metalGlobal: return "metalGlobal"
        case .previewOnly: return "previewOnly"
        case .profileOnly: return "profileOnly"
        case .unsupported: return "unsupported"
        }
    }
}
