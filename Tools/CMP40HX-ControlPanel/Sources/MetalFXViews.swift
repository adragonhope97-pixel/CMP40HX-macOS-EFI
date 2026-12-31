// MetalFXViews.swift — CMP40HX 控制面板「MetalFX 超分」页
// 能力探测卡片 + 实时预览（40HX 渲染 → MetalFX → MTKView）+ 基准（FPS / GPU ms / PSNR / RUSD 遥测）+ PNG 证据导出。

import SwiftUI
import AppKit
import Metal
import MetalKit

@MainActor
final class MetalFXViewModel: ObservableObject {
    @Published var caps = MetalFXCapabilities()
    @Published var probed = false
    @Published var mode: MetalFXPreviewMode = .spatial
    @Published var liveFPS: Double = 0
    @Published var liveError: String = ""
    @Published var benchRunning = false
    @Published var benchProgress = ""
    @Published var report: MetalFXBenchmarkReport? = nil
    @Published var work: Double = 512

    private var benchQueue = DispatchQueue(label: "com.cmp40hx.metalfx.bench", qos: .userInitiated)

    func probe() {
        let c = MetalFXCapabilities.probe()
        caps = c
        probed = true
        if let e = c.error { liveError = e }
    }

    func runBenchmark() {
        guard !benchRunning else { return }
        guard let dev = MTLCopyAllDevices().first(where: { $0.name.contains("40HX") || $0.name.contains("NVIDIA") }) else {
            benchProgress = caps.error ?? "未找到 CMP 40HX Metal 设备"
            return
        }
        guard let runner = MetalFXBenchmarkRunner(device: dev) else { return }
        benchRunning = true
        benchProgress = "准备基准 …"
        let w = Int(work.rounded())
        benchQueue.async { [weak self] in
            runner.run(work: w, progress: { msg in
                DispatchQueue.main.async { self?.benchProgress = msg }
            }, completion: { rep in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    self.benchRunning = false
                    self.report = rep
                    self.benchProgress = rep.error ?? ""
                }
            })
        }
    }

    func openEvidenceDir() {
        let dir = MetalFXBenchmarkRunner.evidenceDirectory()
        NSWorkspace.shared.open(dir)
    }
}

// MARK: - MTKView 承载

final class MetalFXPreviewDelegate: NSObject, MTKViewDelegate {
    let renderer: MetalFXLiveRenderer
    var mode: MetalFXPreviewMode = .spatial
    var onFPS: ((Double) -> Void)?
    private var lastReport: CFAbsoluteTime = 0

    init(renderer: MetalFXLiveRenderer) { self.renderer = renderer }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        renderer.draw(in: view, mode: mode)
        let now = CFAbsoluteTimeGetCurrent()
        if now - lastReport >= 0.5 {
            lastReport = now
            let fps = renderer.latestFPS
            DispatchQueue.main.async { [weak self] in self?.onFPS?(fps) }
        }
    }
}

struct MetalFXPreviewView: NSViewRepresentable {
    var mode: MetalFXPreviewMode
    var onFPS: (Double) -> Void
    var onError: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> MTKView {
        let dev = MTLCopyAllDevices().first(where: { $0.name.contains("40HX") || $0.name.contains("NVIDIA") })
        let view = MTKView(frame: NSRect(x: 0, y: 0, width: 640, height: 360), device: dev)
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = true
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        view.preferredFramesPerSecond = 60
        view.enableSetNeedsDisplay = false
        view.isPaused = false
        if let dev = dev {
            do {
                let live = try MetalFXLiveRenderer(device: dev)
                let d = MetalFXPreviewDelegate(renderer: live)
                d.mode = mode
                d.onFPS = onFPS
                context.coordinator.delegate = d
                view.delegate = d
            } catch {
                DispatchQueue.main.async { onError("\(error.localizedDescription)") }
                view.isPaused = true
            }
        } else {
            DispatchQueue.main.async { onError("未找到 CMP 40HX Metal 设备（NVMTL）") }
            view.isPaused = true
        }
        return view
    }

    func updateNSView(_ nsView: MTKView, context: Context) {
        context.coordinator.delegate?.mode = mode
        context.coordinator.delegate?.onFPS = onFPS
    }

    final class Coordinator {
        var delegate: MetalFXPreviewDelegate?
    }
}

// MARK: - 主页面

struct MetalFXSettingsView: View {
    @ObservedObject var app: AppSettings
    @StateObject private var model = MetalFXViewModel()
    var liveEnabled: Bool = true

    private var lang: AppLanguage { app.language }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                headerCard
                capabilityCard
                previewCard
                benchmarkCard
                notesCard
            }
            .padding(16)
            .frame(maxWidth: 1180, alignment: .leading)
        }
        .onAppear { model.probe() }
    }

    // MARK: 头部

    private var headerCard: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "wand.and.stars")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.purple)
                .frame(width: 56, height: 56)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.purple.opacity(0.14)))
            VStack(alignment: .leading, spacing: 4) {
                Text(app.t("mfxTitle")).font(.system(size: 18, weight: .bold))
                Text(app.t("mfxSubtitle")).font(.system(size: 11.5)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if model.caps.spatial && model.caps.temporal {
                Label(app.t("mfxBadgeLive"), systemImage: "checkmark.seal.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.green)
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.green.opacity(0.12)))
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.secondary.opacity(0.18), lineWidth: 1))
    }

    // MARK: 能力

    private func capChip(_ title: String, _ ok: Bool, _ okText: String, _ noText: String) -> some View {
        capChipT(title, ok, okText, noText)
    }
    private func capChipT(_ title: String, _ ok: Bool, _ okText: String, _ noText: String, translatedText: String? = nil) -> some View {
        let translated = !ok && translatedText != nil
        return HStack(spacing: 8) {
            Image(systemName: ok ? "checkmark.circle.fill" : (translated ? "wand.and.stars" : "xmark.circle"))
                .foregroundStyle(ok ? Color.green : (translated ? Color.blue : Color.secondary))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12, weight: .semibold))
                Text(ok ? okText : (translated ? translatedText! : noText))
                    .font(.system(size: 10))
                    .foregroundStyle(ok ? .green : (translated ? Color.blue : .secondary))
            }
            Spacer()
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 9).fill(Color.secondary.opacity(ok ? 0.08 : 0.05)))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.secondary.opacity(0.15), lineWidth: 1))
    }

    private var capabilityCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(app.t("mfxCapsTitle")).font(.system(size: 13, weight: .semibold))
            HStack(spacing: 10) {
                capChipT(app.t("mfxSpatial"), model.caps.spatial, app.t("mfxSupported"), app.t("mfxUnsupported"))
                capChipT(app.t("mfxTemporal"), model.caps.temporal, app.t("mfxSupported"), app.t("mfxUnsupported"))
                capChipT(app.t("mfxFrameInterp"), model.caps.frameInterpolator, app.t("mfxSupported"), app.t("mfxUnsupported"), translatedText: app.t("mfxTranslated"))
                capChipT(app.t("mfxDenoised"), model.caps.denoised, app.t("mfxSupported"), app.t("mfxUnsupported"), translatedText: app.t("mfxTranslated"))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("\(app.t("mfxDevice")): \(model.caps.deviceName)")
                Text("\(app.t("mfxRegID")): \(model.caps.registryID)   ·   \(app.t("mfxTemporalScale")): \(String(format: "%.1f× – %.1f×", model.caps.minInputScale, model.caps.maxInputScale))")
                if let e = model.caps.error { Text("\(app.t("mfxLiveUnavailable"))\(e)").foregroundStyle(.red) }
            }
            .font(.system(size: 10.5, design: .monospaced))
            .foregroundStyle(.secondary)
            Text(app.t("mfxUnsupportedNote")).font(.system(size: 10.5)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.secondary.opacity(0.18), lineWidth: 1))
    }

    // MARK: 实时预览

    private func modeTitle(_ m: MetalFXPreviewMode) -> String {
        switch m {
        case .native: return app.t("mfxModeNative")
        case .low: return app.t("mfxModeLow")
        case .spatial: return app.t("mfxModeSpatial")
        case .temporal: return app.t("mfxModeTemporal")
        case .frameInterp: return app.t("mfxModeFrameInterp")
        case .denoised: return app.t("mfxModeDenoised")
        }
    }
    private func modeDesc(_ m: MetalFXPreviewMode) -> String {
        switch m {
        case .native: return app.t("mfxModeDescNative")
        case .low: return app.t("mfxModeDescLow")
        case .spatial: return app.t("mfxModeDescSpatial")
        case .temporal: return app.t("mfxModeDescTemporal")
        case .frameInterp: return app.t("mfxModeDescFrameInterp")
        case .denoised: return app.t("mfxModeDescDenoised")
        }
    }

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(app.t("mfxPreviewTitle")).font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("\(app.t("mfxLiveFPS")): \(String(format: "%.0f", model.liveFPS))")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(model.liveFPS > 0 ? Color.green : Color.secondary)
            }
            Picker("", selection: $model.mode) {
                ForEach(MetalFXPreviewMode.allCases) { m in
                    Text(modeTitle(m)).tag(m)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .disabled(!(model.caps.spatial || model.caps.temporal))

            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(Color.black)
                if liveEnabled && model.caps.error == nil && model.caps.spatial && model.caps.temporal {
                    MetalFXPreviewView(mode: model.mode, onFPS: { fps in
                        if abs(fps - model.liveFPS) >= 1 || fps == 0 { model.liveFPS = fps }
                    }, onError: { err in
                        model.liveError = err
                    })
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                } else {
                    VStack(spacing: 6) {
                        Image(systemName: "wand.and.stars").font(.system(size: 26)).foregroundStyle(.secondary)
                        Text(model.liveError.isEmpty ? app.t("mfxPreviewOff") : "\(app.t("mfxLiveUnavailable"))\(model.liveError)")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
            }
            .frame(height: 330)
            .frame(maxWidth: .infinity)

            Text(modeDesc(model.mode)).font(.system(size: 11)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.secondary.opacity(0.18), lineWidth: 1))
    }

    // MARK: 基准

    private func fmtFPS(_ v: Double) -> String { String(format: "%.1f", v) }

    private var benchmarkCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(app.t("mfxBenchTitle")).font(.system(size: 13, weight: .semibold))

            HStack(spacing: 10) {
                Text("\(app.t("mfxWorkLabel")): \(Int(model.work))")
                    .font(.system(size: 11.5, design: .monospaced))
                    .frame(width: 250, alignment: .leading)
                Slider(value: $model.work, in: 0...1024, step: 64)
                    .frame(maxWidth: 320)
                    .disabled(model.benchRunning)
            }
            Text(app.t("mfxWorkHint")).font(.system(size: 10.5)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Button {
                    model.runBenchmark()
                } label: {
                    Label(model.benchRunning ? app.t("mfxBenchRunning") : app.t("mfxRunBench"), systemImage: "speedometer")
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.benchRunning || model.caps.error != nil)
                if model.benchRunning { ProgressView().controlSize(.small) }
                if !model.benchProgress.isEmpty {
                    Text(model.benchProgress).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
            }

            if let rep = model.report {
                if let err = rep.error {
                    Text(err).font(.system(size: 11.5)).foregroundStyle(.red)
                } else {
                    benchTable(rep)
                    telemetryLine(rep)
                    HStack(spacing: 12) {
                        Button {
                            model.openEvidenceDir()
                        } label: {
                            Label(app.t("mfxOpenEvidence"), systemImage: "folder")
                        }
                        Text(app.t("mfxEvidenceHint")).font(.system(size: 10)).foregroundStyle(.secondary)
                    }
                }
            } else if !model.benchRunning {
                Text(app.t("mfxBenchIdle")).font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.secondary.opacity(0.18), lineWidth: 1))
    }

    private func rowTitle(_ key: String) -> String {
        switch key {
        case "native": return app.t("mfxRowNative")
        case "low": return app.t("mfxRowLow")
        case "spatial": return app.t("mfxRowSpatial")
        case "temporal": return app.t("mfxRowTemporal")
        default: return key
        }
    }

    private func benchTable(_ rep: MetalFXBenchmarkReport) -> some View {
        let nativeFPS = rep.rows.first(where: { $0.key == "native" })?.fps ?? 0
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(app.t("mfxColMode")).frame(maxWidth: .infinity, alignment: .leading)
                Text(app.t("mfxColFPS")).frame(width: 92, alignment: .trailing)
                Text(app.t("mfxColGPU")).frame(width: 96, alignment: .trailing)
                Text(app.t("mfxColRatio")).frame(width: 82, alignment: .trailing)
                Text(app.t("mfxColPSNR")).frame(width: 92, alignment: .trailing)
            }
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.vertical, 5)
            Divider()
            ForEach(rep.rows) { r in
                HStack(spacing: 8) {
                    Text(rowTitle(r.key)).font(.system(size: 11.5))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(fmtFPS(r.fps)).font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(r.key == "native" ? Color.primary : (r.fps >= nativeFPS ? Color.green : Color.orange))
                        .frame(width: 92, alignment: .trailing)
                    Text(String(format: "%.2f", r.gpuMs)).font(.system(size: 11.5, design: .monospaced))
                        .frame(width: 96, alignment: .trailing)
                    Text(nativeFPS > 0 ? String(format: "%.2f×", r.fps / nativeFPS) : "—")
                        .font(.system(size: 11.5, design: .monospaced))
                        .frame(width: 82, alignment: .trailing)
                    Text(r.psnr.map { String(format: "%.2f dB", $0) } ?? "—")
                        .font(.system(size: 11.5, design: .monospaced))
                        .frame(width: 92, alignment: .trailing)
                }
                .padding(.vertical, 4)
                Divider().opacity(0.5)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 9).fill(Color.secondary.opacity(0.06)))
    }

    private func telemetryLine(_ rep: MetalFXBenchmarkReport) -> some View {
        let sp = rep.rows.first(where: { $0.key == "spatial" })
        let tm = rep.rows.first(where: { $0.key == "temporal" })
        return VStack(alignment: .leading, spacing: 2) {
            if let s = sp, let t = tm {
                Text("\(app.t("mfxTelemetryLine")) — Spatial: \(String(format: "P_avg %.1fW / P_max %.1fW · util max %d%% · clk max %.0fMHz · %.0f°C", s.powerAvg, s.powerMax, s.utilMax, s.clkMax, s.tempMax))")
                Text("Temporal: \(String(format: "P_avg %.1fW / P_max %.1fW · util max %d%% · clk max %.0fMHz · %.0f°C", t.powerAvg, t.powerMax, t.utilMax, t.clkMax, t.tempMax))")
            }
            Text(app.t("mfxPsnrLabel"))
        }
        .font(.system(size: 10.5, design: .monospaced))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var notesCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(app.t("mfxNotesTitle")).font(.system(size: 12.5, weight: .semibold))
            Text(app.t("mfxSummary")).font(.system(size: 11, weight: .medium)).foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Text(app.t("mfxNotesBody")).font(.system(size: 11)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.secondary.opacity(0.18), lineWidth: 1))
    }
}
