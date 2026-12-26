// RMBridge.swift — 实时 PCIe 链路读回（NVIDIA RM NV2080_CTRL_CMD_BUS_GET_INFO_V2）
// 通过 NVAccel / NVRM user client 的 SEL_ESC 桥接转发 NV_ESC_RM_ALLOC / NV_ESC_RM_CONTROL。
// 纯只读：GET_INFO_V2 (0x20801823) 索引 0x03 (PCIE_GPU_LINK_CAPS)、0x07 (LINK_CTRL_STATUS)、0x2D (GEN_INFO)。
// 字段解码与 Cyridd/cmpunlocker（windows/tools/40hxcore/rm_wire.go）一致。

import Foundation
import IOKit
import Darwin

// MARK: - 小端字节读写

@inline(__always) func putU32(_ a: inout [UInt8], _ off: Int, _ v: UInt32) {
    a[off] = UInt8(v & 0xFF)
    a[off + 1] = UInt8((v >> 8) & 0xFF)
    a[off + 2] = UInt8((v >> 16) & 0xFF)
    a[off + 3] = UInt8((v >> 24) & 0xFF)
}

@inline(__always) func getU32(_ a: [UInt8], _ off: Int) -> UInt32 {
    UInt32(a[off]) | (UInt32(a[off + 1]) << 8) | (UInt32(a[off + 2]) << 16) | (UInt32(a[off + 3]) << 24)
}

@inline(__always) func getU16(_ a: [UInt8], _ off: Int) -> UInt16 {
    UInt16(a[off]) | (UInt16(a[off + 1]) << 8)
}

@inline(__always) func putU64(_ a: inout [UInt8], _ off: Int, _ v: UInt64) {
    putU32(&a, off, UInt32(v & 0xFFFF_FFFF))
    putU32(&a, off + 4, UInt32((v >> 32) & 0xFFFF_FFFF))
}

// MARK: - 快照模型

struct LinkSnapshot: Equatable {
    var ok: Bool = false
    var errorText: String? = nil
    var gpuId: UInt32 = 0
    var domain: UInt32 = 0
    var bus: UInt32 = 0
    var slot: UInt32 = 0
    var lcap: UInt32 = 0
    var lnksta: UInt32 = 0
    var genInfo: UInt32 = 0

    /// LCAP 低 4 位：链路最大代（1=Gen1, 2=Gen2, 3=Gen3）
    var maxGen: Int { Int(lcap & 0xF) }
    /// LCAP bits[9:4]：最大宽度
    var maxWidth: Int { Int((lcap >> 4) & 0x3F) }
    /// LNKSTA bits[19:16]：当前链路速度代号
    var curGen: Int { Int((lnksta >> 16) & 0xF) }
    /// LNKSTA bits[25:20]：当前链路宽度
    var curWidth: Int { Int((lnksta >> 20) & 0x3F) }
    /// GEN_INFO[15:12]+1：能力代
    var capGen: Int { genInfoAvailable ? Int((genInfo >> 12) & 0xF) + 1 : 0 }
    /// GEN_INFO[19:16]+1：当前代
    var currGen: Int { genInfoAvailable ? Int((genInfo >> 16) & 0xF) + 1 : 0 }
    /// GEN_INFO[23:20]+1：GPU 静态代号（与当前速度无关）
    var gpuGen: Int { genInfoAvailable ? Int((genInfo >> 20) & 0xF) + 1 : 0 }
    /// GEN_INFO bit24：RM 是否禁用 PCIe 调速
    var speedChangesDisabled: Bool { ((genInfo >> 24) & 1) != 0 }
    var genInfoAvailable: Bool { genInfo != 0 }

    var bdfText: String { String(format: "%04x:%02x:%02x.0", domain, bus, slot) }
    var gpuIdText: String { String(format: "0x%x", gpuId) }
    var gpuName: String { "NVIDIA CMP 40HX" }

    /// 用于界面主徽标的当前代与宽度
    var isGen3: Bool { ok && curGen >= 3 && curWidth == 16 }
    var isGen2: Bool { ok && curGen == 2 }
    var isGen1: Bool { ok && curGen <= 1 }

    var speedText: String {
        switch curGen {
        case 1: return "2.5 GT/s (Gen1)"
        case 2: return "5.0 GT/s (Gen2)"
        case 3: return "8.0 GT/s (Gen3)"
        case 4: return "16.0 GT/s (Gen4)"
        default: return "未知"
        }
    }

    var genLabel: String {
        if !ok { return "未检测到" }
        if curGen >= 1 { return "Gen\(curGen) x\(curWidth)" }
        return "Gen? x\(curWidth)"
    }

    var capLabel: String {
        if !genInfoAvailable { return "不可用" }
        return "Gen\(capGen) x\(maxWidth)"
    }
}

// MARK: - RM 只读会话

final class RMLinkSession {
    private var ctlConn: io_connect_t = 0
    private var devConn: io_connect_t = 0
    private var fdCtl: Int32 = -1
    private var fdDev: Int32 = -1
    private var extFds: [Int32] = []

    private var client: UInt32 = 0
    private var hdev: UInt32 = 0
    private var hsub: UInt32 = 0
    private var opened = false
    private var gpuId: UInt32 = 0
    private var domain: UInt32 = 0
    private var bus: UInt32 = 0
    private var slot: UInt32 = 0
    private(set) var lastError: String?

    private let SEL_ESC: UInt32 = 1
    private let SEL_BINDFD: UInt32 = 3

    deinit { close() }

    // MARK: 连接

    private func openConn(type: UInt32) -> (io_connect_t, Int32)? {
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
                guard svc != 0 else { return nil }
                kr = IOServiceOpen(svc, mach_task_self_, type, &conn)
                IOObjectRelease(svc)
            }
        }
        guard kr == KERN_SUCCESS, conn != 0 else { return nil }
        let fd = open("/dev/null", O_RDONLY)
        guard fd >= 0 else {
            IOServiceClose(conn)
            return nil
        }
        var v = UInt64(fd)
        _ = IOConnectCallScalarMethod(conn, SEL_BINDFD, &v, 1, nil, nil)
        return (conn, fd)
    }

    // MARK: 底层 RM 转发

    private func esc(_ conn: io_connect_t, _ cmd: UInt32, _ data: inout [UInt8]) -> kern_return_t {
        var scalar = UInt64(cmd)
        var outCnt = data.count
        return data.withUnsafeMutableBytes { buf -> kern_return_t in
            IOConnectCallMethod(conn, SEL_ESC, &scalar, 1,
                                buf.baseAddress, buf.count,
                                nil, nil,
                                buf.baseAddress, &outCnt)
        }
    }

    /// NV_ESC_RM_CONTROL (0x2A)：NVOS54 32 字节
    private func rmControl(_ conn: io_connect_t, client: UInt32, obj: UInt32, cmd: UInt32,
                           params: inout [UInt8]) -> UInt32 {
        return params.withUnsafeMutableBytes { pbuf -> UInt32 in
            var p = [UInt8](repeating: 0, count: 32)
            putU32(&p, 0, client)
            putU32(&p, 4, obj)
            putU32(&p, 8, cmd)
            putU32(&p, 12, 0)
            putU64(&p, 16, UInt64(UInt(bitPattern: pbuf.baseAddress)))
            putU32(&p, 24, UInt32(pbuf.count))
            let kr = esc(conn, 0x2A, &p)
            if kr != KERN_SUCCESS { return 0xFFFF_FFFF }
            return getU32(p, 28)
        }
    }

    /// NV_ESC_RM_ALLOC (0x2B)：NVOS21 32 字节，返回 (status, newHandle)
    private func rmAlloc(_ conn: io_connect_t, root: UInt32, parent: UInt32, newObj: UInt32,
                         cls: UInt32, params: inout [UInt8]) -> (UInt32, UInt32) {
        return params.withUnsafeMutableBytes { pbuf -> (UInt32, UInt32) in
            var p = [UInt8](repeating: 0, count: 32)
            putU32(&p, 0, root)
            putU32(&p, 4, parent)
            putU32(&p, 8, newObj)
            putU32(&p, 12, cls)
            let addr = pbuf.count > 0 ? UInt64(UInt(bitPattern: pbuf.baseAddress)) : 0
            putU64(&p, 16, addr)
            putU32(&p, 24, UInt32(pbuf.count))
            let kr = esc(conn, 0x2B, &p)
            if kr != KERN_SUCCESS { return (0xFFFF_FFFF, 0) }
            return (getU32(p, 28), getU32(p, 8))
        }
    }

    private func rmFree(_ conn: io_connect_t, root: UInt32, parent: UInt32, obj: UInt32) {
        var p = [UInt8](repeating: 0, count: 16)
        putU32(&p, 0, root)
        putU32(&p, 4, parent)
        putU32(&p, 8, obj)
        _ = esc(conn, 0x29, &p)
    }

    // MARK: 建立 / 关闭

    private func setup() -> Bool {
        guard let c = openConn(type: 0), let d = openConn(type: 1) else {
            lastError = "未找到 NVAccel / NVRM 用户客户端（NVRM.kext 未加载？）"
            return false
        }
        ctlConn = c.0; fdCtl = c.1
        devConn = d.0; fdDev = d.1

        // 1) root client (NV01_ROOT_CLIENT 0x41)
        var empty: [UInt8] = []
        let rootRes = rmAlloc(ctlConn, root: 0, parent: 0, newObj: 0, cls: 0x41, params: &empty)
        guard rootRes.0 == 0, rootRes.1 != 0 else {
            lastError = String(format: "RM_ALLOC(NV01_ROOT_CLIENT) 失败 status=0x%x", rootRes.0)
            return false
        }
        client = rootRes.1

        // 2) ATTACH_IDS (0x215)
        var at = [UInt8](repeating: 0, count: 132)
        putU32(&at, 0, 0x0000_FFFF)
        putU32(&at, 4, 0xFFFF_FFFF)
        var st = rmControl(ctlConn, client: client, obj: client, cmd: 0x215, params: &at)
        guard st == 0 else { lastError = String(format: "GPU_ATTACH_IDS 失败 status=0x%x", st); return false }

        // 3) GET_ATTACHED_IDS (0x201)
        var att = [UInt8](repeating: 0, count: 128)
        st = rmControl(ctlConn, client: client, obj: client, cmd: 0x201, params: &att)
        guard st == 0 else { lastError = String(format: "GPU_GET_ATTACHED_IDS 失败 status=0x%x", st); return false }

        // 4) 找 0000:01:00.0 的 GPU（否则取第一张）
        var chosen: UInt32 = 0xFFFF_FFFF
        var chosenBDF: (UInt32, UInt32, UInt32) = (0, 0, 0)
        for i in 0..<32 {
            let id = getU32(att, i * 4)
            if id == 0xFFFF_FFFF { break }
            var pi = [UInt8](repeating: 0, count: 12)
            putU32(&pi, 0, id)
            if rmControl(ctlConn, client: client, obj: client, cmd: 0x21B, params: &pi) == 0 {
                let dom = getU32(pi, 4)
                let b = UInt32(getU16(pi, 8))
                let s = UInt32(getU16(pi, 10))
                if dom == 0 && b == 1 && s == 0 {
                    chosen = id; chosenBDF = (dom, b, s)
                    break
                }
                if chosen == 0xFFFF_FFFF { chosen = id; chosenBDF = (dom, b, s) }
            }
        }
        guard chosen != 0xFFFF_FFFF else {
            lastError = "未找到已附加的 NVIDIA GPU"
            return false
        }
        gpuId = chosen; domain = chosenBDF.0; bus = chosenBDF.1; slot = chosenBDF.2

        // 5) GET_ID_INFO (0x202)
        var info = [UInt8](repeating: 0, count: 40)
        putU32(&info, 0, gpuId)
        st = rmControl(ctlConn, client: client, obj: client, cmd: 0x202, params: &info)
        guard st == 0 else { lastError = String(format: "GPU_GET_ID_INFO 失败 status=0x%x", st); return false }
        let deviceInstance = getU32(info, 8)
        let subDeviceInstance = getU32(info, 12)

        // 6) NV01_DEVICE_0 (0x80)
        var devp = [UInt8](repeating: 0, count: 56)
        putU32(&devp, 0, deviceInstance)
        putU32(&devp, 4, client)
        let devRes = rmAlloc(ctlConn, root: client, parent: client, newObj: 0x4E56_0001,
                             cls: 0x80, params: &devp)
        guard devRes.0 == 0 else {
            lastError = String(format: "RM_ALLOC(NV01_DEVICE_0) 失败 status=0x%x", devRes.0)
            return false
        }
        hdev = devRes.1

        // 7) NV20_SUBDEVICE_0 (0x2080)
        var subp = [UInt8](repeating: 0, count: 4)
        putU32(&subp, 0, subDeviceInstance)
        let subRes = rmAlloc(ctlConn, root: client, parent: hdev, newObj: 0x4E56_0002,
                             cls: 0x2080, params: &subp)
        guard subRes.0 == 0 else {
            lastError = String(format: "RM_ALLOC(NV20_SUBDEVICE_0) 失败 status=0x%x", subRes.0)
            return false
        }
        hsub = subRes.1
        opened = true
        lastError = nil
        return true
    }

    func close() {
        if ctlConn != 0 && client != 0 {
            if hsub != 0 { rmFree(ctlConn, root: client, parent: hdev, obj: hsub) }
            if hdev != 0 { rmFree(ctlConn, root: client, parent: hdev, obj: hdev) }
            rmFree(ctlConn, root: client, parent: client, obj: client)
        }
        if ctlConn != 0 { IOServiceClose(ctlConn) }
        if devConn != 0 { IOServiceClose(devConn) }
        if fdCtl >= 0 { Darwin.close(fdCtl) }
        if fdDev >= 0 { Darwin.close(fdDev) }
        for fd in extFds { Darwin.close(fd) }
        ctlConn = 0; devConn = 0; fdCtl = -1; fdDev = -1; extFds = []
        client = 0; hdev = 0; hsub = 0; opened = false
    }

    // MARK: 读取实时链路

    func snapshot() -> LinkSnapshot {
        var s = LinkSnapshot()
        if !opened {
            guard setup() else {
                s.errorText = lastError ?? "初始化 RM 会话失败"
                return s
            }
        }
        // BUS_GET_INFO_V2：count=3，entries: idx 0x03 / 0x07 / 0x2D，每个 {u32 index, u32 data}
        var buf = [UInt8](repeating: 0, count: 4 + 0x34 * 8)
        putU32(&buf, 0, 3)
        putU32(&buf, 4, 0x03)
        putU32(&buf, 12, 0x07)
        putU32(&buf, 20, 0x2D)

        let st = rmControl(ctlConn, client: client, obj: hsub, cmd: 0x2080_1823, params: &buf)
        if st != 0 {
            s.errorText = String(format: "BUS_GET_INFO_V2 返回 status=0x%x", st)
            close()
            return s
        }
        s.ok = true
        s.gpuId = gpuId
        s.domain = domain
        s.bus = bus
        s.slot = slot
        s.lcap = getU32(buf, 8)
        s.lnksta = getU32(buf, 16)
        s.genInfo = getU32(buf, 24)
        return s
    }

    /// 透传 NV20_SUBDEVICE_0 RM 控制命令（供温度/风扇只读接口使用）
    func rawSubdevControl(_ cmd: UInt32, params: inout [UInt8]) -> UInt32? {
        if !opened {
            guard setup() else { return nil }
        }
        return rmControl(ctlConn, client: client, obj: hsub, cmd: cmd, params: &params)
    }
}
