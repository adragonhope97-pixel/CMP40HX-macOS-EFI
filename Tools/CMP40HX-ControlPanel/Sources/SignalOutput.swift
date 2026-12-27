// SignalOutput.swift — 信号输出切换页（DDC/CI 显示器输入源切换 + 安全倒计时自动切回 + macOS 主屏切换）
// DDC 采用 IOKit/i2c 公开接口（与主流显示器控制工具相同的 Simple Transaction 方式），全程无需 root。

import SwiftUI
import AppKit
import IOKit
import IOKit.i2c
import IOKit.graphics
import CoreGraphics

@_silgen_name("CGSServiceForDisplayNumber") private func CGSServiceForDisplayNumber(_ display: CGDirectDisplayID, _ service: UnsafeMutablePointer<io_service_t>) -> CGError

private struct DDCTransport {
    static func send(request: inout IOI2CRequest, to framebuffer: io_service_t) -> Bool {
        var busCount: IOItemCount = 0
        guard IOFBGetI2CInterfaceCount(framebuffer, &busCount) == KERN_SUCCESS else { return false }
        for bus in 0..<busCount {
            var interface = io_service_t()
            guard IOFBCopyI2CInterfaceForBus(framebuffer, bus, &interface) == KERN_SUCCESS else { continue }
            var connect: IOI2CConnectRef?
            let krOpen = IOI2CInterfaceOpen(interface, IOOptionBits(), &connect)
            IOObjectRelease(interface)
            guard krOpen == KERN_SUCCESS, let connect = connect else { continue }
            let krSend = IOI2CSendRequest(connect, IOOptionBits(), &request)
            IOI2CInterfaceClose(connect, IOOptionBits())
            if krSend == KERN_SUCCESS && request.result == KERN_SUCCESS { return true }
        }
        return false
    }

    static func framebufferPort(for displayID: CGDirectDisplayID) -> io_service_t? {
        // 首选：遍历 IOFramebuffer 服务，按 vendor/product 匹配且要求挂载了 I2C 接口（避免拿到无 I2C 的 IONDRVFramebuffer）
        var it = io_iterator_t()
        if IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOFramebuffer"), &it) == KERN_SUCCESS {
            defer { IOObjectRelease(it) }
            var fallback: io_service_t = 0
            while case let s = IOIteratorNext(it), s != 0 {
                var bc: IOItemCount = 0
                let hasBus = (IOFBGetI2CInterfaceCount(s, &bc) == KERN_SUCCESS && bc > 0)
                let d = IODisplayCreateInfoDictionary(s, IOOptionBits(kIODisplayOnlyPreferredName)).takeRetainedValue() as NSDictionary
                let vid = (d["DisplayVendorID"] as? NSNumber)?.uint32Value ?? 0
                let pid = (d["DisplayProductID"] as? NSNumber)?.uint32Value ?? 0
                if hasBus && vid != 0 && vid == UInt32(CGDisplayVendorNumber(displayID)) && pid == UInt32(CGDisplayModelNumber(displayID)) {
                    if fallback != 0 { IOObjectRelease(fallback) }
                    return s
                }
                if hasBus && fallback == 0 { fallback = s } else { IOObjectRelease(s) }
            }
            if fallback != 0 { return fallback }
        }
        var port: io_service_t = 0
        if CGSServiceForDisplayNumber(displayID, &port) == .success && port != 0 { return port }
        return nil
    }

    // 返回当前值与最大值；严格校验 VCP 码与异或校验和，杜绝串包误读
    static func readVCP(port: io_service_t, cmd: UInt8) -> (UInt16, UInt16)? {
        var frame: [UInt8] = [0x51, 0x82, 0x01, cmd, 0]
        frame[4] = 0x6E ^ frame[0] ^ frame[1] ^ frame[2] ^ frame[3]
        let sp = UnsafeMutablePointer<UInt8>.allocate(capacity: 16)
        defer { sp.deallocate() }
        for _ in 0..<8 {
            usleep(45000)
            sp.initialize(from: frame, count: 5)
            let rp = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
            rp.initialize(repeating: 0, count: 64)
            var req = IOI2CRequest()
            req.sendTransactionType = IOOptionBits(kIOI2CSimpleTransactionType)
            req.replyTransactionType = IOOptionBits(kIOI2CSimpleTransactionType)
            req.sendAddress = 0x6E
            req.replyAddress = 0x6F
            req.replySubAddress = 0x51
            req.minReplyDelay = 40
            req.sendBuffer = vm_address_t(bitPattern: sp)
            req.sendBytes = 5
            req.replyBuffer = vm_address_t(bitPattern: rp)
            req.replyBytes = 11
            let ok = send(request: &req, to: port)
            let out = Array(UnsafeBufferPointer(start: rp, count: Int(req.replyBytes)))
            rp.deallocate()
            if ok, out.count >= 11 {
                let checksum = out.dropLast().reduce(0x50 as UInt8, { $0 ^ $1 })
                guard checksum == out.last, out[2] == 0x02, out[3] == 0x00, out[4] == cmd else { continue }
                let maxV = UInt16(out[6]) << 8 | UInt16(out[7])
                let curV = UInt16(out[8]) << 8 | UInt16(out[9])
                return (curV, maxV)
            }
        }
        return nil
    }

    static func writeVCP(port: io_service_t, cmd: UInt8, value: UInt16) -> Bool {
        var data: [UInt8] = [0x51, 0x84, 0x03, cmd, UInt8((value >> 8) & 0xff), UInt8(value & 0xff), 0]
        data[6] = 0x6E ^ data[0] ^ data[1] ^ data[2] ^ data[3] ^ data[4] ^ data[5]
        let sp = UnsafeMutablePointer<UInt8>.allocate(capacity: 16)
        defer { sp.deallocate() }
        var success = false
        for _ in 0..<3 {
            usleep(35000)
            sp.initialize(from: data, count: 7)
            var req = IOI2CRequest()
            req.sendTransactionType = IOOptionBits(kIOI2CSimpleTransactionType)
            req.replyTransactionType = IOOptionBits(kIOI2CNoTransactionType)
            req.sendAddress = 0x6E
            req.sendBuffer = vm_address_t(bitPattern: sp)
            req.sendBytes = 7
            req.replyBytes = 0
            if send(request: &req, to: port) { success = true }
        }
        return success
    }
}

struct SignalDisplayItem: Identifiable {
    let id: CGDirectDisplayID
    let name: String
    let gpuLabel: String
    let resolution: String
    let isMain: Bool
    let hasI2C: Bool
}

final class SignalOutputVM: ObservableObject {
    @Published var displays: [SignalDisplayItem] = []
    @Published var selectedDisplayID: CGDirectDisplayID = 0
    @Published var currentInputHex: String = "—"
    @Published var currentMaxHex: String = ""
    @Published var igfxInputHex: String {
        didSet { UserDefaults.standard.set(igfxInputHex, forKey: "sigOut.igfxInputHex") }
    }
    @Published var dviInputHex: String {
        didSet { UserDefaults.standard.set(dviInputHex, forKey: "sigOut.dviInputHex") }
    }
    @Published var dp40InputHex: String {
        didSet { UserDefaults.standard.set(dp40InputHex, forKey: "sigOut.dp40InputHex") }
    }
    @Published var countdownSeconds: Int {
        didSet {
            let clamped = min(600, max(3, countdownSeconds))
            if clamped != countdownSeconds { countdownSeconds = clamped; return }
            UserDefaults.standard.set(countdownSeconds, forKey: "sigOut.countdownSeconds")
        }
    }
    @Published var remainingSeconds: Int = 0
    @Published var activeTrialLabel: String = ""
    @Published var statusText: String = "就绪。40HX 物理输出为 J5（DVI-D）与 J1（DP）；核显信号通过当前显示器的 I2C 通道发送。"
    @Published var statusIsError: Bool = false

    private var tickTimer: Timer?
    private var isBusy = false

    init() {
        let ud = UserDefaults.standard
        let g = ud.string(forKey: "sigOut.igfxInputHex") ?? "0x11"
        let d = ud.string(forKey: "sigOut.dviInputHex") ?? "0x03"
        let p = ud.string(forKey: "sigOut.dp40InputHex") ?? "0x0F"
        let c = ud.object(forKey: "sigOut.countdownSeconds") as? Int ?? 30
        _igfxInputHex = Published(initialValue: g)
        _dviInputHex = Published(initialValue: d)
        _dp40InputHex = Published(initialValue: p)
        _countdownSeconds = Published(initialValue: max(3, min(600, c)))
        refreshDisplays(autoRead: true)
        tickTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        if let t = tickTimer { RunLoop.main.add(t, forMode: .common) }
    }

    deinit { tickTimer?.invalidate() }

    private func tick() {
        if remainingSeconds > 0 {
            remainingSeconds -= 1
            if remainingSeconds == 0 {
                statusText = "倒计时结束：正在自动切回核显信号…"
                activeTrialLabel = ""
                DispatchQueue.global(qos: .userInitiated).async { _ = self.performSwitch(toValueHex: self.igfxInputHex, label: "核显（自动切回）") }
            }
        }
    }

    func refreshDisplays(autoRead: Bool = false) {
        var count: UInt32 = 0
        CGGetOnlineDisplayList(32, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(max(count, 1)))
        CGGetOnlineDisplayList(max(count, 1), &ids, &count)
        var items: [SignalDisplayItem] = []
        for id in ids.prefix(Int(count)) {
            let name = Self.displayName(id)
            let gpu = Self.gpuLabel(for: id)
            let w = CGDisplayPixelsWide(id)
            let h = CGDisplayPixelsHigh(id)
            let port = DDCTransport.framebufferPort(for: id)
            let i2cOK: Bool
            if let p = port {
                var bc: IOItemCount = 0
                i2cOK = (IOFBGetI2CInterfaceCount(p, &bc) == KERN_SUCCESS && bc > 0)
                IOObjectRelease(p)
            } else { i2cOK = false }
            items.append(SignalDisplayItem(id: id, name: name, gpuLabel: gpu, resolution: "\(w)×\(h)", isMain: CGDisplayIsMain(id) != 0, hasI2C: i2cOK))
        }
        self.displays = items
        if !items.contains(where: { $0.id == selectedDisplayID }), let first = items.first {
            self.selectedDisplayID = first.id
        }
        if autoRead { self.readCurrentInput() }
    }

    private static func displayName(_ id: CGDirectDisplayID) -> String {
        var it = io_iterator_t()
        if IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleDisplay"), &it) == KERN_SUCCESS {
            defer { IOObjectRelease(it) }
            while case let svc = IOIteratorNext(it), svc != 0 {
                defer { IOObjectRelease(svc) }
                let d = (IORegistryEntryCreateCFProperty(svc, "DisplayVendorID" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? NSNumber)?.intValue ?? -1
                let p = (IORegistryEntryCreateCFProperty(svc, "DisplayProductID" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? NSNumber)?.intValue ?? -1
                if d == Int(CGDisplayVendorNumber(id)) && p == Int(CGDisplayModelNumber(id)) {
                    if let data = IORegistryEntryCreateCFProperty(svc, "IODisplayEDID" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Data,
                       let n = Self.nameFromEDID(data) { return n }
                    return "显示器 \(String(format: "%X", d)):\(String(format: "%X", p))"
                }
            }
        }
        return "显示器 \(String(format: "%X", CGDisplayVendorNumber(id))):\(String(format: "%X", CGDisplayModelNumber(id)))"
    }

    private static func nameFromEDID(_ edid: Data) -> String? {
        guard edid.count >= 126 else { return nil }
        for base in [54, 72, 90, 108] where base + 18 <= edid.count {
            if edid[base + 3] == 0xFC {
                let raw = Array(edid[(base + 5)..<(base + 18)])
                let str = String(bytes: raw.prefix(while: { $0 >= 0x20 }), encoding: .ascii)?.trimmingCharacters(in: .whitespaces) ?? ""
                if !str.isEmpty { return str }
            }
        }
        return nil
    }

    private static func gpuLabel(for id: CGDirectDisplayID) -> String {
        guard let p = DDCTransport.framebufferPort(for: id) else { return "显卡输出" }
        defer { IOObjectRelease(p) }
        var buf = [CChar](repeating: 0, count: 128)
        _ = IORegistryEntryGetName(p, &buf)
        let nm = String(cString: buf)
        if nm.contains("AppleIntel") || nm.contains("Intel") { return "核显输出" }
        if nm.contains("NVRM") || nm.contains("NVIDIA") { return "40HX 输出" }
        return nm.isEmpty ? "显卡输出" : nm
    }

    private func parseHex(_ s: String) -> UInt16? {
        var t = s.trimmingCharacters(in: .whitespaces).lowercased()
        if t.hasPrefix("0x") { t = String(t.dropFirst(2)) }
        guard !t.isEmpty, let v = UInt16(t, radix: 16), v <= 0xff else { return nil }
        return v
    }

    func readCurrentInput() {
        guard let item = displays.first(where: { $0.id == selectedDisplayID }) else {
            statusText = "请先选择一台外接显示器"; statusIsError = true; return
        }
        guard item.hasI2C, let port = DDCTransport.framebufferPort(for: item.id) else {
            statusText = "该显示器所在 framebuffer 不支持 I2C/DDC 通道"; statusIsError = true; return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let res = DDCTransport.readVCP(port: port, cmd: 0x60)
            IOObjectRelease(port)
            DispatchQueue.main.async {
                if let (cur, maxV) = res {
                    self.currentInputHex = String(format: "0x%02X", cur)
                    self.currentMaxHex = String(format: "0x%02X", maxV)
                    self.statusIsError = false
                    self.statusText = "读取成功：当前信号输入源 = \(self.currentInputHex)（支持范围至 \(self.currentMaxHex)）"
                } else {
                    self.currentInputHex = "读取失败"
                    self.statusIsError = true
                    self.statusText = "未能读取 0x60 输入源（部分显示器在非当前输入下不回应 DDC，不影响发送切换指令）"
                }
            }
        }
    }

    func learnCurrent(asIGFX: Bool, label: String) {
        let v = currentInputHex
        guard parseHex(v) != nil else {
            statusText = "当前没有有效的输入源读数，请先点“读取当前输入源”"; statusIsError = true; return
        }
        if asIGFX { igfxInputHex = v } else { dp40InputHex = v }
        statusIsError = false
        statusText = "已记住：\(label) 信号编号 = \(v)"
    }

    private func performSwitch(toValueHex: String, label: String) -> Bool {
        guard !isBusy else { return false }
        isBusy = true
        defer { isBusy = false }
        guard let val = parseHex(toValueHex) else {
            DispatchQueue.main.async { self.statusIsError = true; self.statusText = "输入源编号格式无效：\(toValueHex)（请用 0x03 这类十六进制值）" }
            return false
        }
        guard let item = displays.first(where: { $0.id == selectedDisplayID }) else {
            DispatchQueue.main.async { self.statusIsError = true; self.statusText = "请先选择一台外接显示器" }
            return false
        }
        guard let port = DDCTransport.framebufferPort(for: item.id) else {
            DispatchQueue.main.async { self.statusIsError = true; self.statusText = "找不到该显示器对应的 framebuffer 端口" }
            return false
        }
        let ok = DDCTransport.writeVCP(port: port, cmd: 0x60, value: val)
        IOObjectRelease(port)
        DispatchQueue.main.async {
            self.statusIsError = !ok
            self.statusText = ok ? "已发送 DDC/CI 信号切换指令 → \(label)（\(String(format: "0x%02X", val))），显示器切换信号源通常需要 1–3 秒。" : "DDC 发送失败：请检查所选显示器是否接在核显上（核显 I2C 通道发指令最稳）"
        }
        return ok
    }

    func switchToIGFX() {
        remainingSeconds = 0
        activeTrialLabel = ""
        statusText = "正在切回核显信号…"
        DispatchQueue.global(qos: .userInitiated).async { _ = self.performSwitch(toValueHex: self.igfxInputHex, label: "核显信号") }
    }

    func switchToDVI(withAutoReturn: Bool) {
        trialTarget(toValueHex: dviInputHex, label: "40HX DVI（J5）", withAutoReturn: withAutoReturn)
    }

    func switchToDP40(withAutoReturn: Bool) {
        trialTarget(toValueHex: dp40InputHex, label: "40HX DP（J1）", withAutoReturn: withAutoReturn)
    }

    private func trialTarget(toValueHex: String, label: String, withAutoReturn: Bool) {
        if withAutoReturn {
            remainingSeconds = countdownSeconds
            activeTrialLabel = label
        } else {
            remainingSeconds = 0
            activeTrialLabel = ""
        }
        let keepNote = withAutoReturn ? "（\(countdownSeconds) 秒后自动切回核显）" : "（不切回）"
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = self.performSwitch(toValueHex: toValueHex, label: label)
            DispatchQueue.main.async {
                if ok { self.statusText += " " + keepNote }
                else { self.remainingSeconds = 0; self.activeTrialLabel = "" }
            }
        }
    }

    func cancelAutoReturn() {
        remainingSeconds = 0
        activeTrialLabel = ""
        statusText = "已取消自动切回，将保持在当前选择的信号源。"
        statusIsError = false
    }

    func setMainDisplay(_ targetID: CGDirectDisplayID) {
        var config: CGDisplayConfigRef? = nil
        guard CGBeginDisplayConfiguration(&config) == .success, let c = config else {
            statusIsError = true; statusText = "无法开始显示器配置"; return
        }
        var rects: [(id: CGDirectDisplayID, x: Int32, y: Int32)] = []
        var count: UInt32 = 0
        CGGetOnlineDisplayList(32, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(max(count, 1)))
        CGGetOnlineDisplayList(max(count, 1), &ids, &count)
        for id in ids.prefix(Int(count)) {
            let b = CGDisplayBounds(id)
            rects.append((id, Int32(b.origin.x), Int32(b.origin.y)))
        }
        let tx = Int32(CGDisplayBounds(targetID).origin.x)
        let ty = Int32(CGDisplayBounds(targetID).origin.y)
        for r in rects {
            CGConfigureDisplayOrigin(c, r.id, r.x - tx, r.y - ty)
        }
        let err = CGCompleteDisplayConfiguration(c, CGConfigureOption.forAppOnly)
        statusIsError = (err != CGError.success)
        statusText = err == CGError.success ? "已将主桌面（菜单栏所在屏）切到显示器 \(targetID)。" : "主屏切换失败（错误码 \(err.rawValue)），40HX 屏幕需已被系统识别才能作为主屏。"
    }
}

struct SignalOutputView: View {
    static let sharedVM = SignalOutputVM()
    @ObservedObject var vm: SignalOutputVM = SignalOutputView.sharedVM
    @ObservedObject private var app = AppSettings.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).font(.system(size: 16))
                VStack(alignment: .leading, spacing: 3) {
                    Text(app.t("expWarnShort")).font(.system(size: 12, weight: .bold)).foregroundStyle(.orange)
                    Text(app.t("expPageWarnBody")).font(.system(size: 10.5)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.10)))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.orange.opacity(0.4), lineWidth: 1))
            GPUControlCard(title: "当前显示器与信号源读取（DDC/CI）", accent: Color(red: 0.2, green: 0.8, blue: 0.38)) {
                HStack(spacing: 10) {
                    Text("目标显示器：").font(.system(size: 12)).foregroundStyle(.secondary)
                    Picker("", selection: $vm.selectedDisplayID) {
                        ForEach(vm.displays) { d in
                            Text("\(d.name) · \(d.gpuLabel) · \(d.resolution)\(d.isMain ? "（主屏）" : "")").tag(d.id)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 440)
                    Button("刷新") { vm.refreshDisplays() }
                    Spacer()
                }
                HStack(spacing: 10) {
                    Button("读取当前输入源") { vm.readCurrentInput() }
                    Text("当前：\(vm.currentInputHex)").font(.system(size: 13, weight: .semibold, design: .monospaced)).foregroundStyle(.green)
                    if !vm.currentMaxHex.isEmpty {
                        Text("（范围至 \(vm.currentMaxHex)）").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
            }

            GPUControlCard(title: "信号输入源切换（核显 / 40HX DVI / 40HX DP，不切线不按显示器键）", accent: Color(red: 0.16, green: 0.72, blue: 0.95)) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("核显信号编号").font(.system(size: 11)).foregroundStyle(.secondary)
                            HStack(spacing: 6) {
                                TextField("0x11", text: $vm.igfxInputHex).frame(width: 62).textFieldStyle(.roundedBorder)
                                Button("记当前") { vm.learnCurrent(asIGFX: true, label: "核显") }.font(.system(size: 11))
                            }
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("40HX DVI（J5 DVI-D）编号").font(.system(size: 11)).foregroundStyle(.secondary)
                            HStack(spacing: 6) {
                                TextField("0x03", text: $vm.dviInputHex).frame(width: 62).textFieldStyle(.roundedBorder)
                                Button("记当前") { vm.dviInputHex = vm.currentInputHex; vm.statusText = "已记住 40HX DVI 编号 = \(vm.dviInputHex)" }.font(.system(size: 11))
                                Button("DVI1 03") { vm.dviInputHex = "0x03" }.font(.system(size: 11))
                            }
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("40HX DP（J1）编号").font(.system(size: 11)).foregroundStyle(.secondary)
                            HStack(spacing: 6) {
                                TextField("0x0F", text: $vm.dp40InputHex).frame(width: 62).textFieldStyle(.roundedBorder)
                                Button("记当前") { vm.learnCurrent(asIGFX: false, label: "40HX DP") }.font(.system(size: 11))
                                Button("DP1 0F") { vm.dp40InputHex = "0x0F" }.font(.system(size: 11))
                                Button("DP2 10") { vm.dp40InputHex = "0x10" }.font(.system(size: 11))
                            }
                        }
                        Spacer()
                    }

                    Divider()

                    HStack(spacing: 10) {
                        Button(action: { vm.switchToIGFX() }) {
                            Label("切到核显信号", systemImage: "desktopcomputer")
                                .font(.system(size: 12.5, weight: .semibold))
                                .padding(.horizontal, 8).padding(.vertical, 4)
                        }
                        .buttonStyle(.borderedProminent).tint(.gray)

                        Button(action: { vm.switchToDVI(withAutoReturn: true) }) {
                            Label(vm.activeTrialLabel.contains("DVI") && vm.remainingSeconds > 0 ? "DVI 试切 \(vm.remainingSeconds)s" : "试切到 40HX DVI（安全）", systemImage: "bolt.shield.fill")
                                .font(.system(size: 12.5, weight: .semibold))
                                .padding(.horizontal, 8).padding(.vertical, 4)
                        }
                        .buttonStyle(.borderedProminent).tint(.blue)

                        Button(action: { vm.switchToDP40(withAutoReturn: true) }) {
                            Label(vm.activeTrialLabel.contains("DP") && vm.remainingSeconds > 0 ? "DP 试切 \(vm.remainingSeconds)s" : "试切到 40HX DP（安全）", systemImage: "bolt.shield.fill")
                                .font(.system(size: 12.5, weight: .semibold))
                                .padding(.horizontal, 8).padding(.vertical, 4)
                        }
                        .buttonStyle(.borderedProminent).tint(.purple)

                        if vm.remainingSeconds > 0 {
                            Button("保持（取消切回）") { vm.cancelAutoReturn() }
                                .buttonStyle(.bordered).tint(.orange)
                        }
                    }

                    HStack(spacing: 12) {
                        Button("直接切到 DVI（不切回）") { vm.switchToDVI(withAutoReturn: false) }.font(.system(size: 11))
                        Button("直接切到 DP（不切回）") { vm.switchToDP40(withAutoReturn: false) }.font(.system(size: 11))
                        Spacer()
                    }

                    HStack(spacing: 8) {
                        Text("自动切回倒计时：").font(.system(size: 11)).foregroundStyle(.secondary)
                        TextField("30", value: $vm.countdownSeconds, format: .number)
                            .frame(width: 60).textFieldStyle(.roundedBorder)
                            .font(.system(size: 12, design: .monospaced))
                        Text("秒（可自由输入 3–600）").font(.system(size: 11)).foregroundStyle(.secondary)
                        Button("−") { vm.countdownSeconds = max(3, vm.countdownSeconds - 5) }.font(.system(size: 11))
                        Button("+") { vm.countdownSeconds = min(600, vm.countdownSeconds + 5) }.font(.system(size: 11))
                        ForEach([10, 30, 60, 120], id: \.self) { s in
                            Button("\(s)s") { vm.countdownSeconds = s }.font(.system(size: 11))
                        }
                        Spacer()
                    }

                    Text("使用提示：40HX 卡上只有 J5（DVI-D 双排针口）与 J1（DP 梯形口），无原生 HDMI 母座。首次使用请先手动把显示器输入切到 40HX DVI 那条线对应的输入，点“读取当前输入源”后点 DVI 旁的“记当前”，编号即填准；试切时若 40HX 未点亮，倒计时结束会自动切回核显信号。")
                        .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }

            GPUControlCard(title: "macOS 主桌面（菜单栏）切换", accent: Color(red: 1.0, green: 0.48, blue: 0.08)) {
                Text("适用于两块屏幕都已被 macOS 识别（扩展模式）的场景。无需切显示器物理输入源，直接把菜单栏和 Dock 主桌面挪到核显屏或 40HX 屏：")
                    .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    ForEach(vm.displays) { d in
                        Button("\(d.gpuLabel) · \(d.name)\(d.isMain ? "（当前主屏）" : "")") {
                            vm.setMainDisplay(d.id)
                        }
                        .disabled(d.isMain)
                    }
                    Spacer()
                }
            }

            Text(vm.statusText)
                .font(.system(size: 11.5))
                .foregroundStyle(vm.statusIsError ? Color.red : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
            Spacer(minLength: 0)
        }
        .onAppear { vm.refreshDisplays(autoRead: true) }
    }
}

extension ContentView {
    var signalTab: some View {
        SignalOutputView()
    }
}
