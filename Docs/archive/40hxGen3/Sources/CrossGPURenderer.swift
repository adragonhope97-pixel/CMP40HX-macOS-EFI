// CrossGPURenderer.swift — 40HX 完全渲染 → IOSurface 共享纹理 → Intel UHD 核显采样上屏
//
// 原理与边界：
//  - CMP 40HX 无显示输出接口，内屏/外接显示器接在 Intel UHD 630 上，WindowServer 合成也在核显侧。
//  - 这里实现的“完全使用 40HX 渲染”指：每一帧的几何/片元着色 100% 在 40HX（NVMTL Metal device）上执行，
//    输出到 IOSurface 纹理；上屏侧（Intel UHD 630）只做一次全屏纹理采样 blit 到 CAMetalLayer，不再绘制场景。
//  - 用于验证“跨 GPU 渲染共享”真实可用，并可加压测负载观察 40HX 温度/风扇联动。
//  - macOS 没有公开 API 强制任意第三方闭源 App 改用指定 GPU 渲染（见渲染页说明）。

import Foundation
import Metal
import QuartzCore
import IOSurface
import AppKit
import simd

private let kRenderW = 1280
private let kRenderH = 720

private let kSceneShaderSrc = """
#include <metal_stdlib>
using namespace metal;

struct VOut { float4 pos [[position]]; float2 uv; };

vertex VOut vmain(uint vid [[vertex_id]]) {
    float2 p[3] = { float2(-1,-1), float2(3,-1), float2(-1,3) };
    VOut o; o.pos = float4(p[vid], 0, 1); o.uv = p[vid] * 0.5 + 0.5; return o;
}

// 光线步进霓虹机械隧道：iterations 由负载档位控制，用于纯 40HX 着色器压测
static float3 tunnel(float3 p, float t) {
    float a = atan2(p.y, p.x);
    float r = length(p.xy);
    float rings = sin(p.z * 1.4 - t * 2.0) * 0.5 + 0.5;
    float hex = cos(a * 6.0 + sin(p.z * 0.35) + t * 0.6);
    float wall = 1.6 + 0.25 * hex - r;
    float glow = exp(-abs(wall) * 5.0) * (0.6 + 0.4 * rings);
    float3 base = 0.5 + 0.5 * cos(6.28318 * (float3(0.0, 0.33, 0.67) + p.z * 0.06 - t * 0.2 + r * 0.4));
    return base * (glow * 2.4 + 0.04 * (1.0 / (r + 0.2)));
}

fragment float4 fmain(VOut i [[stage_in]], constant float4 &u [[buffer(0)]]) {
    // u: x=time, y=steps, z=aspect, w=bright
    float t = u.x;
    int steps = int(u.y);
    float2 uv = float2(i.uv.x, 1.0 - i.uv.y) * 2.0 - 1.0;
    uv.x *= u.z;
    float3 ro = float3(sin(t * 0.7) * 0.35, cos(t * 0.5) * 0.35, t * 2.2);
    float3 rd = normalize(float3(uv, 1.35));
    float3 col = float3(0.0);
    float z = 0.0;
    for (int s = 0; s < 400; s++) {
        if (s >= steps) break;
        float3 p = ro + rd * z;
        float a = atan2(p.y, p.x);
        float r = length(p.xy);
        float hex = cos(a * 6.0 + sin(p.z * 0.35) + t * 0.6);
        float d = max(1.6 + 0.25 * hex - r, 0.0);
        col += tunnel(p, t) * 0.12 / (1.0 + d * d * 20.0);
        z += 0.08;
    }
    col = col / (1.0 + col * 0.35);
    col = pow(clamp(col, 0.0, 1.0), float3(0.85));
    return float4(col, 1.0);
}
"""

private let kPresentShaderSrc = """
#include <metal_stdlib>
using namespace metal;
struct VOut { float4 pos [[position]]; float2 uv; };
vertex VOut vmain(uint vid [[vertex_id]]) {
    float2 p[3] = { float2(-1,-1), float2(3,-1), float2(-1,3) };
    VOut o; o.pos = float4(p[vid], 0, 1); o.uv = p[vid] * 0.5 + 0.5; return o;
}
fragment float4 fmain(VOut i [[stage_in]], texture2d<float> t [[texture(0)]], sampler s [[sampler(0)]]) {
    // 经像素实测验证：与 40HX 渲染纹理保持 1:1 行序（不上下翻转）
    return t.sample(s, float2(i.uv.x, 1.0 - i.uv.y));
}
"""

final class CrossGPURenderer {
    let renderDev: MTLDevice
    let presentDev: MTLDevice
    let renderName: String
    let presentName: String
    private let qG: MTLCommandQueue
    private let qI: MTLCommandQueue
    private let psG: MTLRenderPipelineState
    private let psI: MTLRenderPipelineState
    private let smp: MTLSamplerState
    private let surface: IOSurface
    private let texG: MTLTexture
    private let texI: MTLTexture
    let layer: CAMetalLayer

    private var timer: Timer?
    private var lastPresentCB: MTLCommandBuffer?
    private let startTime = CFAbsoluteTimeGetCurrent()
    var stressLevel: Int = 2 // 1..5
    private var frameCount = 0
    private var lastStatTime = CFAbsoluteTimeGetCurrent()
    private var lastGpuMs: Double = 0
    var onStats: ((Double, Double) -> Void)? // fps, 40HX gpu ms/frame

    static func pickDevices() -> (render: MTLDevice, present: MTLDevice)? {
        let all = MTLCopyAllDevices()
        guard let r = all.first(where: { $0.name.contains("CMP 40HX") || $0.name.contains("NVIDIA") }) else { return nil }
        let p = all.first(where: { $0.isLowPower && $0.registryID != r.registryID })
            ?? all.first(where: { $0.registryID != r.registryID })
        guard let present = p else { return nil }
        return (r, present)
    }

    init?() {
        guard let pair = Self.pickDevices() else { return nil }
        renderDev = pair.render
        presentDev = pair.present
        renderName = pair.render.name
        presentName = pair.present.name

        guard let qg = renderDev.makeCommandQueue(), let qi = presentDev.makeCommandQueue() else { return nil }
        qG = qg; qI = qi

        do {
            let libG = try renderDev.makeLibrary(source: kSceneShaderSrc, options: nil)
            let dG = MTLRenderPipelineDescriptor()
            dG.vertexFunction = libG.makeFunction(name: "vmain")
            dG.fragmentFunction = libG.makeFunction(name: "fmain")
            dG.colorAttachments[0].pixelFormat = .bgra8Unorm
            psG = try renderDev.makeRenderPipelineState(descriptor: dG)

            let libI = try presentDev.makeLibrary(source: kPresentShaderSrc, options: nil)
            let dI = MTLRenderPipelineDescriptor()
            dI.vertexFunction = libI.makeFunction(name: "vmain")
            dI.fragmentFunction = libI.makeFunction(name: "fmain")
            dI.colorAttachments[0].pixelFormat = .bgra8Unorm
            psI = try presentDev.makeRenderPipelineState(descriptor: dI)
        } catch {
            return nil
        }

        let sd = MTLSamplerDescriptor()
        sd.minFilter = .linear; sd.magFilter = .linear
        sd.sAddressMode = .clampToEdge; sd.tAddressMode = .clampToEdge
        guard let s = presentDev.makeSamplerState(descriptor: sd) else { return nil }
        smp = s

        let w = kRenderW, h = kRenderH
        let props: [IOSurfacePropertyKey: Any] = [
            .width: w, .height: h,
            .pixelFormat: 0x42475241, // 'BGRA'
            .bytesPerElement: 4,
            .bytesPerRow: w * 4,
            .allocSize: w * h * 4
        ]
        guard let surf = IOSurface(properties: props) else { return nil }
        surface = surf
        func wrap(_ d: MTLDevice) -> MTLTexture? {
            let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
            td.usage = [.renderTarget, .shaderRead]
            td.storageMode = .shared
            return d.makeTexture(descriptor: td, iosurface: surf, plane: 0)
        }
        guard let tg = wrap(renderDev), let ti = wrap(presentDev) else { return nil }
        texG = tg; texI = ti

        layer = CAMetalLayer()
        layer.device = presentDev
        layer.pixelFormat = .bgra8Unorm
        layer.framebufferOnly = false
        layer.drawableSize = CGSize(width: w, height: h)
    }

    func start() {
        guard timer == nil else { return }
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in self?.drawFrame() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        lastPresentCB?.waitUntilCompleted()
    }

    private func drawFrame() {
        if let last = lastPresentCB, last.status != .completed { last.waitUntilCompleted() }
        let elapsed = Float(CFAbsoluteTimeGetCurrent() - startTime)
        let stepsTable: [Float] = [20, 55, 110, 200, 360]
        let idx = max(1, min(5, stressLevel)) - 1
        var u = SIMD4<Float>(elapsed, stepsTable[idx], Float(kRenderW) / Float(kRenderH), 1.0)

        guard let cbG = qG.makeCommandBuffer() else { return }
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = texG
        rp.colorAttachments[0].loadAction = .clear
        rp.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        rp.colorAttachments[0].storeAction = .store
        if let enc = cbG.makeRenderCommandEncoder(descriptor: rp) {
            enc.setRenderPipelineState(psG)
            enc.setFragmentBytes(&u, length: MemoryLayout<SIMD4<Float>>.size, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            enc.endEncoding()
        }
        let wall0 = CFAbsoluteTimeGetCurrent()
        cbG.commit()
        cbG.waitUntilCompleted()
        let wallG = (CFAbsoluteTimeGetCurrent() - wall0) * 1000.0
        if cbG.status != .completed { return }

        guard let drawable = layer.nextDrawable() else { return }
        guard let cbI = qI.makeCommandBuffer() else { return }
        let rpI = MTLRenderPassDescriptor()
        rpI.colorAttachments[0].texture = drawable.texture
        rpI.colorAttachments[0].loadAction = .clear
        rpI.colorAttachments[0].storeAction = .store
        if let enc = cbI.makeRenderCommandEncoder(descriptor: rpI) {
            enc.setRenderPipelineState(psI)
            enc.setFragmentTexture(texI, index: 0)
            enc.setFragmentSamplerState(smp, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            enc.endEncoding()
        }
        cbI.present(drawable)
        cbI.commit()
        lastPresentCB = cbI

        let gpuMs = (cbG.gpuEndTime > cbG.gpuStartTime && cbG.gpuStartTime > 0)
            ? (cbG.gpuEndTime - cbG.gpuStartTime) * 1000.0 : wallG
        lastGpuMs = lastGpuMs * 0.8 + gpuMs * 0.2
        frameCount += 1
        let now = CFAbsoluteTimeGetCurrent()
        if now - lastStatTime >= 0.5 {
            let fps = Double(frameCount) / (now - lastStatTime)
            onStats?(fps, lastGpuMs)
            frameCount = 0
            lastStatTime = now
        }
    }
}

/// 跨 GPU 像素一致性自检：40HX 渲染渐变 → IOSurface → Intel 采样 → 读回像素与 40HX 源纹理逐点比对
/// 在后台线程调用。
func runCrossGPUSelfTest() -> (ok: Bool, detail: String) {
    guard let pair = CrossGPURenderer.pickDevices() else {
        return (false, "未找到 40HX 或第二块 Metal 设备（核显）")
    }
    let g = pair.render, ig = pair.present
    let w = 64, h = 64
    let props: [IOSurfacePropertyKey: Any] = [
        .width: w, .height: h, .pixelFormat: 0x42475241,
        .bytesPerElement: 4, .bytesPerRow: w * 4, .allocSize: w * h * 4
    ]
    guard let surf = IOSurface(properties: props) else { return (false, "IOSurface 创建失败") }
    func wrapShared(_ d: MTLDevice, _ s: IOSurface) -> MTLTexture? {
        let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
        td.usage = [.renderTarget, .shaderRead]; td.storageMode = .shared
        return d.makeTexture(descriptor: td, iosurface: s, plane: 0)
    }
    guard let texG = wrapShared(g, surf), let texI = wrapShared(ig, surf) else { return (false, "IOSurface Metal 纹理绑定失败") }
    let outDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
    outDesc.usage = [.renderTarget, .shaderRead]; outDesc.storageMode = .shared
    guard let outTexI = ig.makeTexture(descriptor: outDesc) else { return (false, "Intel 输出纹理创建失败") }

    let srcG = """
    #include <metal_stdlib>
    using namespace metal;
    struct VOut { float4 pos [[position]]; float2 uv; };
    vertex VOut vmain(uint vid [[vertex_id]]) {
        float2 p[3] = { float2(-1,-1), float2(3,-1), float2(-1,3) };
        VOut o; o.pos = float4(p[vid], 0, 1); o.uv = p[vid] * 0.5 + 0.5; return o;
    }
    fragment float4 fmain(VOut i [[stage_in]]) {
        return float4(i.uv.x * 0.5 + 0.25, i.uv.y * 0.5 + 0.25, 0.5, 1.0);
    }
    """
    do {
        guard let libG = try? g.makeLibrary(source: srcG, options: nil),
              let libI = try? ig.makeLibrary(source: kPresentShaderSrc, options: nil) else {
            return (false, "Metal 着色器编译失败")
        }
        let dg = MTLRenderPipelineDescriptor()
        dg.vertexFunction = libG.makeFunction(name: "vmain"); dg.fragmentFunction = libG.makeFunction(name: "fmain")
        dg.colorAttachments[0].pixelFormat = .bgra8Unorm
        let di = MTLRenderPipelineDescriptor()
        di.vertexFunction = libI.makeFunction(name: "vmain"); di.fragmentFunction = libI.makeFunction(name: "fmain")
        di.colorAttachments[0].pixelFormat = .bgra8Unorm
        guard let psG = try? g.makeRenderPipelineState(descriptor: dg),
              let psI = try? ig.makeRenderPipelineState(descriptor: di),
              let qg = g.makeCommandQueue(), let qi = ig.makeCommandQueue() else { return (false, "管线或队列创建失败") }

        // 1) 40HX 渲染进 IOSurface
        if let cb = qg.makeCommandBuffer() {
            let rp = MTLRenderPassDescriptor()
            rp.colorAttachments[0].texture = texG; rp.colorAttachments[0].loadAction = .clear; rp.colorAttachments[0].storeAction = .store
            if let enc = cb.makeRenderCommandEncoder(descriptor: rp) {
                enc.setRenderPipelineState(psG); enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3); enc.endEncoding()
            }
            cb.commit(); cb.waitUntilCompleted()
            guard cb.status == .completed else { return (false, "40HX 渲染未完成 status=\(cb.status.rawValue)") }
        }
        // 2) Intel 采样 IOSurface 写入独立纹理
        if let cb = qi.makeCommandBuffer() {
            let rp = MTLRenderPassDescriptor()
            rp.colorAttachments[0].texture = outTexI; rp.colorAttachments[0].loadAction = .clear; rp.colorAttachments[0].storeAction = .store
            if let enc = cb.makeRenderCommandEncoder(descriptor: rp) {
                let sd = MTLSamplerDescriptor(); sd.minFilter = .nearest; sd.magFilter = .nearest
                sd.sAddressMode = .clampToEdge; sd.tAddressMode = .clampToEdge
                enc.setRenderPipelineState(psI)
                enc.setFragmentTexture(texI, index: 0)
                if let s = ig.makeSamplerState(descriptor: sd) { enc.setFragmentSamplerState(s, index: 0) }
                enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                enc.endEncoding()
            }
            cb.commit(); cb.waitUntilCompleted()
            guard cb.status == .completed else { return (false, "Intel 采样未完成 status=\(cb.status.rawValue)") }
        }
        // 3) 分别读回 texG（40HX 直读）和 outTexI（Intel 输出）
        func readBack(_ tex: MTLTexture, on dev: MTLDevice, q: MTLCommandQueue) -> [UInt8]? {
            guard let b = dev.makeBuffer(length: w * h * 4, options: .storageModeShared), let cb = q.makeCommandBuffer() else { return nil }
            guard let bl = cb.makeBlitCommandEncoder() else { return nil }
            bl.copy(from: tex, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                    sourceSize: MTLSize(width: w, height: h, depth: 1), to: b, destinationOffset: 0,
                    destinationBytesPerRow: w * 4, destinationBytesPerImage: w * h * 4)
            bl.endEncoding(); cb.commit(); cb.waitUntilCompleted()
            let p = b.contents().bindMemory(to: UInt8.self, capacity: w * h * 4)
            return Array(UnsafeBufferPointer(start: p, count: w * h * 4))
        }
        guard let src = readBack(texG, on: g, q: qg), let dst = readBack(outTexI, on: ig, q: qi) else { return (false, "像素读回失败") }
        let coords = [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)]
        var lines: [String] = []
        var allMatch = true
        var maxDiff = 0
        for (x, y) in coords {
            let o = (y * w + x) * 4
            let sRGB = (Int(src[o + 2]), Int(src[o + 1]), Int(src[o]))
            let dRGB = (Int(dst[o + 2]), Int(dst[o + 1]), Int(dst[o]))
            let diff = max(abs(sRGB.0 - dRGB.0), max(abs(sRGB.1 - dRGB.1), abs(sRGB.2 - dRGB.2)))
            maxDiff = max(maxDiff, diff)
            if diff > 4 { allMatch = false }
            lines.append("(\(x),\(y)): 40HX RGB(\(sRGB.0),\(sRGB.1),\(sRGB.2)) → Intel RGB(\(dRGB.0),\(dRGB.1),\(dRGB.2)) [差 \(diff)]")
        }
        return (allMatch, (allMatch ? "PASS（4 角点像素一致，最大误差 \(maxDiff) ≤ 4）\n" : "FAIL：像素不一致\n") + lines.joined(separator: "\n"))
    }
}
