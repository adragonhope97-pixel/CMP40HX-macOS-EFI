// MetalFXEngine.swift — CMP40HX 控制面板内置 MetalFX 超分引擎（NVMTL/NVK on CMP 40HX）
//  - 场景渲染器：离屏渲染同一 3D 场景（天空 + 高频纹理地面 + 扭转旋涡），支持 MRT（颜色 + 运动矢量）与深度。
//  - 能力探测：MTLFXSpatialScalerDescriptor / MTLFXTemporalScalerDescriptor 等 supportsDevice 真机查询（不伪造）。
//  - 实时预览：960x540 渲染 → MetalFX 2x → 1920x1080 离屏输出 → 全屏拷贝到 MTKView。
//  - 基准：native 1920x1080 / low 960x540 / +Spatial 2x / +Temporal 2x（jitter + depth + motion），
//          输出 FPS / GPU 耗时 / PSNR（对照 native）/ RUSD 功耗与频率遥测 / PNG 证据。

import Foundation
import Metal
import MetalFX
import MetalKit
import ImageIO
import CoreGraphics
import AppKit

enum MetalFXConst {
    static let inW = 960, inH = 540
    static let outW = 1920, outH = 1080
}

// MARK: - 能力探测

struct MetalFXCapabilities {
    var deviceName = "—"
    var registryID: UInt64 = 0
    var spatial = false
    var temporal = false
    var frameInterpolator = false
    var denoised = false
    var minInputScale: Float = 0
    var maxInputScale: Float = 0
    var error: String? = nil

    static func probe() -> MetalFXCapabilities {
        var c = MetalFXCapabilities()
        guard let dev = MTLCopyAllDevices().first(where: { $0.name.contains("40HX") || $0.name.contains("NVIDIA") }) else {
            c.error = "未找到 CMP 40HX Metal 设备（NVMTL）"
            return c
        }
        c.deviceName = dev.name
        c.registryID = dev.registryID
        c.spatial = MTLFXSpatialScalerDescriptor.supportsDevice(dev)
        c.temporal = MTLFXTemporalScalerDescriptor.supportsDevice(dev)
        c.minInputScale = MTLFXTemporalScalerDescriptor.supportedInputContentMinScale(device: dev)
        c.maxInputScale = MTLFXTemporalScalerDescriptor.supportedInputContentMaxScale(device: dev)
        if #available(macOS 26.0, *) {
            c.frameInterpolator = MTLFXFrameInterpolatorDescriptor.supportsDevice(dev)
            c.denoised = MTLFXTemporalDenoisedScalerDescriptor.supportsDevice(dev)
        }
        return c
    }
}

// MARK: - 场景着色器

struct MetalFXVIn {
    var px: Float, py: Float, pz: Float
    var nx: Float, ny: Float, nz: Float
    var u: Float, v: Float
    var kind: Float
}

struct MetalFXUniforms {
    var mvp: simd_float4x4
    var prevMvp: simd_float4x4
    var dims: SIMD4<Float>   // xy=输入像素尺寸；z=像素着色负载迭代数
}

let metalFXShaderSource = """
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
    float4x4 prevMvp;
    float4 dims;
};
struct VOut {
    float4 pos [[position]];
    float3 wpos;
    float3 nrm;
    float2 uv;
    float kind;
    float2 motion;
};
struct FOut {
    float4 color [[color(0)]];
    float2 motion [[color(1)]];
};

vertex VOut pv(VIn in [[stage_in]], constant U &u [[buffer(1)]]) {
    VOut o;
    o.pos = u.mvp * float4(in.pos, 1.0);
    float4 pp = u.prevMvp * float4(in.pos, 1.0);
    float2 cur = o.pos.xy / o.pos.w;
    float2 prev = pp.xy / pp.w;
    // MetalFX 语义：motion = prevPixel - curPixel（像素，y 向下）；motionVectorScale = 1.0
    o.motion = float2((prev.x - cur.x) * 0.5 * u.dims.x, (cur.y - prev.y) * 0.5 * u.dims.y);
    o.wpos = in.pos;
    o.nrm = normalize(in.nrm);
    o.uv = in.uv;
    o.kind = in.kind;
    return o;
}

static float3 mfxShade(VOut in, texture2d<float> tex, sampler s, float work) {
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
    col = max(col, 0.0);
    // 像素着色负载：真实的逐像素依赖 ALU 链（模拟重着色应用），对画面只加 1e-6 量级的可忽略项
    int n = int(work + 0.5);
    if (n > 0) {
        float x = dot(col, float3(0.3, 0.6, 0.1));
        float acc = 0.0;
        for (int i = 0; i < n; i++) {
            x = fract(sin(x * 12.9898 + float(i) * 0.731) * 43758.5453);
            acc += x;
        }
        col += acc * 1e-7;
    }
    return col;
}

fragment float4 pf(VOut in [[stage_in]], texture2d<float> tex [[texture(0)]], sampler s [[sampler(0)]], constant U &u [[buffer(0)]]) {
    return float4(mfxShade(in, tex, s, u.dims.z), 1.0);
}

fragment FOut pfm(VOut in [[stage_in]], texture2d<float> tex [[texture(0)]], sampler s [[sampler(0)]], constant U &u [[buffer(0)]]) {
    FOut o;
    o.color = float4(mfxShade(in, tex, s, u.dims.z), 1.0);
    o.motion = in.motion;
    return o;
}

// 全屏呈现（把离屏结果拷贝到 MTKView drawable）
struct POut {
    float4 pos [[position]];
    float2 uv;
};
vertex POut pvs(uint vid [[vertex_id]]) {
    POut o;
    float2 p = float2((vid == 1) ? 3.0 : -1.0, (vid == 2) ? 3.0 : -1.0);
    o.pos = float4(p, 0.0, 1.0);
    o.uv = float2(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5);
    return o;
}
fragment float4 pfs(POut in [[stage_in]], texture2d<float> src [[texture(0)]], sampler s [[sampler(0)]]) {
    return float4(src.sample(s, in.uv).rgb, 1.0);
}
"""

// MARK: - 矩阵工具

func mfxPerspective(aspect: Float, fovY: Float, near: Float, far: Float) -> simd_float4x4 {
    let y = 1 / tan(fovY * 0.5)
    let z = far / (near - far)
    return simd_float4x4(columns: (
        simd_float4(y / aspect, 0, 0, 0),
        simd_float4(0, y, 0, 0),
        simd_float4(0, 0, z, -1),
        simd_float4(0, 0, z * near, 0)
    ))
}
func mfxLookAt(eye: simd_float3, center: simd_float3, up: simd_float3) -> simd_float4x4 {
    let f = simd_normalize(center - eye)
    let s = simd_normalize(simd_cross(f, up))
    let u = simd_cross(s, f)
    return simd_float4x4(columns: (
        simd_float4(s.x, u.x, -f.x, 0),
        simd_float4(s.y, u.y, -f.y, 0),
        simd_float4(s.z, u.z, -f.z, 0),
        simd_float4(-simd_dot(s, eye), -simd_dot(u, eye), simd_dot(f, eye), 1)
    ))
}
func mfxRotZ(_ a: Float) -> simd_float4x4 {
    let c = cos(a), s = sin(a)
    return simd_float4x4(columns: (simd_float4(c, s, 0, 0), simd_float4(-s, c, 0, 0), simd_float4(0, 0, 1, 0), simd_float4(0, 0, 0, 1)))
}
func mfxRotX(_ a: Float) -> simd_float4x4 {
    let c = cos(a), s = sin(a)
    return simd_float4x4(columns: (simd_float4(1, 0, 0, 0), simd_float4(0, c, s, 0), simd_float4(0, -s, c, 0), simd_float4(0, 0, 0, 1)))
}
func mfxTranslateY(_ y: Float) -> simd_float4x4 {
    var m = matrix_identity_float4x4
    m.columns.3 = simd_float4(0, y, 0, 1)
    return m
}
func mfxHalton(_ index: Int, _ base: Int) -> Float {
    var f: Float = 1, r: Float = 0
    var i = index
    while i > 0 {
        f /= Float(base)
        r += f * Float(i % base)
        i /= base
    }
    return r
}

// MARK: - 渲染目标

struct MetalFXTargets {
    let w: Int, h: Int
    let color: MTLTexture
    let motion: MTLTexture?
    let depth: MTLTexture
}

func mfxMakeTargets(_ dev: MTLDevice, _ w: Int, _ h: Int, withMotion: Bool) -> MetalFXTargets? {
    let cd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
    cd.usage = [.renderTarget, .shaderRead]
    cd.storageMode = .shared
    guard let color = dev.makeTexture(descriptor: cd) else { return nil }
    var motion: MTLTexture? = nil
    if withMotion {
        let md = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rg16Float, width: w, height: h, mipmapped: false)
        md.usage = [.renderTarget, .shaderRead]
        md.storageMode = .shared
        guard let m = dev.makeTexture(descriptor: md) else { return nil }
        motion = m
    }
    let dd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: w, height: h, mipmapped: false)
    dd.usage = [.renderTarget, .shaderRead]
    dd.storageMode = .private
    guard let depth = dev.makeTexture(descriptor: dd) else { return nil }
    return MetalFXTargets(w: w, h: h, color: color, motion: motion, depth: depth)
}

// MARK: - 场景渲染器（40HX / NVMTL）

final class MetalFXSceneRenderer {
    let dev: MTLDevice
    let queue: MTLCommandQueue
    private let lib: MTLLibrary
    private let pipeColor: MTLRenderPipelineState
    private let pipeMRT: MTLRenderPipelineState
    private let pipePresent: MTLRenderPipelineState
    private let ds: MTLDepthStencilState
    private let vbuf: MTLBuffer
    private let ibuf: MTLBuffer
    private let groundCount: Int
    private let idxCount: Int
    private let tex: MTLTexture
    private let sampler: MTLSamplerState
    private let presentSampler: MTLSamplerState

    init(device: MTLDevice) throws {
        self.dev = device
        guard let q = device.makeCommandQueue() else { throw NSError(domain: "mfx", code: 1, userInfo: [NSLocalizedDescriptionKey: "makeCommandQueue failed"]) }
        self.queue = q
        guard let l = try? device.makeLibrary(source: metalFXShaderSource, options: nil) else {
            throw NSError(domain: "mfx", code: 2, userInfo: [NSLocalizedDescriptionKey: "shader compile failed"])
        }
        self.lib = l

        let vd = MTLVertexDescriptor()
        vd.attributes[0].format = .float3; vd.attributes[0].offset = 0;  vd.attributes[0].bufferIndex = 0
        vd.attributes[1].format = .float3; vd.attributes[1].offset = 12; vd.attributes[1].bufferIndex = 0
        vd.attributes[2].format = .float2; vd.attributes[2].offset = 24; vd.attributes[2].bufferIndex = 0
        vd.attributes[3].format = .float;  vd.attributes[3].offset = 32; vd.attributes[3].bufferIndex = 0
        vd.layouts[0].stride = MemoryLayout<MetalFXVIn>.stride
        vd.layouts[0].stepFunction = .perVertex

        func makePipe(mrt: Bool) throws -> MTLRenderPipelineState {
            let pd = MTLRenderPipelineDescriptor()
            pd.label = mrt ? "mfx-scene-mrt" : "mfx-scene-color"
            pd.vertexFunction = l.makeFunction(name: "pv")
            pd.fragmentFunction = l.makeFunction(name: mrt ? "pfm" : "pf")
            pd.vertexDescriptor = vd
            pd.colorAttachments[0].pixelFormat = .bgra8Unorm
            if mrt { pd.colorAttachments[1].pixelFormat = .rg16Float }
            pd.depthAttachmentPixelFormat = .depth32Float
            pd.rasterSampleCount = 1
            return try device.makeRenderPipelineState(descriptor: pd)
        }
        self.pipeColor = try makePipe(mrt: false)
        self.pipeMRT = try makePipe(mrt: true)

        // 呈现管线：无顶点缓冲，全屏三角形
        let ppd = MTLRenderPipelineDescriptor()
        ppd.label = "mfx-present"
        ppd.vertexFunction = l.makeFunction(name: "pvs")
        ppd.fragmentFunction = l.makeFunction(name: "pfs")
        ppd.colorAttachments[0].pixelFormat = .bgra8Unorm
        self.pipePresent = try device.makeRenderPipelineState(descriptor: ppd)

        let dsd = MTLDepthStencilDescriptor()
        dsd.depthCompareFunction = .lessEqual
        dsd.isDepthWriteEnabled = true
        guard let d = device.makeDepthStencilState(descriptor: dsd) else {
            throw NSError(domain: "mfx", code: 3, userInfo: [NSLocalizedDescriptionKey: "depth state failed"])
        }
        self.ds = d

        // 256x256 高频纹理（棋盘 + 斜条纹 + 高光细格）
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
        guard let t = device.makeTexture(descriptor: td) else {
            throw NSError(domain: "mfx", code: 4, userInfo: [NSLocalizedDescriptionKey: "texture failed"])
        }
        t.replace(region: MTLRegionMake2D(0, 0, sz, sz), mipmapLevel: 0, withBytes: pixels, bytesPerRow: sz * 4)
        if let blit = q.makeCommandBuffer(), let enc = blit.makeBlitCommandEncoder() {
            enc.generateMipmaps(for: t)
            enc.endEncoding()
            blit.commit()
            blit.waitUntilCompleted()
        }
        self.tex = t

        let sd = MTLSamplerDescriptor()
        sd.minFilter = .linear; sd.magFilter = .linear; sd.mipFilter = .linear
        sd.maxAnisotropy = 16
        sd.sAddressMode = .repeat; sd.tAddressMode = .repeat
        guard let s = device.makeSamplerState(descriptor: sd) else {
            throw NSError(domain: "mfx", code: 5, userInfo: [NSLocalizedDescriptionKey: "sampler failed"])
        }
        self.sampler = s

        let psd = MTLSamplerDescriptor()
        psd.minFilter = .linear; psd.magFilter = .linear
        psd.sAddressMode = .clampToEdge; psd.tAddressMode = .clampToEdge
        guard let ps = device.makeSamplerState(descriptor: psd) else {
            throw NSError(domain: "mfx", code: 6, userInfo: [NSLocalizedDescriptionKey: "present sampler failed"])
        }
        self.presentSampler = ps

        // 几何：地面 + 扭转方截面旋涡环
        var verts: [MetalFXVIn] = []
        var indices: [UInt32] = []
        let ext: Float = 8.0
        verts.append(MetalFXVIn(px: -ext, py: -1.1, pz: -ext, nx: 0, ny: 1, nz: 0, u: 0, v: 0, kind: 1))
        verts.append(MetalFXVIn(px:  ext, py: -1.1, pz: -ext, nx: 0, ny: 1, nz: 0, u: 8, v: 0, kind: 1))
        verts.append(MetalFXVIn(px:  ext, py: -1.1, pz:  ext, nx: 0, ny: 1, nz: 0, u: 8, v: 8, kind: 1))
        verts.append(MetalFXVIn(px: -ext, py: -1.1, pz:  ext, nx: 0, ny: 1, nz: 0, u: 0, v: 8, kind: 1))
        indices += [0, 1, 2, 0, 2, 3]
        self.groundCount = indices.count

        let segs = 120
        let R: Float = 1.05, w: Float = 0.36, h: Float = 0.12
        let cross: [(Float, Float)] = [(w, h), (-w, h), (-w, -h), (w, -h)]
        for i in 0..<segs {
            let t = Float(i) / Float(segs) * 2 * Float.pi
            let twist = t * 1.5
            for j in 0..<4 {
                let (ux, vy) = cross[j]
                let rotW = cos(twist), rotH = sin(twist)
                let radialOff = ux * rotW - vy * rotH * 0.6
                let zOff = ux * rotH + vy * rotW
                let px = cos(t) * (R + radialOff), py = sin(t) * (R + radialOff), pz = zOff
                let nx = cos(t) * (j == 0 || j == 1 ? 0.3 : -0.3)
                let ny = sin(t) * (j == 0 || j == 1 ? 0.3 : -0.3)
                let nz = (j <= 1 ? Float(1) : Float(-1)) * 0.9
                verts.append(MetalFXVIn(px: px, py: py, pz: pz, nx: nx, ny: ny, nz: nz, u: 0, v: 0, kind: 0))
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
        self.idxCount = indices.count
        guard let vb = device.makeBuffer(bytes: verts, length: verts.count * MemoryLayout<MetalFXVIn>.stride, options: .storageModeShared),
              let ib = device.makeBuffer(bytes: indices, length: indices.count * MemoryLayout<UInt32>.stride, options: .storageModeShared) else {
            throw NSError(domain: "mfx", code: 7, userInfo: [NSLocalizedDescriptionKey: "vertex/index buffer failed"])
        }
        self.vbuf = vb
        self.ibuf = ib
    }

    func encodeScene(_ cb: MTLCommandBuffer, _ t: MetalFXTargets, angle: Float, prevAngle: Float, jx: Float, jy: Float,
                     withMotion: Bool, work: Float) {
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = t.color
        rp.colorAttachments[0].loadAction = .clear
        rp.colorAttachments[0].clearColor = MTLClearColor(red: 0.53, green: 0.73, blue: 0.96, alpha: 1)
        rp.colorAttachments[0].storeAction = .store
        if withMotion, let m = t.motion {
            rp.colorAttachments[1].texture = m
            rp.colorAttachments[1].loadAction = .clear
            rp.colorAttachments[1].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
            rp.colorAttachments[1].storeAction = .store
        }
        rp.depthAttachment.texture = t.depth
        rp.depthAttachment.loadAction = .clear
        rp.depthAttachment.clearDepth = 1.0
        rp.depthAttachment.storeAction = .store
        guard let enc = cb.makeRenderCommandEncoder(descriptor: rp) else { return }
        enc.setRenderPipelineState(withMotion ? pipeMRT : pipeColor)
        enc.setDepthStencilState(ds)

        let W = Float(t.w), H = Float(t.h)
        var proj = mfxPerspective(aspect: W / H, fovY: 50 * Float.pi / 180, near: 0.2, far: 60)
        proj.columns.2.x -= 2 * jx / W
        proj.columns.2.y += 2 * jy / H
        let viewM = mfxLookAt(eye: simd_float3(0, 1.65, 4.8), center: simd_float3(0, 0, 0), up: simd_float3(0, 1, 0))
        let rot = mfxRotZ(angle) * mfxRotX(0.22 + sin(angle * 0.7) * 0.08)
        let prevRot = mfxRotZ(prevAngle) * mfxRotX(0.22 + sin(prevAngle * 0.7) * 0.08)
        let dims = SIMD4<Float>(W, H, work, 0)

        var ug = MetalFXUniforms(mvp: proj * viewM, prevMvp: proj * viewM, dims: dims)
        enc.setVertexBuffer(vbuf, offset: 0, index: 0)
        enc.setVertexBytes(&ug, length: MemoryLayout<MetalFXUniforms>.stride, index: 1)
        enc.setFragmentBytes(&ug, length: MemoryLayout<MetalFXUniforms>.stride, index: 0)
        enc.setFragmentTexture(tex, index: 0)
        enc.setFragmentSamplerState(sampler, index: 0)
        enc.drawIndexedPrimitives(type: .triangle, indexCount: groundCount, indexType: .uint32, indexBuffer: ibuf, indexBufferOffset: 0)

        var ul = MetalFXUniforms(mvp: proj * viewM * mfxTranslateY(0.15) * rot,
                                 prevMvp: proj * viewM * mfxTranslateY(0.15) * prevRot, dims: dims)
        enc.setVertexBytes(&ul, length: MemoryLayout<MetalFXUniforms>.stride, index: 1)
        enc.setFragmentBytes(&ul, length: MemoryLayout<MetalFXUniforms>.stride, index: 0)
        enc.drawIndexedPrimitives(type: .triangle, indexCount: idxCount - groundCount, indexType: .uint32,
                                  indexBuffer: ibuf, indexBufferOffset: groundCount * MemoryLayout<UInt32>.stride)
        enc.endEncoding()
    }

    /// 把离屏结果全屏呈现到 drawable（aspect-fit 16:9 居中）
    func encodePresent(_ cb: MTLCommandBuffer, source: MTLTexture, drawable: MTLTexture) {
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = drawable
        rp.colorAttachments[0].loadAction = .clear
        rp.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        rp.colorAttachments[0].storeAction = .store
        guard let enc = cb.makeRenderCommandEncoder(descriptor: rp) else { return }
        enc.setRenderPipelineState(pipePresent)
        enc.setFragmentTexture(source, index: 0)
        enc.setFragmentSamplerState(presentSampler, index: 0)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
    }
}

// MARK: - 预览模式

enum MetalFXPreviewMode: String, CaseIterable, Identifiable {
    case native, low, spatial, temporal
    case frameInterp   // 帧插值（转译近似）：Temporal 输出与上一帧 50% 混合，隔帧交替呈现
    case denoised      // 时域降噪（转译近似）：Temporal 时域累积 + 3×3 亮度双边降噪
    var id: String { rawValue }
}

// MARK: - 实时预览渲染器（MTKView 驱动）

final class MetalFXLiveRenderer {
    let dev: MTLDevice
    let scene: MetalFXSceneRenderer
    private let lowMRT: MetalFXTargets
    private let native: MetalFXTargets
    private let spatialScaler: MTLFXSpatialScaler
    private let temporalScaler: MTLFXTemporalScaler
    private let spatialOut: MTLTexture
    private let temporalOut: MTLTexture
    private let postOut: MTLTexture    // 转译模式（帧插值 / 降噪）的中间输出
    private let prevOut: MTLTexture    // 上一帧 Temporal 输出（帧插值混合用）
    private var postPipeCache: [String: MTLRenderPipelineState] = [:]
    private var postLibDevice: MTLDevice?
    private var postLib: MTLLibrary?
    private var frameIndex = 0
    private var lastTime = CFAbsoluteTimeGetCurrent()
    private var angle: Float = 0
    private var fpsWindow: [CFAbsoluteTime] = []
    private(set) var latestFPS: Double = 0
    var gpuMsSample: Double = 0

    init(device: MTLDevice) throws {
        self.dev = device
        self.scene = try MetalFXSceneRenderer(device: device)
        guard let low = mfxMakeTargets(device, MetalFXConst.inW, MetalFXConst.inH, withMotion: true),
              let nat = mfxMakeTargets(device, MetalFXConst.outW, MetalFXConst.outH, withMotion: false) else {
            throw NSError(domain: "mfx", code: 10, userInfo: [NSLocalizedDescriptionKey: "targets failed"])
        }
        self.lowMRT = low
        self.native = nat
        let sd = MTLFXSpatialScalerDescriptor()
        sd.colorTextureFormat = .bgra8Unorm
        sd.outputTextureFormat = .bgra8Unorm
        sd.inputWidth = MetalFXConst.inW; sd.inputHeight = MetalFXConst.inH
        sd.outputWidth = MetalFXConst.outW; sd.outputHeight = MetalFXConst.outH
        sd.colorProcessingMode = .perceptual
        guard let ss = sd.makeSpatialScaler(device: device) else {
            throw NSError(domain: "mfx", code: 11, userInfo: [NSLocalizedDescriptionKey: "spatial scaler nil"])
        }
        self.spatialScaler = ss
        let td = MTLFXTemporalScalerDescriptor()
        td.colorTextureFormat = .bgra8Unorm
        td.depthTextureFormat = .depth32Float
        td.motionTextureFormat = .rg16Float
        td.outputTextureFormat = .bgra8Unorm
        td.inputWidth = MetalFXConst.inW; td.inputHeight = MetalFXConst.inH
        td.outputWidth = MetalFXConst.outW; td.outputHeight = MetalFXConst.outH
        td.isAutoExposureEnabled = false
        td.isInputContentPropertiesEnabled = false
        td.isReactiveMaskTextureEnabled = false
        guard let ts = td.makeTemporalScaler(device: device) else {
            throw NSError(domain: "mfx", code: 12, userInfo: [NSLocalizedDescriptionKey: "temporal scaler nil"])
        }
        self.temporalScaler = ts
        func makeOut(_ usage: MTLTextureUsage) -> MTLTexture? {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: MetalFXConst.outW, height: MetalFXConst.outH, mipmapped: false)
            d.usage = usage
            d.storageMode = .shared
            return device.makeTexture(descriptor: d)
        }
        guard let so = makeOut(ss.outputTextureUsage), let to = makeOut(ts.outputTextureUsage) else {
            throw NSError(domain: "mfx", code: 13, userInfo: [NSLocalizedDescriptionKey: "output texture failed"])
        }
        self.spatialOut = so
        self.temporalOut = to
        guard let po = makeOut([.renderTarget, .shaderRead]), let pv = makeOut([.renderTarget, .shaderRead]) else {
            throw NSError(domain: "mfx", code: 14, userInfo: [NSLocalizedDescriptionKey: "post textures failed"])
        }
        self.postOut = po
        self.prevOut = pv
    }

    /// 编码一帧（不 commit）：场景（+MetalFX）→ 全屏呈现到 dst。返回未提交的 command buffer。
    func encodeFrame(mode: MetalFXPreviewMode, presentInto dst: MTLTexture) -> MTLCommandBuffer? {
        guard let cb = scene.queue.makeCommandBuffer() else { return nil }
        let step: Float = 0.02
        let prevAngle = angle
        angle += step
        let source: MTLTexture
        switch mode {
        case .native:
            scene.encodeScene(cb, native, angle: angle, prevAngle: prevAngle, jx: 0, jy: 0, withMotion: false, work: 0)
            source = native.color
        case .low:
            scene.encodeScene(cb, lowMRT, angle: angle, prevAngle: prevAngle, jx: 0, jy: 0, withMotion: false, work: 0)
            source = lowMRT.color
        case .spatial:
            scene.encodeScene(cb, lowMRT, angle: angle, prevAngle: prevAngle, jx: 0, jy: 0, withMotion: false, work: 0)
            spatialScaler.colorTexture = lowMRT.color
            spatialScaler.outputTexture = spatialOut
            spatialScaler.inputContentWidth = MetalFXConst.inW
            spatialScaler.inputContentHeight = MetalFXConst.inH
            spatialScaler.encode(commandBuffer: cb)
            source = spatialOut
        case .temporal:
            source = encodeTemporalPass(cb, prevAngle: prevAngle, angle: angle)
        case .frameInterp:
            // 转译近似：Temporal 输出与上一帧 50% 混合作为插值帧，隔帧交替呈现（近似 2× 帧率；无真运动补偿）
            let tOut = encodeTemporalPass(cb, prevAngle: prevAngle, angle: angle)
            let interp = (frameIndex % 2 == 1)
            encodeMFXPost(cb, src: tOut, prev: prevOut, into: postOut, mode: interp ? 1 : 0)
            if let blit = cb.makeBlitCommandEncoder() {
                blit.copy(from: tOut, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOriginMake(0, 0, 0),
                          sourceSize: MTLSizeMake(tOut.width, tOut.height, 1),
                          to: prevOut, destinationSlice: 0, destinationLevel: 0, destinationOrigin: MTLOriginMake(0, 0, 0))
                blit.endEncoding()
            }
            scene.encodePresent(cb, source: postOut, drawable: dst)
            return cb
        case .denoised:
            // 转译近似：Temporal 时域累积 + 3×3 亮度双边降噪（Apple Temporal Denoised Scaler 本机不可用）
            let tOut = encodeTemporalPass(cb, prevAngle: prevAngle, angle: angle)
            encodeMFXPost(cb, src: tOut, prev: prevOut, into: postOut, mode: 2)
            scene.encodePresent(cb, source: postOut, drawable: dst)
            return cb
        }
        scene.encodePresent(cb, source: source, drawable: dst)
        return cb
    }

    /// 编码 Temporal Scaler 一帧（temporal 与两个转译模式共用），返回输出纹理
    private func encodeTemporalPass(_ cb: MTLCommandBuffer, prevAngle: Float, angle: Float) -> MTLTexture {
        let jx = mfxHalton(frameIndex + 1, 2) - 0.5
        let jy = mfxHalton(frameIndex + 1, 3) - 0.5
        scene.encodeScene(cb, lowMRT, angle: angle, prevAngle: prevAngle, jx: jx, jy: jy, withMotion: true, work: 0)
        temporalScaler.colorTexture = lowMRT.color
        temporalScaler.depthTexture = lowMRT.depth
        temporalScaler.motionTexture = lowMRT.motion
        temporalScaler.outputTexture = temporalOut
        temporalScaler.jitterOffsetX = jx
        temporalScaler.jitterOffsetY = jy
        temporalScaler.motionVectorScaleX = 1.0
        temporalScaler.motionVectorScaleY = 1.0
        temporalScaler.preExposure = 1.0
        temporalScaler.reset = (frameIndex == 0)
        temporalScaler.encode(commandBuffer: cb)
        return temporalOut
    }

    // MARK: 转译模式后处理（帧插值混合 / 双边降噪）

    private struct MFXPostArgs { var size: SIMD2<Float>; var mode: Float; var pad: Float }

    private static let mfxPostMSL = """
#include <metal_stdlib>
using namespace metal;
struct VO { float4 pos [[position]]; float2 uv; };
struct Args { float2 size; float mode; float pad; };
vertex VO vpost(uint vid [[vertex_id]]) { float2 p = float2((vid << 1) & 2, vid & 2); VO o; o.pos = float4(p * 2.0 - 1.0, 0.0, 1.0); o.uv = p; return o; }
fragment float4 fpost(VO in [[stage_in]], texture2d<float> src [[texture(0)]], texture2d<float> prev [[texture(1)]], constant Args &A [[buffer(0)]]) {
  constexpr sampler smp(coord::normalized, address::clamp_to_edge, filter::linear);
  float2 uv = clamp(in.uv, float2(0.0), float2(1.0 - 1e-5));
  if (A.mode < 0.5) return src.sample(smp, uv);
  if (A.mode < 1.5) { return mix(src.sample(smp, uv), prev.sample(smp, uv), 0.5); }
  float2 texel = 1.0 / A.size;
  float4 c = src.sample(smp, uv);
  float lc = dot(c.rgb, float3(0.299, 0.587, 0.114));
  float3 acc = c.rgb; float wsum = 1.0;
  float2 o[8] = { float2(-1,-1), float2(0,-1), float2(1,-1), float2(-1,0), float2(1,0), float2(-1,1), float2(0,1), float2(1,1) };
  for (int i = 0; i < 8; i++) {
    float4 s = src.sample(smp, uv + o[i] * texel);
    float ls = dot(s.rgb, float3(0.299, 0.587, 0.114));
    float w = exp(-fabs(ls - lc) * 12.0);
    acc += s.rgb * w; wsum += w;
  }
  return float4(acc / wsum, c.a);
}
"""

    private func postPipeline(_ fmt: MTLPixelFormat) -> MTLRenderPipelineState? {
        let key = String(fmt.rawValue)
        if let p = postPipeCache[key] { return p }
        if postLibDevice !== dev || postLib == nil {
            do { postLib = try dev.makeLibrary(source: Self.mfxPostMSL, options: nil) } catch { return nil }
            postLibDevice = dev
        }
        guard let lib = postLib, let vf = lib.makeFunction(name: "vpost"), let ff = lib.makeFunction(name: "fpost") else { return nil }
        let pd = MTLRenderPipelineDescriptor()
        pd.vertexFunction = vf
        pd.fragmentFunction = ff
        pd.colorAttachments[0].pixelFormat = fmt
        guard let p = try? dev.makeRenderPipelineState(descriptor: pd) else { return nil }
        postPipeCache[key] = p
        return p
    }

    private func encodeMFXPost(_ cb: MTLCommandBuffer, src: MTLTexture, prev: MTLTexture, into dst: MTLTexture, mode: Float) {
        guard let pipe = postPipeline(dst.pixelFormat) else { return }
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = dst
        rp.colorAttachments[0].loadAction = .dontCare
        rp.colorAttachments[0].storeAction = .store
        guard let enc = cb.makeRenderCommandEncoder(descriptor: rp) else { return }
        enc.setRenderPipelineState(pipe)
        enc.setFragmentTexture(src, index: 0)
        enc.setFragmentTexture(prev, index: 1)
        var args = MFXPostArgs(size: SIMD2<Float>(Float(src.width), Float(src.height)), mode: mode, pad: 0)
        enc.setFragmentBytes(&args, length: MemoryLayout<MFXPostArgs>.stride, index: 0)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
    }

    /// 在 MTKView 的一帧里渲染
    func draw(in view: MTKView, mode: MetalFXPreviewMode) {
        guard let drawable = view.currentDrawable, let cb = encodeFrame(mode: mode, presentInto: drawable.texture) else { return }
        cb.present(drawable)
        cb.commit()
        frameIndex += 1
        let now = CFAbsoluteTimeGetCurrent()
        fpsWindow.append(now)
        while let f = fpsWindow.first, now - f > 1.0 { fpsWindow.removeFirst() }
        latestFPS = Double(max(0, fpsWindow.count - 1))
    }

    /// 离屏自测：真实编码 frames 帧并回读像素（冒烟测试 / 命令行验证用）
    func renderOffscreenTest(mode: MetalFXPreviewMode, width: Int = 960, height: Int = 540, frames: Int = 24) -> (ok: Bool, nonBlackRatio: Double) {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]
        d.storageMode = .shared
        guard let dst = dev.makeTexture(descriptor: d) else { return (false, 0) }
        for _ in 0..<frames {
            guard let cb = encodeFrame(mode: mode, presentInto: dst) else { return (false, 0) }
            cb.commit()
            cb.waitUntilCompleted()
            if cb.status != .completed { return (false, 0) }
            frameIndex += 1
        }
        let px = mfxTexBytes(dst)
        var lit = 0
        var i = 0
        let total = width * height
        while i < total * 4 {
            if px[i] > 16 || px[i+1] > 16 || px[i+2] > 16 { lit += 1 }
            i += 4
        }
        return (true, Double(lit) / Double(total))
    }

    func resetTemporal() { frameIndex = 0 }
}

// MARK: - PNG / PSNR / 读取

func mfxTexBytes(_ tex: MTLTexture) -> [UInt8] {
    let w = tex.width, h = tex.height
    var px = [UInt8](repeating: 0, count: w * h * 4)
    px.withUnsafeMutableBytes { p in
        tex.getBytes(p.baseAddress!, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
    }
    return px
}

func mfxSavePNG(_ tex: MTLTexture, to path: String) -> Bool {
    let w = tex.width, h = tex.height
    let px = mfxTexBytes(tex)
    guard let cs = CGColorSpace(name: CGColorSpace.sRGB) else { return false }
    let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    var ok = false
    px.withUnsafeBytes { p in
        guard let ctx = CGContext(data: UnsafeMutableRawPointer(mutating: p.baseAddress), width: w, height: h, bitsPerComponent: 8,
                                  bytesPerRow: w * 4, space: cs, bitmapInfo: bitmapInfo.rawValue), let img = ctx.makeImage() else { return }
        let url = URL(fileURLWithPath: path) as CFURL
        guard let dest = CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(dest, img, nil)
        ok = CGImageDestinationFinalize(dest)
    }
    return ok
}

func mfxPSNR(_ a: [UInt8], _ b: [UInt8], w: Int, h: Int) -> Double {
    var se = 0.0
    let n = w * h
    for i in 0..<n {
        let o = i * 4
        for c in 0..<3 {
            let d = Double(Int(a[o + c]) - Int(b[o + c]))
            se += d * d
        }
    }
    let mse = se / Double(n * 3)
    if mse <= 0 { return 99.0 }
    return 10.0 * log10(255.0 * 255.0 / mse)
}

// MARK: - RUSD 采样（基准期间）

final class MetalFXTelemetrySampler {
    private let session = RUSDSession()
    private var running = false
    private let lock = NSLock()
    private var samples: [RUSDTelemetry] = []
    private var thread: Thread?

    func start() {
        running = true
        let t = Thread { [weak self] in
            guard let self = self else { return }
            while self.running {
                self.session.requestPoll()
                let s = self.session.sample()
                self.lock.lock()
                if s.ok { self.samples.append(s) }
                self.lock.unlock()
                Thread.sleep(forTimeInterval: 0.2)
            }
        }
        thread = t
        t.start()
    }
    func reset() { lock.lock(); samples.removeAll(); lock.unlock() }
    func stop() {
        running = false
        session.close()
    }
    struct Snap { var n = 0; var avgP = 0.0; var maxP = 0.0; var avgUtil = 0.0; var maxUtil = 0; var maxClk = 0.0; var maxTemp = 0.0 }
    func snap() -> Snap {
        lock.lock(); let ss = samples; lock.unlock()
        var r = Snap()
        guard !ss.isEmpty else { return r }
        r.n = ss.count
        var sumP = 0.0, sumU = 0.0
        for s in ss {
            sumP += s.powerW; r.maxP = max(r.maxP, s.powerW)
            sumU += Double(s.gpuUtil); r.maxUtil = max(r.maxUtil, s.gpuUtil)
            r.maxClk = max(r.maxClk, s.coreMHz)
            if s.tempValid { r.maxTemp = max(r.maxTemp, s.tempC) }
        }
        r.avgP = sumP / Double(ss.count)
        r.avgUtil = sumU / Double(ss.count)
        return r
    }
}

// MARK: - 基准

struct MetalFXBenchRow: Identifiable {
    let id = UUID()
    let key: String          // native / low / spatial / temporal
    let frames: Int
    let seconds: Double
    let fps: Double
    let gpuMs: Double
    let psnr: Double?
    let powerAvg: Double
    let powerMax: Double
    let utilAvg: Double
    let utilMax: Int
    let clkMax: Double
    let tempMax: Double
}

struct MetalFXBenchmarkReport {
    var rows: [MetalFXBenchRow] = []
    var work: Int = 0
    var date = Date()
    var evidenceDir = ""
    var totalSeconds: Double = 0
    var spatialGain: Double = 0
    var temporalGain: Double = 0
    var psnrSpatial: Double? = nil
    var psnrTemporal: Double? = nil
    var error: String? = nil
}

final class MetalFXBenchmarkRunner: @unchecked Sendable {
    let device: MTLDevice

    init?(device: MTLDevice) { self.device = device }

    static func evidenceDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("CMP40HX-ControlPanel", isDirectory: true)
            .appendingPathComponent("metalfx-evidence", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// 在工作线程上运行基准；progress/完成回调在后台线程调用，调用方自行切主线程。
    func run(work: Int, progress: (String) -> Void, completion: (MetalFXBenchmarkReport) -> Void) {
        var report = MetalFXBenchmarkReport()
        report.work = work
        let t0 = CFAbsoluteTimeGetCurrent()
        let outDir = MetalFXBenchmarkRunner.evidenceDirectory()
        report.evidenceDir = outDir.path

        guard let scene = try? MetalFXSceneRenderer(device: device) else {
            report.error = "场景渲染器初始化失败（NVMTL）"
            completion(report); return
        }
        guard let lowT = mfxMakeTargets(device, MetalFXConst.inW, MetalFXConst.inH, withMotion: true),
              let natT = mfxMakeTargets(device, MetalFXConst.outW, MetalFXConst.outH, withMotion: false),
              let lowNoMotion = mfxMakeTargets(device, MetalFXConst.inW, MetalFXConst.inH, withMotion: false) else {
            report.error = "渲染目标创建失败"
            completion(report); return
        }
        let sd = MTLFXSpatialScalerDescriptor()
        sd.colorTextureFormat = .bgra8Unorm
        sd.outputTextureFormat = .bgra8Unorm
        sd.inputWidth = MetalFXConst.inW; sd.inputHeight = MetalFXConst.inH
        sd.outputWidth = MetalFXConst.outW; sd.outputHeight = MetalFXConst.outH
        sd.colorProcessingMode = .perceptual
        guard let spatial = sd.makeSpatialScaler(device: device) else {
            report.error = "Spatial scaler 创建失败（设备不支持）"
            completion(report); return
        }
        let td = MTLFXTemporalScalerDescriptor()
        td.colorTextureFormat = .bgra8Unorm
        td.depthTextureFormat = .depth32Float
        td.motionTextureFormat = .rg16Float
        td.outputTextureFormat = .bgra8Unorm
        td.inputWidth = MetalFXConst.inW; td.inputHeight = MetalFXConst.inH
        td.outputWidth = MetalFXConst.outW; td.outputHeight = MetalFXConst.outH
        td.isAutoExposureEnabled = false
        td.isInputContentPropertiesEnabled = false
        td.isReactiveMaskTextureEnabled = false
        td.requiresSynchronousInitialization = true
        guard let temporal = td.makeTemporalScaler(device: device) else {
            report.error = "Temporal scaler 创建失败（设备不支持）"
            completion(report); return
        }
        func outTex(_ usage: MTLTextureUsage) -> MTLTexture? {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: MetalFXConst.outW, height: MetalFXConst.outH, mipmapped: false)
            d.usage = usage
            d.storageMode = .shared
            return device.makeTexture(descriptor: d)
        }
        guard let spatialOut = outTex(spatial.outputTextureUsage), let temporalOut = outTex(temporal.outputTextureUsage) else {
            report.error = "输出纹理创建失败"
            completion(report); return
        }

        let telemetry = MetalFXTelemetrySampler()
        telemetry.start()
        Thread.sleep(forTimeInterval: 0.8)

        let angleStep: Float = 0.02

        func bench(_ key: String, workV: Int, progressText: String) -> MetalFXBenchRow? {
            progress(progressText)
            var cbs: [MTLCommandBuffer] = []
            var frames = 0
            let minFrames = 120
            let maxFrames = 1500
            let minSec = 3.0
            func encodeOne(_ f: Int) -> MTLCommandBuffer? {
                guard let cb = scene.queue.makeCommandBuffer() else { return nil }
                let ang = Float(f) * angleStep
                switch key {
                case "native":
                    scene.encodeScene(cb, natT, angle: ang, prevAngle: ang - angleStep, jx: 0, jy: 0, withMotion: false, work: Float(workV))
                case "low":
                    scene.encodeScene(cb, lowNoMotion, angle: ang, prevAngle: ang - angleStep, jx: 0, jy: 0, withMotion: false, work: Float(workV))
                case "spatial":
                    scene.encodeScene(cb, lowNoMotion, angle: ang, prevAngle: ang - angleStep, jx: 0, jy: 0, withMotion: false, work: Float(workV))
                    spatial.colorTexture = lowNoMotion.color
                    spatial.outputTexture = spatialOut
                    spatial.inputContentWidth = MetalFXConst.inW
                    spatial.inputContentHeight = MetalFXConst.inH
                    spatial.encode(commandBuffer: cb)
                default:
                    let jx = mfxHalton(f + 1, 2) - 0.5
                    let jy = mfxHalton(f + 1, 3) - 0.5
                    scene.encodeScene(cb, lowT, angle: ang, prevAngle: ang - angleStep, jx: jx, jy: jy, withMotion: true, work: Float(workV))
                    temporal.colorTexture = lowT.color
                    temporal.depthTexture = lowT.depth
                    temporal.motionTexture = lowT.motion
                    temporal.outputTexture = temporalOut
                    temporal.jitterOffsetX = jx
                    temporal.jitterOffsetY = jy
                    temporal.motionVectorScaleX = 1.0
                    temporal.motionVectorScaleY = 1.0
                    temporal.preExposure = 1.0
                    temporal.reset = (f == 0)
                    temporal.encode(commandBuffer: cb)
                }
                return cb
            }
            // 预热 10 帧
            for f in 0..<10 {
                guard let cb = encodeOne(f) else { return nil }
                cb.commit()
                cbs.append(cb)
            }
            cbs.last?.waitUntilCompleted()
            cbs.removeAll()
            telemetry.reset()
            let start = CFAbsoluteTimeGetCurrent()
            var f = 10
            var elapsed = 0.0
            while frames < maxFrames {
                guard let cb = encodeOne(f) else { break }
                cb.commit()
                cbs.append(cb)
                frames += 1
                f += 1
                if cbs.count % 16 == 0 {
                    cbs.last?.waitUntilCompleted()
                    elapsed = CFAbsoluteTimeGetCurrent() - start
                    if elapsed >= minSec && frames >= minFrames { break }
                }
            }
            cbs.last?.waitUntilCompleted()
            elapsed = CFAbsoluteTimeGetCurrent() - start
            var gpuSum = 0.0
            for cb in cbs where cb.status == .completed {
                let d = cb.gpuEndTime - cb.gpuStartTime
                if d > 0 { gpuSum += d }
            }
            let t = telemetry.snap()
            let fps = elapsed > 0 ? Double(frames) / elapsed : 0
            let gpuMs = frames > 0 ? gpuSum / Double(frames) * 1000.0 : 0
            return MetalFXBenchRow(key: key, frames: frames, seconds: elapsed, fps: fps, gpuMs: gpuMs, psnr: nil,
                                   powerAvg: t.avgP, powerMax: t.maxP, utilAvg: t.avgUtil, utilMax: t.maxUtil, clkMax: t.maxClk, tempMax: t.maxTemp)
        }

        if let r = bench("native", workV: work, progressText: "基准 1/4：原生 1920×1080 …") { report.rows.append(r) }
        if let r = bench("low", workV: work, progressText: "基准 2/4：低分辨率 960×540 直出 …") { report.rows.append(r) }
        if let r = bench("spatial", workV: work, progressText: "基准 3/4：MetalFX Spatial 2× …") { report.rows.append(r) }
        if let r = bench("temporal", workV: work, progressText: "基准 4/4：MetalFX Temporal 2× …") { report.rows.append(r) }

        // 画质采集（work=0，干净画面）
        progress("导出 PNG 与 PSNR …")
        let capAngle: Float = 37 * angleStep
        func renderSync(_ body: (MTLCommandBuffer) -> Void) {
            guard let cb = scene.queue.makeCommandBuffer() else { return }
            body(cb)
            cb.commit()
            cb.waitUntilCompleted()
        }
        renderSync { cb in scene.encodeScene(cb, natT, angle: capAngle, prevAngle: capAngle, jx: 0, jy: 0, withMotion: false, work: 0) }
        let refBytes = mfxTexBytes(natT.color)
        _ = mfxSavePNG(natT.color, to: outDir.appendingPathComponent("01_native_1920x1080.png").path)
        renderSync { cb in scene.encodeScene(cb, lowNoMotion, angle: capAngle, prevAngle: capAngle, jx: 0, jy: 0, withMotion: false, work: 0) }
        _ = mfxSavePNG(lowNoMotion.color, to: outDir.appendingPathComponent("02_low_960x540.png").path)
        renderSync { cb in
            scene.encodeScene(cb, lowNoMotion, angle: capAngle, prevAngle: capAngle, jx: 0, jy: 0, withMotion: false, work: 0)
            spatial.colorTexture = lowNoMotion.color
            spatial.outputTexture = spatialOut
            spatial.inputContentWidth = MetalFXConst.inW
            spatial.inputContentHeight = MetalFXConst.inH
            spatial.encode(commandBuffer: cb)
        }
        _ = mfxSavePNG(spatialOut, to: outDir.appendingPathComponent("03_spatial_960x540_to_1920x1080.png").path)
        let sBytes = mfxTexBytes(spatialOut)
        report.psnrSpatial = mfxPSNR(sBytes, refBytes, w: MetalFXConst.outW, h: MetalFXConst.outH)
        if let i = report.rows.firstIndex(where: { $0.key == "spatial" }) {
            let r = report.rows[i]
            report.rows[i] = MetalFXBenchRow(key: r.key, frames: r.frames, seconds: r.seconds, fps: r.fps, gpuMs: r.gpuMs,
                                            psnr: report.psnrSpatial, powerAvg: r.powerAvg, powerMax: r.powerMax,
                                            utilAvg: r.utilAvg, utilMax: r.utilMax, clkMax: r.clkMax, tempMax: r.tempMax)
        }
        // temporal：先积累 40 帧历史
        let nHist = 40
        for i in 0..<nHist {
            let ang = capAngle - Float(nHist - 1 - i) * angleStep
            let jx = mfxHalton(i + 1, 2) - 0.5
            let jy = mfxHalton(i + 1, 3) - 0.5
            renderSync { cb in
                scene.encodeScene(cb, lowT, angle: ang, prevAngle: ang - angleStep, jx: jx, jy: jy, withMotion: true, work: 0)
                temporal.colorTexture = lowT.color
                temporal.depthTexture = lowT.depth
                temporal.motionTexture = lowT.motion
                temporal.outputTexture = temporalOut
                temporal.jitterOffsetX = jx
                temporal.jitterOffsetY = jy
                temporal.motionVectorScaleX = 1.0
                temporal.motionVectorScaleY = 1.0
                temporal.preExposure = 1.0
                temporal.reset = (i == 0)
                temporal.encode(commandBuffer: cb)
            }
        }
        _ = mfxSavePNG(temporalOut, to: outDir.appendingPathComponent("04_temporal_960x540_to_1920x1080.png").path)
        let tBytes = mfxTexBytes(temporalOut)
        report.psnrTemporal = mfxPSNR(tBytes, refBytes, w: MetalFXConst.outW, h: MetalFXConst.outH)
        if let i = report.rows.firstIndex(where: { $0.key == "temporal" }) {
            let r = report.rows[i]
            report.rows[i] = MetalFXBenchRow(key: r.key, frames: r.frames, seconds: r.seconds, fps: r.fps, gpuMs: r.gpuMs,
                                            psnr: report.psnrTemporal, powerAvg: r.powerAvg, powerMax: r.powerMax,
                                            utilAvg: r.utilAvg, utilMax: r.utilMax, clkMax: r.clkMax, tempMax: r.tempMax)
        }
        telemetry.stop()

        if let n = report.rows.first(where: { $0.key == "native" }), let s = report.rows.first(where: { $0.key == "spatial" }), let t = report.rows.first(where: { $0.key == "temporal" }) {
            report.spatialGain = n.fps > 0 ? s.fps / n.fps : 0
            report.temporalGain = n.fps > 0 ? t.fps / n.fps : 0
        }
        report.totalSeconds = CFAbsoluteTimeGetCurrent() - t0
        writeReport(report)
        completion(report)
    }

    private func writeReport(_ r: MetalFXBenchmarkReport) {
        var lines: [String] = []
        let df = DateFormatter(); df.dateFormat = "yyyy-MM-dd HH:mm:ss"
        lines.append("CMP40HX MetalFX benchmark — \(df.string(from: r.date))")
        lines.append("device: \(device.name) registryID=\(device.registryID)")
        lines.append("input=\(MetalFXConst.inW)x\(MetalFXConst.inH)  output=\(MetalFXConst.outW)x\(MetalFXConst.outH)  pixel-shading-work=\(r.work)")
        lines.append("")
        for row in r.rows {
            var s = String(format: "%-9@ frames=%d sec=%.2f fps=%.1f gpu_ms=%.2f", row.key as NSString, row.frames, row.seconds, row.fps, row.gpuMs)
            if let p = row.psnr { s += String(format: " psnr=%.2f dB", p) }
            s += String(format: " | P_avg=%.1fW P_max=%.1fW util_avg=%.0f%% util_max=%d clk_max=%.0fMHz temp_max=%.0fC",
                        row.powerAvg, row.powerMax, row.utilAvg, row.utilMax, row.clkMax, row.tempMax)
            lines.append(s)
        }
        lines.append("")
        lines.append(String(format: "spatial=%.2fx native   temporal=%.2fx native", r.spatialGain, r.temporalGain))
        if let p = r.psnrSpatial { lines.append(String(format: "PSNR spatial  = %.2f dB (vs native, work=0 capture)", p)) }
        if let p = r.psnrTemporal { lines.append(String(format: "PSNR temporal = %.2f dB (vs native, work=0 capture)", p)) }
        lines.append("evidence: 01_native_1920x1080.png / 02_low_960x540.png / 03_spatial_960x540_to_1920x1080.png / 04_temporal_960x540_to_1920x1080.png")
        let path = URL(fileURLWithPath: r.evidenceDir).appendingPathComponent("report.txt")
        try? lines.joined(separator: "\n").appending("\n").write(to: path, atomically: true, encoding: .utf8)
    }
}
