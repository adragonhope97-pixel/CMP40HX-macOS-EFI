// FanRenderTabs.swift — 温度与风扇页 + 40HX 专属渲染页 UI

import SwiftUI
import AppKit
import QuartzCore

// MARK: - Metal CAMetalLayer 承载视图（device = 核显，内容来自 40HX IOSurface）

final class CrossGPUMetalHostView: NSView {
    let renderer: CrossGPURenderer

    init(renderer: CrossGPURenderer, frame: NSRect) {
        self.renderer = renderer
        super.init(frame: frame)
        self.wantsLayer = true
        self.layerContentsRedrawPolicy = .never
    }
    required init?(coder: NSCoder) { return nil }

    override func makeBackingLayer() -> CALayer {
        return renderer.layer
    }

    override func layout() {
        super.layout()
        let b = convertToBacking(bounds).size
        if b.width > 1 && b.height > 1 { renderer.layer.drawableSize = b }
        renderer.layer.frame = bounds
    }
}

struct CrossGPURenderPreview: NSViewRepresentable {
    let renderer: CrossGPURenderer
    let running: Bool

    func makeNSView(context: Context) -> CrossGPUMetalHostView {
        CrossGPUMetalHostView(renderer: renderer, frame: NSRect(x: 0, y: 0, width: 640, height: 360))
    }
    func updateNSView(_ nsView: CrossGPUMetalHostView, context: Context) {
        if running { renderer.start() } else { renderer.stop() }
    }
}

// MARK: - 温度曲线图（最近 120 秒）

struct TempSparkline: View {
    let values: [Double]

    var body: some View {
        GeometryReader { geo in
            let minV = min(20.0, (values.min() ?? 30) - 2)
            let maxV = max(80.0, (values.max() ?? 60) + 5)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.18))
                Path { p in
                    for temp in [40, 60, 80] {
                        let y = geo.size.height * CGFloat(1 - (Double(temp) - minV) / (maxV - minV))
                        p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: geo.size.width, y: y))
                    }
                }
                .stroke(Color.secondary.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                if values.count >= 2 {
                    Path { p in
                        for (i, v) in values.enumerated() {
                            let x = geo.size.width * CGFloat(i) / CGFloat(max(1, values.count - 1))
                            let y = geo.size.height * CGFloat(1 - (v - minV) / (maxV - minV))
                            if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                        }
                    }
                    .stroke(Color.orange, lineWidth: 2)
                }
                HStack {
                    Text("温度曲线（60–80°C 参考线）").font(.system(size: 10)).foregroundStyle(.secondary)
                    Spacer()
                    Text(values.count >= 2 ? String(format: "当前 %.0f°C · 区间 %.0f–%.0f°C", values.last ?? 0, values.min() ?? 0, values.max() ?? 0) : "采样中…")
                        .font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
                }
                .padding(6)
                VStack {
                    Spacer()
                    Text("120 秒窗口").font(.system(size: 9)).foregroundStyle(.tertiary).padding(6)
                }
            }
        }
        .frame(height: 92)
    }
}

// MARK: - Tab 4 & Tab 5

extension ContentView {
    // MARK: Tab 4 — 温度与风扇

    var tempFanTab: some View {
        let t = vm.thermal
        let tempColor: Color = !t.tempOk ? .secondary : (t.tempC >= 80 ? .red : (t.tempC >= 60 ? .orange : .green))
        let fanManualByDaemon = vm.fanDaemonState.manualActive

        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    MetricCard(title: "GPU 实时温度", value: t.tempOk ? "\(t.tempC) °C" : "不可用",
                               detail: "THERMAL_SYSTEM_EXECUTE_V2 实时读回", accent: tempColor)
                    MetricCard(title: "风扇实时转速", value: t.fanOk ? "\(t.rpm) RPM" : "不可用",
                               detail: "量程 \(t.rpmMin)–\(t.rpmMax) RPM · 目标 level \(t.levelTgt)%", accent: .primary)
                    MetricCard(title: "风扇等级 / 电气 PWM", value: t.fanOk ? "\(t.levelCur)% / \(t.pwmCur)%" : "—",
                               detail: "PWM 请求 \(t.pwmReq)% · 下限 \(t.pwmMin)% 上限 \(t.pwmMax)%", accent: .blue)
                    MetricCard(title: "40HX GPU 利用率", value: "\(t.gpuUtil)%",
                               detail: "IOAccelerator Device Utilization %", accent: t.gpuUtil > 10 ? .green : .secondary)
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("手动风扇转速控制").font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Text(vm.fanDaemonState.stateLabel)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(fanManualByDaemon ? Color.orange : Color.green)
                    }
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("目标风扇等级").font(.system(size: 11)).foregroundStyle(.secondary)
                                Text("\(Int(vm.fanSliderPct))%").font(.system(size: 16, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.blue)
                            }
                            Slider(value: $vm.fanSliderPct, in: Double(max(0, t.pwmMin))...100, step: 1,
                                   onEditingChanged: { editing in
                                       if !editing { vm.applyFanPercent(Int(vm.fanSliderPct)) }
                                   })
                            .disabled(vm.fanBusy)
                            Text("下限 \(t.pwmMin)%（硬件最小转速） · 松手立即下发（手动模式开启后调转速不再弹管理员密码）")
                                .font(.system(size: 10)).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)

                        Divider().frame(height: 64)

                        VStack(alignment: .leading, spacing: 4) {
                            Text("温度保护阈值：\(Int(vm.fanTempLimit))°C")
                                .font(.system(size: 11, weight: .medium)).foregroundStyle(.orange)
                            Slider(value: $vm.fanTempLimit, in: 70...92, step: 1)
                            Text("GPU 温度达到此阈值，守护自动恢复默认风扇曲线")
                                .font(.system(size: 10)).foregroundStyle(.secondary)
                        }
                        .frame(width: 260)
                    }

                    HStack(spacing: 10) {
                        if !fanManualByDaemon {
                            Button {
                                vm.startManualFan(pct: Int(vm.fanSliderPct))
                            } label: { Label(vm.fanBusy ? "处理中…" : "开启手动控制…", systemImage: "hand.raised.fill") }
                                .buttonStyle(.borderedProminent)
                                .disabled(vm.fanBusy)
                        } else {
                            Button {
                                vm.applyFanPercent(Int(vm.fanSliderPct))
                            } label: { Label("应用 \(Int(vm.fanSliderPct))%", systemImage: "checkmark.circle") }
                                .buttonStyle(.borderedProminent)
                            Button {
                                vm.restoreFanAuto()
                            } label: { Label("恢复自动默认", systemImage: "arrow.uturn.backward.circle") }
                                .tint(.green)
                        }
                        Button {
                            vm.restoreFanAuto()
                        } label: { Label("恢复自动曲线", systemImage: "fanblades") }
                            .disabled(!vm.isFanDaemonReachableForUI)
                        Button {
                            vm.stopFanDaemon()
                        } label: { Label("停止风扇守护", systemImage: "stop.circle") }
                            .disabled(!vm.fanDaemonState.present)
                    }

                    if !vm.fanStatusMsg.isEmpty {
                        Text(vm.fanStatusMsg)
                            .font(.system(size: 11)).foregroundStyle(.secondary).textSelection(.enabled)
                    }

                    HStack(spacing: 16) {
                        Label("手动 level 覆写：\(t.bLevelSim ? "开启 (\(t.levelSimPct)%)":"关闭")", systemImage: t.bLevelSim ? "hand.raised" : "gearshape")
                            .foregroundStyle(t.bLevelSim ? Color.orange : Color.secondary)
                        if t.bPwmSim { Label("PWM 覆写开启", systemImage: "exclamationmark.triangle") }
                        Label("MAX Fan 事件：\(t.bMax != 0 ? "触发中" : "未触发")", systemImage: "gauge.with.dots.needle.bottom.50percent")
                    }
                    .font(.system(size: 10.5))
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("自定义风扇曲线（温度 → 风扇等级 %）").font(.system(size: 13, weight: .semibold))
                        Spacer()
                        if fanManualByDaemon || vm.fanDaemonState.appliedMode == "curve" {
                            Text(vm.fanDaemonState.appliedMode == "curve" ? "曲线生效中" : "手动模式生效中")
                                .font(.system(size: 11, weight: .semibold)).foregroundStyle(.orange)
                        }
                    }
                    FanCurveEditorView(points: $vm.fanCurvePoints, interpStep: vm.fanCurveStep,
                                       currentTemp: vm.thermal.tempOk ? Double(vm.thermal.tempC) : 40)
                    HStack(spacing: 8) {
                        Text("插值：").font(.system(size: 11)).foregroundStyle(.secondary)
                        Picker("", selection: $vm.fanCurveStep) {
                            Text("线性插值").tag(false)
                            Text("阶梯模式").tag(true)
                        }.pickerStyle(.segmented).frame(width: 180)
                        Text("预设：").font(.system(size: 11)).foregroundStyle(.secondary)
                        ForEach(0..<FanCurvePreset.all.count, id: \.self) { i in
                            Button(FanCurvePreset.all[i].name) {
                                vm.fanCurvePoints = FanCurvePreset.all[i].points
                                Task { await vm.applyCustomFanCurve(points: vm.fanCurvePoints, interp: vm.fanCurveStep) }
                            }.font(.system(size: 10.5)).buttonStyle(.bordered)
                        }
                    }
                    HStack(spacing: 8) {
                        Button("应用这条风扇曲线（首次一次授权）") {
                            Task { await vm.applyCustomFanCurve(points: vm.fanCurvePoints, interp: vm.fanCurveStep) }
                        }.buttonStyle(.borderedProminent).tint(.orange).disabled(vm.fanBusy)
                        Button("恢复默认自动曲线") { vm.restoreFanAuto() }.buttonStyle(.bordered)
                    }
                    Text("曲线与「显卡主控面板」页共享同一套风扇守护；手动/曲线模式下 App 每 4 秒自动续租（22 秒租约），守护退出自动恢复默认。")
                        .font(.system(size: 10)).foregroundStyle(.secondary)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))

                TempSparkline(values: vm.tempHistory)

                VStack(alignment: .leading, spacing: 5) {
                    Label("安全机制（为什么风扇不会卡在手动高转速下不来）", systemImage: "shield.checkered")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text("1. 风扇写入需 root：非 root 调 SET_CONTROL 实测返回 0x1b（权限不足），因此通过 helper fanmon 常驻守护执行（仅首次启动一次管理员授权）。\n2. 温度上限保护：守护每 200ms 独立读取 GPU 温度，达到阈值立即恢复 VBIOS 默认自动曲线（实测从手动 ~1750 RPM 在 3 秒内回落到 ~1300 RPM 自动曲线）。\n3. 租约看门狗：App 在手动模式下每 4 秒续租 22 秒；一旦 App 退出/崩溃停止续租，守护 22 秒内自动恢复默认。\n4. 退出/信号保护：正常退出 App 或守护收到 SIGTERM/SIGINT 时都会立即恢复默认曲线。只读温度与转速刷新完全免 root。")
                        .font(.system(size: 10.5)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.06)))
            }
            .padding(.bottom, 4)
        }
        .frame(minHeight: 572, alignment: .topLeading)
    }
}

extension ContentView {
    // MARK: Tab 5 — 40HX 专属渲染（原 40hxGen3 入口保留；控制面板已并入「管理 3D 设置 › 程序设置」）

    var render40Tab: some View {
        Render40PanelView(vm: vm)
    }
}

/// 40HX 专属渲染管线 + 指定程序负载实测（独立视图，供「程序设置」直接嵌入）
struct Render40PanelView: View {
    let vm: SwitchViewModel
    var embedded: Bool = false
    @ObservedObject private var app = AppSettings.shared

    var body: some View {
        if embedded {
            panelContent
        } else {
            ScrollView { panelContent }
                .frame(minHeight: 572, alignment: .topLeading)
        }
    }

    private var panelContent: some View {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Label(app.t("r40PipelineTitle"), systemImage: "cube.transparent.fill")
                        .font(.system(size: 13, weight: .semibold))
                    Text("CMP 40HX 没有显示输出接口，显示器接在 Intel UHD 630 上。macOS 的窗口合成必须由核显完成，因此这里的「完全使用 40HX 渲染输出」是指：场景的几何与着色 100% 在 40HX 的 Metal 设备上计算并写入 IOSurface 共享纹理，核显只负责一次纹理采样上屏（像素一致性可由下方自检实测）。")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 10) {
                        Button {
                            if vm.renderPreviewOn { vm.stopRenderPreview() } else { vm.startRenderPreview() }
                        } label: { Label(vm.renderPreviewOn ? app.t("r40Stop") : app.t("r40Start"), systemImage: vm.renderPreviewOn ? "stop.circle" : "play.circle.fill") }
                            .buttonStyle(.borderedProminent)

                        Button {
                            vm.openRenderBigWindow()
                        } label: { Label(app.t("r40BigWin"), systemImage: "macwindow.badge.plus") }

                        Button {
                            vm.runRenderSelfTest()
                        } label: { Label(app.t("r40SelfTest"), systemImage: "checkmark.shield") }
                            .disabled(vm.renderSelfTestRunning)
                    }

                    if vm.renderPreviewOn, let r = vm.renderRunner {
                        CrossGPURenderPreview(renderer: r, running: vm.renderPreviewOn)
                            .id(ObjectIdentifier(r))
                            .frame(height: 256)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    } else {
                        RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.85))
                            .frame(height: 160)
                            .overlay(Text(app.t("r40Placeholder")).foregroundStyle(.secondary).font(.system(size: 12)))
                    }

                    HStack {
                        Text("\(app.t("r40Stress"))\(vm.renderStress)")
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                        Picker("", selection: Binding(get: { vm.renderStress }, set: { vm.updateRenderStress($0) })) {
                            Text("1 轻载").tag(1)
                            Text("2 中").tag(2)
                            Text("3 较高").tag(3)
                            Text("4 高").tag(4)
                            Text("5 满压").tag(5)
                        }
                        .pickerStyle(.segmented).frame(maxWidth: 360)
                    }
                    Text(vm.renderStatsText)
                        .font(.system(size: 11, design: .monospaced)).foregroundStyle(.green).textSelection(.enabled)
                    Text(vm.renderDeviceNames)
                        .font(.system(size: 10.5, design: .monospaced)).foregroundStyle(.secondary).textSelection(.enabled)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(vm.renderSelfTestText)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(vm.renderSelfTestOK == nil ? Color.secondary : (vm.renderSelfTestOK! ? Color.green : Color.red))
                            .textSelection(.enabled)
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))

                // 指定程序部分
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label(app.t("r40AppsTitle"), systemImage: "app.badge.checkmark")
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Button { vm.addProgramViaPanel() } label: { Label(app.t("addProg"), systemImage: "plus") }
                    }
                    Text("macOS 没有公开的 API 强制任意第三方闭源 App 更换 GPU：窗口程序默认在驱动显示器的核显上渲染，且系统完整性保护（SIP）阻止用注入方式劫持第三方 App 的 Metal 设备选择。因此此处提供两种真实有效的方式：\n① 程序自身支持 GPU 选择环境变量时，通过「带环境变量启动」传入对应参数；\n② 常规启动后用「40HX 利用率 + 温度」实测该程序是否真的把负载交给了 40HX（避免凭感觉误判）。若你开发自己的 Metal 程序，推荐直接采用上方「渲染到 IOSurface → 核显上屏」方案指定 40HX 渲染。")
                        .font(.system(size: 10.5)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    if vm.programs.isEmpty {
                        Text(app.t("r40NoApp"))
                            .font(.system(size: 11)).foregroundStyle(.tertiary)
                    }
                    ForEach(vm.programs) { prog in
                        ProgramRowView(prog: prog, status: vm.programStatus[prog.id] ?? "未启动",
                                       onEnvChange: { vm.updateProgramEnv(prog.id, env: $0) },
                                       onLaunchEnv: { vm.launchProgram(prog, useCustomEnv: true) },
                                       onLaunchNormal: { vm.launchProgram(prog, useCustomEnv: false) },
                                       onTerminate: { vm.terminateProgram(prog) },
                                       onRemove: { vm.removeProgram(prog.id) })
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
            }
            .padding(.bottom, 4)
    }
}

private struct ProgramRowView: View {
    let prog: RenderProgram
    let status: String
    let onEnvChange: (String) -> Void
    let onLaunchEnv: () -> Void
    let onLaunchNormal: () -> Void
    let onTerminate: () -> Void
    let onRemove: () -> Void

    @State private var envDraft: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: prog.path))
                    .resizable().frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(prog.name).font(.system(size: 12, weight: .semibold))
                    Text(prog.path).font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                }
                Spacer()
                Button(L10n.ui("launchNormal", AppSettings.shared.language), action: onLaunchNormal).font(.system(size: 11))
                Button(L10n.ui("launchEnv", AppSettings.shared.language), action: onLaunchEnv).font(.system(size: 11))
                Button(L10n.ui("terminate", AppSettings.shared.language), action: onTerminate).font(.system(size: 11))
                Button(role: .destructive, action: onRemove) { Image(systemName: "trash") }.buttonStyle(.borderless)
            }
            HStack {
                Text("环境变量").font(.system(size: 10)).foregroundStyle(.secondary)
                TextField("可选，例如程序自定义的 GPU_INDEX=0（多个用空格分隔）", text: Binding(get: { envDraft.isEmpty ? prog.envText : envDraft }, set: { v in envDraft = v; onEnvChange(v) }))
                    .textFieldStyle(.roundedBorder).font(.system(size: 10.5, design: .monospaced))
            }
            Text(status).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(.blue).textSelection(.enabled)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.06)))
        .onAppear { envDraft = prog.envText }
    }
}

// 供 UI 按钮禁用判断的小工具扩展
extension SwitchViewModel {
    var isFanDaemonReachableForUI: Bool { fanDaemonState.present }
}
