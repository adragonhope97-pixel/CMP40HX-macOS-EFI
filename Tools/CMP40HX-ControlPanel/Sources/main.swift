// main.swift — CMP 40HX Gen2 → Gen3 图形化切换器
// 实时读回 NVIDIA RM 的 PCIe 链路状态（LCAP / LNKSTA / GEN_INFO），
// 以「切换路径（4 步）」展示前置条件与完成度，一键（管理员）下发 SET_PCIE_SPEED(2) → (3)。

import SwiftUI
import AppKit
import IOKit
import UniformTypeIdentifiers

// MARK: - 模型

struct SwitchRecord: Identifiable {
    let id = UUID()
    let time: String
    let mode: String
    let label: String
    let before: LinkSnapshot
    let after: LinkSnapshot
    let success: Bool
    let verdict: String
    let detail: String
}

enum StepState {
    case done      // 已完成
    case pending   // 待执行（条件已满足）
    case blocked   // 被前置条件阻塞
}

struct StepItem: Identifiable {
    let id = UUID()
    let number: Int
    let title: String
    let detail: String
    let state: StepState
}

struct LogLine: Identifiable {
    let id = UUID()
    let time: String
    let text: String
}

struct EnvCheck: Identifiable {
    let id = UUID()
    let ok: Bool
    let title: String
    let detail: String
}

struct KextRow: Identifiable {
    let name: String
    let path: String
    let version: String
    let mtimeText: String
    let loaded: Bool
    let repoAvailable: Bool
    var id: String { name }
}

extension LinkSnapshot {
    var lcapText: String { ok ? String(format: "0x%08x · max Gen%d x%d", lcap, maxGen, maxWidth) : "—" }
    var lnkText: String { ok ? String(format: "0x%08x · Gen%d x%d · %@", lnksta, curGen, curWidth, speedText) : "—" }
    var genText: String {
        guard ok else { return "—" }
        return genInfoAvailable ? String(format: "0x%08x · cap=Gen%d cur=Gen%d", genInfo, capGen, currGen)
                                : "0x00000000 · 不可用"
    }
}

// MARK: - ViewModel

@MainActor
final class SwitchViewModel: ObservableObject {
    @Published var snapshot = LinkSnapshot()
    @Published var hostLcap: UInt32?
    @Published var autoRefresh = true
    @Published var busy = false
    @Published var logLines: [LogLine] = []
    @Published var driverOK = false
    @Published var driverInfo = "检测中…"
    @Published var bootArgs = ""
    @Published var bootArgsOK = false
    @Published var lastUpdated: Date?
    @Published var lastSwitch: SwitchRecord?
    @Published var statusMessage = ""
    @Published var tab: Int = 0
    // 开机自动 Gen3
    @Published var autoInstalled = false
    @Published var autoLoaded = false
    @Published var autoLogTail: [String] = []
    @Published var autoCheckedAt: Date?
    @Published var autoWorking = false
    // 带宽基准
    @Published var benchmarkRunning = false
    @Published var benchCompareRunning = false
    @Published var benchStage = ""
    @Published var benchResults: [BandwidthResult] = []
    let benchBufferMiB = 256
    let benchIterations = 5
    // 环境体检
    @Published var envChecks: [EnvCheck] = []
    @Published var envCheckedAt: Date?
    @Published var envRunning = false
    @Published var envRepairing = false
    @Published var envMeta = ""
    @Published var envRepairNote = ""
    // 扩展驱动体检与补全（/Library/Extensions）
    @Published var kextRows: [KextRow] = []
    @Published var kextScanned = false
    @Published var kextBusy = false
    @Published var kextNote = ""
    // 温度与风扇（只读轮询免 root；手动风扇由 root fanmon 守护执行，一次授权多次调节）
    @Published var thermal = ThermalFanData()
    @Published var tempHistory: [Double] = []
    @Published var fanDaemonState = FanDaemonState()
    @Published var fanSliderPct: Double = 50
    @Published var fanTempLimit: Double = 85
    @Published var fanBusy = false
    @Published var fanStatusMsg = ""
    // 40HX 专属渲染
    @Published var renderPreviewOn = false
    @Published var renderStress = 2
    @Published var renderStatsText = "渲染器未启动"
    @Published var renderSelfTestText = "尚未运行跨 GPU 像素自检"
    @Published var renderSelfTestOK: Bool? = nil
    @Published var renderSelfTestRunning = false
    @Published var renderDeviceNames = "未初始化"
    @Published var programs: [RenderProgram] = []
    @Published var programStatus: [UUID: String] = [:]
    private var tickCount = 0
    var fanPoller: FanSensorPoller?
    var fanSeq: Int = 1
    var fanTickCount = 0
    var fanLastReportedState = ""
    var renderRunner: CrossGPURenderer?
    var bigWindowRenderer: CrossGPURenderer?
    var renderWindow: NSWindow?
    var trackedProcs: [UUID: Process] = [:]
    var progWatchStart: [UUID: Date] = [:]
    var progPeakUtil: [UUID: Int] = [:]

    // —— 显卡高级控制与监控扩展（RUSD 共享内存遥测 / 自定义风扇曲线 / 悬浮窗 / 烤机 / CSV 日志 / 全局热键） ——
    @Published var fanCurvePoints: [FanCurvePoint] = FanCurvePreset.all[1].points
    @Published var fanCurveStep = false
    @Published var abt = RUSDTelemetry()
    @Published var abHistTemp: [Double] = []
    @Published var abHistPower: [Double] = []
    @Published var abHistCore: [Double] = []
    @Published var abHistMem: [Double] = []
    @Published var abHistUtil: [Double] = []
    @Published var abHistFan: [Double] = []
    @Published var abPollMs = 200
    @Published var abProfiles: [ABFanProfile] = ABFanProfile.defaults()
    @Published var abActiveProfile = 1
    @Published var abApplyOnLaunch = false
    @Published var abHudVisible = false
    @Published var abHudOpacity: Double = 0.86
    @Published var abHudCompact = false
    @Published var abHudLocked = false
    @Published var abHudTopLevel = false
    @Published var abHudFontScale: Double = 1.0
    @Published var abBurnRunning = false
    @Published var abBurnLoad: Double = 3
    @Published var abBurnScene = 0
    @Published var abBurnUncapped = true
    @Published var abBurnDurationMin: Double = 5
    @Published var abBurnStatsText = "烤机未运行"
    @Published var abBurnResultText = "尚无烤机结果"
    @Published var abBurnResultOK: Bool? = nil
    @Published var abBurnMaxTemp: Double = 0
    @Published var abBurnMaxPower: Double = 0
    @Published var abBurnPeakCore: Double = 0
    @Published var abBurnFPSHist: [Double] = []
    @Published var abCSVLogging = false
    @Published var abCSVRowCount = 0
    @Published var abCSVPath = ""
    @Published var abCSVIntervalMs = 500
    @Published var abLastSnapshotPath = ""
    @Published var abStatusMsg = ""

    var abWorker: RUSDPollWorker?
    var abHotKeys: GlobalHotKeys?
    var abHudCtl = HUDController()
    var abBurnEngine: GPUBurnEngine?
    var abBurnStartWall: Date = Date()
    var abBurnSummaryDone = false
    var abCSVHandle: FileHandle?
    var abLastCSVWrite: Date = Date()
    var abTelemetryStarted = false
    var abPollingActive = false

    let osVersion: String = {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }()

    private let session = RMLinkSession()
    private let snapshotQueue = DispatchQueue(label: "com.cmp40hx.rm.snapshot", qos: .utility)
    private var snapshotInFlight = false
    private var helperPathCache: String?

    init() {
        refresh()
        refreshHostInfo()
        refreshAutoStatus()
        loadPrograms()
        initFanPoller()
        if let s = ProcessInfo.processInfo.environment["CMP40HX_INITIAL_TAB"], let n = Int(s) {
            tab = n
        }
        initGPUControlFeatures()
    }

    func tick() {
        tickThermalAndFan()
        updateABPollingWanted()
        guard autoRefresh, !busy else { return }
        refresh()
        if hostLcap == nil && snapshot.ok { refreshHostInfo() }
        tickCount += 1
        if tab == 1 && tickCount % 4 == 0 && !autoWorking { refreshAutoStatus() }
    }

    func refresh() {
        // 非阻塞刷新：RM snapshot() 内部为同步 IOConnectCallMethod，禁止在主线程执行（RM 慢响应时会冻住整个 App）
        guard !snapshotInFlight else { return }
        snapshotInFlight = true
        snapshotQueue.async { [weak self] in
            guard let self else { return }
            let snap = self.session.snapshot()
            DispatchQueue.main.async {
                self.snapshot = snap
                self.lastUpdated = Date()
                self.snapshotInFlight = false
            }
        }
    }

    func refreshAll() {
        refresh()
        refreshHostInfo()
    }

    // MARK: 宿主信息（ioreg 缓存能力 / nvram boot-args / 驱动加载）

    func refreshHostInfo() {
        DispatchQueue.global(qos: .userInitiated).async {
            let hostCap = Self.readHostLinkCap()
            let nv = Self.findNVRAM()
            var argsText = ""
            if let nv {
                argsText = Self.runSimple(nv, ["boot-args"]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            var drvLine = ""
            let loaded = Self.runSimple("/usr/bin/kmutil", ["showloaded"])
            for line in loaded.components(separatedBy: .newlines) {
                if line.contains("com.cmp40hx.nvrm7") { drvLine = line.trimmingCharacters(in: .whitespaces); break }
            }
            if drvLine.isEmpty {
                let ireg = Self.runSimple("/usr/sbin/ioreg", ["-r", "-c", "NVRM", "-l", "-w0"])
                if ireg.contains("com.cmp40hx.nvrm7") { drvLine = "NVRM 节点已发布（com.cmp40hx.nvrm7）" }
            }
            let drvOK = !drvLine.isEmpty
            let resolvedArgs: String
            if let r = argsText.range(of: "boot-args") {
                resolvedArgs = String(argsText[r.upperBound...]).trimmingCharacters(in: CharacterSet(charactersIn: "\t \n"))
            } else { resolvedArgs = argsText }
            let argsOK = resolvedArgs.contains("RMPcieLinkSpeed=0x5") && resolvedArgs.contains("EnablePCIeGen3")
            DispatchQueue.main.async {
                self.hostLcap = hostCap
                self.driverOK = drvOK
                self.driverInfo = drvOK ? Self.compactDriverLine(drvLine) : "未检测到 com.cmp40hx.nvrm7"
                self.bootArgs = resolvedArgs
                self.bootArgsOK = argsOK
            }
        }
    }

    nonisolated private static func compactDriverLine(_ line: String) -> String {
        var parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        if let idx = parts.firstIndex(where: { $0.contains("com.cmp40hx.nvrm7") }) {
            parts = Array(parts[idx...])
        }
        return parts.joined(separator: " ")
    }

    nonisolated private static func findNVRAM() -> String? {
        for p in ["/usr/sbin/nvram", "/usr/bin/nvram"] where FileManager.default.isExecutableFile(atPath: p) { return p }
        return nil
    }

    nonisolated private static func runSimple(_ path: String, _ args: [String]) -> String {
        guard FileManager.default.isExecutableFile(atPath: path) else { return "" }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        do { try p.run() } catch { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(data: data, encoding: .utf8) ?? ""
    }

    /// 读取 IOPCIFamily 在开机枚举时记录的硬件链路能力（IOPCIExpressLinkCapabilities）。
    /// 这是缓存属性，但正好可用来区分「EFI 是否解锁（开机枚举时能力是否已是 Gen3）」与「RM 是否承认 Gen3」。
    nonisolated private static func readHostLinkCap() -> UInt32? {
        func u32(_ v: Any?) -> UInt32? {
            if let d = v as? Data, d.count >= 4 { return d.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }.littleEndian }
            if let n = v as? NSNumber { return n.uint32Value }
            return nil
        }
        var iter: io_iterator_t = 0
        guard let match = IOServiceMatching("IOPCIDevice"),
              IOServiceGetMatchingServices(kIOMainPortDefault, match, &iter) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iter) }
        while case let svc = IOIteratorNext(iter), svc != 0 {
            defer { IOObjectRelease(svc) }
            var ref: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(svc, &ref, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let props = ref?.takeRetainedValue() as? [String: Any] else { continue }
            guard u32(props["vendor-id"]) == 0x10DE else { continue }
            // class-code 低 24 位为 PCI class code：bits[23:16] = base class（0x03 = 显示控制器）
            let baseClass = ((u32(props["class-code"]) ?? 0) >> 16) & 0xFF
            guard baseClass == 0x03 else { continue }
            if let cap = u32(props["IOPCIExpressLinkCapabilities"]), cap != 0 { return cap }
        }
        return nil
    }

    // MARK: 判定

    var hostCapGen: Int? { hostLcap.map { Int($0 & 0xF) } }
    /// RM 当前报告的能力是否已到 Gen3
    var rmCapGen3: Bool { snapshot.ok && (snapshot.genInfoAvailable ? snapshot.capGen >= 3 : snapshot.maxGen >= 3) }
    /// EFI 解锁是否生效：IOPCI 开机能力已是 Gen3，或 RM 已报告 Gen3 能力
    var efiUnlocked: Bool { snapshot.ok && (rmCapGen3 || (hostCapGen ?? 0) >= 3) }
    /// RM 是否已承认 Gen3 且未禁用调速
    var rmPermits: Bool { rmCapGen3 && !snapshot.speedChangesDisabled }
    /// 允许下发调速请求（Gen2→Gen3）的先决条件
    var canSwitch: Bool { snapshot.ok && rmPermits }
    var isGen3: Bool { snapshot.ok && snapshot.isGen3 }

    var steps: [StepItem] {
        let s = snapshot
        guard s.ok else {
            return (1...4).map { StepItem(number: $0, title: Self.stepTitle($0), detail: "等待 RM 实时读回…", state: .blocked) }
        }
        let rmCapText = s.genInfoAvailable ? "RM cap=Gen\(s.capGen)" : "RM LCAP max=Gen\(s.maxGen)"
        let hostText: String = hostLcap.map { String(format: "IOPCI 能力 0x%08x · max Gen%d", $0, Int($0 & 0xF)) } ?? "IOPCI 能力未读到"

        let step1: StepItem
        if efiUnlocked {
            step1 = StepItem(number: 1, title: "EFI 解锁",
                             detail: "\(hostText) · \(rmCapText)", state: .done)
        } else {
            step1 = StepItem(number: 1, title: "EFI 解锁",
                             detail: "未解锁（\(hostText) · \(rmCapText)）。完全关机 → 开机在选择器选「CMP40HX Gen3 Unlock (EFI)」→ 回选择器进 macOS",
                             state: .blocked)
        }

        let step2: StepItem
        if rmPermits {
            step2 = StepItem(number: 2, title: "RM 许可",
                             detail: "RMPcieLinkSpeed=0x5 已生效 · speedChangesDisabled=false" + (bootArgsOK ? "" : " · nvram 中未读到 boot-args"),
                             state: .done)
        } else if efiUnlocked {
            step2 = StepItem(number: 2, title: "RM 许可",
                             detail: "EFI 已解锁但 \(rmCapText)：注册表许可未生效（检查 nvregdwords 与 NVRM 的 os_strtoul 修复）",
                             state: .blocked)
        } else {
            step2 = StepItem(number: 2, title: "RM 许可",
                             detail: "boot-args 许可\(bootArgsOK ? "存在" : "缺失")（EnablePCIeGen3=1; RMPcieLinkSpeed=0x5）；需先完成步骤 1",
                             state: .blocked)
        }

        let gen2OK = s.curGen >= 2 && s.curWidth == 16
        let step3: StepItem
        if gen2OK {
            step3 = StepItem(number: 3, title: "训练 Gen2", detail: "已到 Gen\(s.curGen) x\(s.curWidth)（SET_PCIE_SPEED(2) 已生效）", state: .done)
        } else {
            step3 = StepItem(number: 3, title: "训练 Gen2",
                             detail: String(format: "待执行 SET_PCIE_SPEED(2) · 当前 Gen%d x%d · %@", s.curGen, s.curWidth, s.speedText),
                             state: canSwitch ? .pending : .blocked)
        }

        let gen3OK = s.curGen >= 3 && s.curWidth == 16
        let step4: StepItem
        if gen3OK {
            step4 = StepItem(number: 4, title: "训练 Gen3", detail: String(format: "LNKSTA 0x%08x · Gen3 x16\n8.0 GT/s · 判据通过", s.lnksta), state: .done)
        } else {
            step4 = StepItem(number: 4, title: "训练 Gen3",
                             detail: "待执行 SET_PCIE_SPEED(3) · 当前 Gen\(s.curGen) x\(s.curWidth)",
                             state: canSwitch ? .pending : .blocked)
        }
        return [step1, step2, step3, step4]
    }

    nonisolated private static func stepTitle(_ n: Int) -> String {
        switch n {
        case 1: return "EFI 解锁"
        case 2: return "RM 许可"
        case 3: return "训练 Gen2"
        default: return "训练 Gen3"
        }
    }

    var headline: (title: String, detail: String, color: Color) {
        let s = snapshot
        if !s.ok {
            return ("无法读取 RM 链路状态",
                    s.errorText ?? "请确认 NVRM.kext（com.cmp40hx.nvrm7）与 NVAccel 已加载。",
                    .red)
        }
        if !efiUnlocked {
            return ("Gen3 能力未解锁（本次启动未走 EFI 解锁）",
                    "熔丝 shadow 是易失的。请完全关机 → 开机在 OpenCore 选择器运行「CMP40HX Gen3 Unlock (EFI)」→ 再选 macOS，回到这里点「一键切换」。",
                    .orange)
        }
        if !rmPermits {
            let why = s.speedChangesDisabled ? "speedChangesDisabled=true" : "RM 报告 cap=Gen\(s.genInfoAvailable ? s.capGen : s.maxGen)"
            return ("EFI 解锁生效，但 RM 尚未承认 Gen3",
                    "IOPCI 能力已到 Gen3，但 \(why)。检查 boot-args 的 nvregdwords=EnablePCIeGen3=1;RMPcieLinkSpeed=0x5 与 NVRM 的 os_strtoul 修复。",
                    .orange)
        }
        if s.isGen3 {
            return ("已完成：PCIe Gen3 x16（8.0 GT/s）",
                    String(format: "LNKSTA=0x%08x · Gen3 x16 · LCAP=0x%08x（max Gen3 x16）· 链路运行在 Gen3。", s.lnksta, s.lcap),
                    .green)
        }
        if s.curGen == 2 {
            return ("当前 Gen2 x16，可一键切到 Gen3",
                    "点击「一键切换：Gen2 → Gen3」并输入管理员密码，约 1–2 秒内徽标变为 Gen3 x16。",
                    .orange)
        }
        return ("当前 Gen1 x16，可一键切到 Gen3",
                "点击「一键切换：Gen2 → Gen3」并输入管理员密码（内部先 SET_PCIE_SPEED(2) 再 SET_PCIE_SPEED(3)）。",
                .orange)
    }

    var gateHint: String {
        if busy { return "等待管理员授权…（请在系统弹窗中输入密码）" }
        let s = snapshot
        if !s.ok { return "先决条件未满足：RM 实时读回不可用" }
        if !efiUnlocked { return "先决条件未满足：先完成冷启动 EFI 解锁（见步骤 1）" }
        if !rmPermits { return "先决条件未满足：RM 未承认 Gen3 能力（见步骤 2）" }
        if s.isGen3 { return "已达成 Gen3 x16；可再次下发复测，或回落 Gen1 验证读数为实时值" }
        return "就绪：点击右侧按钮将下发 SET_PCIE_SPEED(2) → SET_PCIE_SPEED(3)"
    }

    // MARK: 日志

    func appendLog(_ text: String) {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        for line in text.components(separatedBy: .newlines) where !line.trimmingCharacters(in: .whitespaces).isEmpty {
            logLines.append(LogLine(time: f.string(from: Date()), text: line))
        }
        if logLines.count > 400 { logLines.removeFirst(logLines.count - 400) }
    }

    // MARK: 管理员动作

    func ensureHelperCopy() -> String? {
        if let cached = helperPathCache, FileManager.default.isExecutableFile(atPath: cached) { return cached }
        let src: URL
        if let env = ProcessInfo.processInfo.environment["CMP40HX_HELPER_SRC"],
           FileManager.default.isExecutableFile(atPath: env) {
            src = URL(fileURLWithPath: env)
        } else if let bundled = Bundle.main.url(forResource: "cmp40hx-gen3-helper", withExtension: nil) {
            src = bundled
        } else {
            return nil
        }
        let dstPath = "/tmp/cmp40hx-gen3-helper-\(getuid())"
        let fm = FileManager.default
        do {
            if fm.fileExists(atPath: dstPath) { try fm.removeItem(atPath: dstPath) }
            try fm.copyItem(atPath: src.path, toPath: dstPath)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dstPath)
            helperPathCache = dstPath
            return dstPath
        } catch {
            return nil
        }
    }

    func confirm(_ title: String, _ info: String) -> Bool {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = info
        a.alertStyle = .warning
        a.addButton(withTitle: "继续")
        a.addButton(withTitle: "取消")
        return a.runModal() == .alertFirstButtonReturn
    }

    // MARK: 通用进程 / 管理员脚本执行

    nonisolated static func exec(_ path: String, _ args: [String]) -> (code: Int32, out: String) {
        guard FileManager.default.isExecutableFile(atPath: path) else { return (-1, "") }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do { try p.run() } catch { return (-1, error.localizedDescription) }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(data: data, encoding: .utf8) ?? "")
    }

    /// 以管理员执行一段 shell 命令：osascript … with administrator privileges
    nonisolated static func runOsaAdmin(_ command: String) async -> (code: Int32, raw: String) {
        await withCheckedContinuation { (cont: CheckedContinuation<(Int32, String), Never>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let osa = Process()
                osa.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                osa.arguments = ["-e", "do shell script \"\(command) 2>&1; echo EXIT=$?\" with administrator privileges"]
                let pipe = Pipe()
                osa.standardOutput = pipe
                osa.standardError = pipe
                var out = ""
                var code: Int32 = -1
                do {
                    try osa.run()
                    out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                    osa.waitUntilExit()
                    code = osa.terminationStatus
                } catch {
                    out = "无法启动 osascript：\(error.localizedDescription)"
                }
                cont.resume(returning: (code, out))
            }
        }
    }

    nonisolated static func parseOut(_ raw: String) -> (lines: [String], kv: [String: String], exit: Int32) {
        let lines = raw.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var kv: [String: String] = [:]
        var exit: Int32 = 0
        for l in lines {
            if let r = l.range(of: "="), !l.contains(" -> ") {
                let k = String(l[..<r.lowerBound])
                if !k.isEmpty && !k.contains(" ") { kv[k] = String(l[r.upperBound...]) }
            }
            if l.hasPrefix("EXIT="), let v = Int32(l.dropFirst(5)) { exit = v }
        }
        return (lines, kv, exit)
    }

    private func scriptURL(_ name: String) -> URL? {
        if let dir = ProcessInfo.processInfo.environment["CMP40HX_SCRIPTS_DIR"] {
            let u = URL(fileURLWithPath: dir).appendingPathComponent(name + ".sh")
            if FileManager.default.isReadableFile(atPath: u.path) { return u }
        }
        return Bundle.main.url(forResource: name, withExtension: "sh")
    }

    private func helperSourceURL() -> URL? {
        if let env = ProcessInfo.processInfo.environment["CMP40HX_HELPER_SRC"],
           FileManager.default.isExecutableFile(atPath: env) {
            return URL(fileURLWithPath: env)
        }
        return Bundle.main.url(forResource: "cmp40hx-gen3-helper", withExtension: nil)
    }

    // MARK: 调速（切换页）

    /// 执行一次管理员调速：osascript … with administrator privileges → helper <mode>
    func performSwitch(mode: String, label: String) {
        guard !busy, !benchCompareRunning, !benchmarkRunning else { return }
        guard let helper = ensureHelperCopy() else {
            appendLog("✗ 未找到内置 helper（cmp40hx-gen3-helper）")
            return
        }
        let before = snapshot
        busy = true
        statusMessage = "等待管理员授权…"
        appendLog("→ 管理员执行：\(label)（helper \(mode)）")
        Task { await performSwitchAsync(helper: helper, mode: mode, label: label, before: before) }
    }

    private func performSwitchAsync(helper: String, mode: String, label: String, before: LinkSnapshot) async {
        let res = await Self.runOsaAdmin("'\(helper)' \(mode)")
        busy = false
        statusMessage = ""
        let parsed = Self.parseOut(res.raw)
        let canceled = res.raw.contains("User canceled") || res.raw.contains("execution error")
        for l in parsed.lines { appendLog("  " + l) }
        let after = session.snapshot()
        snapshot = after
        lastUpdated = Date()
        let rec = makeRecord(mode: mode, label: label, before: before, after: after,
                             output: parsed.lines, procCode: res.code, canceled: canceled)
        lastSwitch = rec
        appendLog(rec.success ? "✓ \(rec.verdict)：\(rec.detail)" : "✗ \(rec.verdict)：\(rec.detail)")
    }

    // MARK: 开机自动 Gen3 守护

    func refreshAutoStatus() {
        DispatchQueue.global(qos: .utility).async {
            let installed = FileManager.default.fileExists(atPath: "/Library/LaunchDaemons/com.cmp40hx.gen3auto.plist")
            var loaded = false
            if installed { loaded = Self.exec("/bin/launchctl", ["print", "system/com.cmp40hx.gen3auto"]).code == 0 }
            var tail: [String] = []
            if let txt = try? String(contentsOfFile: "/Library/Logs/CMP40HX-gen3auto.log", encoding: .utf8) {
                tail = txt.components(separatedBy: .newlines).filter { !$0.isEmpty }
                if tail.count > 14 { tail = Array(tail.suffix(14)) }
            }
            DispatchQueue.main.async {
                self.autoInstalled = installed
                self.autoLoaded = loaded
                self.autoLogTail = tail
                self.autoCheckedAt = Date()
            }
        }
    }

    func installAutoDaemon() {
        guard !autoWorking, !busy, !benchCompareRunning else { return }
        guard let script = scriptURL("gen3auto-install"), let helperSrc = helperSourceURL() else {
            appendLog("✗ 缺少内置文件（gen3auto-install.sh / cmp40hx-gen3-helper）")
            return
        }
        autoWorking = true
        appendLog("→ 安装开机自动 Gen3 守护（管理员）…")
        Task {
            let res = await Self.runOsaAdmin("bash '\(script.path)' install '\(helperSrc.path)'")
            let p = Self.parseOut(res.raw)
            for l in p.lines { self.appendLog("  " + l) }
            self.autoWorking = false
            let ok = p.kv["INSTALLED"] == "1" && p.kv["LOADED"] == "1"
            if ok {
                self.appendLog("✓ 开机自动 Gen3 已安装并启用（RunAtLoad；日志 /Library/Logs/CMP40HX-gen3auto.log）")
            } else {
                self.appendLog("✗ 开机自动 Gen3 安装未完成" + (p.kv["ERROR"].map { "：\($0)" } ?? ""))
            }
            self.refreshAutoStatus()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { self.refreshAutoStatus() }
        }
    }

    func uninstallAutoDaemon() {
        guard !autoWorking, !busy, !benchCompareRunning else { return }
        guard let script = scriptURL("gen3auto-install") else { appendLog("✗ 缺少内置脚本 gen3auto-install.sh"); return }
        autoWorking = true
        appendLog("→ 卸载开机自动 Gen3 守护（管理员）…")
        Task {
            let res = await Self.runOsaAdmin("bash '\(script.path)' uninstall")
            let p = Self.parseOut(res.raw)
            for l in p.lines { self.appendLog("  " + l) }
            self.autoWorking = false
            let ok = p.kv["INSTALLED"] == "0"
            self.appendLog(ok ? "✓ 开机自动 Gen3 已卸载（日志保留）" : "✗ 卸载未完成" + (p.kv["ERROR"].map { "：\($0)" } ?? ""))
            self.refreshAutoStatus()
        }
    }

    // MARK: 带宽基准

    func runBenchmarkNow() {
        guard !benchmarkRunning, !benchCompareRunning, !busy, !envRunning, !envRepairing, !autoWorking else { return }
        let s = snapshot
        guard s.ok else { appendLog("✗ 无法测试：RM 实时读回不可用"); return }
        benchmarkRunning = true
        benchStage = "运行 H2D / D2H / 设备内 copy…"
        appendLog("→ 带宽基准（当前链路 \(s.genLabel) · \(benchBufferMiB) MiB × \(benchIterations) 次）…")
        let snapGen = s.curGen, snapWidth = s.curWidth
        let mib = benchBufferMiB, iters = benchIterations
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let r = try runBandwidthTest(bufferMiB: mib, iterations: iters)
                let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
                let rec = BandwidthResult(time: f.string(from: Date()), gen: snapGen, width: snapWidth,
                                          h2dGBs: r.h2dGBs, d2hGBs: r.d2hGBs, d2dGBs: r.d2dGBs,
                                          bufferMiB: mib, iterations: iters)
                DispatchQueue.main.async {
                    self.benchmarkRunning = false
                    self.benchStage = ""
                    self.benchResults.append(rec)
                    if self.benchResults.count > 16 { self.benchResults.removeFirst(self.benchResults.count - 16) }
                    self.appendLog(String(format: "✓ 带宽 Gen%d x%d：H2D %.2f GB/s · D2H %.2f GB/s · 设备内 copy %.1f GB/s（%@）",
                                          snapGen, snapWidth, r.h2dGBs, r.d2hGBs, r.d2dGBs, r.device))
                }
            } catch {
                DispatchQueue.main.async {
                    self.benchmarkRunning = false
                    self.benchStage = ""
                    self.appendLog("✗ 带宽测试失败：\(error.localizedDescription)")
                }
            }
        }
    }

    func runBenchmarkCompare() {
        guard !benchmarkRunning, !benchCompareRunning, !busy, !envRunning, !envRepairing, !autoWorking else { return }
        guard canSwitch else { appendLog("✗ 无法开始各档对比：\(gateHint)"); return }
        guard let helper = ensureHelperCopy() else { appendLog("✗ 未找到内置 helper（cmp40hx-gen3-helper）"); return }
        benchCompareRunning = true
        benchResults.removeAll()
        appendLog("→ 各档带宽对比：Gen1 → Gen2 → Gen3（管理员；依次调用 helper 并测带宽，授权窗口可能只出现一次）")
        Task { await benchCompareAsync(helper: helper) }
    }

    private func benchCompareAsync(helper: String) async {
        let stages: [(Int, String, String)] = [(1, "gen1", "Gen1"), (2, "gen2", "Gen2"), (3, "gen3", "Gen3")]
        var failed = false
        for (i, item) in stages.enumerated() {
            let (level, mode, label) = item
            benchStage = "切换 \(label)（\(i + 1)/3）并请求管理员授权…"
            let res = await Self.runOsaAdmin("'\(helper)' \(mode)")
            let canceled = res.raw.contains("User canceled") || res.raw.contains("execution error")
            let p = Self.parseOut(res.raw)
            let statusLines = p.lines.filter { $0.hasPrefix("SET_PCIE_SPEED") }
            for l in statusLines { appendLog("  [\(label)] " + l) }
            let bad = statusLines.isEmpty || statusLines.contains { !$0.contains("status=0x0") }
            if canceled || p.exit != 0 || bad {
                appendLog("✗ \(label) 切换未成功" + (canceled ? "（已取消管理员授权）" : ""))
                failed = true; break
            }
            snapshot = session.snapshot()
            lastUpdated = Date()
            try? await Task.sleep(nanoseconds: 250_000_000)
            snapshot = session.snapshot()
            let snap = snapshot
            benchStage = "测试 \(label) 链路带宽（当前 \(snap.ok ? snap.genLabel : "未知")）…"
            appendLog("→ \(label) 链路已切换（\(snap.ok ? snap.genLabel : "未知")），运行带宽测试…")
            let mib = benchBufferMiB, iters = benchIterations
            let mres: Result<(device: String, h2dGBs: Double, d2hGBs: Double, d2dGBs: Double), Error> = await withCheckedContinuation { cont in
                DispatchQueue.global(qos: .userInitiated).async {
                    do { cont.resume(returning: .success(try runBandwidthTest(bufferMiB: mib, iterations: iters))) }
                    catch { cont.resume(returning: .failure(error)) }
                }
            }
            switch mres {
            case .success(let r):
                let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
                let rec = BandwidthResult(time: f.string(from: Date()), gen: snap.curGen, width: snap.curWidth,
                                          h2dGBs: r.h2dGBs, d2hGBs: r.d2hGBs, d2dGBs: r.d2dGBs,
                                          bufferMiB: mib, iterations: iters)
                benchResults.append(rec)
                appendLog(String(format: "  Gen%d x%d：H2D %.2f GB/s · D2H %.2f GB/s · 设备内 copy %.1f GB/s",
                                 snap.curGen, snap.curWidth, r.h2dGBs, r.d2hGBs, r.d2dGBs))
                if snap.curGen != level { appendLog("  ⚠ 期望停在 Gen\(level)，实测 Gen\(snap.curGen)（以实测为准）") }
            case .failure(let e):
                appendLog("✗ 带宽测试失败（\(label)）：\(e.localizedDescription)")
                failed = true
            }
            if failed { break }
        }
        if failed {
            appendLog("✗ 各档对比中断（当前 \(snapshot.genLabel)）；可再点「一键切换」恢复 Gen3")
        } else if let g1 = benchResults.first(where: { $0.gen == 1 }),
                  let g3 = benchResults.first(where: { $0.gen == 3 }), g1.h2dGBs > 0 {
            appendLog(String(format: "✓ 各档对比完成：H2D Gen1 %.2f → Gen3 %.2f GB/s（%.2f×）；D2H %.2f → %.2f GB/s（%.2f×）",
                             g1.h2dGBs, g3.h2dGBs, g3.h2dGBs / g1.h2dGBs,
                             g1.d2hGBs, g3.d2hGBs, g1.d2hGBs > 0 ? g3.d2hGBs / g1.d2hGBs : 0))
        } else {
            appendLog("✓ 各档对比完成")
        }
        benchStage = ""
        benchCompareRunning = false
    }

    // MARK: 环境体检与修复

    nonisolated private static let NVRM_SHA_V35 = "2dca251197e27e1538edbdbb094abd92c20c0cabb45035bbc2f1ca4db1d8aff1"
    nonisolated private static let UNLOCKER_SHA_V35 = "43fd27228f94fc9df801730d9c917971c0555f442c88df6aa86025c09695c89f"

    func runEnvCheck() {
        guard !envRunning, !envRepairing, !busy, !benchCompareRunning, !autoWorking else { return }
        guard scriptURL("gen3check") != nil else { appendLog("✗ 缺少内置脚本 gen3check.sh"); return }
        envRunning = true
        appendLog("→ 环境体检（只读读取 ESP，可能弹管理员密码）…")
        Task { await envCheckAsync() }
    }

    // MARK: 扩展驱动体检与补全（/Library/Extensions）

    nonisolated static let kextRepoNames = ["NVAccel", "NVRMFB", "NVRMAGDC"]

    func scanKexts() {
        guard !kextBusy else { return }
        kextBusy = true
        defer { kextBusy = false }
        let fm = FileManager.default
        let extDir = "/Library/Extensions"
        // kextstat 全量解析：ident → 版本（用于载入状态与「AuxKC/EFI 注入」扩展）
        var loadedInfo: [String: String] = [:]
        {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/sbin/kextstat")
            p.arguments = []
            let pipe = Pipe(); p.standardOutput = pipe; p.standardError = FileHandle.nullDevice
            do { try p.run() } catch { return }
            p.waitUntilExit()
            let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            for ln in out.split(separator: "\n").dropFirst() {
                let toks = ln.split(separator: " ", omittingEmptySubsequences: true)
                if toks.count >= 7, toks[6].hasPrefix("("), toks[6].hasSuffix(")") {
                    loadedInfo[String(toks[5])] = String(toks[6].dropFirst().dropLast())
                } else if toks.count >= 6 {
                    loadedInfo[String(toks[5])] = "?"
                }
            }
        }()
        var rows: [KextRow] = []
        let items = ((try? fm.contentsOfDirectory(atPath: extDir)) ?? []).filter { $0.hasSuffix(".kext") }.sorted()
        let bundle = Bundle.main
        var seenIdents = Set<String>()
        for name in items {
            let path = extDir + "/" + name
            var version = "?", ident = ""
            if let data = fm.contents(atPath: path + "/Contents/Info.plist"),
               let pl = (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)) as? [String: Any] {
                version = (pl["CFBundleVersion"] as? String) ?? (pl["CFBundleShortVersionString"] as? String) ?? "?"
                ident = (pl["CFBundleIdentifier"] as? String) ?? ""
            }
            let mtime = (try? fm.attributesOfItem(atPath: path))?[.modificationDate] as? Date
            let short = (name as NSString).deletingPathExtension
            let repo = Self.kextRepoNames.contains(short)
                && (bundle.path(forResource: short, ofType: "kext", inDirectory: "KextRepo") != nil
                    || fm.fileExists(atPath: "/Library/NullMoth/l6-aux-repo/\(short).kext"))
            seenIdents.insert(ident)
            rows.append(KextRow(name: name, path: path, version: version,
                                mtimeText: mtime.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "—",
                                loaded: !ident.isEmpty && loadedInfo[ident] != nil,
                                repoAvailable: repo))
        }
        // 已载入但不在 /Library/Extensions 的第三方扩展（AuxKC / EFI 注入），如实列出
        for ident in loadedInfo.keys.sorted() where !ident.hasPrefix("com.apple") && !seenIdents.contains(ident) {
            rows.append(KextRow(name: ident, path: "AuxKC/EFI 注入", version: loadedInfo[ident] ?? "?",
                                mtimeText: "—", loaded: true, repoAvailable: false))
        }
        // 核心驱动缺失项（应装而未装，可从内置源补全）
        for n in Self.kextRepoNames where !items.contains(n + ".kext") {
            rows.append(KextRow(name: n + ".kext", path: "", version: "缺失", mtimeText: "—", loaded: false, repoAvailable: true))
        }
        kextRows = rows
        kextScanned = true
        let notLoaded = rows.filter { !$0.loaded && !$0.path.isEmpty }
        let missing = rows.filter { $0.path.isEmpty && $0.repoAvailable }
        if missing.isEmpty {
            kextNote = notLoaded.isEmpty
                ? "✅ 全部 \(rows.count) 个扩展已安装且已载入。"
                : "⚠️ 未载入：\(notLoaded.map { $0.name }.joined(separator: "、"))（新安装的扩展需重启或重建 AuxKC 后载入）。"
        } else {
            kextNote = "⚠️ 缺失核心驱动：\(missing.map { $0.name }.joined(separator: "、"))。点「补全缺失驱动（管理员）」从内置源安装，然后「重建 AuxKC（管理员）」并重启生效。"
        }
        appendLog("✓ 扩展驱动扫描：\(rows.count) 项（已载入 \(rows.count - notLoaded.count)）")
    }

    func repairKexts() {
        guard !kextBusy else { return }
        let missing = kextRows.filter { !$0.loaded && $0.path.isEmpty && $0.repoAvailable }
        guard !missing.isEmpty else { kextNote = "没有可补全的缺失项。"; return }
        kextBusy = true
        let bundle = Bundle.main
        var script = "#!/bin/bash\nn=0\n"
        for row in missing {
            let name = (row.name as NSString).deletingPathExtension
            let repoPath = "/Library/NullMoth/l6-aux-repo/\(name).kext"
            let bundled = bundle.path(forResource: name, ofType: "kext", inDirectory: "KextRepo") ?? ""
            script += """
            SRC=''
            [ -d '\(repoPath)' ] && SRC='\(repoPath)'
            [ -z "$SRC" ] && [ -d '\(bundled)' ] && SRC='\(bundled)'
            if [ -n "$SRC" ] && [ ! -d '/Library/Extensions/\(name).kext' ]; then
              cp -R "$SRC" '/Library/Extensions/\(name).kext'
              chown -R root:wheel '/Library/Extensions/\(name).kext'
              chmod -R go-w '/Library/Extensions/\(name).kext'
              n=$((n+1))
            fi

            """
        }
        script += "echo INSTALLED=$n\n"
        let scriptPath = "/tmp/cmp40hx-kext-repair.sh"
        try? script.write(toFile: scriptPath, atomically: true, encoding: .utf8)
        _ = try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptPath)
        let names = missing.map { $0.name }
        Task {
            let res = await Self.runOsaAdmin("bash '\(scriptPath)'")
            kextBusy = false
            let line = res.raw.split(separator: "\n").reversed().first { $0.contains("INSTALLED=") }.map { String($0) } ?? ""
            if line.contains("INSTALLED=") && !line.hasSuffix("INSTALLED=0") {
                appendLog("✅ 已补全缺失驱动：\(names.joined(separator: "、"))（\(line)）。建议「重建 AuxKC」并重启。")
                kextNote = "✅ 已补全：\(names.joined(separator: "、"))。接下来点「重建 AuxKC（管理员）」并重启生效。"
                scanKexts()
            } else {
                appendLog("✗ 扩展驱动补全失败：\(String(res.raw.prefix(200)))")
                kextNote = "✗ 补全失败：" + String(res.raw.prefix(200))
            }
        }
    }

    func rebuildAuxKC() {
        guard !kextBusy else { return }
        kextBusy = true
        let script = """
        #!/bin/bash
        set -e
        TS=$(date +%Y%m%d-%H%M%S)
        cp /Library/KernelCollections/AuxiliaryKernelExtensions.kc /Library/NullMoth/AuxiliaryKernelExtensions.kc.bak-$TS 2>/dev/null || true
        kmutil create -n aux --volume-root / --allow-missing-kdk --kernel /System/Library/Kernels/kernel -B /System/Library/KernelCollections/BootKernelExtensions.kc -S /System/Library/KernelCollections/SystemKernelExtensions.kc --repository /Library/Extensions -A /tmp/aux-rebuild.kc -z
        cp /tmp/aux-rebuild.kc /Library/KernelCollections/AuxiliaryKernelExtensions.kc
        echo AUXKC_OK
        """
        let scriptPath = "/tmp/cmp40hx-auxkc.sh"
        try? script.write(toFile: scriptPath, atomically: true, encoding: .utf8)
        _ = try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptPath)
        Task {
            let res = await Self.runOsaAdmin("bash '\(scriptPath)'")
            kextBusy = false
            if res.raw.contains("AUXKC_OK") {
                appendLog("✅ AuxKC 已重建（重启后生效）")
                kextNote = "✅ AuxKC 已重建并写入 /Library/KernelCollections/AuxiliaryKernelExtensions.kc（旧文件已备份到 /Library/NullMoth/）。重启后生效。"
            } else {
                appendLog("✗ AuxKC 重建失败：\(String(res.raw.prefix(200)))")
                kextNote = "✗ AuxKC 重建失败：" + String(res.raw.prefix(200))
            }
        }
    }

    private func envCheckAsync() async {
        guard let script = scriptURL("gen3check") else { envRunning = false; appendLog("✗ 缺少内置脚本 gen3check.sh"); return }
        let res = await Self.runOsaAdmin("bash '\(script.path)'")
        envRunning = false
        let p = Self.parseOut(res.raw)
        if p.kv["ERROR"] != nil || p.kv["RESULT"] != "ok" {
            let e = p.kv["ERROR"] ?? String(res.raw.prefix(120))
            appendLog("✗ 体检失败：\(e)")
            envRepairNote = "体检失败：\(e)"
            return
        }
        envMeta = "ESP \(p.kv["ESP"] ?? "?") · config \((p.kv["CONFIG_SHA"] ?? "?").prefix(12))…"
        envChecks = buildEnvChecks(p.kv)
        envCheckedAt = Date()
        let passed = envChecks.filter { $0.ok }.count
        appendLog("✓ 体检完成：\(passed)/\(envChecks.count) 项通过" + (passed == envChecks.count ? "" : "（详见「环境体检」页）"))
        refreshHostInfo()
    }

    private func buildEnvChecks(_ kv: [String: String]) -> [EnvCheck] {
        var list: [EnvCheck] = []
        let nvrmSha = kv["NVRM_SHA"] ?? "missing"
        let nvrmOK = nvrmSha == Self.NVRM_SHA_V35
        let nvrmDetail: String
        if nvrmOK {
            nvrmDetail = "SHA-256 2dca2511…（v3.5：os_strtoul 真实实现）"
        } else if nvrmSha.hasPrefix("e2c7a02f") {
            nvrmDetail = "旧版 NVRM（e2c7a02f…，os_strtoul 弱桩）→ 需替换为 EFI v3.5 的 NVRM.kext"
        } else if nvrmSha == "missing" {
            nvrmDetail = "ESP 上未找到 NVRM.kext/Contents/MacOS/NVRM"
        } else {
            nvrmDetail = "未知版本 SHA-256 \(nvrmSha.prefix(16))…（期望 2dca2511…）"
        }
        list.append(EnvCheck(ok: driverOK, title: "NVRM 驱动已加载（com.cmp40hx.nvrm7）",
                             detail: driverOK ? driverInfo : "未加载：请确认 OC Kernel->Add 中 NVRM.kext 已启用"))

        list.append(EnvCheck(ok: nvrmOK, title: "NVRM 为 v3.5 修复版（os_strtoul）", detail: nvrmDetail))

        let unlkSha = kv["UNLOCKER_SHA"] ?? "missing"
        let unlkExists = kv["UNLOCKER_EXISTS"] == "1"
        let unlkOK = unlkExists && unlkSha == Self.UNLOCKER_SHA_V35
        let unlkDetail: String
        if unlkOK { unlkDetail = "OC/Tools/40HXUNLK.EFI · SHA 43fd2722…（Cyridd cmp unlocker v3.1.5）" }
        else if unlkExists { unlkDetail = "SHA 与 v3.5 不一致：\(unlkSha.prefix(16))…（期望 43fd2722…）" }
        else { unlkDetail = "ESP 缺少 EFI/OC/Tools/40HXUNLK.EFI（请用 EFI v3.5 包或 Tools/CMP40HX-install-gen3-efi.command 补齐）" }
        list.append(EnvCheck(ok: unlkOK, title: "40HXUNLK.EFI 存在且版本匹配", detail: unlkDetail))

        let entry = kv["TOOL_ENTRY"] == "present"
        let real = kv["TOOL_REALPATH"] == "1"
        let en = kv["TOOL_ENABLED"] == "1"
        let args = kv["TOOL_ARGS"] ?? ""
        let toolOK = entry && real && en && args == "--return-to-bootloader"
        var toolDetail: String
        if toolOK { toolDetail = "CMP40HX Gen3 Unlock (EFI) · Path=40HXUNLK.EFI · RealPath=true · Enabled=true · Arguments=--return-to-bootloader" }
        else if !entry { toolDetail = "Misc->Tools 缺少 Path=40HXUNLK.EFI 的条目（可点「一键修复配置」补上）" }
        else { toolDetail = "条目存在但配置不对：RealPath=\(real ? "true" : "false")（必须 true）· Enabled=\(en) · Arguments=\(args.isEmpty ? "(空)" : args)" }
        list.append(EnvCheck(ok: toolOK, title: "OC 工具条目：RealPath=true / Enabled / 参数", detail: toolDetail))

        let need = "nvregdwords=EnablePCIeGen3=1;RMPcieLinkSpeed=0x5"
        let cfgOK = (kv["BOOT_ARGS_CONFIG"] ?? "").contains(need)
        let nvOK = (kv["NVRAM_BOOT_ARGS"] ?? "").contains(need)
        let baOK = cfgOK && nvOK
        let baDetail: String
        if baOK { baDetail = "ESP config 与当前 NVRAM 均含 nvregdwords=EnablePCIeGen3=1;RMPcieLinkSpeed=0x5" }
        else if cfgOK && !nvOK { baDetail = "config 已含但当前 NVRAM 未生效（需重启由 OC 写入或重置 NVRAM）" }
        else if !cfgOK && nvOK { baDetail = "当前 NVRAM 有但 ESP config 没有（下次冷启动会丢失；可点「一键修复配置」）" }
        else { baDetail = "缺少 nvregdwords=EnablePCIeGen3=1;RMPcieLinkSpeed=0x5（可点「一键修复配置」）" }
        list.append(EnvCheck(ok: baOK, title: "boot-args 含 Gen3 注册表许可", detail: baDetail))

        let dbgT = Int(kv["DEBUG_TARGET"] ?? "0") ?? 0
        let dbgL = Int((kv["DEBUG_LEVEL"] ?? "0x0").replacingOccurrences(of: "0x", with: ""), radix: 16) ?? 0
        let dbgOK = (dbgT & 0x40) != 0 && (dbgL & 0x40) != 0
        let dbgDetail = dbgOK
            ? String(format: "Target=%d（含文件日志 0x40）· DisplayLevel=0x%x", dbgT, dbgL)
            : String(format: "未开文件日志：Target=%d · DisplayLevel=0x%x（期望两者均含 0x40；可点「一键修复配置」）", dbgT, dbgL)
        list.append(EnvCheck(ok: dbgOK, title: "OpenCore 文件日志已开启", detail: dbgDetail))

        let logOK = kv["LATEST_LOG_OK"] == "1"
        let thisBoot = kv["LATEST_LOG_THIS_BOOT"] == "1"
        let logName = kv["LATEST_LOG"] ?? ""
        var logPass = false
        var logDetail: String
        if logOK && thisBoot {
            logPass = true
            logDetail = "\(logName) 含 CMPUNLOCKER-GEN3: RESULT Ok(()) / gpu_tls=true · 本次启动"
        } else if logOK && !thisBoot {
            logDetail = "最近成功日志 \(logName) 不属于本次启动 → 本次冷启动尚未走 EFI 解锁"
        } else if logName.isEmpty {
            logDetail = "EFI/40HX/LOGS/ 中没有 L*.LOG（冷启动后未运行过 Gen3 Unlock 工具？）"
        } else {
            logDetail = "最新日志 \(logName) 未含成功标志（RESULT Ok(()) / gpu_tls=true）"
        }
        list.append(EnvCheck(ok: logPass, title: "EFI 解锁日志（本次启动成功）", detail: logDetail))
        return list
    }

    func runEnvRepair() {
        guard !envRunning, !envRepairing, !busy, !benchCompareRunning, !autoWorking else { return }
        guard scriptURL("gen3repair") != nil else { appendLog("✗ 缺少内置脚本 gen3repair.sh"); return }
        envRepairing = true
        appendLog("→ 一键修复 OC 配置（先备份 config.plist；管理员）…")
        Task { await envRepairAsync() }
    }

    private func envRepairAsync() async {
        guard let script = scriptURL("gen3repair") else { envRepairing = false; appendLog("✗ 缺少内置脚本 gen3repair.sh"); return }
        do {
            let res = await Self.runOsaAdmin("bash '\(script.path)'")
            let p = Self.parseOut(res.raw)
            envRepairing = false
            if p.kv["ERROR"] != nil || p.kv["RESULT"] != "ok" || p.kv["PLIST_OK"] == "0" {
                let e = p.kv["ERROR"] ?? (p.kv["PLIST_OK"] == "0" ? "config.plist 校验失败" : "未知错误")
                envRepairNote = "修复失败：\(e)"
                appendLog("✗ 修复失败：\(e)")
                return
            }
            for l in p.lines where l.hasPrefix("CHANGES=") || l.hasPrefix("BACKUP=") || l.hasPrefix("WARN=") {
                appendLog("  " + l)
            }
            let changed = p.kv["CHANGED"] == "1"
            if changed {
                envRepairNote = "已修复并备份到 \(p.kv["BACKUP"] ?? "-")（重启后生效）· CHANGES: \(p.kv["CHANGES"] ?? "")"
                appendLog("✓ 配置已修复（\(p.kv["CHANGES"] ?? "")）；备份：\(p.kv["BACKUP"] ?? "-")")
            } else {
                envRepairNote = "config.plist 已符合 v3.5 要求，无需修改"
                appendLog("✓ config.plist 已符合 v3.5 要求，无需修改")
            }
            if p.kv["NVRM_OK"] == "0" {
                appendLog("⚠ NVRM 不是 v3.5 修复版：请用 EFI v3.5 的 NVRM.kext 替换（本修复不替换驱动文件）")
            }
            if p.kv["UNLOCKER_OK"] == "0" {
                appendLog("⚠ 40HXUNLK.EFI 缺失或 SHA 不符：请从 EFI v3.5 包复制到 EFI/OC/Tools/（本修复不下载文件）")
            }
            envRunning = true
            await envCheckAsync()
        }
    }

    nonisolated private static func statusName(_ st: UInt32) -> String {
        switch st {
        case 0: return "OK"
        case 0x1b: return "NV_ERR_INSUFFICIENT_PERMISSIONS（权限不足）"
        case 0x56: return "NV_ERR_NOT_SUPPORTED（RM 不承认该速度）"
        case 0x53: return "NV_ERR_NO_VALID_PATH"
        case 0x0c: return "NV_ERR_FIFO_BAD_ACCESS"
        case 0x5e: return "NV_ERR_PID_NOT_FOUND"
        default: return "NV 错误"
        }
    }

    private func makeRecord(mode: String, label: String, before: LinkSnapshot, after: LinkSnapshot,
                            output: [String], procCode: Int32, canceled: Bool) -> SwitchRecord {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
        let time = f.string(from: Date())
        if canceled {
            return SwitchRecord(time: time, mode: mode, label: label, before: before, after: after, success: false,
                                verdict: "已取消管理员授权", detail: "未下发任何调速请求（SET_PCIE_SPEED 未执行）。")
        }
        func setStatus(_ speed: Int) -> UInt32? {
            let prefix = "SET_PCIE_SPEED(\(speed)) -> status="
            guard let line = output.first(where: { $0.hasPrefix(prefix) }) else { return nil }
            let hex = line.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
                .replacingOccurrences(of: "0x", with: "")
            return UInt32(hex, radix: 16)
        }
        var success = false
        var verdict = ""
        var detail = ""
        switch mode {
        case "gen3":
            let st2 = setStatus(2), st3 = setStatus(3)
            success = procCode == 0 && after.ok && after.isGen3 && st2 == 0 && st3 == 0
            if success {
                verdict = "Gen2 → Gen3 成功"
                detail = String(format: "SET_PCIE_SPEED(2)=0x0 · SET_PCIE_SPEED(3)=0x0 → LNKSTA 0x%08x → 0x%08x（Gen3 x16 · 8.0 GT/s）",
                                before.lnksta, after.lnksta)
            } else if let st = st3, st != 0 {
                verdict = "Gen3 未达成"
                detail = String(format: "SET_PCIE_SPEED(3) 返回 0x%x（%@）；SET_PCIE_SPEED(2)=%@；当前 LNKSTA=0x%08x（Gen%d x%d）",
                                st, Self.statusName(st), st2.map { String(format: "0x%x", $0) } ?? "未执行",
                                after.lnksta, after.curGen, after.curWidth)
            } else if let st = st2, st != 0 {
                verdict = "Gen3 未达成"
                detail = String(format: "SET_PCIE_SPEED(2) 返回 0x%x（%@）；当前 LNKSTA=0x%08x（Gen%d x%d）",
                                st, Self.statusName(st), after.lnksta, after.curGen, after.curWidth)
            } else if !after.ok {
                verdict = "读回失败"
                detail = "命令已执行，但复核读回失败：\(after.errorText ?? "未知错误")"
            } else {
                verdict = "Gen3 未达成"
                detail = String(format: "命令已执行，但当前 LNKSTA=0x%08x（Gen%d x%d），未训练到 Gen3 x16",
                                after.lnksta, after.curGen, after.curWidth)
            }
        case "gen2":
            let st = setStatus(2)
            success = procCode == 0 && after.ok && after.curGen == 2 && after.curWidth == 16 && st == 0
            verdict = success ? "已切到 Gen2 x16" : "Gen2 未达成"
            detail = success
                ? String(format: "SET_PCIE_SPEED(2)=0x0 → LNKSTA=0x%08x（Gen2 x16 · 5.0 GT/s）", after.lnksta)
                : String(format: "SET_PCIE_SPEED(2)=%@；当前 LNKSTA=0x%08x（Gen%d x%d）",
                         st.map { String(format: "0x%x", $0) } ?? "未执行", after.lnksta, after.curGen, after.curWidth)
        case "gen1":
            let st = setStatus(1)
            success = procCode == 0 && after.ok && after.curGen == 1 && after.curWidth == 16 && st == 0
            verdict = success ? "已回落 Gen1 x16" : "回落 Gen1 未达成"
            detail = success
                ? String(format: "SET_PCIE_SPEED(1)=0x0 → LNKSTA=0x%08x（Gen1 x16 · 2.5 GT/s）", after.lnksta)
                : String(format: "SET_PCIE_SPEED(1)=%@；当前 LNKSTA=0x%08x（Gen%d x%d）",
                         st.map { String(format: "0x%x", $0) } ?? "未执行", after.lnksta, after.curGen, after.curWidth)
        default:
            verdict = "未知模式"
            detail = "mode=\(mode)"
        }
        return SwitchRecord(time: time, mode: mode, label: label, before: before, after: after,
                            success: success, verdict: verdict, detail: detail)
    }

    // MARK: 报告

    func summaryForExport() -> String {
        let s = snapshot
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH:mm:ss zzz"
        var out = ""
        out += "CMP 40HX Gen2 → Gen3 切换报告\n"
        out += "生成时间: \(df.string(from: Date()))\n"
        out += "主机: \(osVersion)\n"
        out += "驱动: \(driverInfo)\n"
        out += "boot-args: \(bootArgs.isEmpty ? "(未读取)" : bootArgs)\n"
        if let hc = hostLcap {
            out += String(format: "IOPCI 能力（开机缓存）: 0x%08x（max Gen%d x%d）\n", hc, Int(hc & 0xF), Int((hc >> 4) & 0x3F))
        }
        out += "\n[当前实时快照]\n"
        if s.ok {
            out += "GPU: \(s.gpuName)  BDF \(s.bdfText)\n"
            out += "LCAP   = \(s.lcapText)\n"
            out += "LNKSTA = \(s.lnkText)\n"
            out += "genInfo= \(s.genText) · speedChangesDisabled=\(s.speedChangesDisabled)\n"
        } else {
            out += "错误: \(s.errorText ?? "未知")\n"
        }
        out += "\n[切换路径]\n"
        for st in steps {
            let tag = st.state == .done ? "[DONE]" : (st.state == .pending ? "[TODO]" : "[BLOCKED]")
            out += "\(tag) 步骤 \(st.number) \(st.title): \(st.detail)\n"
        }
        out += "\n[结论]\n\(headline.title)\n\(headline.detail)\n"
        if let r = lastSwitch {
            out += "\n[最近一次切换] \(r.time) · \(r.label) · \(r.success ? "成功" : "未成功") · \(r.verdict)\n"
            out += "  LCAP   : \(r.before.lcapText)  →  \(r.after.lcapText)\n"
            out += "  LNKSTA : \(r.before.lnkText)  →  \(r.after.lnkText)\n"
            out += "  genInfo: \(r.before.genText)  →  \(r.after.genText)\n"
            out += "  \(r.detail)\n"
        } else {
            out += "\n[最近一次切换] 尚未执行\n"
        }
        out += "\n[开机自动 Gen3]\n"
        out += "LaunchDaemon: \(autoInstalled ? "已安装" : "未安装") · launchd: \(autoLoaded ? "已加载" : "未加载")\n"
        if !autoLogTail.isEmpty {
            for l in autoLogTail.suffix(8) { out += "  \(l)\n" }
        }
        if !benchResults.isEmpty {
            out += "\n[带宽基准]（\(benchBufferMiB) MiB × \(benchIterations)，GB/s = 10^9 B/s）\n"
            for r in benchResults {
                out += String(format: "  %@  %@  H2D %.2f GB/s  D2H %.2f GB/s  设备内 copy %.1f GB/s\n",
                              r.label, r.time, r.h2dGBs, r.d2hGBs, r.d2dGBs)
            }
        }
        if !envChecks.isEmpty {
            out += "\n[环境体检] \(envChecks.filter { $0.ok }.count)/\(envChecks.count) 通过\(envMeta.isEmpty ? "" : " · \(envMeta)")\n"
            for c in envChecks { out += "\(c.ok ? "[PASS]" : "[FAIL]") \(c.title): \(c.detail)\n" }
        }
        out += "\n[活动日志]\n"
        for l in logLines { out += "\(l.time)  \(l.text)\n" }
        out += "\n注: system_profiler / ioreg 的 IOPCIExpressLinkStatus 是开机枚举缓存，不随 RM 调速刷新；本报告实时值来自 RM BUS_GET_INFO_V2。\n"
        return out
    }

    func copySummary() {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(summaryForExport(), forType: .string)
        appendLog("已复制诊断摘要到剪贴板")
    }

    func exportReport() {
        let panel = NSSavePanel()
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"
        panel.nameFieldStringValue = "CMP40HX-gen3-switch-\(f.string(from: Date())).txt"
        panel.allowedContentTypes = [.plainText]
        panel.canCreateDirectories = true
        panel.title = "导出切换报告"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try summaryForExport().write(to: url, atomically: true, encoding: .utf8)
                appendLog("已导出报告：\(url.path)")
            } catch {
                appendLog("导出失败：\(error.localizedDescription)")
            }
        }
    }
}

// MARK: - 视图

struct MetricCard: View {
    let title: String
    let value: String
    let detail: String
    var accent: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 16, weight: .semibold, design: .monospaced)).foregroundStyle(accent)
                .lineLimit(1).minimumScaleFactor(0.8)
                .textSelection(.enabled)
            Text(detail).font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
    }
}

struct StepCard: View {
    let step: StepItem

    private var color: Color {
        switch step.state {
        case .done: return .green
        case .pending: return .orange
        case .blocked: return .red
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ZStack {
                    Circle().fill(color.opacity(0.16)).frame(width: 22, height: 22)
                    switch step.state {
                    case .done:
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(color)
                    case .blocked:
                        Image(systemName: "lock.fill").font(.system(size: 9, weight: .bold)).foregroundStyle(color)
                    case .pending:
                        Text("\(step.number)").font(.system(size: 11, weight: .bold)).foregroundStyle(color)
                    }
                }
                Text("步骤 \(step.number) · \(step.title)").font(.system(size: 11.5, weight: .semibold))
                Spacer(minLength: 0)
            }
            Text(step.detail)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 10).fill(color.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(color.opacity(step.state == .done ? 0.35 : 0.5), lineWidth: 1))
    }
}

struct RecordRow: View {
    let label: String
    let before: String
    let after: String
    var highlight: Bool = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label).font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(.secondary).frame(width: 62, alignment: .leading)
            Text(before).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).lineLimit(1).minimumScaleFactor(0.8).textSelection(.enabled)
            Image(systemName: "arrow.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
            Text(after).font(.system(size: 11, weight: highlight ? .semibold : .regular, design: .monospaced))
                .foregroundStyle(highlight ? .green : .primary)
                .frame(maxWidth: .infinity, alignment: .leading).lineLimit(1).minimumScaleFactor(0.8).textSelection(.enabled)
        }
    }
}

struct ContentView: View {
    @StateObject var vm: SwitchViewModel
    var controlPanelMode = false   // 由 CMP40HX 控制面板外壳隐藏顶部页签栏
    var refreshInterval: Double = 1.0   // 由控制面板「设置」控制刷新节流
    @State private var lastTickAt: Date = .distantPast
    private let timer = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()

    init() { _vm = StateObject(wrappedValue: SwitchViewModel()) }
    init(vm: SwitchViewModel, controlPanelMode: Bool = false, refreshInterval: Double = 1.0) {
        _vm = StateObject(wrappedValue: vm)
        self.controlPanelMode = controlPanelMode
        self.refreshInterval = refreshInterval
    }

    private var badgeColor: Color {
        let s = vm.snapshot
        if !s.ok { return .red }
        if s.isGen3 { return .green }
        return .orange
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if !controlPanelMode { tabPicker }
            Group {
                switch vm.tab {
                case 1: autoTab
                case 2: benchTab
                case 3: envTab
                case 4: tempFanTab
                case 5: render40Tab
                case 6: gpuControlTab
                case 7: gpuMonitorTab
                case 8: gpuBurnTab
                case 9: signalTab
                default: switchTab
                }
            }
            .frame(maxWidth: .infinity, minHeight: 572, alignment: .topLeading)
            logPanel
            footer
        }
        .padding(controlPanelMode ? 8 : 16)
        .frame(minWidth: controlPanelMode ? 620 : 1000, minHeight: controlPanelMode ? 560 : 950, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
        .onReceive(timer) { now in
            if now.timeIntervalSince(lastTickAt) >= max(0.5, refreshInterval) {
                lastTickAt = now
                vm.tick()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            vm.cleanupGPUControlExtras()
            vm.onAppWillTerminate()
        }
        .onChange(of: vm.tab) { _, newValue in
            if newValue == 1 { vm.refreshAutoStatus() }
            if newValue != 5 && vm.renderPreviewOn { vm.stopRenderPreview() }
        }
    }

    // MARK: Header / Tabs

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "bolt.horizontal.fill")
                .font(.system(size: 26)).foregroundStyle(.blue)
            VStack(alignment: .leading, spacing: 2) {
                Text("40hxGen3").font(.system(size: 20, weight: .bold))
                Text("Gen2→Gen3 切换 · 开机自动 · 带宽基准 · 环境体检 · 温度风扇与自定义曲线 · 显卡主控/监控日志/烤机 · 信号输出切换 · \(vm.osVersion)")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            if vm.thermal.tempOk || vm.thermal.fanOk {
                HStack(spacing: 8) {
                    Label(vm.thermal.tempOk ? "\(vm.thermal.tempC)°C" : "—°C", systemImage: "thermometer.medium")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(vm.thermal.tempC >= 80 ? Color.red : (vm.thermal.tempC >= 60 ? Color.orange : Color.green))
                    Label(vm.thermal.fanOk ? "\(vm.thermal.rpm) RPM" : "— RPM", systemImage: "wind")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.1)))
            }
            if vm.abBurnRunning {
                Text("● 烤机中").font(.system(size: 11, weight: .bold)).foregroundStyle(.orange)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Color.orange.opacity(0.15)))
            }
            if vm.abCSVLogging {
                Text("● 记录中").font(.system(size: 11, weight: .bold)).foregroundStyle(.red)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 5).fill(Color.red.opacity(0.12)))
            }
            Spacer()
            if let t = vm.lastUpdated {
                Text("更新于 \(t.formatted(date: .omitted, time: .standard))")
                    .font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
            }
            Toggle("自动刷新 1s", isOn: $vm.autoRefresh)
                .toggleStyle(.checkbox).font(.system(size: 12))
            Button {
                vm.refreshAll(); vm.refreshAutoStatus()
            } label: { Label("刷新", systemImage: "arrow.clockwise") }
                .keyboardShortcut("r", modifiers: [.command])
        }
    }

    private var tabPicker: some View {
        VStack(spacing: 5) {
            Picker("", selection: $vm.tab) {
                Text("Gen2 → Gen3 切换").tag(0)
                Text("开机自动 Gen3").tag(1)
                Text("带宽基准").tag(2)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Picker("", selection: $vm.tab) {
                Text("环境体检").tag(3)
                Text("温度与风扇").tag(4)
                Text("40HX 专属渲染").tag(5)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Picker("", selection: $vm.tab) {
                Text("显卡主控面板").tag(6)
                Text("硬件监控与日志").tag(7)
                Text("满载烤机与基准").tag(8)
                Text("信号输出切换").tag(9)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }

    // MARK: Tab 0 — 切换

    private var switchTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            heroCard
            stepsCard
            metricsGrid
            recordCard
            controls
            Spacer(minLength: 0)
        }
    }

    private var heroCard: some View {
        let s = vm.snapshot
        let h = vm.headline
        return HStack(alignment: .center, spacing: 14) {
            VStack(spacing: 3) {
                Text(s.ok ? s.genLabel : "—")
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundStyle(badgeColor)
                Text(s.ok ? s.speedText : "等待 RM")
                    .font(.system(size: 11, weight: .medium, design: .monospaced)).foregroundStyle(.secondary)
            }
            .frame(width: 186, height: 86)
            .background(RoundedRectangle(cornerRadius: 14).fill(badgeColor.opacity(0.13)))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(badgeColor.opacity(0.55), lineWidth: 1.5))

            Image(systemName: "arrow.right").font(.system(size: 18, weight: .bold)).foregroundStyle(.secondary)

            VStack(spacing: 3) {
                Text("目标").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                Text("Gen3 x16").font(.system(size: 20, weight: .heavy, design: .rounded)).foregroundStyle(.green)
                Text("8.0 GT/s").font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
            }
            .frame(width: 126, height: 86)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.green.opacity(0.07)))
            .overlay(RoundedRectangle(cornerRadius: 14)
                .strokeBorder(Color.green.opacity(0.55), style: StrokeStyle(lineWidth: 1.5, dash: [5, 3])))

            VStack(alignment: .leading, spacing: 6) {
                Text(h.title).font(.system(size: 16.5, weight: .bold)).foregroundStyle(h.color)
                Text(h.detail).font(.system(size: 11.5)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 14) {
                    Label(s.ok ? "GPU \(s.gpuName) @ \(s.bdfText)" : "未发现 GPU", systemImage: "cpu")
                    Label(s.ok ? "能力 \(s.capLabel)" : "能力 —", systemImage: "gauge.with.dots.needle.33percent")
                    Label("驱动 \(vm.driverOK ? "已加载" : "未加载")", systemImage: "checkmark.seal")
                }
                .font(.system(size: 10.5, design: .monospaced)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
    }

    private var stepsCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("切换路径（4 步）").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                Spacer()
                Text("完成判据：LNKSTA 的 (val>>16)&0xF == 3（Gen3 x16 · 8.0 GT/s）")
                    .font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(vm.steps) { st in StepCard(step: st) }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
    }

    private var metricsGrid: some View {
        let s = vm.snapshot
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            MetricCard(title: "LCAP · 链路能力 (LnkCap)",
                       value: s.ok ? String(format: "0x%08x", s.lcap) : "—",
                       detail: s.ok ? "max Gen\(s.maxGen) x\(s.maxWidth)" : (s.errorText ?? "—"))
            MetricCard(title: "LNKSTA · 当前链路 (LnkSta 实时)",
                       value: s.ok ? String(format: "0x%08x", s.lnksta) : "—",
                       detail: s.ok ? "Gen\(s.curGen) x\(s.curWidth) · \(s.speedText)" : "—",
                       accent: s.isGen3 ? .green : .primary)
            MetricCard(title: "GEN_INFO · RM PCIe 策略",
                       value: s.ok && s.genInfoAvailable ? String(format: "0x%08x", s.genInfo) : "—",
                       detail: s.ok ? (s.genInfoAvailable
                            ? "cap=Gen\(s.capGen) cur=Gen\(s.currGen) gpu=Gen\(s.gpuGen) disabled=\(s.speedChangesDisabled)"
                            : "genInfo unavailable") : "—")
            MetricCard(title: "GPU · PCI BDF",
                       value: s.ok ? s.bdfText : "—",
                       detail: s.ok ? String(format: "RM gpu_id=0x%x · %@", s.gpuId, s.gpuName) : "—")
        }
    }

    private var recordCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("最近一次切换").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                if let r = vm.lastSwitch {
                    Text("\(r.time) · \(r.label)").font(.system(size: 10.5, design: .monospaced)).foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: r.success ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(r.success ? .green : .orange).font(.system(size: 12))
                    Text(r.verdict).font(.system(size: 12, weight: .bold))
                        .foregroundStyle(r.success ? .green : .orange)
                } else {
                    Spacer()
                }
            }
            if let r = vm.lastSwitch {
                RecordRow(label: "LCAP", before: r.before.lcapText, after: r.after.lcapText)
                RecordRow(label: "LNKSTA", before: r.before.lnkText, after: r.after.lnkText,
                          highlight: r.mode == "gen3" && r.success)
                RecordRow(label: "genInfo", before: r.before.genText, after: r.after.genText)
                Text(r.detail).font(.system(size: 10.5)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("尚未执行切换。点击下方「一键切换：Gen2 → Gen3」并输入管理员密码后，这里会显示 LCAP / LNKSTA / GEN_INFO 的前后对比与校验结论。")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 14)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
    }

    private var controls: some View {
        let actionsDisabled = vm.busy || vm.benchCompareRunning || vm.benchmarkRunning
        let hintText = vm.benchCompareRunning ? "各档带宽对比进行中…（见「带宽基准」页）" : vm.gateHint
        let hintColor: Color = (vm.busy || vm.benchCompareRunning) ? .primary : (vm.canSwitch ? .secondary : .orange)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Button {
                    vm.performSwitch(mode: "gen3", label: "Gen2 → Gen3")
                } label: {
                    Label(vm.isGen3 ? "重新下发：Gen2 → Gen3（管理员）" : "一键切换：Gen2 → Gen3（管理员）",
                          systemImage: "arrow.up.forward.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .controlSize(.large)
                .disabled(actionsDisabled || !vm.canSwitch)

                Button {
                    vm.performSwitch(mode: "gen2", label: "仅请求 Gen2")
                } label: {
                    Label("仅 Gen2（管理员）", systemImage: "2.circle")
                }
                .disabled(actionsDisabled || !vm.canSwitch)

                Button {
                    if vm.confirm("回落链路到 Gen1？", "将下发 SET_PCIE_SPEED(1) 把链路降到 Gen1 x16，用于验证实时读数；之后可再点「一键切换」恢复 Gen3。") {
                        vm.performSwitch(mode: "gen1", label: "回落 Gen1")
                    }
                } label: {
                    Label("回落 Gen1（管理员）", systemImage: "arrow.down.circle")
                }
                .disabled(actionsDisabled || !vm.snapshot.ok)

                Spacer()

                Button { vm.copySummary() } label: { Label("复制报告", systemImage: "doc.on.doc") }
                Button { vm.exportReport() } label: { Label("导出报告…", systemImage: "square.and.arrow.up") }
            }
            HStack(spacing: 6) {
                if vm.busy { ProgressView().controlSize(.small) }
                Text(hintText)
                    .font(.system(size: 10.5))
                    .foregroundStyle(hintColor)
                Spacer()
            }
            .frame(height: 16)
        }
    }

    // MARK: Tab 1 — 开机自动 Gen3

    private func statusChip(good: Bool, title: String, text: String) -> some View {
        let color: Color = good ? .green : .orange
        return HStack(spacing: 6) {
            Image(systemName: good ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(color).font(.system(size: 12))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 10)).foregroundStyle(.secondary)
                Text(text).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(color)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8).fill(color.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(color.opacity(0.35), lineWidth: 1))
    }

    private var autoTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("开机自动 Gen3（LaunchDaemon）").font(.system(size: 16, weight: .bold))
                Spacer()
                if let t = vm.autoCheckedAt {
                    Text("检查于 \(t.formatted(date: .omitted, time: .standard))")
                        .font(.system(size: 10.5, design: .monospaced)).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 10) {
                statusChip(good: vm.autoInstalled, title: "LaunchDaemon",
                           text: vm.autoInstalled ? "已安装" : "未安装")
                statusChip(good: vm.autoLoaded, title: "launchd",
                           text: vm.autoLoaded ? "已加载" : "未加载")
                statusChip(good: vm.isGen3, title: "当前链路",
                           text: vm.snapshot.ok ? vm.snapshot.genLabel : "等待 RM")
                Spacer()
            }
            Text("工作原理：进入 macOS 后，守护进程以 root 运行内置 helper 的 auto 模式，轮询 RM 直到 NVRM/GSP 就绪；若 RM 已承认 Gen3（本次开机走过 CMP40HX Gen3 Unlock (EFI)），自动下发 SET_PCIE_SPEED(2) → (3) 把链路训练到 Gen3 x16；若本次开机未做 EFI 解锁（RM cap=Gen2），记录一行 skip 后退出，不做任何无效写入；已是 Gen3 则直接退出。")
                .font(.system(size: 11)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button { vm.installAutoDaemon() } label: {
                    Label(vm.autoInstalled ? "重新安装（管理员）" : "安装并立即启用（管理员）", systemImage: "power")
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)
                .disabled(vm.autoWorking || vm.busy)

                Button {
                    if vm.confirm("卸载开机自动 Gen3 守护？", "将移除 /Library/LaunchDaemons/com.cmp40hx.gen3auto.plist 与 /usr/local/libexec/cmp40hx-gen3-helper；日志保留。之后每次冷启动需手动点「一键切换」。") {
                        vm.uninstallAutoDaemon()
                    }
                } label: { Label("卸载（管理员）", systemImage: "trash") }
                    .disabled(vm.autoWorking || vm.busy || !vm.autoInstalled)

                Button { vm.refreshAutoStatus() } label: { Label("刷新状态", systemImage: "arrow.clockwise") }
                    .disabled(vm.autoWorking)
                if vm.autoWorking {
                    ProgressView().controlSize(.small)
                    Text("等待管理员授权…").font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer()
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("守护日志").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                    Spacer()
                    Text("/Library/Logs/CMP40HX-gen3auto.log").font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        if vm.autoLogTail.isEmpty {
                            Text("尚无日志（安装后守护会立即运行一次并写入；以后每次开机自动运行）")
                                .font(.system(size: 11)).foregroundStyle(.secondary)
                        } else {
                            ForEach(Array(vm.autoLogTail.enumerated()), id: \.offset) { _, line in
                                Text(line).font(.system(size: 10.5, design: .monospaced)).textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .padding(8)
                }
                .frame(height: 156)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
            }
            Text("注意：熔丝 shadow 每次冷启动都会复位，EFI 选择器那一步（选 CMP40HX Gen3 Unlock (EFI)）无法由 macOS 内的守护代劳；它解决的是进入系统后不用再手动点切换。安装后会立刻运行一次做快速验证；之后每次开机自动执行。")
                .font(.system(size: 10.5)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
    }

    // MARK: Tab 2 — 带宽基准

    private var benchTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("链路带宽基准（Metal blit）").font(.system(size: 16, weight: .bold))
                Spacer()
                Text("缓冲 \(vm.benchBufferMiB) MiB × \(vm.benchIterations) 次 · GB/s = 10^9 B/s")
                    .font(.system(size: 10.5, design: .monospaced)).foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                Button { vm.runBenchmarkNow() } label: { Label("测试当前链路带宽", systemImage: "speedometer") }
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                    .disabled(vm.benchmarkRunning || vm.benchCompareRunning || vm.busy || !vm.snapshot.ok)
                Button { vm.runBenchmarkCompare() } label: {
                    Label("各档对比：Gen1 → Gen2 → Gen3（管理员）", systemImage: "chart.bar.xaxis")
                }
                .disabled(vm.benchmarkRunning || vm.benchCompareRunning || vm.busy || !vm.canSwitch)
                if vm.benchmarkRunning || vm.benchCompareRunning {
                    ProgressView().controlSize(.small)
                }
                Spacer()
                Text(vm.snapshot.ok ? "当前链路 \(vm.snapshot.genLabel) · \(vm.snapshot.speedText)" : "当前链路等待 RM")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(vm.isGen3 ? .green : .orange)
            }
            if !vm.benchStage.isEmpty {
                Text(vm.benchStage).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text("链路").frame(width: 92, alignment: .leading)
                    Text("时间").frame(width: 66, alignment: .leading)
                    Text("H2D（上传 shared→GPU）").frame(maxWidth: .infinity, alignment: .leading)
                    Text("D2H（下载 GPU→shared）").frame(maxWidth: .infinity, alignment: .leading)
                    Text("设备内 copy").frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.secondary)
                Divider()
                if vm.benchResults.isEmpty {
                    Text("尚无结果。可先点「测试当前链路带宽」（只读，无需管理员）；或点「各档对比」让工具依次切到 Gen1 / Gen2 / Gen3 并各测一次（需要管理员授权；会改写当前链路速度，结束时停在 Gen3 或中断处）。")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, 14)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 3) {
                            ForEach(vm.benchResults) { r in
                                HStack(spacing: 8) {
                                    Text(r.label).font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(r.gen >= 3 ? .green : .primary)
                                        .frame(width: 92, alignment: .leading)
                                    Text(r.time).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(.secondary)
                                        .frame(width: 66, alignment: .leading)
                                    Text(String(format: "%.2f GB/s", r.h2dGBs))
                                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    Text(String(format: "%.2f GB/s", r.d2hGBs))
                                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    Text(String(format: "%.1f GB/s", r.d2dGBs))
                                        .font(.system(size: 11.5, design: .monospaced)).foregroundStyle(.secondary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .textSelection(.enabled)
                            }
                        }
                    }
                    .frame(height: 180, alignment: .top)
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .textBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
            Text("说明：256 MiB 共享缓冲 ↔ 私有缓冲的 Metal blit 批量拷贝（H2D 上传 / D2H 下载），以及显存内 blit copy（D2D，不走 PCIe）。数字是应用侧端到端吞吐（含驱动与提交开销），用于 Gen1/Gen2/Gen3 相对对比，不是理论线速。理论量级：Gen1 x16 2.5 GT/s ≈ 4 GB/s、Gen2 5.0 ≈ 8 GB/s、Gen3 8.0 ≈ 16 GB/s（编码前）。")
                .font(.system(size: 10.5)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
    }

    // MARK: Tab 3 — 环境体检

    private var envTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("环境体检与修复（EFI v3.5）").font(.system(size: 16, weight: .bold))
                Spacer()
                if let t = vm.envCheckedAt {
                    Text("体检于 \(t.formatted(date: .omitted, time: .standard))")
                        .font(.system(size: 10.5, design: .monospaced)).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 10) {
                Button { vm.runEnvCheck() } label: { Label("运行体检（读取 ESP，管理员）", systemImage: "checklist") }
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                    .disabled(vm.envRunning || vm.envRepairing)
                Button {
                    if vm.confirm("一键修复 OC 配置？", "将先备份 EFI/OC/config.plist，然后补齐/修正：① Misc->Tools 的「CMP40HX Gen3 Unlock (EFI)」条目（RealPath=true、Enabled、Arguments=--return-to-bootloader）；② Debug 文件日志位（Target |= 0x42，DisplayLevel |= 0x40）；③ boot-args 追加 nvregdwords=EnablePCIeGen3=1;RMPcieLinkSpeed=0x5；④ 创建 EFI/40HX/LOGS。不会替换 NVRM.kext 或下载 40HXUNLK.EFI。修改后需重启生效。") {
                        vm.runEnvRepair()
                    }
                } label: { Label("一键修复配置（管理员）", systemImage: "wrench.and.screwdriver") }
                    .disabled(vm.envRunning || vm.envRepairing || vm.envChecks.isEmpty)
                if vm.envRunning || vm.envRepairing {
                    ProgressView().controlSize(.small)
                    Text(vm.envRepairing ? "修复中…" : "体检中…").font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Spacer()
                if !vm.envMeta.isEmpty {
                    Text(vm.envMeta).font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            if !vm.envRepairNote.isEmpty {
                Text(vm.envRepairNote).font(.system(size: 11))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if vm.envChecks.isEmpty {
                Text("尚未体检。点击「运行体检」：会以管理员身份只读挂载 ESP 并检查 7 项 —— NVRM 驱动已加载、NVRM 为 v3.5 修复版（SHA 2dca2511…）、40HXUNLK.EFI 版本（SHA 43fd2722…）、OC Tools 条目 RealPath=true、boot-args 含 nvregdwords 许可、OC 文件日志位、以及本次启动的 EFI 解锁日志（L*.LOG 含 RESULT Ok(()) 且时间晚于开机）。")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 10)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(vm.envChecks) { c in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: c.ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundStyle(c.ok ? .green : .red).font(.system(size: 13))
                            Text(c.title).font(.system(size: 12, weight: .medium))
                                .frame(width: 268, alignment: .leading)
                            Text(c.detail).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.vertical, 5)
                        if c.id != vm.envChecks.last?.id { Divider() }
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
            }
            Text("体检只读（挂载 ESP 只读，退出自动卸载）。修复只改 config.plist（先备份为 config-before-repair-*.plist）并创建 LOGS 目录；不改动 NVRM.kext 与 40HXUNLK.EFI 文件——若体检提示它们旧/缺失，请用 EFI v3.5 包替换或运行仓库 Tools/CMP40HX-install-gen3-efi.command。修复与解锁日志相关项在下次重启后生效。")
                .font(.system(size: 10.5)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Divider().padding(.vertical, 2)
            HStack(spacing: 10) {
                Text("扩展驱动体检与补全（/Library/Extensions）").font(.system(size: 14, weight: .semibold))
                Spacer()
                Button { vm.scanKexts() } label: { Label("扫描扩展驱动", systemImage: "magnifyingglass") }
                    .disabled(vm.kextBusy)
                if vm.kextRows.contains(where: { !$0.loaded && $0.repoAvailable && $0.path.isEmpty }) {
                    Button { vm.repairKexts() } label: { Label("补全缺失驱动（管理员）", systemImage: "arrow.down.circle") }
                        .buttonStyle(.borderedProminent).tint(.orange)
                        .disabled(vm.kextBusy)
                }
                Button { vm.rebuildAuxKC() } label: { Label("重建 AuxKC（管理员）", systemImage: "hammer") }
                    .disabled(vm.kextBusy)
                if vm.kextBusy { ProgressView().controlSize(.small) }
            }
            if vm.kextRows.isEmpty {
                Text("尚未扫描。点击「扫描扩展驱动」：列出 /Library/Extensions 全部第三方扩展（名称 / 版本 / 修改时间 / 是否已载入），并核对核心驱动 NVAccel / NVRMFB / NVRMAGDC 是否在位——缺失时可从内置源一键补全（NVAccel 为 IOGLBundleName 修复版；补全后建议「重建 AuxKC」并重启）。EFI 侧的 NVRM.kext / 40HXUNLK.EFI 属上方 ESP 体检范围。")
                    .font(.system(size: 10.5)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 0) {
                        Text("扩展").font(.system(size: 10.5, weight: .semibold)).frame(width: 190, alignment: .leading)
                        Text("版本").font(.system(size: 10.5, weight: .semibold)).frame(width: 90, alignment: .leading)
                        Text("修改时间").font(.system(size: 10.5, weight: .semibold)).frame(width: 150, alignment: .leading)
                        Text("已载入").font(.system(size: 10.5, weight: .semibold)).frame(width: 64, alignment: .leading)
                        Text("补全源").font(.system(size: 10.5, weight: .semibold))
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 4)
                    ForEach(vm.kextRows) { r in
                        HStack(spacing: 0) {
                            Text(r.name).font(.system(size: 11)).frame(width: 190, alignment: .leading)
                            Text(r.version).font(.system(size: 11, design: .monospaced)).frame(width: 90, alignment: .leading)
                            Text(r.mtimeText).font(.system(size: 11, design: .monospaced)).frame(width: 150, alignment: .leading)
                            Image(systemName: r.loaded ? "checkmark.circle.fill" : "xmark.circle")
                                .foregroundStyle(r.loaded ? .green : .orange).font(.system(size: 12))
                                .frame(width: 64, alignment: .leading)
                            Text(r.repoAvailable ? "内置源（可补全）" : (r.path.isEmpty ? "缺失" : "—"))
                                .font(.system(size: 10.5)).foregroundStyle(r.repoAvailable && r.path.isEmpty ? .orange : .secondary)
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 3)
                        if r.id != vm.kextRows.last?.id { Divider() }
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
            }
            if !vm.kextNote.isEmpty {
                Text(vm.kextNote).font(.system(size: 11)).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
    }

    // MARK: 共享日志 / 页脚

    private var logPanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("活动日志").font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                Spacer()
                Text("\(vm.logLines.count) 行").font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(vm.logLines) { e in
                            HStack(alignment: .top, spacing: 8) {
                                Text(e.time).foregroundStyle(.secondary)
                                Text(e.text).textSelection(.enabled)
                            }
                            .font(.system(size: 11, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Color.clear.frame(height: 1).id("bottom")
                    }
                    .padding(8)
                }
                .frame(height: 118)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
                .onChange(of: vm.logLines.count) { _, _ in
                    withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                }
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 3) {
            Divider()
            Text("说明：熔丝 shadow 易失，每次冷启动仍须先在 OpenCore 选择器运行「CMP40HX Gen3 Unlock (EFI)」；进入 macOS 后可用「Gen2 → Gen3 切换」手动点，或安装「开机自动 Gen3」守护自动下发（均需管理员）。只读刷新 / 单次带宽测试无需管理员。")
                .font(.system(size: 10.5)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("注意：system_profiler / ioreg 的 IOPCIExpressLinkStatus 是开机枚举时的缓存快照，不会随 RM 调速刷新；本工具读的是 RM/GSP 的实时链路状态（LnkSta）。genInfo 里的 gpu=Gen1 不是当前速度。")
                .font(.system(size: 10.5)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

@main
struct Gen3SwitchApp: App {
    var body: some Scene {
        WindowGroup("40hxGen3") {
            ContentView()
        }
    }
}
