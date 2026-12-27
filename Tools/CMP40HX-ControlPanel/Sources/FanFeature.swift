// FanFeature.swift — 风扇守护控制、指定程序启动/监控、跨 GPU 渲染窗口控制（SwitchViewModel 扩展）

import Foundation
import AppKit
import UniformTypeIdentifiers

// MARK: - 指定程序模型

struct RenderProgram: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var path: String
    var envText: String = ""   // 例如 "MY_GPU_ID=1 MY_FOO=bar"（空格分隔 KEY=VALUE）
}

// MARK: - ViewModel 扩展（Fan / Render / Programs）

extension SwitchViewModel {
    // 私有目录路径（无空格无双引号，便于安全嵌入管理员 shell 命令）
    var fanDir: String { "/tmp/cmp40hx-fan-\(getuid())" }
    var fanCtlPath: String { fanDir + "/cmd.conf" }
    var fanStatusPath: String { fanDir + "/status.conf" }
    var fanLogPath: String { fanDir + "/fanmon-audit.log" }
    var fanDaemonOutPath: String { fanDir + "/fanmon.out" }

    // MARK: 传感器轮询与定时安全续租

    func initFanPoller() {
        if fanPoller == nil { fanPoller = FanSensorPoller() }
        fanPoller?.poll { [weak self] d in self?.applyThermalSample(d) }
    }

    private func applyThermalSample(_ d: ThermalFanData) {
        thermal = d
        if d.tempOk {
            tempHistory.append(Double(d.tempC))
            if tempHistory.count > 120 { tempHistory.removeFirst(tempHistory.count - 120) }
        }
        refreshFanDaemonStatusFromDisk()
    }

    func tickThermalAndFan() {
        fanTickCount += 1
        fanPoller?.poll { [weak self] d in self?.applyThermalSample(d) }
        monitorProgramsTick()

        // 手动控制激活期间：每 4 秒续租一次（lease = now + 22s）；App 崩溃/退出则 22 秒内守护自动恢复默认
        let now = Int(Date().timeIntervalSince1970)
        if fanDaemonState.isOverriding {
            if fanTickCount % 4 == 0 {
                writeFanCmdFile(seq: fanDaemonState.lastSeq, mode: fanDaemonState.appliedMode,
                                pct: fanDaemonState.appliedPct, tempMax: Int(fanTempLimit), lease: now + 22,
                                interp: fanCurveStep, points: fanCurvePoints)
            }
            // 滑块下方温度联动显示（守护自身每 200ms 也独立检测温度，App 卡死不影响保护）
            if thermal.tempOk && thermal.tempC >= Int(fanTempLimit) {
                fanStatusMsg = "温度已达保护阈值，守护正在恢复默认曲线…"
            }
        } else if fanDaemonState.present {
            if fanDaemonState.state == "tripped_temp" && fanLastReportedState != "tripped_temp" {
                fanLastReportedState = "tripped_temp"
                fanStatusMsg = "已触发温度上限保护（≥\(Int(fanTempLimit))°C），自动恢复默认风扇曲线。"
                appendLog("风扇温度保护触发：恢复默认风扇策略")
            } else if fanDaemonState.state == "tripped_lease" && fanLastReportedState != "tripped_lease" {
                fanLastReportedState = "tripped_lease"
                fanStatusMsg = "租约超时（App 无响应/退出），守护已自动恢复默认风扇曲线。"
                appendLog("风扇租约看门狗触发：恢复默认风扇策略")
            }
        }
        _ = now
    }

    func onAppWillTerminate() {
        // 退出时同步写入 stop=1：root 守护 200ms 内恢复默认风扇并自行退出
        if fanDaemonState.present || isFanDaemonProcessAlive() {
            writeFanCmdFile(seq: fanDaemonState.lastSeq + 1, mode: "auto",
                            pct: fanDaemonState.appliedPct, tempMax: Int(fanTempLimit),
                            lease: Int(Date().timeIntervalSince1970), stop: 1)
        }
        renderRunner?.stop()
        bigWindowRenderer?.stop()
    }

    // MARK: fanmon 守护管理

    private func writeFanCmdFile(seq: Int, mode: String, pct: Int, tempMax: Int, lease: Int, stop: Int = 0, interp: Bool = false, points: [FanCurvePoint] = []) {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: fanDir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
        let ptsStr = points.sorted { $0.temp < $1.temp }.prefix(16).map { "\(Int($0.temp)),\(Int($0.pct))" }.joined(separator: ";")
        let body = "seq=\(seq)\nmode=\(mode)\npct=\(pct)\ntempMax=\(tempMax)\nlease=\(lease)\ninterp=\(interp ? 1 : 0)\nstop=\(stop)\npts=\(ptsStr)\n"
        let tmp = fanCtlPath + ".tmp"
        do {
            try body.write(toFile: tmp, atomically: true, encoding: .utf8)
            _ = tmp.withCString { t in fanCtlPath.withCString { c in rename(t, c) } }
        } catch {
            fanStatusMsg = "写入风扇指令文件失败：\(error.localizedDescription)"
        }
    }

    private func readFanStatusFile() -> FanDaemonState {
        guard let s = try? String(contentsOfFile: fanStatusPath, encoding: .utf8) else { return FanDaemonState() }
        return FanDaemonState.parse(s)
    }

    private func refreshFanDaemonStatusFromDisk() {
        let st = readFanStatusFile()
        if st.present {
            // 校验进程确实还在（EPERM 表示进程存在但属 root；ESRCH 表示已退出）
            if st.daemonPid > 0 {
                if kill(pid_t(st.daemonPid), 0) != 0 && errno == ESRCH {
                    fanDaemonState.present = false
                    fanDaemonState.state = "stopped"
                    return
                }
            }
            // 状态文件太旧（超过 4 秒未更新）视为守护失联
            if st.updatedEpoch > 0 && Date().timeIntervalSince1970 - st.updatedEpoch > 4.0 {
                var dead = st; dead.state = "stopped"; dead.appliedMode = "auto"
                fanDaemonState = dead
                return
            }
            if st.state != fanDaemonState.state || st.appliedMode != fanDaemonState.appliedMode {
                fanStatusMsg = st.stateLabel
            }
        }
        fanDaemonState = st
        if st.manualActive && !fanSliderPct.isEqual(to: Double(st.appliedPct)) {
            // 外部状态同步（如重开 App 后已有手动会话）：不覆盖正在拖动的滑块（拖动中由 Slider 自身驱动）
        }
    }

    func isFanDaemonProcessAlive() -> Bool {
        let st = readFanStatusFile()
        guard st.daemonPid > 0 else { return false }
        if kill(pid_t(st.daemonPid), 0) != 0 && errno == ESRCH { return false }
        return true
    }

    func startManualFan(pct: Int) {
        if fanBusy { return }
        fanBusy = true
        fanStatusMsg = "正在准备风扇守护…"
        Task {
            // 若守护已在运行且状态文件新鲜，直接复用（无需再次管理员授权）
            let existing = readFanStatusFile()
            if isFanDaemonProcessAlive() && existing.daemonPid > 0 {
                let now = Int(Date().timeIntervalSince1970)
                fanSeq = max(fanSeq, existing.lastSeq) + 1
                writeFanCmdFile(seq: fanSeq, mode: "manual", pct: pct, tempMax: Int(fanTempLimit), lease: now + 22)
                fanSliderPct = Double(pct)
                fanStatusMsg = "已下发手动转速 \(pct)%（复用运行中的守护）"
                appendLog("风扇手动设置：\(pct)%（复用守护）")
                fanBusy = false
                return
            }

            guard let helperSrc = ensureHelperCopy() else {
                fanStatusMsg = "找不到内置 helper"
                fanBusy = false
                return
            }
            // 先写好初始手动指令，守护启动后第一轮即读取并执行
            fanSeq = 1
            let now = Int(Date().timeIntervalSince1970)
            writeFanCmdFile(seq: fanSeq, mode: "manual", pct: pct, tempMax: Int(fanTempLimit), lease: now + 600)

            let helperRun = "/tmp/cmp40hx-fan-helper-\(getuid())"
            // 注意：命令内不能出现双引号或反斜杠（runOsaAdmin 用 AppleScript 双引号包裹）
            let cmd = "mkdir -p \(fanDir); cp \(helperSrc) \(helperRun); chmod 755 \(helperRun); " +
                      "\(helperRun) fanmon --ctl \(fanCtlPath) --status \(fanStatusPath) --log \(fanLogPath) " +
                      "</dev/null >\(fanDaemonOutPath) 2>&1 & echo FANMON_PID=$!"
            appendLog("请求管理员授权以启动风扇守护（手动 \(pct)%）")
            let res = await Self.runOsaAdmin(cmd)
            if res.code != 0 {
                fanStatusMsg = "管理员授权被取消或失败（未修改风扇设置）"
                appendLog("风扇守护启动取消/失败：\(res.raw.trimmingCharacters(in: .whitespacesAndNewlines))")
                fanBusy = false
                return
            }
            fanSliderPct = Double(pct)
            writeFanCmdFile(seq: fanSeq, mode: "manual", pct: pct, tempMax: Int(fanTempLimit),
                            lease: Int(Date().timeIntervalSince1970) + 22) // 立即续上正常租约（同 seq 不重复写 RM）
            fanStatusMsg = "风扇守护已启动，正在应用手动 \(pct)%…"
            appendLog("风扇守护已启动（手动目标 \(pct)%，温度上限 \(Int(fanTempLimit))°C）")

            // 轮询最多 5 秒等守护确认
            var confirmed = false
            for _ in 0..<25 {
                try? await Task.sleep(nanoseconds: 200_000_000)
                refreshFanDaemonStatusFromDisk()
                if fanDaemonState.present && fanDaemonState.lastSeq >= fanSeq {
                    confirmed = true
                    break
                }
            }
            if !confirmed {
                fanStatusMsg = "守护未在预期时间内响应，请查看 \(fanDaemonOutPath)"
                appendLog("风扇守护状态确认超时")
            }
            fanBusy = false
        }
    }

    func applyFanPercent(_ pct: Int) {
        fanSliderPct = Double(pct)
        guard isFanDaemonProcessAlive() else {
            fanStatusMsg = "守护未运行，请点击「开启手动控制」启动守护"
            fanDaemonState.present = false
            return
        }
        let now = Int(Date().timeIntervalSince1970)
        let seq = max(fanSeq, fanDaemonState.lastSeq) + 1
        fanSeq = seq
        writeFanCmdFile(seq: seq, mode: "manual", pct: pct, tempMax: Int(fanTempLimit), lease: now + 22)
        fanStatusMsg = "已下发手动转速 \(pct)%"
    }

    func restoreFanAuto() {
        guard isFanDaemonProcessAlive() else {
            // 守护不在但希望确保默认：走一次性 fanreset（需管理员）
            restoreFanAutoOneShot()
            return
        }
        let seq = max(fanSeq, fanDaemonState.lastSeq) + 1
        fanSeq = seq
        let now = Int(Date().timeIntervalSince1970)
        writeFanCmdFile(seq: seq, mode: "auto", pct: fanDaemonState.appliedPct, tempMax: Int(fanTempLimit), lease: now + 22)
        fanStatusMsg = "正在恢复 VBIOS 默认风扇曲线…"
        appendLog("恢复风扇默认曲线（守护 mode=auto）")
        Task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            refreshFanDaemonStatusFromDisk()
            fanPoller?.poll { [weak self] d in self?.thermal = d }
        }
    }

    private func restoreFanAutoOneShot() {
        guard !fanBusy, let helper = ensureHelperCopy() else { return }
        fanBusy = true
        Task {
            let r = await Self.runOsaAdmin("\(helper) fanreset")
            if r.code == 0 { fanStatusMsg = "已恢复默认风扇曲线（一次性 fanreset）"; appendLog("风扇 fanreset 成功") }
            else { fanStatusMsg = "恢复默认失败或授权取消" }
            fanBusy = false
        }
    }

    func stopFanDaemon() {
        if isFanDaemonProcessAlive() {
            let seq = max(fanSeq, fanDaemonState.lastSeq) + 1
            fanSeq = seq
            writeFanCmdFile(seq: seq, mode: "auto", pct: fanDaemonState.appliedPct,
                            tempMax: Int(fanTempLimit), lease: Int(Date().timeIntervalSince1970), stop: 1)
            appendLog("已发送风扇守护停止指令（守护恢复默认后退出）")
            fanStatusMsg = "正在停止守护并恢复默认风扇…"
            Task {
                try? await Task.sleep(nanoseconds: 900_000_000)
                refreshFanDaemonStatusFromDisk()
            }
        }
    }

    // MARK: 40HX 专属渲染控制

    func startRenderPreview() {
        if renderRunner == nil {
            guard let r = CrossGPURenderer() else {
                renderStatsText = "初始化失败：需要 CMP 40HX 与 Intel 核显两个 Metal 设备均可用"
                return
            }
            r.stressLevel = renderStress
            r.onStats = { [weak self] fps, ms in
                Task { @MainActor in
                    guard let self else { return }
                    self.renderStatsText = String(format: "%.0f FPS · 40HX 帧耗时 %.2f ms · 40HX 利用率 %d%% · 温度 %@°C",
                                                  fps, ms, self.thermal.gpuUtil,
                                                  self.thermal.tempOk ? "\(self.thermal.tempC)" : "—")
                }
            }
            renderRunner = r
            renderDeviceNames = "渲染：\(r.renderName)  ｜  采样上屏：\(r.presentName)  ｜  桥接：IOSurface 1280×720"
        }
        renderRunner?.stressLevel = renderStress
        renderRunner?.start()
        renderPreviewOn = true
    }

    func stopRenderPreview() {
        renderRunner?.stop()
        renderPreviewOn = false
        if renderRunner != nil { renderStatsText = "已停止渲染（窗口画面保留最后一帧）" }
    }

    func updateRenderStress(_ v: Int) {
        renderStress = v
        renderRunner?.stressLevel = v
    }

    func openRenderBigWindow() {
        if let w = renderWindow {
            w.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        guard let bigR = CrossGPURenderer() else { return }
        bigR.stressLevel = renderStress
        bigWindowRenderer = bigR
        bigR.start()
        let view = CrossGPUMetalHostView(renderer: bigR, frame: NSRect(x: 0, y: 0, width: 960, height: 540))
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 540),
                         styleMask: [.titled, .closable, .resizable, .miniaturizable],
                         backing: .buffered, defer: false)
        w.title = "40HX 专属渲染输出 — 渲染 100% 在 40HX（IOSurface → 核显采样上屏）"
        w.contentView = view
        w.isReleasedWhenClosed = false
        w.center()
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        renderWindow = w
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.bigWindowRenderer?.stop()
                self.bigWindowRenderer = nil
                self.renderWindow = nil
            }
        }
    }

    func runRenderSelfTest() {
        if renderSelfTestRunning { return }
        renderSelfTestRunning = true
        renderSelfTestText = "正在 40HX 渲染并交核显采样比对…"
        DispatchQueue.global(qos: .userInitiated).async {
            let res = runCrossGPUSelfTest()
            DispatchQueue.main.async {
                self.renderSelfTestOK = res.ok
                self.renderSelfTestText = res.detail
                self.renderSelfTestRunning = false
                self.appendLog("跨 GPU 渲染自检：\(res.ok ? "PASS" : "FAIL")")
            }
        }
    }

    // MARK: 指定程序列表

    private static let progDefaultsKey = "CMP40HXRenderProgramsV1"

    func loadPrograms() {
        guard let data = UserDefaults.standard.data(forKey: Self.progDefaultsKey),
              let arr = try? JSONDecoder().decode([RenderProgram].self, from: data) else { return }
        programs = arr
    }

    func addRenderProgramEntry(name: String, path: String) {
        if !programs.contains(where: { $0.path == path }) {
            programs.append(RenderProgram(name: name, path: path))
            savePrograms()
            appendLog("已添加指定程序：\(name)")
        }
    }

    private func savePrograms() {
        if let data = try? JSONEncoder().encode(programs) {
            UserDefaults.standard.set(data, forKey: Self.progDefaultsKey)
        }
    }

    func addProgramViaPanel() {
        let p = NSOpenPanel()
        p.title = "选择要添加到 40HX 监控/启动列表的程序"
        p.message = "可选择 .app 应用包或具有执行权限的程序文件（第三方 App 能否用 40HX 取决于其自身是否支持）"
        p.canChooseFiles = true
        p.canChooseDirectories = false
        p.allowsMultipleSelection = false
        p.allowedContentTypes = [] // 空数组 = 不限制类型；下方再校验 .app 或执行权限
        guard p.runModal() == .OK, let url = p.url else { return }
        let path = url.path
        if !path.hasSuffix(".app") && !FileManager.default.isExecutableFile(atPath: path) {
            let a = NSAlert()
            a.messageText = "该文件不是可执行程序"
            a.informativeText = "请选择 .app 应用包，或带有可执行权限的命令行程序。"
            a.runModal()
            return
        }
        let name = url.deletingPathExtension().lastPathComponent
        if !programs.contains(where: { $0.path == path }) {
            programs.append(RenderProgram(name: name, path: path))
            savePrograms()
            appendLog("已添加指定程序：\(name)")
        }
    }

    func removeProgram(_ id: UUID) {
        if let proc = trackedProcs[id], proc.isRunning { proc.terminate() }
        programs.removeAll { $0.id == id }
        programStatus[id] = nil
        progWatchStart[id] = nil
        progPeakUtil[id] = nil
        savePrograms()
    }

    func updateProgramEnv(_ id: UUID, env: String) {
        if let i = programs.firstIndex(where: { $0.id == id }) {
            programs[i].envText = env
            savePrograms()
        }
    }

    func launchProgram(_ prog: RenderProgram, useCustomEnv: Bool) {
        let url = URL(fileURLWithPath: prog.path)
        if useCustomEnv && prog.envText.trimmingCharacters(in: .whitespaces).isEmpty {
            programStatus[prog.id] = "请先填写环境变量（格式 KEY=VALUE，多个用空格分隔）"
            return
        }
        if !useCustomEnv && prog.path.hasSuffix(".app") {
            let cfg = NSWorkspace.OpenConfiguration()
            cfg.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: cfg) { [weak self] _, err in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if let err {
                        self.programStatus[prog.id] = "启动失败：\(err.localizedDescription)"
                    } else {
                        self.progWatchStart[prog.id] = Date()
                        self.progPeakUtil[prog.id] = 0
                        self.programStatus[prog.id] = "已常规启动 · 正在观察 40HX 利用率…"
                    }
                }
            }
            return
        }
        // 直接启动可执行文件（支持自定义环境变量）
        var binURL = url
        if prog.path.hasSuffix(".app"), let b = Bundle(url: url), let exe = b.executableURL {
            binURL = exe
        }
        guard FileManager.default.isExecutableFile(atPath: binURL.path) else {
            programStatus[prog.id] = "可执行文件不可运行：\(binURL.lastPathComponent)"
            return
        }
        let p = Process()
        p.executableURL = binURL
        var env = ProcessInfo.processInfo.environment
        if useCustomEnv {
            let tokens = prog.envText.split { $0 == " " || $0 == "\t" || $0 == "\n" }.map(String.init)
            var applied: [String] = []
            for t in tokens {
                if let eq = t.firstIndex(of: "=") {
                    let k = String(t[..<eq])
                    let v = String(t[t.index(after: eq)...])
                    if !k.isEmpty && k.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) {
                        env[k] = v; applied.append(k)
                    }
                }
            }
            programStatus[prog.id] = "以环境变量 \(applied.joined(separator: ", ")) 启动中…"
        } else {
            programStatus[prog.id] = "以自定义进程方式启动中…"
        }
        p.environment = env
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do {
            try p.run()
            trackedProcs[prog.id] = p
            progWatchStart[prog.id] = Date()
            progPeakUtil[prog.id] = 0
            let tag = useCustomEnv ? "（带自定义环境变量）" : ""
            programStatus[prog.id] = "运行中 PID \(p.processIdentifier) \(tag) · 观察 40HX 利用率…"
            appendLog("启动程序 \(prog.name)\(tag) PID=\(p.processIdentifier)")
        } catch {
            programStatus[prog.id] = "启动失败：\(error.localizedDescription)"
        }
    }

    func terminateProgram(_ prog: RenderProgram) {
        if let proc = trackedProcs[prog.id], proc.isRunning {
            proc.terminate()
            programStatus[prog.id] = "已终止"
        } else if prog.path.hasSuffix(".app"), let bid = Bundle(url: URL(fileURLWithPath: prog.path))?.bundleIdentifier {
            for app in NSRunningApplication.runningApplications(withBundleIdentifier: bid) { app.terminate() }
            programStatus[prog.id] = "已发送退出请求"
        } else {
            programStatus[prog.id] = "该程序不是由本工具直接托管的进程（请在程序内退出）"
        }
    }

    private func isProgramRunningNow(_ prog: RenderProgram) -> Bool {
        if let p = trackedProcs[prog.id] { return p.isRunning }
        if prog.path.hasSuffix(".app"), let bid = Bundle(url: URL(fileURLWithPath: prog.path))?.bundleIdentifier {
            return !NSRunningApplication.runningApplications(withBundleIdentifier: bid).isEmpty
        }
        return false
    }

    func monitorProgramsTick() {
        for prog in programs {
            guard let start = progWatchStart[prog.id] else { continue }
            let running = isProgramRunningNow(prog)
            if !running {
                if let old = programStatus[prog.id], old.hasPrefix("运行中") {
                    let pk = progPeakUtil[prog.id] ?? 0
                    programStatus[prog.id] = "已退出 · 运行期间 40HX 峰值利用率 \(pk)%"
                }
                progWatchStart[prog.id] = nil
                continue
            }
            let secs = Int(Date().timeIntervalSince(start))
            let peak = max(progPeakUtil[prog.id] ?? 0, thermal.gpuUtil)
            progPeakUtil[prog.id] = peak
            if secs >= 3 {
                if peak >= 5 {
                    programStatus[prog.id] = "运行中 \(secs)s · 期间 40HX 峰值利用率 \(peak)%（有 40HX 负载）"
                } else {
                    programStatus[prog.id] = "运行中 \(secs)s · 40HX 利用率仍 ~0%（未观察到 40HX 负载）"
                }
            }
        }
    }

    /// 启用自定义风扇曲线（复用同一 root 守护；首次启动守护需一次管理员授权，之后免密码）
    func applyCustomFanCurve(points: [FanCurvePoint], interp: Bool) async {
        if fanBusy { return }
        let clean = points.sorted { $0.temp < $1.temp }.prefix(16).map { FanCurvePoint(temp: max(20, min(100, $0.temp.rounded())), pct: max(20, min(100, $0.pct.rounded()))) }
        guard clean.count >= 2 else { fanStatusMsg = "风扇曲线至少需要 2 个控制点"; return }
        fanCurvePoints = clean
        fanCurveStep = interp
        fanBusy = true
        fanStatusMsg = "正在应用自定义风扇曲线…"

        if isFanDaemonProcessAlive() {
            let st = readFanStatusFile()
            let s = max(fanSeq, st.lastSeq) + 1
            fanSeq = s
            writeFanCmdFile(seq: s, mode: "curve", pct: st.appliedPct, tempMax: Int(fanTempLimit),
                            lease: Int(Date().timeIntervalSince1970) + 22, interp: interp, points: clean)
            fanStatusMsg = "自定义风扇曲线已下发（\(clean.count) 个控制点，免密码）"
            appendLog("风扇自定义曲线下发：\(clean.count) 个控制点")
            fanBusy = false
            return
        }

        guard let helperSrc = ensureHelperCopy() else { fanStatusMsg = "内置 helper 不可用"; fanBusy = false; return }
        fanSeq = 1
        writeFanCmdFile(seq: 1, mode: "curve", pct: Int(clean[0].pct), tempMax: Int(fanTempLimit),
                        lease: Int(Date().timeIntervalSince1970) + 600, interp: interp, points: clean)
        let helperRun = "/tmp/cmp40hx-fan-helper-\(getuid())"
        let cmd = "mkdir -p \(fanDir); cp \(helperSrc) \(helperRun); chmod 755 \(helperRun); " +
                  "\(helperRun) fanmon --ctl \(fanCtlPath) --status \(fanStatusPath) --log \(fanLogPath) " +
                  "</dev/null >\(fanDaemonOutPath) 2>&1 & echo FANMON_PID=$!"
        appendLog("请求管理员授权启动风扇守护（自定义风扇曲线）")
        let r = await Self.runOsaAdmin(cmd)
        if r.code != 0 {
            fanStatusMsg = "管理员授权被取消或失败，风扇保持原状"
            fanBusy = false
            return
        }
        writeFanCmdFile(seq: 1, mode: "curve", pct: Int(clean[0].pct), tempMax: Int(fanTempLimit),
                        lease: Int(Date().timeIntervalSince1970) + 22, interp: interp, points: clean)
        var ok = false
        for _ in 0..<25 {
            try? await Task.sleep(nanoseconds: 200_000_000)
            refreshFanDaemonStatusFromDisk()
            if fanDaemonState.appliedMode == "curve" && fanDaemonState.present { ok = true; break }
        }
        fanStatusMsg = ok ? "自定义风扇曲线已生效（守护运行中）" : "守护未确认曲线状态，请查看守护日志"
        appendLog("风扇曲线守护启动结果：\(ok ? "成功" : "未确认")")
        fanBusy = false
    }
}
