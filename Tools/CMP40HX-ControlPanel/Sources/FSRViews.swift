// FSRViews.swift — 「FSR 超分」页（3D / 计算设置分组）
// AMD FidelityFX Super Resolution 空间超分（EASU+RCAS）Metal 移植的实时预览与说明；
// FSR 4（最新版）为 AMD RDNA4 专属、本机 NVIDIA 不可用，如实标注；FSR 2/3 时域管线官方无 Metal 移植。

import SwiftUI
import MetalKit

// MARK: - 三语文案

enum FSRL10n {
    static func t(_ key: String, _ lang: AppLanguage) -> String {
        let zh = [
            "title": "FSR 超分（FidelityFX Super Resolution）",
            "capsTitle": "能力与适用性（真机/上游事实）",
            "fsr4": "FSR 4（最新版）",
            "fsr4Text": "AMD RDNA4 独占硬件路径（ML 机内模型），NVIDIA GPU 与本机驱动栈不可用——本页不提供假开关。",
            "fsr23": "FSR 2 / FSR 3 / FSR 3.1",
            "fsr23Text": "时域管线官方仅提供 HLSL/GPU 原生集成，无 Metal 移植；NVMTL 上无法以 Apple 框架运行，本页不伪造。",
            "fsr1": "FSR 空间超分（EASU + RCAS，FSR 1.x 算法）",
            "fsr1Text": "依 AMD GPUOpen FidelityFX-FSR（MIT）ffx_fsr1.h 移植为 Metal Shading Language：EASU 边缘自适应空间上采样（12 tap 各向异性 lanczos 近似）+ RCAS 鲁棒对比度自适应锐化（含降噪权重）。本机 40HX 真实可运行。",
            "modeNative": "原生 1920×1080",
            "modeLow": "低分辨率直出",
            "modeFsr": "FSR 空间超分",
            "preview": "实时预览（960×540 → 1920×1080）",
            "sharpness": "RCAS 锐度（0=最强，越大越柔）",
            "selfTest": "离屏自测",
            "selfTestHint": "渲染 12 帧并回读像素统计（真实 GPU 输出）",
            "note": "上采样在帧末 tonemapping 后、UI 合成前应用效果最佳；输入需 [0,1] 范围的 sRGB 类显示曲线。FSR 空间超分是纯单帧算法（不使用运动矢量/历史帧），运动画面锐度与时域方案（MetalFX Temporal / FSR 2+）机制不同。",
        ]
        let en = [
            "title": "FSR Upscaling (FidelityFX Super Resolution)",
            "capsTitle": "Capability & applicability (real machine / upstream facts)",
            "fsr4": "FSR 4 (latest)",
            "fsr4Text": "AMD RDNA4-exclusive on-device ML path; unavailable on NVIDIA GPUs and this driver stack — no fake toggles here.",
            "fsr23": "FSR 2 / FSR 3 / FSR 3.1",
            "fsr23Text": "The temporal pipeline ships only as HLSL/native GPU integration with no official Metal port; it cannot run via Apple frameworks on NVMTL, so it is not faked here.",
            "fsr1": "FSR spatial upscaling (EASU + RCAS, FSR 1.x algorithm)",
            "fsr1Text": "Ported to Metal Shading Language from AMD GPUOpen FidelityFX-FSR (MIT) ffx_fsr1.h: EASU edge-adaptive spatial upsampling (12-tap anisotropic lanczos approximation) + RCAS robust contrast-adaptive sharpening (with denoise weighting). Runs for real on this 40HX.",
            "modeNative": "Native 1920×1080",
            "modeLow": "Low-res direct",
            "modeFsr": "FSR spatial upscale",
            "preview": "Live preview (960×540 → 1920×1080)",
            "sharpness": "RCAS sharpness (0 = strongest, higher = softer)",
            "selfTest": "Offscreen self-test",
            "selfTestHint": "renders 12 frames and reads back pixel stats (real GPU output)",
            "note": "Apply upscaling after tonemapping and before UI compositing for best results; input must be [0,1] sRGB-like display curve. FSR spatial upscaling is a pure single-frame algorithm (no motion vectors/history), so its motion behavior differs from temporal solutions (MetalFX Temporal / FSR 2+).",
        ]
        let tc = [
            "title": "FSR 超分（FidelityFX Super Resolution）",
            "capsTitle": "能力與適用性（真機/上游事實）",
            "fsr4": "FSR 4（最新版）",
            "fsr4Text": "AMD RDNA4 獨佔硬體路徑（ML 機內模型），NVIDIA GPU 與本機驅動堆疊不可用——本頁不提供假開關。",
            "fsr23": "FSR 2 / FSR 3 / FSR 3.1",
            "fsr23Text": "時域管線官方僅提供 HLSL/GPU 原生整合，無 Metal 移植；NVMTL 上無法以 Apple 框架執行，本頁不偽造。",
            "fsr1": "FSR 空間超分（EASU + RCAS，FSR 1.x 演算法）",
            "fsr1Text": "依 AMD GPUOpen FidelityFX-FSR（MIT）ffx_fsr1.h 移植為 Metal Shading Language：EASU 邊緣自適應空間上取樣（12 tap 各向異性 lanczos 近似）+ RCAS 魯棒對比度自適應銳化（含降噪權重）。本機 40HX 真實可執行。",
            "modeNative": "原生 1920×1080",
            "modeLow": "低解析度直出",
            "modeFsr": "FSR 空間超分",
            "preview": "即時預覽（960×540 → 1920×1080）",
            "sharpness": "RCAS 銳度（0=最強，越大越柔）",
            "selfTest": "離屏自測",
            "selfTestHint": "渲染 12 幀並回讀像素統計（真實 GPU 輸出）",
            "note": "上取樣在幀末 tonemapping 後、UI 合成前應用效果最佳；輸入需 [0,1] 範圍的 sRGB 類顯示曲線。FSR 空間超分是純單幀演算法（不使用運動向量/歷史幀），運動畫面銳度與時域方案（MetalFX Temporal / FSR 2+）機制不同。",
        ]
        switch lang {
        case .zhHans: return zh[key] ?? key
        case .en: return en[key] ?? key
        case .zhHant: return tc[key] ?? key
        }
    }
}

// MARK: - MTKView 预览

struct FSRPreviewView: NSViewRepresentable {
    var mode: FSRPreviewMode
    var sharpness: Float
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
        if let dev {
            do {
                let live = try FSRRenderer(device: dev)
                let d = FSRDelegate(renderer: live)
                d.mode = mode
                d.sharpness = sharpness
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
        context.coordinator.delegate?.sharpness = sharpness
        context.coordinator.delegate?.onFPS = onFPS
    }

    final class Coordinator {
        var delegate: FSRDelegate?
    }

    final class FSRDelegate: NSObject, MTKViewDelegate {
        let renderer: FSRRenderer
        var mode: FSRPreviewMode = .fsr
        var sharpness: Float = 0.3
        var onFPS: (Double) -> Void = { _ in }

        init(renderer: FSRRenderer) { self.renderer = renderer }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        func draw(in view: MTKView) {
            renderer.draw(in: view, mode: mode, sharpness: sharpness)
            onFPS(renderer.latestFPS)
        }
    }
}

// MARK: - 页面

struct FSRSettingsView: View {
    @ObservedObject var app = AppSettings.shared
    @State private var mode: FSRPreviewMode = .fsr
    @State private var sharpness: Float = 0.3
    @State private var liveFPS: Double = 0
    @State private var liveError = ""
    @State private var selfTestText = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(FSRL10n.t("title", app.language)).font(.system(size: 17, weight: .bold))

                capsCard
                previewCard
                noteCard

                if !liveError.isEmpty {
                    Text(liveError).font(.system(size: 11)).foregroundStyle(.red)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var capsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(FSRL10n.t("capsTitle", app.language)).font(.system(size: 13, weight: .semibold))
            fsrRow(icon: "xmark.circle", color: .secondary, title: FSRL10n.t("fsr4", app.language), detail: FSRL10n.t("fsr4Text", app.language))
            fsrRow(icon: "xmark.circle", color: .secondary, title: FSRL10n.t("fsr23", app.language), detail: FSRL10n.t("fsr23Text", app.language))
            fsrRow(icon: "checkmark.circle.fill", color: .green, title: FSRL10n.t("fsr1", app.language), detail: FSRL10n.t("fsr1Text", app.language))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.secondary.opacity(0.18), lineWidth: 1))
    }

    private func fsrRow(icon: String, color: Color, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon).font(.system(size: 13)).foregroundStyle(color).padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 12, weight: .semibold))
                Text(detail).font(.system(size: 10.5)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(FSRL10n.t("preview", app.language)).font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("\(String(format: "%.0f", liveFPS)) FPS")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(liveFPS > 0 ? Color.green : Color.secondary)
            }
            Picker("", selection: $mode) {
                ForEach(FSRPreviewMode.allCases) { m in
                    Text(modeTitle(m)).tag(m)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            HStack {
                Text(FSRL10n.t("sharpness", app.language)).font(.system(size: 11.5))
                    .frame(width: 260, alignment: .leading)
                Slider(value: $sharpness, in: 0...1, step: 0.05)
                    .frame(maxWidth: 320)
                Text(String(format: "%.2f", sharpness))
                    .font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
            }
            .disabled(mode != .fsr)
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(Color.black)
                FSRPreviewView(mode: mode, sharpness: sharpness, onFPS: { fps in
                    if abs(fps - liveFPS) >= 1 || fps == 0 { liveFPS = fps }
                }, onError: { err in
                    liveError = err
                })
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .frame(height: 330)
            .frame(maxWidth: .infinity)
            HStack {
                Button {
                    selfTestText = FSRL10n.t("selfTestHint", app.language) + " …"
                    DispatchQueue.global(qos: .userInitiated).async {
                        let dev = MTLCopyAllDevices().first(where: { $0.name.contains("40HX") || $0.name.contains("NVIDIA") })
                        guard let dev, let r = try? FSRRenderer(device: dev).renderOffscreenTest(mode: .fsr, sharpness: sharpness, frames: 12) else {
                            DispatchQueue.main.async { selfTestText = "✗ 自测失败（40HX 设备/管线不可用）" }
                            return
                        }
                        DispatchQueue.main.async {
                            selfTestText = r.ok
                                ? String(format: "✅ 离屏自测通过：12 帧 completed，非黑像素 %.0f%%", r.nonBlackRatio * 100)
                                : "✗ 自测失败（command buffer 未完成）"
                        }
                    }
                } label: {
                    Label(FSRL10n.t("selfTest", app.language), systemImage: "checkmark.seal")
                }
                .buttonStyle(.bordered)
                Text(selfTestText).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.secondary.opacity(0.18), lineWidth: 1))
    }

    private func modeTitle(_ m: FSRPreviewMode) -> String {
        switch m {
        case .native: return FSRL10n.t("modeNative", app.language)
        case .low: return FSRL10n.t("modeLow", app.language)
        case .fsr: return FSRL10n.t("modeFsr", app.language)
        }
    }

    private var noteCard: some View {
        Text(FSRL10n.t("note", app.language))
            .font(.system(size: 10.5)).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.secondary.opacity(0.18), lineWidth: 1))
    }
}
