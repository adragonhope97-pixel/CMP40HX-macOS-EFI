import Foundation
import Metal
import IOKit
import AppKit

// 工具：查找 IORegistry 中 Metal 设备 registryID 对应的 IOAccelerator 及其 PCI 信息
func findAcceleratorInfo(registryID: UInt64) -> String {
    var it = io_iterator_t()
    guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &it) == KERN_SUCCESS else {
        return "IOAccelerator not found in registry"
    }
    defer { IOObjectRelease(it) }
    while case let svc = IOIteratorNext(it), svc != 0 {
        defer { IOObjectRelease(svc) }
        var entryID: UInt64 = 0
        IORegistryEntryGetRegistryEntryID(svc, &entryID)
        if entryID != registryID { continue }
        var info: [String] = []
        if let cn = IORegistryEntryCreateCFProperty(svc, "IOClass" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String { info.append("IOClass=\(cn)") }
        if let pn = IORegistryEntryCreateCFProperty(svc, "MetalPluginName" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String { info.append("MetalPluginName=\(pn)") }
        // walk up parent chain for vendor-id / device-id
        var cur: io_registry_entry_t = svc
        IOObjectRetain(cur)
        for _ in 0..<8 {
            if let vd = IORegistryEntryCreateCFProperty(cur, "vendor-id" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Data,
               vd.count >= 4 {
                let v = vd.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
                if let dd = IORegistryEntryCreateCFProperty(cur, "device-id" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Data, dd.count >= 4 {
                    let d = dd.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
                    info.append(String(format: "PCI vendor=0x%04x device=0x%04x", v, d))
                }
                break
            }
            var par: io_registry_entry_t = 0
            IORegistryEntryGetParentEntry(cur, nil, &par)
            IOObjectRelease(cur)
            if par == 0 { break }
            cur = par
            IOObjectRetain(cur)
        }
        return info.joined(separator: ", ")
    }
    return "IOAccelerator entry matching registryID \(registryID) NOT FOUND"
}

func ioregNVRMProps() -> String {
    let out = Process()
    out.executableURL = URL(fileURLWithPath: "/usr/sbin/ioreg")
    out.arguments = ["-r", "-c", "NVRM", "-l", "-w0"]
    let pipe = Pipe()
    out.standardOutput = pipe
    do { try out.run() } catch { return "failed to run ioreg" }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    out.waitUntilExit()
    let txt = String(data: data, encoding: .utf8) ?? ""
    var lines: [String] = []
    for l in txt.split(separator: "\n") {
        let s = String(l)
        if s.contains("nvrm-diag-stage") || s.contains("nvrm-pm\"") || s.contains("nvrm-bars") || s.contains("nvrm-display") || s.contains("nvrm-boot-hold") || s.contains("nvrm-autogo") || s.contains("IOProbeScore") {
            lines.append(s.trimmingCharacters(in: .whitespaces))
        }
    }
    return lines.joined(separator: "\n")
}

func runMetalCompute(on dev: MTLDevice, outDir: String) -> Bool {
    print("=== Metal Compute Verification on target device ===")
    print("Device name: \(dev.name)")
    print("registryID: \(dev.registryID)")
    print("IOAccelerator mapping: \(findAcceleratorInfo(registryID: dev.registryID))")
    print("maxBufferLength: \(dev.maxBufferLength), recommendedMaxWorkingSetSize: \(dev.recommendedMaxWorkingSetSize)")
    // 确认不是 Intel 核显
    let registryStr = findAcceleratorInfo(registryID: dev.registryID)
    guard dev.name.contains("40HX") || dev.name.contains("NVIDIA"), registryStr.contains("0x10de") || dev.name.contains("40HX") else {
        print("REFUSED: selected Metal device does not look like NVIDIA CMP 40HX!")
        return false
    }

    guard let q = dev.makeCommandQueue() else { print("FAIL: makeCommandQueue returned nil"); return false }
    print("commandQueue: OK")

    let src1 = """
    #include <metal_stdlib>
    using namespace metal;
    kernel void mixkernel(device const uint *inp [[buffer(0)]], device uint *out [[buffer(1)]], uint id [[thread_position_in_grid]]) {
        uint v = inp[id];
        out[id] = (v * 2654435761u) ^ ((id * 40503u) + (v >> 3));
    }
    kernel void fmaload(device float *out [[buffer(0)]], constant uint &iters [[buffer(1)]], uint id [[thread_position_in_grid]]) {
        float acc = (float)(id & 255u) * 0.001f + 1.0f;
        for (uint i = 0u; i < iters; i++) {
            acc = fma(acc, 1.0000001f, 0.0000001f);
            if (acc > 1e30f) acc = 1.0f;
        }
        out[id] = acc;
    }
    """
    let lib: MTLLibrary
    do { lib = try dev.makeLibrary(source: src1, options: nil) } catch {
        print("FAIL: Metal library compile error: \(error)"); return false
    }
    guard let pso1 = try? dev.makeComputePipelineState(function: lib.makeFunction(name: "mixkernel")!) else {
        print("FAIL: pipeline 1 creation"); return false
    }

    // Kernel 1: 确定性分块大数组混合运算（16 批 × 262,144 = 4,194,304 个元素），CPU 堆数组预存期望值
    let batchN = 262_144
    let batches = 16
    let totalN = batchN * batches
    guard let bIn = dev.makeBuffer(length: batchN * 4, options: .storageModeShared),
          let bOut = dev.makeBuffer(length: batchN * 4, options: .storageModeShared) else {
        print("FAIL: buffer alloc"); return false
    }
    let tgW = pso1.threadExecutionWidth
    var pass1 = 0
    var t1Elapsed = 0.0
    var sampleVals: [UInt32] = []
    for batch in 0..<batches {
        var expArr = [UInt32](repeating: 0, count: batchN)
        do {
            let pin = bIn.contents().bindMemory(to: UInt32.self, capacity: batchN)
            for i in 0..<batchN {
                let idx = UInt32(batch * batchN + i)
                let v = idx &* 1103515245 &+ 12345
                pin[i] = v
                expArr[i] = (v &* 2654435761) ^ ((UInt32(i) &* 40503) &+ (v >> 3))
            }
        }
        let tb = CFAbsoluteTimeGetCurrent()
        guard let cb = q.makeCommandBuffer(), let enc = cb.makeComputeCommandEncoder() else { print("FAIL: cmd enc"); return false }
        enc.setComputePipelineState(pso1)
        enc.setBuffer(bIn, offset: 0, index: 0)
        enc.setBuffer(bOut, offset: 0, index: 1)
        enc.dispatchThreads(MTLSize(width: batchN, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: tgW, height: 1, depth: 1))
        enc.endEncoding()
        cb.commit()
        cb.waitUntilCompleted()
        t1Elapsed += CFAbsoluteTimeGetCurrent() - tb
        guard cb.status == .completed else { print("FAIL: commandBuffer status \(cb.status.rawValue) error=\(cb.error?.localizedDescription ?? "")"); return false }
        // 仅读输出缓冲（不读输入缓冲指针），立即拷入临时数组再比对
        let tmpOut: [UInt32] = {
            let ptr = bOut.contents().bindMemory(to: UInt32.self, capacity: batchN)
            return Array(UnsafeBufferPointer(start: ptr, count: batchN))
        }()
        for i in 0..<batchN where tmpOut[i] == expArr[i] { pass1 += 1 }
        if batch == 0 { sampleVals = [tmpOut[0], tmpOut[10], tmpOut[batchN - 1]] }
    }
    let pass1OK = (pass1 == totalN)
    print("Test1 chunked vector verify: \(pass1OK ? "PASS" : "FAIL") (\(pass1)/\(totalN) elements, 16 dispatches, total wall=\(String(format: "%.4f", t1Elapsed))s) batch0 samples=\(sampleVals)")

    // Kernel 2: 持续 FMA 重负载（12 秒），后台线程连续提交，主线程用 RUSD 采样 40HX 核心频率/功耗/GPU 利用率/温度
    guard let fn2 = lib.makeFunction(name: "fmaload"), let pso2 = try? dev.makeComputePipelineState(function: fn2) else {
        print("FAIL: pipeline 2 creation"); return false
    }
    let mCount = 262_144 // 256K threads per batch (~10.5 GFLOP/batch)
    guard let bAcc = dev.makeBuffer(length: mCount * 4, options: .storageModeShared) else { print("FAIL: bAcc"); return false }
    var iters: UInt32 = 20000 // 20k FMA per thread per dispatch -> ~20 GFLOP/batch
    guard let bIt = dev.makeBuffer(bytes: &iters, length: 4, options: .storageModeShared) else { print("FAIL: bIt"); return false }

    print("\n=== Sustained FMA load for 12s, sampling 40HX hardware RUSD telemetry every 250ms ===")
    let rusd = RUSDSession()
    let rusdOK = rusd.open()
    print("RUSD session open (non-root hardware telemetry): \(rusdOK ? "OK" : "UNAVAILABLE")")
    if rusdOK {
        rusd.requestPoll(); usleep(300_000)
        let pre = rusd.sample()
        print(String(format: "Baseline 40HX RUSD: temp=%.2f°C power=%.2fW avgPower=%.2fW core=%.1fMHz mem=%.1fMHz gpuUtil=%d%% pstate=%@ fanRpm=%u",
                     pre.tempC, pre.powerW, pre.avgPowerW, pre.coreMHz, pre.memMHz, pre.gpuUtil, pre.pstateText, pre.fanRpmRUSD))
    }

    var samples: [(t: Double, power: Double, core: Double, util: Int, temp: Double)] = []
    let startLoad = Date()
    let stopLock = NSLock()
    var stopFlag = false
    var dispatches = 0
    let loadLock = NSLock()

    let worker = DispatchQueue.global(qos: .userInitiated)
    let sem = DispatchSemaphore(value: 0)
    worker.async {
        while true {
            stopLock.lock(); let s = stopFlag; stopLock.unlock()
            if s { break }
            // 每次提交 4 个 command buffer 流水线保持 GPU 满载
            for _ in 0..<4 {
                guard let cb = q.makeCommandBuffer(), let enc = cb.makeComputeCommandEncoder() else { continue }
                enc.setComputePipelineState(pso2)
                enc.setBuffer(bAcc, offset: 0, index: 0)
                enc.setBuffer(bIt, offset: 0, index: 1)
                enc.dispatchThreads(MTLSize(width: mCount, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: pso2.threadExecutionWidth, height: 1, depth: 1))
                enc.endEncoding()
                cb.commit()
            }
            loadLock.lock(); dispatches += 4; loadLock.unlock()
            if let last = q.makeCommandBuffer() { last.commit(); last.waitUntilCompleted() }
        }
        sem.signal()
    }

    // 主线程每 250ms 采样 48 次 = 12 秒
    for step in 0..<48 {
        usleep(250_000)
        let elapsed = Date().timeIntervalSince(startLoad)
        if rusdOK {
            rusd.requestPoll()
            usleep(30_000)
            let s = rusd.sample()
            samples.append((elapsed, s.powerW, s.coreMHz, Int(s.gpuUtil), s.tempC))
            if step % 4 == 0 || step == 47 {
                print(String(format: "t=%5.2fs  40HX power=%6.2fW  core=%7.1fMHz  GPU_util=%3d%%  temp=%.2f°C  (dispatches so far: %d)",
                             elapsed, s.powerW, s.coreMHz, s.gpuUtil, s.tempC, { loadLock.lock(); defer{loadLock.unlock()}; return dispatches }()))
            }
        }
    }
    stopLock.lock(); stopFlag = true; stopLock.unlock()
    _ = sem.wait(timeout: .now() + 10)

    // 校验持续负载输出有效（非 NaN/Inf，且不同位置数值合理）
    let pacc = bAcc.contents().bindMemory(to: Float.self, capacity: mCount)
    var finiteOK = true
    for i in stride(from: 0, to: mCount, by: 997) {
        let v = pacc[i]
        if !v.isFinite || v < 1.0 { finiteOK = false; break }
    }
    rusd.close()

    let maxPower = samples.map { $0.power }.max() ?? 0
    let avgPower = samples.isEmpty ? 0 : samples.map { $0.power }.reduce(0, +) / Double(samples.count)
    let maxCore = samples.map { $0.core }.max() ?? 0
    let maxUtil = samples.map { $0.util }.max() ?? 0
    let maxTemp = samples.map { $0.temp }.max() ?? 0
    print("\n=== Sustained Metal Load Summary ===")
    print("Total command buffers dispatched in ~12s: \(dispatches)")
    print(String(format: "40HX peak GPU utilization: %d%%", maxUtil))
    print(String(format: "40HX peak core clock: %.1f MHz", maxCore))
    print(String(format: "40HX power (avg/peak): %.2f W / %.2f W", avgPower, maxPower))
    print(String(format: "40HX peak temperature: %.2f °C", maxTemp))
    print("Output sanity (finite & >1.0): \(finiteOK ? "PASS" : "FAIL")")

    // 绘制遥测曲线 PNG 证据图
    renderTelemetryChart(samples, to: outDir + "/metal-compute-40hx-telemetry.png")

    return pass1OK && finiteOK && (samples.isEmpty || maxUtil > 0 || maxCore > 0)
}

func renderTelemetryChart(_ s: [(t: Double, power: Double, core: Double, util: Int, temp: Double)], to path: String) {
    guard !s.isEmpty else { return }
    let W: CGFloat = 1280, H: CGFloat = 760
    let img = NSImage(size: NSSize(width: W, height: H))
    img.lockFocus()
    NSColor.white.setFill()
    NSRect(x: 0, y: 0, width: W, height: H).fill()

    // Note: NSImage lockFocus uses bottom-left origin by default on macOS; convert helper Y(topDown)
    func Y(_ yTop: CGFloat) -> CGFloat { H - yTop }
    let titleFont = NSFont.boldSystemFont(ofSize: 22)
    let subFont = NSFont.systemFont(ofSize: 14)
    ("CMP 40HX Metal Compute — Real-Time Hardware Telemetry (RUSD)" as NSString).draw(at: NSPoint(x: 50, y: Y(38)), withAttributes: [.font: titleFont, .foregroundColor: NSColor.black])
    ("Non-root RUSD telemetry read directly from 40HX while running Metal FMA compute (GSP ON, EFI Gen3 Unlock)" as NSString).draw(at: NSPoint(x: 50, y: Y(68)), withAttributes: [.font: subFont, .foregroundColor: NSColor.darkGray])

    let left: CGFloat = 90, right: CGFloat = W - 50, topY: CGFloat = 120, botY: CGFloat = H - 110
    NSColor.lightGray.withAlphaComponent(0.5).setStroke()
    for i in 0...5 {
        let yTop = botY - CGFloat(i) * (botY - topY) / 5
        let p = NSBezierPath()
        p.move(to: NSPoint(x: left, y: Y(yTop)))
        p.line(to: NSPoint(x: right, y: Y(yTop)))
        p.lineWidth = 1
        p.stroke()
        ("\(i * 20)%" as NSString).draw(at: NSPoint(x: 42, y: Y(yTop) - 7), withAttributes: [.font: subFont, .foregroundColor: NSColor.darkGray])
    }
    NSColor.black.setStroke()
    let axes = NSBezierPath()
    axes.move(to: NSPoint(x: left, y: Y(botY))); axes.line(to: NSPoint(x: right, y: Y(botY)))
    axes.move(to: NSPoint(x: left, y: Y(botY))); axes.line(to: NSPoint(x: left, y: Y(topY)))
    axes.lineWidth = 2
    axes.stroke()

    let maxT = max(0.1, s.last!.t)
    let maxCore = max(100.0, s.map { $0.core }.max() ?? 100.0)
    let maxPower = max(20.0, s.map { $0.power }.max() ?? 20.0)

    // helper mapping top-down pixel directly
    func drawLineTop(_ pts: [(x: Double, yNorm: Double)], _ color: NSColor) {
        color.setStroke()
        let p = NSBezierPath()
        p.lineWidth = 3
        for (i, pt) in pts.enumerated() {
            let x = left + CGFloat(pt.x / maxT) * (right - left)
            let yTop = botY - CGFloat(pt.yNorm) * (botY - topY)
            let q = NSPoint(x: x, y: Y(yTop))
            if i == 0 { p.move(to: q) } else { p.line(to: q) }
        }
        p.stroke()
    }
    drawLineTop(s.map { ($0.t, Double($0.util) / 100.0) }, NSColor.systemGreen)
    drawLineTop(s.map { ($0.t, $0.power / maxPower) }, NSColor.systemRed)
    drawLineTop(s.map { ($0.t, $0.core / maxCore) }, NSColor.systemBlue)

    ("Green: 40HX GPU Utilization (0–100%)" as NSString).draw(at: NSPoint(x: 90, y: Y(H - 48)), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 15), .foregroundColor: NSColor.systemGreen])
    (String(format: "Red: 40HX Power (0–%.0f W)", maxPower) as NSString).draw(at: NSPoint(x: 430, y: Y(H - 48)), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 15), .foregroundColor: NSColor.systemRed])
    (String(format: "Blue: Core Clock (0–%.0f MHz)" , maxCore) as NSString).draw(at: NSPoint(x: 730, y: Y(H - 48)), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 15), .foregroundColor: NSColor.systemBlue])
    ("Time → (seconds)" as NSString).draw(at: NSPoint(x: left, y: Y(H - 95)), withAttributes: subFontAttrs())

    img.unlockFocus()
    if let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let data = rep.representation(using: .png, properties: [:]) {
        try? data.write(to: URL(fileURLWithPath: path))
        print("Saved telemetry chart PNG to:", path)
    }
}
func subFontAttrs() -> [NSAttributedString.Key: Any] {
    [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.darkGray]
}

struct ComputeVerifyMain {
    static func main() {
        setvbuf(stdout, nil, Int32(_IONBF), 0)
        let args = CommandLine.arguments
        let outDir = args.count > 1 ? args[1] : "."
        try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

        print("=== 1. NVRM / GSP / RM Boot & Init Diagnostics ===")
        print(ioregNVRMProps())
        print("PCI inventory (NVIDIA):")
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/ioreg")
        p.arguments = ["-r", "-c", "IOPCIDevice", "-l", "-w0"]
        let pipe = Pipe(); p.standardOutput = pipe
        do { try p.run() } catch {}
        let d = pipe.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
        let txt = String(data: d, encoding: .utf8) ?? ""
        for b in txt.components(separatedBy: "\n+-o ") {
            if b.contains("pci1043,8804") || b.contains("<0b1f0000>") {
                for l in b.split(separator: "\n") where l.contains("device-id") || l.contains("vendor-id") || l.contains("subsystem") || l.contains("compatible") {
                    print("  " + l.trimmingCharacters(in: .whitespaces))
                }
            }
        }

        print("\n=== 2. Metal Device Enumeration (MTLCopyAllDevices) ===")
        let all = MTLCopyAllDevices()
        print("Total Metal devices: \(all.count)")
        for (i, d) in all.enumerated() {
            print("Metal[\(i)]: name='\(d.name)' registryID=\(d.registryID) maxBuf=\(d.maxBufferLength) isLowPower=\(d.isLowPower)")
            print("   -> \(findAcceleratorInfo(registryID: d.registryID))")
        }
        let nvidiaDevs = all.filter { $0.name.contains("40HX") || $0.name.contains("NVIDIA") }
        guard let target = nvidiaDevs.first else {
            print("\nRESULT: Metal 40HX device NOT available -> Metal compute on 40HX NOT AVAILABLE in this boot.")
            exit(2)
        }
        let ok = runMetalCompute(on: target, outDir: outDir)
        print("\n=== FINAL METAL 40HX COMPUTE VERDICT: \(ok ? "PASS (verified on NVIDIA CMP 40HX)" : "FAIL") ===")
        exit(ok ? 0 : 3)
    }
}
