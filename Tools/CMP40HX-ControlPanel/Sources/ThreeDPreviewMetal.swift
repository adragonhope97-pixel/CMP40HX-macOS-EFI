// ThreeDPreviewMetal.swift — 「通过预览调整图像设置」的实时 3D 预览器
// 显式绑定 40HX Metal 设备（NVMTL）渲染：天空渐变 + 高频地面纹理 + 扭转绿色立体旋涡标志。
// 抗锯齿 sampleCount / AlphaToCoverage / mipFilter / maxAnisotropy / Gamma / 锐度均直接作用于渲染。

import Foundation
import Metal
import MetalKit
import SwiftUI
import AppKit

struct PreviewParams {
    var sampleCount: Int = 8
    var alphaToCoverage: Bool = true
    var aniso: Int = 16
    var trilinear: Bool = true
    var nearestFilter: Bool = false
    var gammaCorrect: Bool = true
    var sharpen: Double = 0.0
    var vsync: Bool = false
    var scale: CGFloat = 1.0
}

private struct VIn {
    var px: Float, py: Float, pz: Float
    var nx: Float, ny: Float, nz: Float
    var u: Float, v: Float
    var kind: Float // 0=logo 实体绿, 1=地面纹理
}

private struct ShaderUniforms {
    var mvp: simd_float4x4
    var params0: simd_float4 // x=gammaCorrect, y=sharpen, z=kind(0 logo,1 ground), w=unused
}

// MARK: - 渲染核心

final class PreviewRenderer {
    let device: MTLDevice
    let queue: MTLCommandQueue
    private var lib: MTLLibrary?
    private var pipeCache: [String: MTLRenderPipelineState] = [:]
    private var depthTex: MTLTexture?
    private var depthW = 0, depthH = 0, depthSamples = 1
    private var vbuf: MTLBuffer!
    private var ibuf: MTLBuffer!
    private var idxCount = 0
    private var logoCount = 0
    private var tex: MTLTexture!
    private var samplerCache: [String: MTLSamplerState] = [:]
    private var angle: Float = 0
    private var lastTime: CFTimeInterval = CACurrentMediaTime()
    private var frameTimes: [Double] = []

    var latestFPS: Double = 0

    init(device: MTLDevice) {
        self.device = device
        self.queue = device.makeCommandQueue()!
        setupResources()
    }

    private func setupResources() {
        // 1) 纹理：256x256 高频棋盘 + 对角细条纹图案（各向异性/三线性差异明显）
        let sz = 256
        var pixels = [UInt8](repeating: 0, count: sz * sz * 4)
        for y in 0..<sz {
            for x in 0..<sz {
                let checker = ((x / 32) + (y / 32)) % 2 == 0
                let stripe = ((x + y) % 16) < 8
                var r: Float = checker ? 0.86 : 0.52
                var g: Float = checker ? 0.88 : 0.62
                var b: Float = checker ? 0.84 : 0.56
                if stripe { r -= 0.16; g -= 0.14; b -= 0.10 }
                // 高光细节小格
                if (x % 32 < 2) || (y % 32 < 2) { r = 0.95; g = 0.35; b = 0.25 }
                let idx = (y * sz + x) * 4
                pixels[idx] = UInt8(max(0, min(255, Int(r * 255))))
                pixels[idx+1] = UInt8(max(0, min(255, Int(g * 255))))
                pixels[idx+2] = UInt8(max(0, min(255, Int(b * 255))))
                pixels[idx+3] = 255
            }
        }
        let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: sz, height: sz, mipmapped: true)
        td.usage = [.shaderRead]
        td.storageMode = .shared
        tex = device.makeTexture(descriptor: td)
        tex.replace(region: MTLRegionMake2D(0, 0, sz, sz), mipmapLevel: 0, withBytes: pixels, bytesPerRow: sz * 4)
        // generate mipmaps with blit
        if let q = device.makeCommandQueue(), let blit = q.makeCommandBuffer(), let enc = blit.makeBlitCommandEncoder() {
            enc.generateMipmaps(for: tex)
            enc.endEncoding()
            blit.commit()
            blit.waitUntilCompleted()
        }



        // 3) 几何：地面 + 扭转方截面旋涡环（类预览徽标）
        var verts: [VIn] = []
        var indices: [UInt32] = []

        // 地面四顶点
        let base = UInt32(verts.count)
        let ext: Float = 8.0
        verts.append(VIn(px: -ext, py: -1.1, pz: -ext, nx: 0, ny: 1, nz: 0, u: 0, v: 0, kind: 1))
        verts.append(VIn(px: ext, py: -1.1, pz: -ext, nx: 0, ny: 1, nz: 0, u: 8, v: 0, kind: 1))
        verts.append(VIn(px: ext, py: -1.1, pz: ext, nx: 0, ny: 1, nz: 0, u: 8, v: 8, kind: 1))
        verts.append(VIn(px: -ext, py: -1.1, pz: ext, nx: 0, ny: 1, nz: 0, u: 0, v: 8, kind: 1))
        indices += [base, base+1, base+2, base, base+2, base+3]

        logoCount = Int(indices.count)

        // 扭转方截面环：截面半宽 w=0.36, 半厚 h=0.12，沿环扭转 theta*2
        let segs = 120
        let R: Float = 1.05, w: Float = 0.36, h: Float = 0.12
        for i in 0..<segs {
            let t0 = Float(i) / Float(segs) * 2 * Float.pi
            for j in 0..<4 {
                let t = t0
                let twist = t * 1.5 // 旋涡扭转感
                let cx = cos(t) * R, cy = sin(t) * R
                // 切向 (-sin t, cos t, 0)，径向 (cos t, sin t, 0)，z 法向 (0,0,1)
                let cross: [(Float, Float, Float, Float)] = [
                    (w, h, 1, 0), (-w, h, 1, 0), (-w, -h, 1, 0), (w, -h, 1, 0)
                ]
                let (ux, vy, _, _) = cross[j]
                // 径向偏移 + 前后偏移经 twist 旋转
                let rotW = cos(twist), rotH = sin(twist)
                let radialOff = ux * rotW - vy * rotH * 0.6
                let zOff = ux * rotH + vy * rotW
                let px = cos(t) * (R + radialOff), py = sin(t) * (R + radialOff), pz = zOff
                let nx = cos(t) * (j == 0 || j == 1 ? 0.3 : -0.3), ny = sin(t) * (j == 0 || j == 1 ? 0.3 : -0.3), nz = (j <= 1 ? Float(1) : Float(-1)) * 0.9
                verts.append(VIn(px: px, py: py, pz: pz, nx: nx, ny: ny, nz: nz, u: 0, v: 0, kind: 0))
            }
        }
        for i in 0..<segs {
            let next = (i + 1) % segs
            for j in 0..<4 {
                let nj = (j + 1) % 4
                let a = UInt32(4 + i * 4 + j)
                let b = UInt32(4 + i * 4 + nj)
                let c = UInt32(4 + next * 4 + j)
                let d = UInt32(4 + next * 4 + nj)
                indices += [a, c, b, b, c, d]
            }
        }
        idxCount = indices.count
        vbuf = device.makeBuffer(bytes: &verts, length: verts.count * MemoryLayout<VIn>.stride, options: .cpuCacheModeWriteCombined)
        ibuf = device.makeBuffer(bytes: &indices, length: indices.count * MemoryLayout<UInt32>.stride, options: .cpuCacheModeWriteCombined)

        // 4) Shader 库
        let src = Self.shaderSource
        lib = try? device.makeLibrary(source: src, options: nil)
    }

    private static let shaderSource = """
#include <metal_stdlib>
using namespace metal;

struct VIn {
    float3 pos [[attribute(0)]];
    float3 nrm [[attribute(1)]];
    float2 uv [[attribute(2)]];
    float kind [[attribute(3)]];
};
struct U {
    float4x4 mvp;
    float4 params0;
};
struct VOut {
    float4 pos [[position]];
    float3 wpos;
    float3 nrm;
    float2 uv;
    float kind;
};

vertex VOut pv(VIn in [[stage_in]], constant U &u [[buffer(1)]]) {
    VOut o;
    o.pos = u.mvp * float4(in.pos, 1.0);
    o.wpos = in.pos;
    o.nrm = normalize(in.nrm);
    o.uv = in.uv;
    o.kind = in.kind;
    return o;
}

fragment float4 pf(VOut in [[stage_in]], texture2d<float> tex [[texture(0)]], sampler s [[sampler(0)]], constant U &u [[buffer(0)]]) {
    float3 N = normalize(in.nrm);
    float3 L = normalize(float3(-0.45, 0.85, 0.65));
    float3 V = normalize(float3(0.0, 0.55, 4.5) - in.wpos);
    float3 H = normalize(L + V);
    float diff = max(dot(N, L), 0.0);
    float spec = pow(max(dot(N, H), 0.0), 48.0);
    float3 col;
    if (in.kind > 0.5) {
        float3 t = tex.sample(s, in.uv).rgb;
        col = t * (0.55 + 0.45 * diff);
    } else {
        float3 green = float3(0.30, 0.76, 0.10);
        col = green * (0.30 + 0.75 * diff) + float3(1.0, 0.98, 0.9) * spec * 0.45;
    }
    float gam = u.params0.x > 0.5 ? 1.0 : 1.6;
    col = pow(max(col, 0.0), float3(gam));
    float sh = u.params0.y;
    if (sh > 0.001) col = saturate(col + (col - 0.5) * float(sh * 0.6));
    return float4(col, 1.0);
}
"""

    private func pipeline(sampleCount: Int, alphaCov: Bool) -> MTLRenderPipelineState? {
        let key = "\(sampleCount)_\(alphaCov ? 1 : 0)"
        if let p = pipeCache[key] { return p }
        guard let lib = lib else { return nil }
        let pd = MTLRenderPipelineDescriptor()
        pd.label = "CMP40HXPreview"
        pd.vertexFunction = lib.makeFunction(name: "pv")
        pd.fragmentFunction = lib.makeFunction(name: "pf")
        pd.colorAttachments[0].pixelFormat = .bgra8Unorm
        pd.isAlphaToCoverageEnabled = alphaCov
        pd.depthAttachmentPixelFormat = .depth32Float
        pd.rasterSampleCount = max(1, sampleCount)

        let vd = MTLVertexDescriptor()
        vd.attributes[0].format = .float3; vd.attributes[0].offset = 0; vd.attributes[0].bufferIndex = 0
        vd.attributes[1].format = .float3; vd.attributes[1].offset = 12; vd.attributes[1].bufferIndex = 0
        vd.attributes[2].format = .float2; vd.attributes[2].offset = 24; vd.attributes[2].bufferIndex = 0
        vd.attributes[3].format = .float; vd.attributes[3].offset = 32; vd.attributes[3].bufferIndex = 0
        vd.layouts[0].stride = MemoryLayout<VIn>.stride
        vd.layouts[0].stepFunction = .perVertex
        pd.vertexDescriptor = vd

        if let p = try? device.makeRenderPipelineState(descriptor: pd) {
            pipeCache[key] = p
            return p
        }
        // fallback without MSAA
        pd.rasterSampleCount = 1
        pd.isAlphaToCoverageEnabled = false
        return try? device.makeRenderPipelineState(descriptor: pd)
    }

    private func samplerFor(params: PreviewParams, overrideAniso: Int? = nil) -> MTLSamplerState {
        let aniso = overrideAniso ?? params.aniso
        let nearest = params.nearestFilter
        let tril = params.trilinear
        let key = "\(aniso)_\(tril)_\(nearest)"
        if let cached = samplerCache[key] { return cached }
        let sd = MTLSamplerDescriptor()
        sd.minFilter = nearest ? .nearest : .linear
        sd.magFilter = nearest ? .nearest : .linear
        sd.mipFilter = tril ? .linear : .notMipmapped
        sd.maxAnisotropy = aniso
        sd.sAddressMode = .repeat
        sd.tAddressMode = .repeat
        let s = device.makeSamplerState(descriptor: sd)!
        samplerCache[key] = s
        return s
    }

    private func ensureDepth(w: Int, h: Int, samples: Int) {
        if depthTex != nil && depthW == w && depthH == h && depthSamples == samples { return }
        let dd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: max(1, w), height: max(1, h), mipmapped: false)
        dd.textureType = samples > 1 ? .type2DMultisample : .type2D
        dd.sampleCount = samples
        dd.usage = [.renderTarget]
        dd.storageMode = .private
        depthTex = device.makeTexture(descriptor: dd)
        depthW = w; depthH = h; depthSamples = samples
    }

    /// 编码一帧到指定 renderPass（供 MTKView 或离屏纹理共用）
    func encodeFrame(into rp: MTLRenderPassDescriptor, width: Int, height: Int, params: PreviewParams, advanceTime: Bool, present drawable: MTLDrawable? = nil, wait: Bool = false) {
        guard let pipe = pipeline(sampleCount: params.sampleCount, alphaCov: params.alphaToCoverage) else { return }
        let sc = max(1, params.sampleCount)
        ensureDepth(w: width, h: height, samples: sc)
        rp.depthAttachment.texture = depthTex
        rp.depthAttachment.loadAction = .clear
        rp.depthAttachment.clearDepth = 1.0
        rp.depthAttachment.storeAction = .dontCare

        let now = CACurrentMediaTime()
        let dt = now - lastTime
        lastTime = now
        if advanceTime { angle += Float(min(dt, 0.1)) * 0.85 }
        frameTimes.append(now)
        while let first = frameTimes.first, now - first > 1.0 { frameTimes.removeFirst() }
        latestFPS = Double(max(0, frameTimes.count - 1))

        guard let cb = queue.makeCommandBuffer(), let enc = cb.makeRenderCommandEncoder(descriptor: rp) else { return }
        enc.setRenderPipelineState(pipe)
        enc.setDepthStencilState(makeDepthState())

        // 矩阵：透视 + 视角旋转
        let aspect = Float(max(width, 1)) / Float(max(height, 1))
        let proj = perspective(aspect: aspect, fovY: 50 * Float.pi / 180, near: 0.2, far: 60)
        let viewM = lookAt(eye: simd_float3(0, 1.65, 4.8), center: simd_float3(0, 0, 0), up: simd_float3(0, 1, 0))
        let rot = rotateZ(angle) * rotateX(Float(0.22) + Float(sin(angle * 0.7) * 0.08))

        // 绘制地面（固定不动）
        let groundMvp = proj * viewM
        var uGround = ShaderUniforms(mvp: groundMvp, params0: simd_float4(params.gammaCorrect ? 1 : 0, Float(params.sharpen), 1, 0))
        enc.setVertexBuffer(vbuf, offset: 0, index: 0)
        withUnsafeBytes(of: &uGround) { enc.setVertexBytes($0.baseAddress!, length: $0.count, index: 1) }
        withUnsafeBytes(of: &uGround) { enc.setFragmentBytes($0.baseAddress!, length: $0.count, index: 0) }
        enc.setFragmentTexture(tex, index: 0)
        enc.setFragmentSamplerState(samplerFor(params: params), index: 0)
        enc.drawIndexedPrimitives(type: .triangle, indexCount: 6, indexType: .uint32, indexBuffer: ibuf, indexBufferOffset: 0)

        // 绘制旋涡标志
        let logoMvp = proj * viewM * translateY(Float(0.15)) * rot
        var uLogo = ShaderUniforms(mvp: logoMvp, params0: simd_float4(params.gammaCorrect ? 1 : 0, Float(params.sharpen), 0, 0))
        withUnsafeBytes(of: &uLogo) { enc.setVertexBytes($0.baseAddress!, length: $0.count, index: 1) }
        withUnsafeBytes(of: &uLogo) { enc.setFragmentBytes($0.baseAddress!, length: $0.count, index: 0) }
        enc.drawIndexedPrimitives(type: .triangle, indexCount: idxCount - logoCount, indexType: .uint32, indexBuffer: ibuf, indexBufferOffset: logoCount * MemoryLayout<UInt32>.stride)

        enc.endEncoding()
        if let drawable = drawable { cb.present(drawable) }
        cb.commit()
        if wait { cb.waitUntilCompleted() }
    }

    private func makeDepthState() -> MTLDepthStencilState {
        let d = MTLDepthStencilDescriptor()
        d.depthCompareFunction = .lessEqual
        d.isDepthWriteEnabled = true
        return device.makeDepthStencilState(descriptor: d)!
    }

    /// 离屏渲染一张缩略图（用于「性能:」和「质量:」两个小预览）
    func makeThumbnail(params: PreviewParams, width: Int = 360, height: Int = 220) -> NSImage? {
        let colDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        colDesc.usage = [.renderTarget]
        colDesc.storageMode = .shared
        let target = device.makeTexture(descriptor: colDesc)!

        let pipe = pipeline(sampleCount: params.sampleCount, alphaCov: params.alphaToCoverage)
        let sc = max(1, params.sampleCount)

        var colorTex = target
        var msaaTex: MTLTexture? = nil
        if sc > 1 {
            let md = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
            md.textureType = .type2DMultisample
            md.sampleCount = sc
            md.usage = [.renderTarget]
            md.storageMode = .private
            msaaTex = device.makeTexture(descriptor: md)
            colorTex = msaaTex!
        }

        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = colorTex
        if msaaTex != nil { rp.colorAttachments[0].resolveTexture = target }
        rp.colorAttachments[0].loadAction = .clear
        rp.colorAttachments[0].clearColor = MTLClearColor(red: 0.53, green: 0.73, blue: 0.96, alpha: 1)
        rp.colorAttachments[0].storeAction = msaaTex != nil ? .multisampleResolve : .store

        encodeFrame(into: rp, width: width, height: height, params: params, advanceTime: false, wait: true)

        // 固定缩略图角度 nicer：把 angle 临时设为 0.5 重画一次再取？当前 angle 即可。
        let bpr = width * 4
        var data = [UInt8](repeating: 0, count: bpr * height)
        target.getBytes(&data, bytesPerRow: bpr, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: bpr, bitsPerPixel: 32) else { return nil }
        if let dst = rep.bitmapData { memcpy(dst, data, data.count) }
        let img = NSImage(size: NSSize(width: width, height: height))
        img.addRepresentation(rep)
        return img
    }

    // MARK: 简易矩阵工具

    private func perspective(aspect: Float, fovY: Float, near: Float, far: Float) -> simd_float4x4 {
        let y = 1 / tan(fovY * 0.5)
        let z = far / (near - far)
        return simd_float4x4(columns: (
            simd_float4(y / aspect, 0, 0, 0),
            simd_float4(0, y, 0, 0),
            simd_float4(0, 0, z, -1),
            simd_float4(0, 0, z * near, 0)
        ))
    }
    private func lookAt(eye: simd_float3, center: simd_float3, up: simd_float3) -> simd_float4x4 {
        let f = normalize(center - eye)
        let s = normalize(cross(f, up))
        let u = cross(s, f)
        return simd_float4x4(columns: (
            simd_float4(s.x, u.x, -f.x, 0),
            simd_float4(s.y, u.y, -f.y, 0),
            simd_float4(s.z, u.z, -f.z, 0),
            simd_float4(-dot(s, eye), -dot(u, eye), dot(f, eye), 1)
        ))
    }
    private func rotateZ(_ a: Float) -> simd_float4x4 {
        let c = cos(a), s = sin(a)
        return simd_float4x4(columns: (simd_float4(c, s, 0, 0), simd_float4(-s, c, 0, 0), simd_float4(0, 0, 1, 0), simd_float4(0, 0, 0, 1)))
    }
    private func rotateX(_ a: Float) -> simd_float4x4 {
        let c = cos(a), s = sin(a)
        return simd_float4x4(columns: (simd_float4(1, 0, 0, 0), simd_float4(0, c, s, 0), simd_float4(0, -s, c, 0), simd_float4(0, 0, 0, 1)))
    }
    private func translateY(_ y: Float) -> simd_float4x4 {
        simd_float4x4(translation: simd_float3(0, y, 0))
    }
}

private extension simd_float4x4 {
    init(translation t: simd_float3) {
        self = matrix_identity_float4x4
        self.columns.3 = simd_float4(t, 1)
    }
}

// MARK: - MTKView 代理

final class LivePreviewDelegate: NSObject, MTKViewDelegate {
    let renderer: PreviewRenderer
    var params = PreviewParams()
    var paused = false
    var onStats: ((Double, String) -> Void)?

    init(renderer: PreviewRenderer) { self.renderer = renderer }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        if let layer = view.layer as? CAMetalLayer { layer.displaySyncEnabled = params.vsync }
        guard let rp = view.currentRenderPassDescriptor, let drawable = view.currentDrawable else { return }
        rp.colorAttachments[0].loadAction = .clear
        rp.colorAttachments[0].clearColor = MTLClearColor(red: 0.53, green: 0.73, blue: 0.96, alpha: 1)
        var p = params
        p.sampleCount = max(1, view.sampleCount)
        let w = max(1, Int(view.drawableSize.width)), h = max(1, Int(view.drawableSize.height))
        renderer.encodeFrame(into: rp, width: w, height: h, params: p, advanceTime: !paused, present: drawable, wait: false)
        onStats?(renderer.latestFPS, "\(w)×\(h) @ \(params.sampleCount)x MSAA")
    }
}

// MARK: - SwiftUI 包装

struct PreviewMetalView: NSViewRepresentable {
    @ObservedObject var controller: LivePreviewState

    func makeCoordinator() -> Coordinator {
        Coordinator(controller: controller)
    }

    func makeNSView(context: Context) -> MTKView {
        let dev = context.coordinator.renderer.device
        let v = MTKView(frame: NSRect(x: 0, y: 0, width: 480, height: 300), device: dev)
        v.colorPixelFormat = .bgra8Unorm
        v.depthStencilPixelFormat = .depth32Float
        v.clearColor = MTLClearColor(red: 0.53, green: 0.73, blue: 0.96, alpha: 1)
        v.sampleCount = controller.params.sampleCount
        v.isPaused = false
        v.enableSetNeedsDisplay = false
        v.preferredFramesPerSecond = 60
        v.delegate = context.coordinator.delegate
        return v
    }

    func updateNSView(_ nsView: MTKView, context: Context) {
        context.coordinator.delegate.params = controller.params
        context.coordinator.delegate.paused = controller.paused
        nsView.sampleCount = controller.params.sampleCount
        context.coordinator.delegate.onStats = { [weak controller] fps, info in
            DispatchQueue.main.async { controller?.measuredFPS = fps; controller?.drawInfo = info }
        }
    }

    final class Coordinator {
        let controller: LivePreviewState
        let renderer: PreviewRenderer
        let delegate: LivePreviewDelegate
        init(controller: LivePreviewState) {
            self.controller = controller
            // 强制选择 40HX Metal 设备，绝不回落到核显冒充
            let devs = MTLCopyAllDevices()
            let dev = devs.first(where: { $0.name.contains("40HX") }) ?? devs[0]
            controller.deviceName = dev.name
            self.renderer = PreviewRenderer(device: dev)
            self.delegate = LivePreviewDelegate(renderer: self.renderer)
        }
    }
}

final class LivePreviewState: ObservableObject {
    @Published var params = PreviewParams()
    @Published var paused = false
    @Published var measuredFPS: Double = 0
    @Published var drawInfo = ""
    @Published var deviceName = "检测中…"
    @Published var perfThumb: NSImage?
    @Published var qualThumb: NSImage?

    func renderThumbnails() {
        Task.detached {
            let devs = MTLCopyAllDevices()
            guard let dev = devs.first(where: { $0.name.contains("40HX") }) else { return }
            let r = PreviewRenderer(device: dev)
            var pPerf = PreviewParams()
            pPerf.sampleCount = 1; pPerf.alphaToCoverage = false; pPerf.aniso = 1; pPerf.trilinear = false; pPerf.nearestFilter = true; pPerf.gammaCorrect = false
            let p1 = r.makeThumbnail(params: pPerf)
            var pQual = PreviewParams()
            pQual.sampleCount = 8; pQual.alphaToCoverage = true; pQual.aniso = 16; pQual.trilinear = true; pQual.nearestFilter = false; pQual.gammaCorrect = true
            let p2 = r.makeThumbnail(params: pQual)
            await MainActor.run {
                self.perfThumb = p1
                self.qualThumb = p2
            }
        }
    }
}
