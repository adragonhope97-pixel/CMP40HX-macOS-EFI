// GPUControlViews.swift — 集成在 Gen3 工具箱内的显卡高级控制/监控视图（原生卡片风格，无品牌字样）

import SwiftUI
import AppKit
import QuartzCore

private let gcOrange = Color(red: 1.0, green: 0.48, blue: 0.08)
private let gcCyan = Color(red: 0.16, green: 0.72, blue: 0.95)
private let gcGreen = Color(red: 0.2, green: 0.8, blue: 0.38)

struct GPUControlCard<Content: View>: View {
    let title: String
    var accent: Color = gcOrange
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 2).fill(accent).frame(width: 4, height: 14)
                Text(title).font(.system(size: 12.5, weight: .semibold))
                Spacer()
            }
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
    }
}

struct ClockDialView: View {
    let title: String
    let value: Double
    let maxValue: Double
    let detail: String
    var accent: Color = gcCyan

    var body: some View {
        VStack(spacing: 2) {
            Text(title).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.secondary)
            ZStack {
                Canvas { ctx, size in
                    let center = CGPoint(x: size.width / 2, y: size.height * 0.56)
                    let radius = min(size.width, size.height) * 0.40
                    let startA = Angle.degrees(135)
                    let endA = Angle.degrees(405)
                    let frac = CGFloat(max(0, min(1, value / max(1, maxValue))))
                    var base = Path()
                    base.addArc(center: center, radius: radius, startAngle: startA, endAngle: endA, clockwise: false)
                    ctx.stroke(base, with: .color(.secondary.opacity(0.2)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    var fg = Path()
                    fg.addArc(center: center, radius: radius, startAngle: startA, endAngle: startA + Angle.degrees(270 * Double(frac)), clockwise: false)
                    ctx.stroke(fg, with: .color(accent), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    for i in 0...12 {
                        let a = Angle.degrees(135.0 + Double(i) * 22.5).radians
                        let r0 = radius - 13, r1 = radius - 20
                        var tick = Path()
                        tick.move(to: CGPoint(x: center.x + cos(a) * r0, y: center.y + sin(a) * r0))
                        tick.addLine(to: CGPoint(x: center.x + cos(a) * r1, y: center.y + sin(a) * r1))
                        ctx.stroke(tick, with: .color(.secondary.opacity(0.4)), lineWidth: 1)
                    }
                }
                VStack(spacing: 0) {
                    Text(String(format: "%.0f", value))
                        .font(.system(size: 25, weight: .heavy, design: .monospaced)).foregroundStyle(accent)
                    Text("MHz").font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
                }
                .offset(y: 14)
            }
            .frame(height: 96)
            Text(detail).font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

struct MiniCurveChart: View {
    let values: [Double]
    var color: Color = gcOrange
    var height: CGFloat = 52

    var body: some View {
        GeometryReader { geo in
            ZStack {
                RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.08))
                if values.count >= 2, let lo = values.min(), let hi = values.max(), hi > lo {
                    Path { p in
                        for (i, v) in values.enumerated() {
                            let x = geo.size.width * CGFloat(i) / CGFloat(values.count - 1)
                            let y = geo.size.height - 5 - (geo.size.height - 10) * CGFloat((v - lo) / (hi - lo))
                            if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                        }
                    }.stroke(color, lineWidth: 1.8)
                }
            }
        }.frame(height: height)
    }
}

struct InlineMultiCurveChart: View {
    let channels: [(name: String, values: [Double], color: Color, unit: String)]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { geo in
                ZStack {
                    RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.08))
                    Path { p in
                        for i in 1..<4 {
                            let y = geo.size.height * CGFloat(i) / 4
                            p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: geo.size.width, y: y))
                        }
                    }.stroke(Color.secondary.opacity(0.15), lineWidth: 1)
                    ForEach(0..<channels.count, id: \.self) { ci in
                        let ch = channels[ci]
                        if ch.values.count >= 2, let lo = ch.values.min(), let hi = ch.values.max(), hi > lo {
                            Path { p in
                                for (i, v) in ch.values.enumerated() {
                                    let x = geo.size.width * CGFloat(i) / CGFloat(ch.values.count - 1)
                                    let y = geo.size.height - 8 - (geo.size.height - 16) * CGFloat((v - lo) / (hi - lo))
                                    if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                                }
                            }.stroke(ch.color, lineWidth: 2)
                        }
                    }
                }
            }.frame(height: 190)
            HStack(spacing: 10) {
                ForEach(0..<channels.count, id: \.self) { ci in
                    let ch = channels[ci]
                    HStack(spacing: 3) {
                        Circle().fill(ch.color).frame(width: 6, height: 6)
                        Text("\(ch.name) \(ch.values.isEmpty ? "—" : String(format: "%.0f", ch.values.last ?? 0))\(ch.unit)")
                            .font(.system(size: 10, design: .monospaced)).foregroundStyle(ch.color)
                    }
                }
                Spacer()
            }
        }
    }
}

// MARK: 自定义风扇曲线拖拽编辑器

struct FanCurveEditorView: View {
    @Binding var points: [FanCurvePoint]
    let interpStep: Bool
    let currentTemp: Double
    @State private var dragID: UUID?

    private let minT = 20.0, maxT = 100.0, minP = 20.0, maxP = 100.0

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height
                let leftPad: CGFloat = 36, bottomPad: CGFloat = 24, topPad: CGFloat = 14, rightPad: CGFloat = 12
                let pw = w - leftPad - rightPad, ph = h - topPad - bottomPad
                let pos: (FanCurvePoint) -> CGPoint = { p in
                    CGPoint(x: leftPad + CGFloat((p.temp - minT) / (maxT - minT)) * pw,
                            y: topPad + CGFloat((maxP - p.pct) / (maxP - minP)) * ph)
                }
                let sorted = points.sorted { $0.temp < $1.temp }

                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.1))
                    Canvas { ctx, _ in
                        for t in stride(from: 30, through: 90, by: 10) {
                            let x = leftPad + CGFloat((Double(t) - minT) / (maxT - minT)) * pw
                            var path = Path()
                            path.move(to: CGPoint(x: x, y: topPad)); path.addLine(to: CGPoint(x: x, y: topPad + ph))
                            ctx.stroke(path, with: .color(.secondary.opacity(0.2)), lineWidth: 1)
                            ctx.draw(Text("\(t)°").font(.system(size: 10)).foregroundColor(.secondary), at: CGPoint(x: x, y: h - 12))
                        }
                        for p in stride(from: 20, through: 100, by: 20) {
                            let y = topPad + CGFloat((maxP - Double(p)) / (maxP - minP)) * ph
                            var path = Path()
                            path.move(to: CGPoint(x: leftPad, y: y)); path.addLine(to: CGPoint(x: leftPad + pw, y: y))
                            ctx.stroke(path, with: .color(.secondary.opacity(0.2)), lineWidth: 1)
                            ctx.draw(Text("\(p)%").font(.system(size: 10)).foregroundColor(.secondary), at: CGPoint(x: 18, y: y))
                        }
                        var curvePts: [CGPoint] = []
                        for i in 0...160 {
                            let tv = minT + (maxT - minT) * Double(i) / 160.0
                            let pv = evalCurveAt(sorted, tv)
                            curvePts.append(CGPoint(x: leftPad + CGFloat((tv - minT) / (maxT - minT)) * pw,
                                                    y: topPad + CGFloat((maxP - pv) / (maxP - minP)) * ph))
                        }
                        if !curvePts.isEmpty {
                            var fill = Path()
                            fill.move(to: CGPoint(x: curvePts[0].x, y: topPad + ph))
                            for cp in curvePts { fill.addLine(to: cp) }
                            fill.addLine(to: CGPoint(x: curvePts[curvePts.count - 1].x, y: topPad + ph))
                            fill.closeSubpath()
                            ctx.fill(fill, with: .color(gcOrange.opacity(0.18)))
                            var stroke = Path()
                            for (i, cp) in curvePts.enumerated() { if i == 0 { stroke.move(to: cp) } else { stroke.addLine(to: cp) } }
                            ctx.stroke(stroke, with: .color(gcOrange), lineWidth: 2.5)
                        }
                        let ct = max(minT, min(maxT, currentTemp))
                        let cx = leftPad + CGFloat((ct - minT) / (maxT - minT)) * pw
                        var cl = Path()
                        cl.move(to: CGPoint(x: cx, y: topPad)); cl.addLine(to: CGPoint(x: cx, y: topPad + ph))
                        ctx.stroke(cl, with: .color(gcCyan.opacity(0.9)), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    }
                    ForEach(points) { pt in
                        Circle()
                            .fill(dragID == pt.id ? gcCyan : gcOrange)
                            .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                            .frame(width: 13, height: 13)
                            .position(pos(pt))
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let loc = value.location
                            if dragID == nil {
                                var best: (UUID, CGFloat)? = nil
                                for p in points {
                                    let d = hypot(pos(p).x - loc.x, pos(p).y - loc.y)
                                    if best == nil || d < best!.1 { best = (p.id, d) }
                                }
                                dragID = best?.0
                            }
                            guard let id = dragID, let idx = points.firstIndex(where: { $0.id == id }) else { return }
                            let newT = minT + Double((loc.x - leftPad) / max(1, pw)) * (maxT - minT)
                            let newP = maxP - Double((loc.y - topPad) / max(1, ph)) * (maxP - minP)
                            var temp = max(minT, min(maxT, newT))
                            let pct = max(minP, min(maxP, newP.rounded()))
                            let orderedIDs = points.sorted { $0.temp < $1.temp }.map { $0.id }
                            if let rank = orderedIDs.firstIndex(of: id) {
                                let lo = rank > 0 ? (points.first { $0.id == orderedIDs[rank - 1] }?.temp ?? minT) + 0.5 : minT
                                let hi = rank < orderedIDs.count - 1 ? (points.first { $0.id == orderedIDs[rank + 1] }?.temp ?? maxT) - 0.5 : maxT
                                temp = max(lo, min(hi, temp))
                            }
                            points[idx].temp = temp
                            points[idx].pct = pct
                        }
                        .onEnded { _ in dragID = nil }
                )
            }
            .frame(height: 200)
            HStack {
                Text("拖动圆点调温度/转速点；蓝色虚线为当前温度 \(String(format: "%.1f", currentTemp))°C（硬件最小转速约 36%，由驱动保底）")
                    .font(.system(size: 10)).foregroundStyle(.secondary)
                Spacer()
                Button("加点") { addCurvePoint() }.font(.system(size: 10)).buttonStyle(.bordered).disabled(points.count >= 14)
                Button("减点") { if points.count > 2 { _ = points.popLast() } }.font(.system(size: 10)).buttonStyle(.bordered).disabled(points.count <= 2)
            }
        }
    }

    private func evalCurveAt(_ sorted: [FanCurvePoint], _ t: Double) -> Double {
        guard let f = sorted.first, let l = sorted.last else { return 50 }
        if interpStep {
            var pv = f.pct
            for p in sorted { if t >= p.temp { pv = p.pct } else { break } }
            return pv
        }
        if t <= f.temp { return f.pct }
        if t >= l.temp { return l.pct }
        for i in 0..<(sorted.count - 1) {
            let a = sorted[i], b = sorted[i + 1]
            if t >= a.temp && t <= b.temp {
                if b.temp <= a.temp { return a.pct }
                return a.pct + (b.pct - a.pct) * ((t - a.temp) / (b.temp - a.temp))
            }
        }
        return l.pct
    }

    private func addCurvePoint() {
        let sorted = points.sorted { $0.temp < $1.temp }
        guard sorted.count >= 2 else { return }
        var bi = 0, bg = 0.0
        for i in 0..<(sorted.count - 1) {
            let g = sorted[i + 1].temp - sorted[i].temp
            if g > bg { bg = g; bi = i }
        }
        if bg > 2 {
            points.append(FanCurvePoint(temp: ((sorted[bi].temp + sorted[bi + 1].temp) / 2).rounded(),
                                        pct: ((sorted[bi].pct + sorted[bi + 1].pct) / 2).rounded()))
            points.sort { $0.temp < $1.temp }
        }
    }
}

// MARK: 烤机预览 NSView 包装（layer.device 为核显，内容为 40HX 渲染纹理）

struct GPUBurnPreviewNSView: NSViewRepresentable {
    let engine: GPUBurnEngine
    func makeNSView(context: Context) -> GPUBurnHostView {
        GPUBurnHostView(engine: engine, frame: NSRect(x: 0, y: 0, width: 640, height: 360))
    }
    func updateNSView(_ nsView: GPUBurnHostView, context: Context) {}
}

// MARK: 悬浮监控面板视图

struct ABMonitorHUDView: View {
    @ObservedObject var vm: SwitchViewModel

    var body: some View {
        let t = vm.abt
        let s = vm.abHudFontScale
        VStack(alignment: .leading, spacing: vm.abHudCompact ? 2 : 4) {
            HStack(spacing: 6) {
                Circle().fill(gcOrange).frame(width: 7, height: 7)
                Text("CMP 40HX 实时硬件监控").font(.system(size: 11 * s, weight: .bold)).foregroundStyle(gcOrange)
                Spacer()
                if !vm.abHudLocked {
                    Button {
                        vm.abHudLocked = true; vm.refreshABHudOptions()
                    } label: { Image(systemName: "lock.open").font(.system(size: 10)).foregroundStyle(.secondary) }
                        .buttonStyle(.plain).help("锁定并鼠标穿透（再按 ⌃⌥⌘H 可关闭悬浮窗）")
                    Button { vm.setABHudVisible(false) } label: { Image(systemName: "xmark").font(.system(size: 10)).foregroundStyle(.secondary) }
                        .buttonStyle(.plain)
                }
            }
            row("核心频率", String(format: "%.0f MHz", t.coreMHz), t.pstateText, s)
            row("显存频率", String(format: "%.0f MHz", t.memMHz), "", s)
            row("核心温度", t.tempValid ? String(format: "%.1f °C", t.tempC) : "N/A", "", s,
                valColor: t.tempC >= 80 ? .red : (t.tempC >= 60 ? .orange : .primary))
            row("功耗", String(format: "%.1f W", t.powerW), "/ \(Int(t.powerLimitW))W", s)
            row("GPU 占用", "\(t.gpuUtil)%", "显存控 \(t.memUtil)%", s)
            row("风扇", "\(t.fanRpm) RPM", "LV \(t.fanLevelCur)%", s)
            if !vm.abHudCompact {
                row("PCIe 链路", t.linkOK ? "Gen\(t.curGen) x\(t.curWidth)" : "—", "编码 \(t.nvencUtil)%", s * 0.9)
                if t.throttleMask != 0 && t.throttleMask != 1 {
                    Text("降频状态：" + t.throttleNames.prefix(2).joined(separator: " / "))
                        .font(.system(size: 10 * s)).foregroundStyle(.orange).lineLimit(1)
                }
                if vm.abBurnRunning {
                    Text("GPU 烤机进行中").font(.system(size: 10 * s, weight: .semibold)).foregroundStyle(.green)
                }
            }
            if vm.abHudLocked {
                Text("已锁定鼠标穿透 · ⌃⌥⌘H 关闭").font(.system(size: 9)).foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .windowBackgroundColor).opacity(0.96)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(gcOrange.opacity(0.5), lineWidth: 1))
        .padding(3)
    }

    private func row(_ k: String, _ v: String, _ extra: String, _ s: Double, valColor: Color = .primary) -> some View {
        HStack(spacing: 5) {
            Text(k).font(.system(size: 11 * s)).foregroundStyle(.secondary).lineLimit(1)
            Spacer()
            Text(v).font(.system(size: 12 * s, weight: .bold, design: .monospaced)).foregroundStyle(valColor).lineLimit(1).fixedSize()
            if !extra.isEmpty {
                Text(extra).font(.system(size: 10 * s, design: .monospaced)).foregroundStyle(gcOrange).lineLimit(1).fixedSize()
            }
        }
        .frame(minWidth: 245, maxWidth: .infinity)
    }
}

// MARK: 第 6 / 7 / 8 页签

extension ContentView {
    // Profile 1–5 快捷条
    private var abProfileBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                ForEach(1...5, id: \.self) { i in
                    let p = vm.abProfiles.first(where: { $0.id == i })!
                    Button {
                        Task { await vm.applyABProfile(i) }
                    } label: {
                        VStack(spacing: 1) {
                            Text("P\(i)").font(.system(size: 12, weight: .heavy, design: .monospaced))
                            Text(p.name).font(.system(size: 9)).lineLimit(1)
                        }
                        .frame(width: 82).padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 8).fill(vm.abActiveProfile == i ? gcOrange.opacity(0.2) : Color.secondary.opacity(0.08)))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(vm.abActiveProfile == i ? gcOrange : Color.secondary.opacity(0.3), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                Button("保存当前到 P\(vm.abActiveProfile)") { vm.saveCurrentToABProfile(vm.abActiveProfile) }
                    .font(.system(size: 11)).buttonStyle(.bordered)
                Toggle("启动自动应用", isOn: Binding(get: { vm.abApplyOnLaunch }, set: { vm.setABApplyOnLaunch($0) }))
                    .font(.system(size: 11)).toggleStyle(.checkbox)
                Spacer()
            }
            Text("快捷键：⌃⌥⌘1–5 切换并应用 P1–P5 ｜ 风扇曲线/手动首次应用后守护常驻，后续切换配置不再弹管理员密码。")
                .font(.system(size: 10)).foregroundStyle(.secondary)
        }
    }

    // MARK: Tab 6 — 显卡主控面板

    var gpuControlTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                abProfileBar
                HStack(alignment: .top, spacing: 10) {
                    GPUControlCard(title: "频率与状态仪表", accent: gcCyan) {
                        ClockDialView(title: "核心频率 CORE", value: vm.abt.coreMHz, maxValue: 2100,
                                      detail: "目标 \(vm.abt.coreTargetMHz) MHz · \(vm.abt.pstateText)", accent: gcCyan)
                        ClockDialView(title: "显存频率 MEM", value: vm.abt.memMHz, maxValue: 8000,
                                      detail: "目标 \(vm.abt.memTargetMHz) MHz（含总线速率）", accent: gcOrange)
                    }
                    .frame(width: 236)

                    VStack(spacing: 10) {
                        GPUControlCard(title: "风扇转速控制（与「温度与风扇」页共享守护）", accent: gcOrange) {
                            Picker("", selection: Binding(get: { vm.fanDaemonState.appliedMode }, set: { vm.switchABFanMode($0) })) {
                                Text("Auto 自动").tag("auto")
                                Text("Manual 手动").tag("manual")
                                Text("Curve 曲线").tag("curve")
                            }.pickerStyle(.segmented)
                            HStack(spacing: 10) {
                                Text("手动转速").font(.system(size: 11)).foregroundStyle(.secondary)
                                Text("\(Int(vm.fanSliderPct))%").font(.system(size: 16, weight: .bold, design: .monospaced)).foregroundStyle(gcOrange)
                                Slider(value: $vm.fanSliderPct, in: Double(max(20, vm.thermal.pwmMin))...100, step: 1,
                                       onEditingChanged: { editing in if !editing { vm.applyABManualFan(Int(vm.fanSliderPct)) } })
                            }
                            HStack {
                                Text("守护状态：\(vm.fanDaemonState.stateLabel)").font(.system(size: 10.5)).foregroundStyle(.secondary)
                                Spacer()
                                Button("完整曲线编辑器") { vm.tab = 4 }.font(.system(size: 10.5)).buttonStyle(.link)
                            }
                        }
                    }
                    .frame(minWidth: 300, maxWidth: .infinity)

                    VStack(spacing: 10) {
                        GPUControlCard(title: "实时硬件监控", accent: gcCyan) {
                            let t = vm.abt
                            let rows: [(String, String)] = [
                                ("核心温度", t.tempValid ? String(format: "%.1f °C", t.tempC) : "N/A"),
                                ("瞬时功耗", String(format: "%.1f / %.0f W", t.powerW, t.powerLimitW)),
                                ("GPU / 显存控", "\(t.gpuUtil)% / \(t.memUtil)%"),
                                ("编码 / 解码占用", "\(t.nvencUtil)% / \(t.nvdecUtil)%"),
                                ("风扇转速", "\(t.fanRpm) RPM"),
                                ("风扇 PWM / level", "\(t.fanPwmCur)% / \(t.fanLevelCur)%"),
                                ("P-State", t.pstateText),
                                ("PCIe 实时链路", t.linkOK ? "Gen\(t.curGen) x\(t.curWidth)" : "—")
                            ]
                            ForEach(0..<rows.count, id: \.self) { i in
                                HStack {
                                    Text(rows[i].0).font(.system(size: 10.5)).foregroundStyle(.secondary)
                                    Spacer()
                                    Text(rows[i].1).font(.system(size: 10.5, weight: .semibold, design: .monospaced)).foregroundStyle(gcCyan)
                                }
                            }
                        }
                        GPUControlCard(title: "快捷工具", accent: gcOrange) {
                            HStack {
                                Button(vm.abHudVisible ? "关闭悬浮窗" : "悬浮监控窗") { vm.setABHudVisible(!vm.abHudVisible) }.font(.system(size: 10.5))
                                Button("保存快照") { vm.saveABSnapshotPNG() }.font(.system(size: 10.5))
                            }
                            HStack {
                                Button("开关烤机") { vm.toggleABBurn() }.font(.system(size: 10.5))
                                Button("开关 CSV 记录") { vm.toggleABCSV() }.font(.system(size: 10.5))
                            }
                            if !vm.abStatusMsg.isEmpty {
                                Text(vm.abStatusMsg).font(.system(size: 10)).foregroundStyle(.secondary).textSelection(.enabled)
                            }
                        }
                    }
                    .frame(width: 268)
                }

                ROCmCompatibilityCard()
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(minHeight: 572, alignment: .topLeading)
    }

    // MARK: Tab 7 — 硬件监控与日志

    var gpuMonitorTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("RUSD 遥测轮询间隔：").font(.system(size: 11)).foregroundStyle(.secondary)
                    Picker("", selection: Binding(get: { vm.abPollMs }, set: { vm.setABPollMs($0) })) {
                        Text("100ms").tag(100); Text("200ms").tag(200); Text("500ms").tag(500); Text("1s").tag(1000)
                    }.pickerStyle(.segmented).frame(width: 300)
                    Spacer()
                    Button("立即触发一次 RUSD 轮询") { vm.abWorker?.requestPoll() }.font(.system(size: 11)).buttonStyle(.bordered)
                }
                Text("说明：RUSD 默认后台更新周期约 0.5 秒；风扇守护（fanmon）运行期间会向 RM 申请 100ms 轮询间隔，RUSD 原生更新率提升到 10Hz。悬浮窗、CSV 日志与本图表在任何页签下都持续采集。")
                    .font(.system(size: 10.5)).foregroundStyle(.secondary)

                GPUControlCard(title: "多通道实时历史曲线（300 点窗口，各自按区间归一化叠加）", accent: gcCyan) {
                    InlineMultiCurveChart(channels: [
                        ("温度", vm.abHistTemp, .orange, "°C"),
                        ("功耗", vm.abHistPower, .green, "W"),
                        ("核心", vm.abHistCore, gcCyan, "MHz"),
                        ("显存", vm.abHistMem, .purple, "MHz"),
                        ("GPU%", vm.abHistUtil, .yellow, "%"),
                        ("风扇", vm.abHistFan, .pink, "rpm")
                    ])
                }

                HStack(alignment: .top, spacing: 12) {
                    GPUControlCard(title: "CSV 硬件日志记录", accent: gcGreen) {
                        HStack(spacing: 8) {
                            if !vm.abCSVLogging {
                                Button("开始记录（默认目录）") { vm.startABCSV(customURL: nil) }.buttonStyle(.borderedProminent).tint(.red)
                                Button("选择路径…") { vm.chooseABCSVPath() }.buttonStyle(.bordered)
                            } else {
                                Button("停止记录（\(vm.abCSVRowCount) 行）") { vm.stopABCSV() }.buttonStyle(.borderedProminent).tint(.red)
                            }
                            Picker("间隔", selection: $vm.abCSVIntervalMs) {
                                Text("200ms").tag(200); Text("500ms").tag(500); Text("1s").tag(1000); Text("2s").tag(2000)
                            }.pickerStyle(.segmented).frame(width: 210)
                        }
                        if !vm.abCSVPath.isEmpty {
                            Text(vm.abCSVPath).font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary).textSelection(.enabled)
                        }
                        Text("全局快捷键 ⌃⌥⌘L 可随时开始/停止记录。包含温度、频率、功耗、利用率、风扇、P-State、降频掩码与链路代宽共 19 列。")
                            .font(.system(size: 10)).foregroundStyle(.secondary)
                    }

                    GPUControlCard(title: "快照导出与悬浮窗设置", accent: gcOrange) {
                        HStack(spacing: 8) {
                            Button("导出监控快照 PNG（免权限）") { vm.saveABSnapshotPNG() }.buttonStyle(.borderedProminent).tint(gcOrange)
                            Button("打开文件夹") { vm.revealABFiles() }.buttonStyle(.bordered)
                        }
                        HStack(spacing: 10) {
                            Button(vm.abHudVisible ? "隐藏悬浮窗" : "显示悬浮窗") { vm.setABHudVisible(!vm.abHudVisible) }.font(.system(size: 11))
                            Text("透明度").font(.system(size: 10)).foregroundStyle(.secondary)
                            Slider(value: Binding(get: { vm.abHudOpacity }, set: { vm.abHudOpacity = $0; vm.refreshABHudOptions() }), in: 0.3...1.0).frame(width: 80)
                            Toggle("紧凑", isOn: $vm.abHudCompact).font(.system(size: 10)).toggleStyle(.checkbox)
                            Toggle("鼠标穿透锁定", isOn: Binding(get: { vm.abHudLocked }, set: { vm.abHudLocked = $0; vm.refreshABHudOptions() })).font(.system(size: 10)).toggleStyle(.checkbox)
                            Toggle("置顶级别", isOn: Binding(get: { vm.abHudTopLevel }, set: { vm.abHudTopLevel = $0; vm.refreshABHudOptions() })).font(.system(size: 10)).toggleStyle(.checkbox)
                        }
                        Text("悬浮窗可直接用鼠标拖动改变位置（位置自动记忆），支持全空间显示；游戏窗口化或无边框运行时保持置顶。全局热键：⌃⌥⌘H 开关、⌃⌥⌘1–5 配置、⌃⌥⌘B 烤机、⌃⌥⌘L 记录、⌃⌥⌘S 快照。")
                            .font(.system(size: 10)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }

                GPUControlCard(title: "降频状态与其它遥测明细", accent: gcCyan) {
                    HStack(spacing: 20) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("当前降频原因掩码：0x\(String(vm.abt.throttleMask, radix: 16))").font(.system(size: 11, weight: .semibold)).foregroundStyle(.orange)
                            Text(vm.abt.throttleNames.joined(separator: "、")).font(.system(size: 11))
                        }
                        Divider().frame(height: 36)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("链路能力：Gen\(vm.abt.capGen) ｜ 当前实时：\(vm.abt.linkOK ? "Gen\(vm.abt.curGen) x\(vm.abt.curWidth)" : "—")").font(.system(size: 11))
                            Text("显存控制占用 \(vm.abt.memUtil)% · 视频编码 \(vm.abt.nvencUtil)% · 视频解码 \(vm.abt.nvdecUtil)%").font(.system(size: 10.5)).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .frame(minHeight: 572, alignment: .topLeading)
    }

    // MARK: Tab 8 — 满载烤机与基准

    var gpuBurnTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    GPUControlCard(title: "GPU 满载烤机与稳定性测试", accent: gcOrange) {
                        HStack {
                            Text("负载档位：\(Int(vm.abBurnLoad)) / 5").font(.system(size: 11)).foregroundStyle(.secondary)
                            Slider(value: $vm.abBurnLoad, in: 1...5, step: 1).frame(width: 180).disabled(vm.abBurnRunning)
                            Text("时长 \(Int(vm.abBurnDurationMin)) 分钟").font(.system(size: 11)).foregroundStyle(.secondary)
                            Slider(value: $vm.abBurnDurationMin, in: 1...30, step: 1).frame(width: 140).disabled(vm.abBurnRunning)
                        }
                        HStack(spacing: 10) {
                            Picker("场景", selection: $vm.abBurnScene) {
                                Text("熔岩环体").tag(0); Text("分形结构").tag(1); Text("光影隧道").tag(2)
                            }.pickerStyle(.segmented).frame(maxWidth: 360).disabled(vm.abBurnRunning)
                            Picker("强度模式", selection: $vm.abBurnUncapped) {
                                Text("极限无同步满载").tag(true); Text("平稳限帧").tag(false)
                            }.pickerStyle(.segmented).frame(maxWidth: 320).disabled(vm.abBurnRunning)
                        }
                        HStack(spacing: 10) {
                            if !vm.abBurnRunning {
                                Button { vm.startABBurn() } label: { Label("启动 GPU 烤机", systemImage: "flame.fill") }
                                    .buttonStyle(.borderedProminent).tint(gcOrange)
                            } else {
                                Button { vm.stopABBurn() } label: { Label("停止并生成稳定性报告", systemImage: "stop.circle.fill") }
                                    .buttonStyle(.borderedProminent).tint(.red)
                            }
                            Text("⌃⌥⌘B 全局热键开始/停止").font(.system(size: 10)).foregroundStyle(.secondary)
                        }

                        if vm.abBurnRunning, let eng = vm.abBurnEngine {
                            GPUBurnPreviewNSView(engine: eng)
                                .id(ObjectIdentifier(eng))
                                .frame(height: 230)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        } else {
                            RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.12))
                                .frame(height: 150)
                                .overlay(Text("点击「启动 GPU 烤机」开始满载测试并在此显示 40HX 实时渲染画面").font(.system(size: 11)).foregroundStyle(.secondary))
                        }

                        Text(vm.abBurnStatsText).font(.system(size: 11, design: .monospaced)).foregroundStyle(gcCyan).textSelection(.enabled)
                        MiniCurveChart(values: vm.abBurnFPSHist, color: gcGreen, height: 48)
                        Text(vm.abBurnResultText)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(vm.abBurnResultOK == nil ? Color.primary : (vm.abBurnResultOK! ? Color.green : Color.red))
                            .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity)

                    VStack(spacing: 12) {
                        GPUControlCard(title: "烤机实时遥测与峰值记录", accent: gcCyan) {
                            let t = vm.abt
                            let rows: [(String, String)] = [
                                ("核心频率", String(format: "%.0f MHz", t.coreMHz)),
                                ("显存频率", String(format: "%.0f MHz", t.memMHz)),
                                ("核心温度", t.tempValid ? String(format: "%.1f °C", t.tempC) : "N/A"),
                                ("瞬时功耗", String(format: "%.1f W / %.0f W", t.powerW, t.powerLimitW)),
                                ("GPU 占用", "\(t.gpuUtil)%"),
                                ("风扇转速", "\(t.fanRpm) RPM")
                            ]
                            ForEach(0..<rows.count, id: \.self) { i in
                                HStack { Text(rows[i].0).font(.system(size: 11)); Spacer(); Text(rows[i].1).font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundStyle(gcCyan) }
                            }
                            Text("本次峰值：温度 \(String(format: "%.1f", vm.abBurnMaxTemp))°C · 功耗 \(String(format: "%.1f", vm.abBurnMaxPower))W · 核心 \(Int(vm.abBurnPeakCore))MHz")
                                .font(.system(size: 10)).foregroundStyle(gcOrange).padding(.top, 4)
                            Text("工作原理：重型光线步进着色器在 40HX 离屏渲染进 3 槽 IOSurface 共享纹理，核显以独立 30Hz 预览上屏，避免垂直同步卡住 40HX 渲染吞吐。极限模式 4 帧在飞无同步满载。GPU 本身保留固件过温降频保护，风扇曲线守护也可联动加速散热。")
                                .font(.system(size: 10)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }

                        GPUControlCard(title: "PCIe 带宽基准（复用内置基准）", accent: gcGreen) {
                            Button(vm.benchmarkRunning ? "基准运行中…" : "测试当前链路带宽（256MiB×5）") { vm.runBenchmarkNow() }
                                .buttonStyle(.bordered).disabled(vm.benchmarkRunning)
                            ForEach(vm.benchResults.prefix(2)) { r in
                                Text("\(r.label)：H2D \(String(format: "%.2f", r.h2dGBs)) · D2H \(String(format: "%.2f", r.d2hGBs)) · D2D \(String(format: "%.2f", r.d2dGBs)) GB/s")
                                    .font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .frame(width: 340)
                }
            }
        }
        .frame(minHeight: 572, alignment: .topLeading)
    }
}

