// Bandwidth.swift — Metal blit 带宽基准（H2D / D2H / 设备内 copy）
// 用 256 MiB 共享/私有缓冲做批量 blit 拷贝，按 10^9 B/s（GB/s）计。
// 与 CMP 40HX（NVMTL / NVK）在 Gen1 / Gen2 / Gen3 链路上的相对对比使用。

import Foundation
import Metal

struct BandwidthResult: Identifiable, Equatable {
    let id = UUID()
    let time: String
    let gen: Int
    let width: Int
    let h2dGBs: Double
    let d2hGBs: Double
    let d2dGBs: Double
    let bufferMiB: Int
    let iterations: Int

    var label: String { width > 0 ? "Gen\(gen) x\(width)" : (gen > 0 ? "Gen\(gen)" : "—") }
}

enum BandwidthTestError: LocalizedError {
    case noDevice
    case resource(String)
    case command(String)

    var errorDescription: String? {
        switch self {
        case .noDevice: return "未找到 CMP 40HX / NVIDIA Metal 设备（L6 Metal 栈未就绪）"
        case .resource(let s): return "Metal 缓冲/队列创建失败：\(s)"
        case .command(let s): return "GPU 命令执行失败：\(s)"
        }
    }
}

/// 同步执行（应在后台线程调用）。返回 (设备名, H2D GB/s, D2H GB/s, 设备内 copy GB/s)
func runBandwidthTest(bufferMiB: Int = 256, iterations: Int = 5) throws
    -> (device: String, h2dGBs: Double, d2hGBs: Double, d2dGBs: Double) {

    let devices = MTLCopyAllDevices()
    guard let dev = devices.first(where: {
        let n = $0.name.uppercased()
        return n.contains("CMP 40HX") || n.contains("NVIDIA")
    }) else { throw BandwidthTestError.noDevice }

    let bytes = max(1, bufferMiB) * 1024 * 1024
    let iters = max(1, iterations)

    guard let queue = dev.makeCommandQueue() else {
        throw BandwidthTestError.resource("makeCommandQueue")
    }
    guard let shared = dev.makeBuffer(length: bytes, options: .storageModeShared),
          let privA = dev.makeBuffer(length: bytes, options: .storageModePrivate),
          let privB = dev.makeBuffer(length: bytes, options: .storageModePrivate) else {
        throw BandwidthTestError.resource("makeBuffer(\(bufferMiB) MiB)")
    }

    func batch(_ n: Int, from: MTLBuffer, to: MTLBuffer) throws {
        guard let cb = queue.makeCommandBuffer() else {
            throw BandwidthTestError.command("makeCommandBuffer")
        }
        for _ in 0..<n {
            guard let bl = cb.makeBlitCommandEncoder() else {
                throw BandwidthTestError.command("makeBlitCommandEncoder")
            }
            bl.copy(from: from, sourceOffset: 0, to: to, destinationOffset: 0, size: bytes)
            bl.endEncoding()
        }
        cb.commit()
        cb.waitUntilCompleted()
        if cb.status != .completed {
            let err = cb.error?.localizedDescription ?? "无错误信息"
            throw BandwidthTestError.command("status=\(cb.status.rawValue) \(err)")
        }
    }

    func measure(_ n: Int, from: MTLBuffer, to: MTLBuffer) throws -> Double {
        try batch(1, from: from, to: to)            // 预热
        let t0 = CFAbsoluteTimeGetCurrent()
        try batch(n, from: from, to: to)
        let dt = CFAbsoluteTimeGetCurrent() - t0
        guard dt > 0 else { return 0 }
        return Double(bytes) * Double(n) / dt / 1_000_000_000.0
    }

    let h2d = try measure(iters, from: shared, to: privA)   // 共享内存 → 显存（上传）
    let d2h = try measure(iters, from: privA, to: shared)   // 显存 → 共享内存（下载）
    let d2d = try measure(iters, from: privA, to: privB)    // 显存内部 blit copy

    return (dev.name, h2d, d2h, d2d)
}
