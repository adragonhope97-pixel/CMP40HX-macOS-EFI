// RUSDBridge.swift — NVIDIA 用户共享数据块（RUSD，class 0xde）+ RM 只读控制综合采集
// 偏移全部由 620.70.06 厂商 cl00de.h 经编译器 offsetof 导出（见 RUSDOffsets.h）：
//   NV00DE_SHARED_DATA 总大小 3184B；温度单位 1/256 °C；瞬时功耗与功耗墙单位 mW；频率 actualClkKHz；
//   P-state 为位掩码（1<<0=P0, 1<<8=P8）。
// 映射方式（与 NVK 在 macOS 上的 nvrm_xnu 流程一致，并经本机实测非 root 可用）：
//   1) type=0 主 ctl 连接上分配 0xde 对象（polledDataMask=0x7f）；
//   2) 新开专用 type=0 映射连接 mapConn（SEL_BINDFD 绑定独立 fd mapFd）；
//   3) 在 ctl 连接上用 56 字节 nv_ioctl_nvos33_parameters_with_fd 发 NV_ESC_RM_MAP_MEMORY(0x4E)，
//      flags=1(NVOS33_FLAGS_ACCESS_READ_ONLY)、p.fd = mapFd；
//   4) 在 mapConn 上 IOConnectMapMemory64(type=0, kIOMapAnywhere) 取得只读共享映射。

import Foundation
import IOKit
import Metal
import Darwin

// RUSDOffsets.h 机器生成常量（与 RUSDOffsets.h 保持一致）
enum RUSDOff {
    static let structSize = 3184
    static let clkInfo0 = 80, clkStride = 8 // targetClkMHz@+0, actualClkKHz@+4
    static let thrTs = 112, thrMask = 120
    static let utilTs = 1992, utilGpu = 2000, utilMem = 2004, utilNVENC = 2008, utilNVDEC = 2016
    static let pstateTs = 2280, pstate = 2288
    static let plTs = 2296, plReq = 2304, plEnf = 2308
    static let tempTs0 = 2312, tempVal0 = 2320, tempStride = 16
    static let avgPTs = 2472, avgP = 2480
    static let instPTs = 2496, instP = 2504
    static let pciTs = 2536, pciData = 2544
    static let fanTs = 2584, fanRpm0 = 2592
    static let bar1Ts = 0, bar1Size = 8, bar1Avail = 12
}

@inline(__always) private func rU32(_ p: UnsafeRawPointer, _ off: Int) -> UInt32 {
    p.loadUnaligned(fromByteOffset: off, as: UInt32.self)
}
@inline(__always) private func rI32(_ p: UnsafeRawPointer, _ off: Int) -> Int32 {
    p.loadUnaligned(fromByteOffset: off, as: Int32.self)
}
@inline(__always) private func rU64(_ p: UnsafeRawPointer, _ off: Int) -> UInt64 {
    p.loadUnaligned(fromByteOffset: off, as: UInt64.self)
}
@inline(__always) private func tsValid(_ ts: UInt64) -> Bool { ts != 0 && ts != UInt64.max }

struct RUSDTelemetry: Equatable {
    var ok = false
    var rusdMapped = false
    var timestamp = Date()

    // RUSD 高频实时项
    var coreMHz = 0.0, coreTargetMHz = 0
    var memMHz = 0.0, memTargetMHz = 0
    var videoMHz = 0.0
    var powerW = 0.0, powerLimitW = 0.0, avgPowerW = 0.0
    var tempC = 0.0, tempValid = false
    var memTempC = 0.0, memTempValid = false
    var gpuUtil = 0, memUtil = 0, nvencUtil = 0, nvdecUtil = 0
    var throttleMask: UInt32 = 0
    var pstateMask: UInt32 = 0
    var fanRpmRUSD: UInt32 = 0

    // RM 控制补充项（风扇百分比、实时链路、电压支持状态）
    var fanRpm: UInt32 = 0, fanLevelCur = 0, fanLevelMin = 0, fanLevelMax = 100
    var fanPwmCur = 0, fanPwmReq = 0, fanMaxActive = false, fanLevelSim = false
    var fanSimPct = 0
    var fanRMOK = false
    var lnksta: UInt32 = 0, lcap: UInt32 = 0, linkOK = false
    var curGen: Int { Int((lnksta >> 16) & 0xF) }
    var curWidth: Int { Int((lnksta >> 20) & 0x3F) }
    var capGen: Int { Int(lcap & 0xF) }
    var bar1SizeRaw: UInt32 = 0

    // Metal 显存/工作集信息
    var metalMaxWorkingSetMiB = 0
    var metalAllocatedMiB = 0

    var pstateText: String {
        if pstateMask == 0 { return "—" }
        if pstateMask.nonzeroBitCount == 1 {
            let n = pstateMask.trailingZeroBitCount
            if n <= 15 { return "P\(n)" }
        }
        return String(format: "0x%x", pstateMask)
    }

    var throttleNames: [String] {
        // 对应厂商 cl00de.h RUSD_CLK_THROTTLE_REASON_* 位定义
        let table: [(UInt32, String)] = [
            (1, "GPU 空闲 Idle"), (2, "应用频率设置"), (4, "软件功耗上限 SW Power Cap"),
            (8, "硬件降速 HW Slowdown"), (16, "同步 Boost"), (32, "软件热降频 SW Thermal"),
            (64, "硬件热降频 HW Thermal"), (128, "功率制动 Power Brake"),
            (256, "显示频率限制"), (512, "板级限制 Board Limit"), (1024, "可靠性限制 Reliability")
        ]
        var out = table.filter { throttleMask & $0.0 != 0 }.map { $0.1 }
        if out.isEmpty { out.append("无主动降频") }
        return out
    }
}

final class RUSDSession {
    private var ctlConn: io_connect_t = 0
    private var devConn: io_connect_t = 0
    private var mapConn: io_connect_t = 0
    private var fds: [Int32] = []
    private var client: UInt32 = 0
    private var hdev: UInt32 = 0, hsub: UInt32 = 0, hRusd: UInt32 = 0
    private var mapped: UnsafeMutableRawPointer?
    private var opened = false
    private var sampleCount = 0
    private(set) var lastError: String?

    private let SEL_ESC: UInt32 = 1, SEL_BINDFD: UInt32 = 3

    deinit { close() }

    private func openConn(type: UInt32) -> Bool {
        var conn: io_connect_t = 0
        var kr: kern_return_t = KERN_FAILURE
        if let match = IOServiceMatching("NVAccel") {
            let svc = IOServiceGetMatchingService(kIOMainPortDefault, match)
            if svc != 0 {
                kr = IOServiceOpen(svc, mach_task_self_, 0x4E56_0000 | type, &conn)
                IOObjectRelease(svc)
            }
        }
        if kr != KERN_SUCCESS {
            if let match = IOServiceMatching("NVRM") {
                let svc = IOServiceGetMatchingService(kIOMainPortDefault, match)
                guard svc != 0 else { return false }
                kr = IOServiceOpen(svc, mach_task_self_, type, &conn)
                IOObjectRelease(svc)
            }
        }
        guard kr == KERN_SUCCESS, conn != 0 else { return false }
        let fd = Darwin.open("/dev/null", O_RDONLY | O_CLOEXEC)
        guard fd >= 0 else { IOServiceClose(conn); return false }
        var v = UInt64(fd)
        _ = IOConnectCallScalarMethod(conn, SEL_BINDFD, &v, 1, nil, nil)
        switch type {
        case 0 where ctlConn == 0: ctlConn = conn
        case 1 where devConn == 0: devConn = conn
        default: mapConn = conn
        }
        fds.append(fd)
        return true
    }

    private func esc(_ conn: io_connect_t, _ cmd: UInt32, _ data: inout [UInt8]) -> Bool {
        var scalar = UInt64(cmd)
        var outCnt = data.count
        let kr = data.withUnsafeMutableBytes { buf -> kern_return_t in
            IOConnectCallMethod(conn, SEL_ESC, &scalar, 1, buf.baseAddress, buf.count, nil, nil, buf.baseAddress, &outCnt)
        }
        return kr == KERN_SUCCESS
    }

    private func rmControl(obj: UInt32, cmd: UInt32, params: inout [UInt8]) -> UInt32 {
        return params.withUnsafeMutableBytes { pbuf -> UInt32 in
            var p = [UInt8](repeating: 0, count: 32)
            putU32(&p, 0, client); putU32(&p, 4, obj); putU32(&p, 8, cmd)
            putU64(&p, 16, UInt64(UInt(bitPattern: pbuf.baseAddress)))
            putU32(&p, 24, UInt32(pbuf.count))
            guard esc(ctlConn, 0x2A, &p) else { return 0xFFFF_FFFF }
            return getU32(p, 28)
        }
    }

    private func rmAlloc(root: UInt32, parent: UInt32, obj: UInt32, cls: UInt32, params: inout [UInt8]) -> (UInt32, UInt32) {
        return params.withUnsafeMutableBytes { pbuf -> (UInt32, UInt32) in
            var p = [UInt8](repeating: 0, count: 32)
            putU32(&p, 0, root); putU32(&p, 4, parent); putU32(&p, 8, obj); putU32(&p, 12, cls)
            putU64(&p, 16, pbuf.count > 0 ? UInt64(UInt(bitPattern: pbuf.baseAddress)) : 0)
            putU32(&p, 24, UInt32(pbuf.count))
            guard esc(ctlConn, 0x2B, &p) else { return (0xFFFF_FFFF, 0) }
            return (getU32(p, 28), getU32(p, 8))
        }
    }

    private func rmFree(root: UInt32, parent: UInt32, obj: UInt32) {
        var p = [UInt8](repeating: 0, count: 16)
        putU32(&p, 0, root); putU32(&p, 4, parent); putU32(&p, 8, obj)
        _ = esc(ctlConn, 0x29, &p)
    }

    func open() -> Bool {
        if opened { return true }
        guard openConn(type: 0), openConn(type: 1) else {
            lastError = "无法打开 NVAccel/NVRM 用户客户端"; close(); return false
        }
        var empty: [UInt8] = []
        let rc = rmAlloc(root: 0, parent: 0, obj: 0, cls: 0x41, params: &empty)
        guard rc.0 == 0 else { lastError = "RM root client 分配失败"; close(); return false }
        client = rc.1

        var at = [UInt8](repeating: 0, count: 132)
        putU32(&at, 0, 0xFFFF); putU32(&at, 4, 0xFFFF_FFFF)
        guard rmControl(obj: client, cmd: 0x215, params: &at) == 0 else { lastError = "ATTACH_IDS 失败"; close(); return false }
        var att = [UInt8](repeating: 0, count: 128)
        guard rmControl(obj: client, cmd: 0x201, params: &att) == 0 else { lastError = "GET_ATTACHED_IDS 失败"; close(); return false }

        var chosen: UInt32 = 0xFFFF_FFFF
        for i in 0..<32 {
            let gid = getU32(att, i * 4)
            if gid == 0xFFFF_FFFF { break }
            var pi = [UInt8](repeating: 0, count: 12)
            putU32(&pi, 0, gid)
            if rmControl(obj: client, cmd: 0x21B, params: &pi) == 0 {
                if chosen == 0xFFFF_FFFF { chosen = gid }
                if getU16(pi, 8) == 1 && getU16(pi, 10) == 0 { chosen = gid; break }
            }
        }
        guard chosen != 0xFFFF_FFFF else { lastError = "未找到附加的 NVIDIA GPU"; close(); return false }

        var info = [UInt8](repeating: 0, count: 40)
        putU32(&info, 0, chosen)
        guard rmControl(obj: client, cmd: 0x202, params: &info) == 0 else { lastError = "GET_ID_INFO 失败"; close(); return false }
        let devInst = getU32(info, 8), subInst = getU32(info, 12)

        var dp = [UInt8](repeating: 0, count: 56)
        putU32(&dp, 0, devInst); putU32(&dp, 4, client)
        let dr = rmAlloc(root: client, parent: client, obj: 0x4E56_1001, cls: 0x80, params: &dp)
        guard dr.0 == 0 else { lastError = "DEVICE 分配失败"; close(); return false }
        hdev = dr.1

        var sp = [UInt8](repeating: 0, count: 4)
        putU32(&sp, 0, subInst)
        let sr = rmAlloc(root: client, parent: hdev, obj: 0x4E56_1002, cls: 0x2080, params: &sp)
        guard sr.0 == 0 else { lastError = "SUBDEVICE 分配失败"; close(); return false }
        hsub = sr.1

        // 分配 RUSD 0xde 对象并申请全部轮询组（0x7f）
        var rp = [UInt8](repeating: 0, count: 8)
        putU64(&rp, 0, 0x7F)
        let rr = rmAlloc(root: client, parent: hsub, obj: 0x4E56_10DE, cls: 0xDE, params: &rp)
        guard rr.0 == 0 else { lastError = String(format: "RUSD (0xde) 分配失败 0x%x", rr.0); close(); return false }
        hRusd = rr.1

        // 专用 type=0 映射连接
        guard openConn(type: 0), let mapFd = fds.last else { lastError = "RUSD 映射连接创建失败"; close(); return false }

        var mp = [UInt8](repeating: 0, count: 56)
        putU32(&mp, 0, client); putU32(&mp, 4, hdev); putU32(&mp, 8, hRusd)
        putU64(&mp, 24, UInt64(RUSDOff.structSize)) // length
        putU32(&mp, 44, 1)                         // flags = NVOS33_FLAGS_ACCESS_READ_ONLY
        putU32(&mp, 48, UInt32(bitPattern: mapFd)) // fd（字节偏移 48）
        guard esc(ctlConn, 0x4E, &mp) && getU32(mp, 40) == 0 else {
            lastError = String(format: "RUSD MAP_MEMORY 失败 status=0x%x", getU32(mp, 40))
            close(); return false
        }
        var addr: mach_vm_address_t = 0, sz: mach_vm_size_t = 0
        let kr = IOConnectMapMemory64(mapConn, 0, mach_task_self_, &addr, &sz, kIOMapAnywhere)
        guard kr == KERN_SUCCESS, addr != 0 else {
            lastError = String(format: "RUSD IOConnectMapMemory64 失败 kr=0x%x", kr)
            close(); return false
        }
        mapped = UnsafeMutableRawPointer(bitPattern: UInt(addr))
        opened = true
        lastError = nil
        return true
    }

    /// 立即触发一次数据轮询（0xde0001 非 root 实测 status=0）
    func requestPoll() {
        guard opened else { return }
        var p = [UInt8](repeating: 0, count: 8)
        putU64(&p, 0, 0x7F)
        _ = rmControl(obj: hRusd, cmd: 0xDE_0001, params: &p)
    }

    func sample() -> RUSDTelemetry {
        var t = RUSDTelemetry()
        if !opened {
            guard open() else { return t }
        }
        sampleCount += 1
        guard let base = mapped else { return t }

        // RUSD 字段读取（指针直读，无系统调用）
        let clkTs = rU64(base, RUSDOff.clkInfo0 - 8)
        if tsValid(clkTs) {
            t.coreTargetMHz = Int(rU32(base, RUSDOff.clkInfo0))
            t.coreMHz = Double(rU32(base, RUSDOff.clkInfo0 + 4)) / 1000.0
            let mOff = RUSDOff.clkInfo0 + RUSDOff.clkStride
            t.memTargetMHz = Int(rU32(base, mOff))
            t.memMHz = Double(rU32(base, mOff + 4)) / 1000.0
            let vOff = RUSDOff.clkInfo0 + 2 * RUSDOff.clkStride
            t.videoMHz = Double(rU32(base, vOff + 4)) / 1000.0
        }
        if tsValid(rU64(base, RUSDOff.instPTs)) { t.powerW = Double(rU32(base, RUSDOff.instP)) / 1000.0 }
        if tsValid(rU64(base, RUSDOff.plTs)) { t.powerLimitW = Double(rU32(base, RUSDOff.plEnf)) / 1000.0 }
        if tsValid(rU64(base, RUSDOff.avgPTs)) { t.avgPowerW = Double(rU32(base, RUSDOff.avgP)) / 1000.0 }
        if tsValid(rU64(base, RUSDOff.tempTs0)) {
            t.tempValid = true
            t.tempC = Double(rI32(base, RUSDOff.tempVal0)) / 256.0
        }
        if tsValid(rU64(base, RUSDOff.tempTs0 + RUSDOff.tempStride)) {
            t.memTempValid = true
            t.memTempC = Double(rI32(base, RUSDOff.tempVal0 + RUSDOff.tempStride)) / 256.0
        }
        if tsValid(rU64(base, RUSDOff.utilTs)) {
            t.gpuUtil = Int(rU32(base, RUSDOff.utilGpu))
            t.memUtil = Int(rU32(base, RUSDOff.utilMem))
            t.nvencUtil = Int(rU32(base, RUSDOff.utilNVENC))
            t.nvdecUtil = Int(rU32(base, RUSDOff.utilNVDEC))
        }
        if tsValid(rU64(base, RUSDOff.thrTs)) { t.throttleMask = rU32(base, RUSDOff.thrMask) }
        if tsValid(rU64(base, RUSDOff.pstateTs)) { t.pstateMask = rU32(base, RUSDOff.pstate) }
        if tsValid(rU64(base, RUSDOff.fanTs)) { t.fanRpmRUSD = rU32(base, RUSDOff.fanRpm0) }
        if tsValid(rU64(base, RUSDOff.bar1Ts)) { t.bar1SizeRaw = rU32(base, RUSDOff.bar1Size) }

        // 风扇百分比与 level 通过 RM GET_STATUS（只读，免 root）
        var st = [UInt8](repeating: 0, count: 844)
        putU32(&st, 4, 1)
        if rmControl(obj: hsub, cmd: 0x2080_852F, params: &st) == 0 {
            t.fanRMOK = true
            t.fanRpm = getU32(st, 0x14)
            t.fanLevelMin = ufxpPct(getU32(st, 0x18))
            t.fanLevelMax = ufxpPct(getU32(st, 0x1C))
            t.fanLevelCur = ufxpPct(getU32(st, 0x20))
            t.fanPwmCur = ufxpPct(getU32(st, 0x28))
            t.fanPwmReq = ufxpPct(getU32(st, 0x2C))
            t.fanMaxActive = getU32(st, 0x30) != 0
        }

        // 链路 LCAP/LNKSTA 每 10 次采样刷新一次
        if sampleCount % 10 == 1 || !t.linkOK {
            var b = [UInt8](repeating: 0, count: 4 + 0x34 * 8)
            putU32(&b, 0, 3); putU32(&b, 4, 0x03); putU32(&b, 12, 0x07); putU32(&b, 20, 0x2D)
            if rmControl(obj: hsub, cmd: 0x2080_1823, params: &b) == 0 {
                t.lcap = getU32(b, 8); t.lnksta = getU32(b, 16); t.linkOK = true
            }
        }

        // Metal 显存与工作集（每 10 次读一次，避免重复枚举 Metal 设备）
        if sampleCount % 10 == 1 {
            for d in MTLCopyAllDevices() where d.name.contains("CMP 40HX") || d.name.contains("NVIDIA") {
                t.metalMaxWorkingSetMiB = Int(d.recommendedMaxWorkingSetSize / (1024 * 1024))
                t.metalAllocatedMiB = Int(d.currentAllocatedSize / (1024 * 1024))
            }
        }
        t.rusdMapped = true
        t.ok = t.tempValid || t.powerW > 0
        return t
    }

    func close() {
        if let m = mapped, mapConn != 0 {
            IOConnectUnmapMemory64(mapConn, 0, mach_task_self_, mach_vm_address_t(UInt(bitPattern: m)))
            mapped = nil
        }
        if ctlConn != 0 && client != 0 {
            if hRusd != 0 { rmFree(root: client, parent: hsub, obj: hRusd) }
            if hsub != 0 { rmFree(root: client, parent: hdev, obj: hsub) }
            if hdev != 0 { rmFree(root: client, parent: client, obj: hdev) }
            rmFree(root: client, parent: client, obj: client)
        }
        for c in [ctlConn, devConn, mapConn] where c != 0 { IOServiceClose(c) }
        for fd in fds { Darwin.close(fd) }
        ctlConn = 0; devConn = 0; mapConn = 0; fds = []
        client = 0; hdev = 0; hsub = 0; hRusd = 0; opened = false
    }
}

@inline(__always) private func ufxpPct(_ v: UInt32) -> Int {
    let x = v &* 100
    return Int((x >> 16) + ((x >> 15) & 1))
}


/// 专用串行队列轮询器（仅在自身队列访问 RUSDSession，消除跨 actor 并发风险）
final class RUSDPollWorker: @unchecked Sendable {
    private let q = DispatchQueue(label: "com.cmp40hx.ab.rusd", qos: .utility)
    private let session = RUSDSession()
    private var inFlight = false
    private var timer: DispatchSourceTimer?
    private var currentIntervalMs = -1

    func setRepeating(intervalMs: Int, onSample: @escaping (RUSDTelemetry) -> Void) {
        q.async {
            if self.currentIntervalMs == intervalMs, self.timer != nil {
                // 仍然触发一次立即采样保证响应
                self.sampleOnce(onSample)
                return
            }
            self.currentIntervalMs = intervalMs
            self.timer?.cancel()
            let t = DispatchSource.makeTimerSource(queue: self.q)
            let iv = max(200, intervalMs)
            t.schedule(deadline: .now(), repeating: .milliseconds(iv))
            t.setEventHandler { [weak self] in self?.sampleOnce(onSample) }
            self.timer = t
            t.resume()
        }
    }

    func stopRepeating() {
        q.async {
            self.timer?.cancel(); self.timer = nil
            self.currentIntervalMs = -1
        }
    }

    private func sampleOnce(_ done: @escaping (RUSDTelemetry) -> Void) {
        if inFlight { return }
        inFlight = true
        let s = session.sample()
        inFlight = false
        // 给内核 RM 通道留至少 60ms 喘息间隔，避免慢响应时串行队列零空闲背靠背刷屏 ioctl
        usleep(60_000)
        DispatchQueue.main.async { done(s) }
    }

    func requestPoll() {
        q.async { self.session.requestPoll() }
    }
}
