// FSREngine.swift — AMD FidelityFX Super Resolution（FSR）空间超分 Metal 移植
// 依 AMD GPUOpen FidelityFX-FSR（MIT 许可）ffx_fsr1.h 的 EASU/RCAS 32-bit F 版移植为 Metal Shading Language。
// 如实边界：FSR 4（最新版）为 AMD RDNA4 专属硬件路径，本机 NVIDIA 40HX 不可用；FSR 2/3 的时域管线官方未提供
// Metal 移植。本文件提供 FSR 空间超分（EASU 边缘自适应空间上采样 + RCAS 鲁棒对比度自适应锐化），可在 NVMTL 上真实运行。
// 近似函数（APrxLoRcpF1 等）以精确运算替代，结果一致或更精确。

import Foundation
import Metal
import MetalKit

struct FSRConst {
    static let inW = 960, inH = 540
    static let outW = 1920, outH = 1080
}

enum FSRPreviewMode: String, CaseIterable, Identifiable {
    case native, low, fsr
    var id: String { rawValue }
}

// MARK: - 着色器（EASU + RCAS）

let fsrShaderSource = """
#include <metal_stdlib>
using namespace metal;

struct VOut { float4 pos [[position]]; };
vertex VOut vfsr(uint vid [[vertex_id]]) {
  float2 p = float2((vid << 1) & 2, vid & 2);
  VOut o; o.pos = float4(p * 2.0 - 1.0, 0.0, 1.0); return o;
}

struct EasuCon { float4 c0; float4 c1; float4 c2; float4 c3; };
struct RcasCon { float sharp; float pad0; float pad1; float pad2; };

// ---- EASU（FidelityFX FSR1 ffx_fsr1.h 移植）----
static inline void fsrTap(thread float3 &aC, thread float &aW, float2 off, float2 dir, float2 len2, float lob, float clp, float3 c) {
  float2 v; v.x = off.x * dir.x + off.y * dir.y; v.y = -off.x * dir.y + off.y * dir.x;
  v *= len2;
  float d2 = v.x * v.x + v.y * v.y;
  d2 = min(d2, clp);
  float wB = 2.0 / 5.0 * d2 - 1.0;
  float wA = lob * d2 - 1.0;
  wB *= wB; wA *= wA;
  wB = 25.0 / 16.0 * wB - (25.0 / 16.0 - 1.0);
  float w = wB * wA;
  aC += c * w; aW += w;
}
static inline void fsrSet(thread float2 &dir, thread float &len, float2 pp, bool biS, bool biT, bool biU, bool biV,
                          float lA, float lB, float lC, float lD, float lE) {
  float w = 0.0;
  if (biS) w = (1.0 - pp.x) * (1.0 - pp.y);
  if (biT) w = pp.x * (1.0 - pp.y);
  if (biU) w = (1.0 - pp.x) * pp.y;
  if (biV) w = pp.x * pp.y;
  float dc = lD - lC, cb = lC - lB;
  float lenX = max(abs(dc), abs(cb));
  lenX = 1.0 / lenX;
  float dirX = lD - lB;
  dir.x += dirX * w;
  lenX = saturate(abs(dirX) * lenX);
  lenX *= lenX;
  len += lenX * w;
  float ec = lE - lC, ca = lC - lA;
  float lenY = max(abs(ec), abs(ca));
  lenY = 1.0 / lenY;
  float dirY = lE - lA;
  dir.y += dirY * w;
  lenY = saturate(abs(dirY) * lenY);
  lenY *= lenY;
  len += lenY * w;
}
fragment float4 fsrEasu(VOut in [[stage_in]], texture2d<float> src [[texture(0)]], constant EasuCon &EC [[buffer(0)]]) {
  constexpr sampler smp(coord::normalized, address::clamp_to_edge, filter::nearest);
  float2 texel = 1.0 / float2(src.get_width(), src.get_height());
  float2 pp = in.pos.xy * EC.c0.xy + EC.c0.zw;
  float2 fp = floor(pp);
  pp -= fp;
  float3 b = src.sample(smp, (fp + float2( 0,-1) + 0.5) * texel).rgb;
  float3 c = src.sample(smp, (fp + float2( 1,-1) + 0.5) * texel).rgb;
  float3 e = src.sample(smp, (fp + float2(-1, 0) + 0.5) * texel).rgb;
  float3 f = src.sample(smp, (fp + float2( 0, 0) + 0.5) * texel).rgb;
  float3 g = src.sample(smp, (fp + float2( 1, 0) + 0.5) * texel).rgb;
  float3 h = src.sample(smp, (fp + float2( 2, 0) + 0.5) * texel).rgb;
  float3 i = src.sample(smp, (fp + float2(-1, 1) + 0.5) * texel).rgb;
  float3 j = src.sample(smp, (fp + float2( 0, 1) + 0.5) * texel).rgb;
  float3 k = src.sample(smp, (fp + float2( 1, 1) + 0.5) * texel).rgb;
  float3 l = src.sample(smp, (fp + float2( 2, 1) + 0.5) * texel).rgb;
  float3 n = src.sample(smp, (fp + float2( 0, 2) + 0.5) * texel).rgb;
  float3 o = src.sample(smp, (fp + float2( 1, 2) + 0.5) * texel).rgb;
  float bL = b.b * 0.5 + (b.r * 0.5 + b.g);
  float cL = c.b * 0.5 + (c.r * 0.5 + c.g);
  float iL = i.b * 0.5 + (i.r * 0.5 + i.g);
  float jL = j.b * 0.5 + (j.r * 0.5 + j.g);
  float fL = f.b * 0.5 + (f.r * 0.5 + f.g);
  float eL = e.b * 0.5 + (e.r * 0.5 + e.g);
  float kL = k.b * 0.5 + (k.r * 0.5 + k.g);
  float lL = l.b * 0.5 + (l.r * 0.5 + l.g);
  float hL = h.b * 0.5 + (h.r * 0.5 + h.g);
  float gL = g.b * 0.5 + (g.r * 0.5 + g.g);
  float oL = o.b * 0.5 + (o.r * 0.5 + o.g);
  float nL = n.b * 0.5 + (n.r * 0.5 + n.g);
  float2 dir = float2(0.0); float len = 0.0;
  fsrSet(dir, len, pp, true , false, false, false, bL, eL, fL, gL, jL);
  fsrSet(dir, len, pp, false, true , false, false, cL, fL, gL, hL, kL);
  fsrSet(dir, len, pp, false, false, true , false, fL, iL, jL, kL, nL);
  fsrSet(dir, len, pp, false, false, false, true , gL, jL, kL, lL, oL);
  float2 dir2 = dir * dir;
  float dirR = dir2.x + dir2.y;
  bool zro = dirR < 1.0 / 32768.0;
  dirR = 1.0 / sqrt(dirR);
  dirR = zro ? 1.0 : dirR;
  dir.x = zro ? 1.0 : dir.x;
  dir *= float2(dirR);
  len *= 0.5; len *= len;
  float stretch = (dir.x * dir.x + dir.y * dir.y) * (1.0 / max(abs(dir.x), abs(dir.y)));
  float2 len2 = float2(1.0 + (stretch - 1.0) * len, 1.0 + (-0.5) * len);
  float lob = 0.5 + (1.0 / 4.0 - 0.04 - 0.5) * len;
  float clp = 1.0 / lob;
  float3 min4 = min(min(f, g), min(j, k));
  float3 max4 = max(max(f, g), max(j, k));
  float3 aC = float3(0.0); float aW = 0.0;
  fsrTap(aC, aW, float2( 0,-1) - pp, dir, len2, lob, clp, b);
  fsrTap(aC, aW, float2( 1,-1) - pp, dir, len2, lob, clp, c);
  fsrTap(aC, aW, float2(-1, 1) - pp, dir, len2, lob, clp, i);
  fsrTap(aC, aW, float2( 0, 1) - pp, dir, len2, lob, clp, j);
  fsrTap(aC, aW, float2( 0, 0) - pp, dir, len2, lob, clp, f);
  fsrTap(aC, aW, float2(-1, 0) - pp, dir, len2, lob, clp, e);
  fsrTap(aC, aW, float2( 1, 1) - pp, dir, len2, lob, clp, k);
  fsrTap(aC, aW, float2( 2, 1) - pp, dir, len2, lob, clp, l);
  fsrTap(aC, aW, float2( 2, 0) - pp, dir, len2, lob, clp, h);
  fsrTap(aC, aW, float2( 1, 0) - pp, dir, len2, lob, clp, g);
  fsrTap(aC, aW, float2( 1, 2) - pp, dir, len2, lob, clp, o);
  fsrTap(aC, aW, float2( 0, 2) - pp, dir, len2, lob, clp, n);
  return float4(clamp(aC * (1.0 / aW), min4, max4), 1.0);
}

// ---- RCAS（FidelityFX FSR1 ffx_fsr1.h 移植，含 denoise）----
fragment float4 fsrRcas(VOut in [[stage_in]], texture2d<float> src [[texture(0)]], constant RcasCon &C [[buffer(0)]]) {
  constexpr sampler smp(coord::normalized, address::clamp_to_edge, filter::nearest);
  float2 texel = 1.0 / float2(src.get_width(), src.get_height());
  int2 sp = int2(in.pos.xy);
  float3 b = src.sample(smp, (float2(sp) + float2( 0,-1) + 0.5) * texel).rgb;
  float3 d = src.sample(smp, (float2(sp) + float2(-1, 0) + 0.5) * texel).rgb;
  float3 e = src.sample(smp, (float2(sp) + float2( 0, 0) + 0.5) * texel).rgb;
  float3 f = src.sample(smp, (float2(sp) + float2( 1, 0) + 0.5) * texel).rgb;
  float3 h = src.sample(smp, (float2(sp) + float2( 0, 1) + 0.5) * texel).rgb;
  float bL = b.b * 0.5 + (b.r * 0.5 + b.g);
  float dL = d.b * 0.5 + (d.r * 0.5 + d.g);
  float eL = e.b * 0.5 + (e.r * 0.5 + e.g);
  float fL = f.b * 0.5 + (f.r * 0.5 + f.g);
  float hL = h.b * 0.5 + (h.r * 0.5 + h.g);
  float nz = 0.25 * bL + 0.25 * dL + 0.25 * fL + 0.25 * hL - eL;
  float mx3 = max(max(bL, dL), max(fL, hL));
  float mn3 = min(min(bL, dL), min(fL, hL));
  nz = saturate(abs(nz) * (1.0 / max(mx3 - mn3, 1e-6)));
  nz = -0.5 * nz + 1.0;
  float mn4R = min(min(b.r, d.r), min(f.r, h.r));
  float mn4G = min(min(b.g, d.g), min(f.g, h.g));
  float mn4B = min(min(b.b, d.b), min(f.b, h.b));
  float mx4R = max(max(b.r, d.r), max(f.r, h.r));
  float mx4G = max(max(b.g, d.g), max(f.g, h.g));
  float mx4B = max(max(b.b, d.b), max(f.b, h.b));
  float hitMinR = min(mn4R, e.r) * (1.0 / (4.0 * mx4R));
  float hitMinG = min(mn4G, e.g) * (1.0 / (4.0 * mx4G));
  float hitMinB = min(mn4B, e.b) * (1.0 / (4.0 * mx4B));
  float hitMaxR = (1.0 - max(mx4R, e.r)) * (1.0 / (4.0 * mn4R - 4.0));
  float hitMaxG = (1.0 - max(mx4G, e.g)) * (1.0 / (4.0 * mn4G - 4.0));
  float hitMaxB = (1.0 - max(mx4B, e.b)) * (1.0 / (4.0 * mn4B - 4.0));
  float lobeR = max(-hitMinR, hitMaxR);
  float lobeG = max(-hitMinG, hitMaxG);
  float lobeB = max(-hitMinB, hitMaxB);
  float lobe = max(-0.03333, min(max(lobeR, lobeG), max(lobeB, 0.0))) * C.sharp;
  lobe *= nz;
  float rcpL = 1.0 / (4.0 * lobe + 1.0);
  float r = (lobe * (b.r + d.r + h.r + f.r) + e.r) * rcpL;
  float gg = (lobe * (b.g + d.g + h.g + f.g) + e.g) * rcpL;
  float bb = (lobe * (b.b + d.b + h.b + f.b) + e.b) * rcpL;
  return float4(clamp(float3(r, gg, bb), float3(0.0), float3(1.0)), 1.0);
}
"""

// MARK: - 渲染器

final class FSRRenderer {
    let dev: MTLDevice
    let scene: MetalFXSceneRenderer
    private let lowMRT: MetalFXTargets
    private let native: MetalFXTargets
    private let easuOut: MTLTexture
    private let rcasOut: MTLTexture
    private var easuPipe: MTLRenderPipelineState?
    private var rcasPipe: MTLRenderPipelineState?
    private var lib: MTLLibrary?
    private var frameIndex = 0
    private var angle: Float = 0
    private var fpsWindow: [CFAbsoluteTime] = []
    private(set) var latestFPS: Double = 0

    init(device: MTLDevice) throws {
        self.dev = device
        self.scene = try MetalFXSceneRenderer(device: device)
        guard let low = mfxMakeTargets(device, FSRConst.inW, FSRConst.inH, withMotion: false),
              let nat = mfxMakeTargets(device, FSRConst.outW, FSRConst.outH, withMotion: false) else {
            throw NSError(domain: "fsr", code: 10, userInfo: [NSLocalizedDescriptionKey: "targets failed"])
        }
        self.lowMRT = low
        self.native = nat
        func makeOut() -> MTLTexture? {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: FSRConst.outW, height: FSRConst.outH, mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .shared
            return device.makeTexture(descriptor: d)
        }
        guard let eo = makeOut(), let ro = makeOut() else {
            throw NSError(domain: "fsr", code: 11, userInfo: [NSLocalizedDescriptionKey: "output textures failed"])
        }
        self.easuOut = eo
        self.rcasOut = ro
    }

    private func pipeline(_ name: String, fmt: MTLPixelFormat) -> MTLRenderPipelineState? {
        if lib == nil {
            do { lib = try dev.makeLibrary(source: fsrShaderSource, options: nil) } catch { return nil }
        }
        guard let lib, let vf = lib.makeFunction(name: "vfsr"), let ff = lib.makeFunction(name: name) else { return nil }
        let pd = MTLRenderPipelineDescriptor()
        pd.vertexFunction = vf
        pd.fragmentFunction = ff
        pd.colorAttachments[0].pixelFormat = fmt
        return try? dev.makeRenderPipelineState(descriptor: pd)
    }

    private func fsrEasuCon() -> (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>) {
        let w = Float(FSRConst.inW), h = Float(FSRConst.inH), ow = Float(FSRConst.outW), oh = Float(FSRConst.outH)
        var c0 = SIMD4<Float>(0, 0, 0, 0), c1 = c0, c2 = c0, c3 = c0
        c0.x = w / ow; c0.y = h / oh
        c0.z = 0.5 * w / ow - 0.5; c0.w = 0.5 * h / oh - 0.5
        c1.x = 1 / w; c1.y = 1 / h
        c1.z = 1 / w; c1.w = -1 / h
        c2.x = -1 / w; c2.y = 2 / h
        c2.z = 1 / w; c2.w = 2 / h
        c3.x = 0; c3.y = 4 / h; c3.z = 0; c3.w = 0
        return (c0, c1, c2, c3)
    }

    private func makeRPD(_ dst: MTLTexture) -> MTLRenderPassDescriptor {
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = dst
        rp.colorAttachments[0].loadAction = .dontCare
        rp.colorAttachments[0].storeAction = .store
        return rp
    }

    private func encodeEasu(_ cb: MTLCommandBuffer, src: MTLTexture, dst: MTLTexture) {
        guard let p = pipeline("fsrEasu", fmt: dst.pixelFormat),
              let enc = cb.makeRenderCommandEncoder(descriptor: makeRPD(dst)) else { return }
        enc.setRenderPipelineState(p)
        enc.setFragmentTexture(src, index: 0)
        let (c0, c1, c2, c3) = fsrEasuCon()
        var buf: [SIMD4<Float>] = [c0, c1, c2, c3]
        enc.setFragmentBytes(&buf, length: MemoryLayout<[SIMD4<Float>]>.stride, index: 0)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
    }

    private func encodeRcas(_ cb: MTLCommandBuffer, src: MTLTexture, dst: MTLTexture, sharpness: Float) {
        guard let p = pipeline("fsrRcas", fmt: dst.pixelFormat),
              let enc = cb.makeRenderCommandEncoder(descriptor: makeRPD(dst)) else { return }
        enc.setRenderPipelineState(p)
        enc.setFragmentTexture(src, index: 0)
        let s = Float(pow(2.0, -Double(sharpness)))
        var con: (Float, Float, Float, Float) = (s, 0, 0, 0)
        enc.setFragmentBytes(&con, length: 16, index: 0)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
    }

    /// 编码一帧（不 commit）
    func encodeFrame(mode: FSRPreviewMode, sharpness: Float = 0.3, presentInto dst: MTLTexture) -> MTLCommandBuffer? {
        guard let cb = scene.queue.makeCommandBuffer() else { return nil }
        let prevAngle = angle
        angle += 0.02
        switch mode {
        case .native:
            scene.encodeScene(cb, native, angle: angle, prevAngle: prevAngle, jx: 0, jy: 0, withMotion: false, work: 0)
            scene.encodePresent(cb, source: native.color, drawable: dst)
        case .low:
            scene.encodeScene(cb, lowMRT, angle: angle, prevAngle: prevAngle, jx: 0, jy: 0, withMotion: false, work: 0)
            scene.encodePresent(cb, source: lowMRT.color, drawable: dst)
        case .fsr:
            scene.encodeScene(cb, lowMRT, angle: angle, prevAngle: prevAngle, jx: 0, jy: 0, withMotion: false, work: 0)
            encodeEasu(cb, src: lowMRT.color, dst: easuOut)
            encodeRcas(cb, src: easuOut, dst: rcasOut, sharpness: sharpness)
            scene.encodePresent(cb, source: rcasOut, drawable: dst)
        }
        return cb
    }

    /// MTKView 驱动的一帧
    func draw(in view: MTKView, mode: FSRPreviewMode, sharpness: Float) {
        guard let drawable = view.currentDrawable, let cb = encodeFrame(mode: mode, sharpness: sharpness, presentInto: drawable.texture) else { return }
        cb.present(drawable)
        cb.commit()
        frameIndex += 1
        let now = CFAbsoluteTimeGetCurrent()
        fpsWindow.append(now)
        while let f = fpsWindow.first, now - f > 1.0 { fpsWindow.removeFirst() }
        latestFPS = Double(max(0, fpsWindow.count - 1))
    }

    /// 离屏自测：真实编码 frames 帧并回读像素
    func renderOffscreenTest(mode: FSRPreviewMode, sharpness: Float = 0.3, width: Int = 960, height: Int = 540, frames: Int = 12) -> (ok: Bool, nonBlackRatio: Double) {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]
        d.storageMode = .shared
        guard let dst = dev.makeTexture(descriptor: d) else { return (false, 0) }
        for _ in 0..<frames {
            guard let cb = encodeFrame(mode: mode, sharpness: sharpness, presentInto: dst) else { return (false, 0) }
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
            if px[i] > 16 || px[i + 1] > 16 || px[i + 2] > 16 { lit += 1 }
            i += 4
        }
        return (true, Double(lit) / Double(total))
    }
}
