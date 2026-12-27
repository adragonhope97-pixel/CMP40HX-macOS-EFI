// GPUControlFeature.swift — 集成在 Gen3 工具箱内的显卡高级控制/监控模块（SwitchViewModel 扩展）
// 通用命名：不包含第三方品牌字样。所有功能均基于实测硬件通道，不伪造读数。

import Foundation
import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - 风扇曲线模型

struct FanCurvePoint: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var temp: Double
    var pct: Double
}

struct FanCurvePreset {
    let name: String
    let points: [FanCurvePoint]
    static let all: [FanCurvePreset] = [
        FanCurvePreset(name: "静音低温", points: [
            FanCurvePoint(temp: 30, pct: 36), FanCurvePoint(temp: 45, pct: 36),
            FanCurvePoint(temp: 60, pct: 45), FanCurvePoint(temp: 72, pct: 65),
            FanCurvePoint(temp: 82, pct: 88), FanCurvePoint(temp: 92, pct: 100)
        ]),
        FanCurvePreset(name: "均衡推荐", points: [
            FanCurvePoint(temp: 30, pct: 36), FanCurvePoint(temp: 42, pct: 40),
            FanCurvePoint(temp: 55, pct: 52), FanCurvePoint(temp: 65, pct: 66),
            FanCurvePoint(temp: 75, pct: 84), FanCurvePoint(temp: 86, pct: 100)
        ]),
        FanCurvePreset(name: "激进散热", points: [
            FanCurvePoint(temp: 30, pct: 45), FanCurvePoint(temp: 40, pct: 55),
            FanCurvePoint(temp: 50, pct: 70), FanCurvePoint(temp: 60, pct: 85),
            FanCurvePoint(temp: 70, pct: 100)
        ]),
        FanCurvePreset(name: "持续满转", points: [
            FanCurvePoint(temp: 20, pct: 100), FanCurvePoint(temp: 90, pct: 100)
        ])
    ]
}

struct ABFanConfig: Codable, Equatable {
    var mode: String = "auto" // auto / manual / curve
    var manualPct: Int = 50
    var interpStep: Bool = false
    var tempLimit: Int = 85
    var points: [FanCurvePoint] = FanCurvePreset.all[1].points
}

struct ABFanProfile: Codable, Equatable, Identifiable {
    var id: Int
    var name: String
    var fan: ABFanConfig
    var hudVisible: Bool
    var hudOpacity: Double

    static func defaults() -> [ABFanProfile] {
        let names = ["静音曲线", "均衡散热", "手动 60%", "激进散热", "自动曲线"]
        return (1...5).map { i in
            var f = ABFanConfig()
            switch i {
            case 1: f.mode = "curve"; f.points = FanCurvePreset.all[0].points
            case 2: f.mode = "curve"; f.points = FanCurvePreset.all[1].points
            case 3: f.mode = "manual"; f.manualPct = 60
            case 4: f.mode = "curve"; f.points = FanCurvePreset.all[2].points
            default: f.mode = "auto"
            }
            return ABFanProfile(id: i, name: names[i - 1], fan: f, hudVisible: false, hudOpacity: 0.86)
        }
    }
}


// MARK: - SwitchViewModel 扩展

extension SwitchViewModel {
    func initGPUControlFeatures() {
        loadABProfiles()
        let savedActive = UserDefaults.standard.integer(forKey: "CMP40HX_GPU_ActiveProfile")
        if (1...5).contains(savedActive) { abActiveProfile = savedActive }
        abApplyOnLaunch = UserDefaults.standard.bool(forKey: "CMP40HX_GPU_ApplyOnLaunch")

        let worker = RUSDPollWorker()
        abWorker = worker

        let hk = GlobalHotKeys()
        hk.onAction = { [weak self] id in self?.handleABHotKey(id) }
        hk.registerAll()
        abHotKeys = hk
        abTelemetryStarted = true

        if abApplyOnLaunch {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                guard let self else { return }
                Task { await self.applyABProfile(self.abActiveProfile, silent: true) }
            }
        }
        if ProcessInfo.processInfo.environment["CMP40HX_AB_AUTOSTART_BURN"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.startABBurn() }
        }
    }

    func setABPollMs(_ ms: Int) {
        abPollMs = ms
        abPollingActive = false
        updateABPollingWanted()
    }

    /// 按需开启/停止 RUSD 连续采样：仅在监控页、悬浮监控窗或 CSV 日志开启时运行，避免后台常驻占用 RM 通道
    func updateABPollingWanted() {
        let wanted = (tab == 7) || abHudVisible || abCSVLogging
        guard wanted != abPollingActive else { return }
        abPollingActive = wanted
        if wanted {
            abWorker?.setRepeating(intervalMs: max(300, abPollMs)) { [weak self] s in
                Task { @MainActor in self?.ingestABTelemetry(s) }
            }
        } else {
            abWorker?.stopRepeating()
        }
    }

    private func pushABHist(_ v: Double, _ arr: inout [Double]) {
        arr.append(v)
        if arr.count > 300 { arr.removeFirst(arr.count - 300) }
    }

    private func ingestABTelemetry(_ s: RUSDTelemetry) {
        abt = s
        if s.tempValid { pushABHist(s.tempC, &abHistTemp) }
        pushABHist(s.powerW, &abHistPower)
        pushABHist(s.coreMHz, &abHistCore)
        pushABHist(s.memMHz, &abHistMem)
        pushABHist(Double(s.gpuUtil), &abHistUtil)
        pushABHist(Double(s.fanRpm), &abHistFan)

        if abBurnRunning {
            abBurnMaxTemp = max(abBurnMaxTemp, s.tempValid ? s.tempC : 0)
            abBurnMaxPower = max(abBurnMaxPower, s.powerW)
            abBurnPeakCore = max(abBurnPeakCore, s.coreMHz)
            if let eng = abBurnEngine {
                let snap = eng.snapshot()
                pushABHist(snap.fpsCurrent, &abBurnFPSHist)
                abBurnStatsText = String(format: "已运行 %.0f/%d 秒 · 渲染吞吐 ~%.0f FPS · 平均 %.1f FPS · 累计 %d 帧 · 命令错误 %d（画面由核显独立 30Hz 预览）",
                                         snap.elapsedSec, Int(abBurnDurationMin * 60), snap.fpsCurrent, snap.fpsAvg, snap.frames, snap.errorCount)
                if snap.elapsedSec >= abBurnDurationMin * 60 || (snap.errorCount > 0 && snap.elapsedSec > 5) {
                    finishABBurn()
                }
            }
        }
        appendABCSVIfDue(s)
    }

    // MARK: 风扇快捷桥接（与第 4 页温度与风扇共享同一守护与状态）

    func applyABManualFan(_ pct: Int) {
        fanSliderPct = Double(pct)
        Task {
            if fanDaemonState.present {
                applyFanPercent(pct)
            } else {
                startManualFan(pct: pct)
            }
        }
    }

    func switchABFanMode(_ mode: String) {
        switch mode {
        case "auto": restoreFanAuto()
        case "manual":
            Task {
                if fanDaemonState.present { applyFanPercent(Int(fanSliderPct)) }
                else { startManualFan(pct: Int(fanSliderPct)) }
            }
        case "curve":
            Task { await applyCustomFanCurve(points: fanCurvePoints, interp: fanCurveStep) }
        default: break
        }
    }

    // MARK: Profile 1–5

    private func saveABProfilesToDisk() {
        if let data = try? JSONEncoder().encode(abProfiles) {
            UserDefaults.standard.set(data, forKey: "CMP40HX_GPU_Profiles")
        }
        UserDefaults.standard.set(abActiveProfile, forKey: "CMP40HX_GPU_ActiveProfile")
    }

    private func loadABProfiles() {
        if let data = UserDefaults.standard.data(forKey: "CMP40HX_GPU_Profiles"),
           let arr = try? JSONDecoder().decode([ABFanProfile].self, from: data), arr.count == 5 {
            abProfiles = arr
        }
    }

    func setABApplyOnLaunch(_ on: Bool) {
        abApplyOnLaunch = on
        UserDefaults.standard.set(on, forKey: "CMP40HX_GPU_ApplyOnLaunch")
    }

    func saveCurrentToABProfile(_ slot: Int) {
        guard let i = abProfiles.firstIndex(where: { $0.id == slot }) else { return }
        let curMode: String
        if fanDaemonState.isOverriding { curMode = fanDaemonState.appliedMode } else { curMode = "auto" }
        var f = ABFanConfig()
        f.mode = curMode
        f.manualPct = Int(fanSliderPct)
        f.interpStep = fanCurveStep
        f.tempLimit = Int(fanTempLimit)
        f.points = fanCurvePoints
        abProfiles[i].fan = f
        abProfiles[i].hudVisible = abHudVisible
        abProfiles[i].hudOpacity = abHudOpacity
        abActiveProfile = slot
        saveABProfilesToDisk()
        abStatusMsg = "已保存当前配置到 Profile \(slot)（\(abProfiles[i].name)）"
        appendLog(abStatusMsg)
    }

    func applyABProfile(_ slot: Int, silent: Bool = false) async {
        guard let p = abProfiles.first(where: { $0.id == slot }) else { return }
        abActiveProfile = slot
        saveABProfilesToDisk()
        fanTempLimit = Double(p.fan.tempLimit)
        fanCurvePoints = p.fan.points
        fanCurveStep = p.fan.interpStep
        fanSliderPct = Double(p.fan.manualPct)
        abHudOpacity = p.hudOpacity
        setABHudVisible(p.hudVisible)
        switch p.fan.mode {
        case "manual":
            if fanDaemonState.present { applyFanPercent(p.fan.manualPct) } else { startManualFan(pct: p.fan.manualPct) }
        case "curve":
            await applyCustomFanCurve(points: p.fan.points, interp: p.fan.interpStep)
        default:
            restoreFanAuto()
        }
        if !silent {
            abStatusMsg = "已应用 Profile \(slot)（\(p.name)）"
            appendLog(abStatusMsg)
        }
    }

    // MARK: 悬浮监控面板

    func setABHudVisible(_ v: Bool) {
        abHudVisible = v
        if v {
            abHudCtl.show(rootView: ABMonitorHUDView(vm: self))
            refreshABHudOptions()
        } else {
            abHudCtl.hide()
        }
    }

    func refreshABHudOptions() {
        abHudCtl.updateLevel(useStatusBar: abHudTopLevel)
        abHudCtl.updateMousePassThrough(abHudLocked)
        abHudCtl.updateOpacity(abHudOpacity)
    }

    // MARK: GPU 满载烤机

    func startABBurn() {
        if abBurnRunning { return }
        guard let eng = GPUBurnEngine() else {
            abBurnResultText = "烤机引擎初始化失败：未找到 40HX Metal 设备"
            abBurnResultOK = false
            return
        }
        eng.loadLevel = Int(abBurnLoad)
        eng.sceneIndex = abBurnScene
        eng.uncapped = abBurnUncapped
        abBurnEngine = eng
        abBurnMaxTemp = 0; abBurnMaxPower = 0; abBurnPeakCore = 0; abBurnFPSHist = []
        abBurnResultText = "烤机运行中…"; abBurnResultOK = nil
        abBurnSummaryDone = false
        abBurnStartWall = Date()
        abBurnRunning = true
        eng.start()
        abStatusMsg = "GPU 满载烤机已开始（第 8 页可查看 3D 画面，⌃⌥⌘B 随时停止）"
        appendLog("启动 GPU 满载烤机：负载档位 \(Int(abBurnLoad))，模式 \(abBurnUncapped ? "极限无同步" : "平稳限帧")")
    }

    func stopABBurn() {
        if !abBurnRunning { return }
        finishABBurn()
    }

    func toggleABBurn() {
        if abBurnRunning { stopABBurn() } else { startABBurn() }
    }

    private func finishABBurn() {
        if abBurnSummaryDone { abBurnRunning = false; return }
        abBurnSummaryDone = true
        abBurnEngine?.stop()
        let s = abBurnEngine?.snapshot() ?? GPUBurnSnapshot()
        abBurnRunning = false
        abBurnStatsText = String(format: "结束：共 %d 帧 · 渲染平均 %.1f FPS", s.frames, s.fpsAvg)
        if s.errorCount == 0 {
            abBurnResultOK = true
            abBurnResultText = String(format: "PASS ✓ 稳定性通过（0 条 Metal 命令错误）\n时长 %.0f 秒 · 共渲染 %d 帧 · 平均吞吐 %.1f FPS\n峰值温度 %.1f°C · 峰值功耗 %.1f W · 峰值核心频率 %.0f MHz",
                                      s.elapsedSec, s.frames, s.fpsAvg, abBurnMaxTemp, abBurnMaxPower, abBurnPeakCore)
        } else {
            abBurnResultOK = false
            abBurnResultText = "FAIL ✗ 出现 \(s.errorCount) 次 Metal 命令错误，稳定性未通过"
        }
        appendLog("烤机结束：" + (abBurnResultOK == true ? "PASS" : "FAIL") + " 峰值温度 \(String(format: "%.1f", abBurnMaxTemp))°C")
    }

    // MARK: CSV 日志与 Finder 定位

    private func abDefaultLogDir() -> String {
        let dir = NSHomeDirectory() + "/CMP40HX-Logs"
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        return dir
    }

    private static let abStampFmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"; return f
    }()

    func toggleABCSV() {
        if abCSVLogging { stopABCSV() } else { startABCSV(customURL: nil) }
    }

    func startABCSV(customURL: URL?) {
        if abCSVLogging { return }
        let url: URL
        if let u = customURL { url = u }
        else {
            url = URL(fileURLWithPath: abDefaultLogDir()).appendingPathComponent("CMP40HX-Telemetry-\(Self.abStampFmt.string(from: Date())).csv")
        }
        let header = "timestamp_iso,temp_gpu_c,core_mhz,mem_mhz,video_mhz,power_w,power_limit_w,gpu_util_pct,mem_ctrl_util_pct,nvenc_pct,nvdec_pct,fan_rpm,fan_level_pct,fan_pwm_pct,pstate,throttle_mask_hex,link_gen,link_width_lanes\n"
        if FileManager.default.createFile(atPath: url.path, contents: header.data(using: .utf8)),
           let h = try? FileHandle(forWritingTo: url) {
            _ = try? h.seekToEnd()
            abCSVHandle = h
            abCSVLogging = true
            abCSVRowCount = 0
            abCSVPath = url.path
            abLastCSVWrite = Date.distantPast
            abStatusMsg = "CSV 硬件记录已开始：\(url.lastPathComponent)"
            appendLog(abStatusMsg)
        } else {
            abStatusMsg = "CSV 文件创建失败：\(url.path)"
        }
    }

    func chooseABCSVPath() {
        let p = NSSavePanel()
        p.allowedContentTypes = [UTType(filenameExtension: "csv") ?? .data]
        p.nameFieldStringValue = "CMP40HX-Telemetry-\(Self.abStampFmt.string(from: Date())).csv"
        p.title = "选择 CSV 硬件记录保存位置"
        if p.runModal() == .OK, let url = p.url { startABCSV(customURL: url) }
    }

    func stopABCSV() {
        try? abCSVHandle?.close()
        abCSVHandle = nil
        abCSVLogging = false
        abStatusMsg = "CSV 记录已停止：共 \(abCSVRowCount) 行"
        appendLog(abStatusMsg + " → \(abCSVPath)")
    }

    private func appendABCSVIfDue(_ s: RUSDTelemetry) {
        guard abCSVLogging, let h = abCSVHandle else { return }
        let now = Date()
        if now.timeIntervalSince(abLastCSVWrite) * 1000.0 < Double(abCSVIntervalMs) { return }
        abLastCSVWrite = now
        let iso = ISO8601DateFormatter().string(from: now)
        let line = String(format: "%@,%.2f,%.0f,%.0f,%.0f,%.2f,%.1f,%d,%d,%d,%d,%u,%d,%d,%@,0x%x,%d,%d\n",
                          iso, s.tempValid ? s.tempC : -1, s.coreMHz, s.memMHz, s.videoMHz, s.powerW, s.powerLimitW,
                          s.gpuUtil, s.memUtil, s.nvencUtil, s.nvdecUtil, s.fanRpm, s.fanLevelCur, s.fanPwmCur, s.pstateText,
                          s.throttleMask, s.linkOK ? s.curGen : 0, s.linkOK ? s.curWidth : 0)
        if let d = line.data(using: .utf8) {
            _ = try? h.write(contentsOf: d)
            abCSVRowCount += 1
        }
    }

    func revealABFiles() {
        let path = !abCSVPath.isEmpty ? abCSVPath : abLastSnapshotPath
        if !path.isEmpty { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)]) }
        else { NSWorkspace.shared.open(URL(fileURLWithPath: abDefaultLogDir())) }
    }

    // MARK: 遥测快照 PNG（品牌中立，CoreGraphics 绘制，无需屏幕录制权限）

    func saveABSnapshotPNG() {
        let dir = abDefaultLogDir()
        let file = URL(fileURLWithPath: dir).appendingPathComponent("CMP40HX-Snapshot-\(Self.abStampFmt.string(from: Date())).png")
        let W: CGFloat = 1040, H: CGFloat = 680
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W), pixelsHigh: Int(H), bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let nsc = NSGraphicsContext(bitmapImageRep: rep) else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsc
        func Y(_ top: CGFloat, _ boxH: CGFloat) -> CGFloat { H - top - boxH }

        let orange = NSColor(red: 1.0, green: 0.5, blue: 0.1, alpha: 1)
        let cyan = NSColor(red: 0.25, green: 0.85, blue: 1.0, alpha: 1)
        let green = NSColor(red: 0.3, green: 0.95, blue: 0.5, alpha: 1)
        let gray = NSColor(red: 0.66, green: 0.68, blue: 0.72, alpha: 1)
        let panelBG = NSColor(red: 0.13, green: 0.14, blue: 0.16, alpha: 1)

        NSColor(red: 0.07, green: 0.075, blue: 0.085, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: W, height: H).fill()
        orange.setFill()
        NSRect(x: 0, y: Y(0, 5), width: W, height: 5).fill()

        func drawText(_ str: String, _ x: CGFloat, _ top: CGFloat, size: CGFloat, color: NSColor, bold: Bool = false) {
            let font = bold ? NSFont.monospacedSystemFont(ofSize: size, weight: .bold) : NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
            str.draw(at: CGPoint(x: x, y: Y(top, size * 1.25)), withAttributes: [.font: font, .foregroundColor: color])
        }
        drawText("CMP 40HX 硬件监控快照", 28, 24, size: 24, color: orange, bold: true)
        let df = DateFormatter(); df.dateFormat = "yyyy-MM-dd HH:mm:ss"
        drawText("时间 \(df.string(from: Date()))   |   \(osVersion)   |   风扇：\(fanDaemonState.label)", 28, 62, size: 12, color: gray)

        let t = abt
        let items: [(String, String, String, NSColor)] = [
            ("GPU 核心频率", String(format: "%.0f MHz", t.coreMHz), "目标 \(t.coreTargetMHz) MHz · \(t.pstateText)", cyan),
            ("显存频率", String(format: "%.0f MHz", t.memMHz), "目标 \(t.memTargetMHz) MHz", cyan),
            ("GPU 核心温度", t.tempValid ? String(format: "%.1f °C", t.tempC) : "N/A", "1/256 °C 定点精度", orange),
            ("瞬时功耗", String(format: "%.1f W", t.powerW), "功耗墙 \(String(format: "%.0f", t.powerLimitW)) W", green),
            ("GPU / 显存控占用", "\(t.gpuUtil)% / \(t.memUtil)%", "编码 \(t.nvencUtil)% · 解码 \(t.nvdecUtil)%", cyan),
            ("风扇转速", "\(t.fanRpm) RPM", "level \(t.fanLevelCur)% · PWM \(t.fanPwmCur)%", orange),
        ]
        for (i, it) in items.enumerated() {
            let col = i % 3, row = i / 3
            let bx = CGFloat(28 + col * 330), topY = CGFloat(98 + row * 128)
            let rect = NSRect(x: bx, y: Y(topY, 112), width: 310, height: 112)
            panelBG.setFill(); rect.fill()
            let bpath = NSBezierPath(rect: rect); bpath.lineWidth = 1; orange.withAlphaComponent(0.5).setStroke(); bpath.stroke()

            drawText(it.0, bx + 14, topY + 12, size: 13, color: gray)
            drawText(it.1, bx + 14, topY + 34, size: 28, color: it.3, bold: true)
            drawText(it.2, bx + 14, topY + 82, size: 12, color: gray)
        }

        func curveBox(_ values: [Double], x: CGFloat, label: String, color: NSColor) {
            let r = NSRect(x: x, y: Y(362, 170), width: 480, height: 170)
            NSColor(red: 0.1, green: 0.11, blue: 0.12, alpha: 1).setFill(); r.fill()
            guard values.count > 1, let lo = values.min(), let hi = values.max(), hi > lo else {
                drawText(label + "（数据积累中）", r.minX + 10, 372, size: 12, color: gray); return
            }
            drawText("\(label)：当前 \(String(format: "%.1f", values.last ?? 0)) / 区间 \(String(format: "%.1f–%.1f", lo, hi))", r.minX + 10, 372, size: 12, color: color)
            let path = NSBezierPath()
            for (i, v) in values.enumerated() {
                let px = r.minX + 10 + (r.width - 20) * CGFloat(i) / CGFloat(values.count - 1)
                let py = r.minY + 10 + (r.height - 46) * CGFloat((v - lo) / (hi - lo))
                if i == 0 { path.move(to: CGPoint(x: px, y: py)) } else { path.line(to: CGPoint(x: px, y: py)) }
            }
            path.lineWidth = 2; color.setStroke(); path.stroke()
        }
        curveBox(abHistTemp, x: 28, label: "GPU 温度曲线 °C", color: orange)
        curveBox(abHistPower, x: 532, label: "功耗曲线 W", color: green)

        let link = t.linkOK ? "Gen\(t.curGen) x\(t.curWidth)" : "未知"
        drawText("PCIe 实时链路：\(link)（能力 Gen\(t.capGen)）  |  降频状态：\(t.throttleNames.joined(separator: "、")) [0x\(String(t.throttleMask, radix: 16))]", 28, 552, size: 12, color: cyan)
        drawText("风扇守护：\(fanDaemonState.label)   |   \(abBurnRunning ? abBurnStatsText : "烤机未运行")", 28, 578, size: 11, color: gray)
        drawText("40hxGen3 · 硬件监控报告", 28, 640, size: 11, color: gray)

        NSGraphicsContext.restoreGraphicsState()
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: file)
            abLastSnapshotPath = file.path
            abStatusMsg = "监控快照已保存：\(file.lastPathComponent)"
            appendLog(abStatusMsg)
        }
    }

    // MARK: 热键与退出清理

    private func handleABHotKey(_ id: Int) {
        switch id {
        case 1: setABHudVisible(!abHudVisible)
        case 2...6: Task { await applyABProfile(id - 1) }
        case 7: toggleABBurn()
        case 8: toggleABCSV()
        case 9: saveABSnapshotPNG()
        default: break
        }
    }

    func cleanupGPUControlExtras() {
        if abCSVLogging { stopABCSV() }
        abBurnEngine?.stop()
        abWorker?.stopRepeating()
        abPollingActive = false
        abHotKeys?.unregisterAll()
        abHudCtl.hide()
    }
}
