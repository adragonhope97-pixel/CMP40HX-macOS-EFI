// ThermalFan.swift — 温度/风扇只读实时数据模型与进程内读取
// 数据源：RM THERMAL_SYSTEM_EXECUTE_V2 (0x20800513) + FAN_COOLER_GET_STATUS/GET_CONTROL。
// 只读接口无需管理员；非 root 下已在本机实测温度（25→45°C 随负载上升）与 RPM/PWM 实时变化。

import Foundation
import IOKit

struct ThermalFanData: Equatable {
    var tempOk = false
    var tempC = 0
    var fanOk = false
    var ctrlOk = false
    var rpm: UInt32 = 0
    var rpmLast: UInt32 = 0
    var rpmTarget: UInt32 = 0
    var levelCur = 0, levelMin = 0, levelMax = 0, levelTgt = 0
    var pwmCur = 0, pwmReq = 0
    var pwmMin = 0, pwmMax = 100
    var rpmMin: UInt32 = 0, rpmMax: UInt32 = 0
    var bMax: UInt32 = 0
    var bLevelSim = false
    var levelSimPct = 0
    var bPwmSim = false
    var gpuUtil = 0
    var errorText: String? = nil

    var levelPctRounded: Int { levelCur }
    var tempColorName: String {
        if !tempOk { return "secondary" }
        if tempC >= 80 { return "red" }
        if tempC >= 60 { return "orange" }
        return "green"
    }
}

@inline(__always) private func ufxpPct(_ v: UInt32) -> Int {
    let x = v &* 100
    return Int((x >> 16) + ((x >> 15) & 1))
}

private func thExec(_ s: RMLinkSession, _ tp: inout [UInt8]) -> UInt32? {
    // ver=1, rev=0, sizeOf=44, flags=0；偏移 0/4/8/12
    putU32(&tp, 0, 1)
    putU32(&tp, 4, 0)
    putU32(&tp, 8, 44)
    putU32(&tp, 12, 0)
    return s.rawSubdevControl(0x2080_0513, params: &tp)
}

private func readTempInProcess(_ s: RMLinkSession) -> Int? {
    // struct th_params：6 个 u32 头（24B）+ 32 × 44B 指令槽 = 1432B
    var tp = [UInt8](repeating: 0, count: 1432)
    putU32(&tp, 20, 1)          // count = 1
    putU32(&tp, 24 + 8, 0x500)  // instr[0].opcode = sensorsAvailable
    guard thExec(s, &tp) == 0 else { return nil }
    let ns = Int(getU32(tp, 24 + 12)) // instr[0].op[0]
    if ns <= 0 { return nil }
    for i in 0..<min(ns, 16) {
        for k in 0..<32 {
            let b = 24 + 44 * k
            for j in 0..<11 { tp[b + 4 * j] = 0; tp[b + 4 * j + 1] = 0; tp[b + 4 * j + 2] = 0; tp[b + 4 * j + 3] = 0 }
        }
        putU32(&tp, 20, 4)
        let ops: [UInt32] = [0x520, 0x510, 0x540, 0x1500]
        for k in 0..<4 {
            let b = 24 + 44 * k
            putU32(&tp, b + 8, ops[k])
            putU32(&tp, b + 12, UInt32(i))
        }
        guard thExec(s, &tp) == 0 else { continue }
        let b3 = 24 + 44 * 3
        let executed = getU32(tp, b3 + 4)
        let result = getU32(tp, b3)
        if executed == 1 && result == 0 {
            let v = Int(Int32(bitPattern: getU32(tp, b3 + 16)))
            let b2 = 24 + 44 * 2
            let lo = Int(Int32(bitPattern: getU32(tp, b2 + 16)))
            let hi = Int(Int32(bitPattern: getU32(tp, b2 + 20)))
            if v >= lo && v <= hi { return v }
        }
    }
    return nil
}

/// 从 IOAccelerator 的 NVAccel PerformanceStatistics 读实时 GPU 利用率（%）
func readNVGPUUtilization() -> Int? {
    guard let match = IOServiceMatching("NVAccel") as NSMutableDictionary? else { return nil }
    var iter: io_iterator_t = 0
    guard IOServiceGetMatchingServices(kIOMainPortDefault, match, &iter) == KERN_SUCCESS, iter != 0 else { return nil }
    defer { IOObjectRelease(iter) }
    var util: Int? = nil
    var svc = IOIteratorNext(iter)
    while svc != 0 {
        if let props = IORegistryEntryCreateCFProperty(svc, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any],
           let u = props["Device Utilization %"] as? Int {
            if util == nil || u > util! { util = u }
        }
        IOObjectRelease(svc)
        svc = IOIteratorNext(iter)
    }
    return util
}

func readThermalFanInProcess(_ s: RMLinkSession) -> ThermalFanData {
    var out = ThermalFanData()
    if let t = readTempInProcess(s) {
        out.tempOk = true; out.tempC = t
    } else {
        out.errorText = "温度读取不可用（0x20800513 未返回有效读数）"
    }
    out.gpuUtil = readNVGPUUtilization() ?? 0

    var inf = [UInt8](repeating: 0, count: 1432)
    let infoSt = s.rawSubdevControl(0x2080_852e, params: &inf)
    let mask = (infoSt == 0) ? getU32(inf, 0) : 1

    var st = [UInt8](repeating: 0, count: 844)
    putU32(&st, 4, mask != 0 ? mask : 1)
    if let stSt = s.rawSubdevControl(0x2080_852f, params: &st), stSt == 0 {
        out.fanOk = true
        out.rpm = getU32(st, 0x14)
        out.levelMin = ufxpPct(getU32(st, 0x18))
        out.levelMax = ufxpPct(getU32(st, 0x1c))
        out.levelCur = ufxpPct(getU32(st, 0x20))
        out.levelTgt = ufxpPct(getU32(st, 0x24))
        out.pwmCur = ufxpPct(getU32(st, 0x28))
        out.pwmReq = ufxpPct(getU32(st, 0x2c))
        out.bMax = getU32(st, 0x30)
        out.rpmLast = getU32(st, 0x34)
        out.rpmTarget = getU32(st, 0x38)
    }

    var ct = [UInt8](repeating: 0, count: 980)
    putU32(&ct, 0x0c, mask != 0 ? mask : 1)
    ct[0x10] = 0 // bDefault = false
    if let ctSt = s.rawSubdevControl(0x2080_8530, params: &ct), ctSt == 0 {
        out.ctrlOk = true
        out.rpmMin = getU32(ct, 0x1c)
        out.rpmMax = getU32(ct, 0x20)
        out.bLevelSim = ct[0x24] != 0
        out.levelSimPct = ufxpPct(getU32(ct, 0x28))
        out.pwmMin = ufxpPct(getU32(ct, 0x2c))
        out.pwmMax = ufxpPct(getU32(ct, 0x30))
        out.bPwmSim = ct[0x34] != 0
    }
    return out
}

/// 后台串行轮询器，避免 RM 打开/读取阻塞主线程
final class FanSensorPoller {
    private let queue = DispatchQueue(label: "com.cmp40hx.sensorpoll", qos: .utility)
    private let session = RMLinkSession()
    private var running = false
    private var nextAllowedAt: Date = .distantPast

    func poll(_ done: @escaping (ThermalFanData) -> Void) {
        queue.async {
            if self.running { return }
            let wait = self.nextAllowedAt.timeIntervalSinceNow
            if wait > 0 { usleep(useconds_t(min(wait, 5.0) * 1_000_000)) }
            self.running = true
            defer { self.running = false }
            let d = readThermalFanInProcess(self.session)
            self.nextAllowedAt = Date(timeIntervalSinceNow: 0.5)
            DispatchQueue.main.async { done(d) }
        }
    }
}

// MARK: - fanmon 守护状态解析

struct FanDaemonState: Equatable {
    var present = false
    var daemonPid = 0
    var state = "stopped"        // manual / auto / tripped_temp / tripped_lease / error / stopped
    var appliedMode = "auto"     // manual / auto
    var appliedPct = 0
    var lastSeq = -1
    var fansetStatus = "0x0"
    var fanresetStatus = "0x0"
    var tripReason = "none"
    var updatedEpoch: TimeInterval = 0

    static func parse(_ text: String) -> FanDaemonState {
        var d = FanDaemonState()
        for raw in text.components(separatedBy: .newlines) {
            let l = raw.trimmingCharacters(in: .whitespaces)
            guard let r = l.range(of: "=") else { continue }
            let k = String(l[..<r.lowerBound]), v = String(l[r.upperBound...])
            switch k {
            case "daemonPid": d.daemonPid = Int(v) ?? 0
            case "state": d.state = v
            case "appliedMode": d.appliedMode = v
            case "appliedPct": d.appliedPct = Int(v) ?? 0
            case "lastSeq": d.lastSeq = Int(v) ?? -1
            case "fansetStatus": d.fansetStatus = v
            case "fanresetStatus": d.fanresetStatus = v
            case "tripReason": d.tripReason = v
            case "updatedEpoch": d.updatedEpoch = Double(v) ?? 0
            default: break
            }
        }
        d.present = d.daemonPid > 0
        return d
    }

    var stateLabel: String {
        if !present { return "未启动守护 · 当前为 VBIOS 自动曲线" }
        switch state {
        case "manual": return "手动控制中（\(appliedPct)%）"
        case "curve": return "自定义风扇曲线生效中（当前 \(appliedPct)%）"
        case "auto": return "自动模式（VBIOS 曲线）"
        case "tripped_temp": return "温度保护已触发 → 已恢复自动曲线"
        case "tripped_lease": return "租约超时保护 → 已恢复自动曲线"
        case "error": return "下发失败（\(fansetStatus)）→ 已恢复自动"
        case "stopped": return "守护已停止（风扇为默认曲线）"
        default: return state
        }
    }

    var manualActive: Bool { appliedMode == "manual" && state == "manual" }
    var label: String { stateLabel }
    var isOverriding: Bool { (appliedMode == "manual" || appliedMode == "curve") && (state == "manual" || state == "curve") }
}
