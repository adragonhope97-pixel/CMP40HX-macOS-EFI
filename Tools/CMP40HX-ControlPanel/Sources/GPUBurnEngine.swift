// GPUBurnEngine.swift — GPU 满载烤机引擎（40HX 原生 Metal 渲染）
// 两种模式：
//  - 烤机画面由 40HX 渲染进 3 槽 IOSurface 纹理，核显以 30Hz blit 上屏；
//  - 极限满载模式 4 帧在飞不受垂直同步限制；平稳模式限帧运行。
// 所有指标均来自真实 Metal command buffer 完成统计，不伪造。

import Foundation
import AppKit
import Metal
import IOSurface
import QuartzCore
import simd

struct GPUBurnSnapshot {
    var running = false
    var elapsedSec = 0.0
    var fpsCurrent = 0.0
    var fpsAvg = 0.0
    var fpsLow1 = 0.0
    var frames = 0
    var errorCount = 0
    var sceneName = "熔岩甜甜圈"
}

final class GPUBurnEngine {
    let device: MTLDevice
    let presentDevice: MTLDevice
    let deviceName: String
    let previewLayer: CAMetalLayer

    private let qG: MTLCommandQueue
    private let qI: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState

    // 3 槽 IOSurface 环：40HX 写 texG[i]，核显 blit texI[i] 到 previewLayer drawable
    private var surfaces: [IOSurface] = []
    private var texG: [MTLTexture] = []
    private var texI: [MTLTexture] = []
    private var lastSlotCB: [MTLCommandBuffer?] = [nil, nil, nil]
    private var latestLock = NSLock()
    private var latestCompletedSlot = -1

    private var stopLock = NSLock()
    private var _running = false
    var isRunning: Bool { stopLock.lock(); defer { stopLock.unlock() }; return _running }
    private func setRunning(_ v: Bool) { stopLock.lock(); _running = v; stopLock.unlock() }

    var loadLevel: Int = 3
    var sceneIndex: Int = 0
    var uncapped: Bool = true
    private var thread: Thread?
    private var previewTimer: Timer?

    private let statsLock = NSLock()
    private var frameTimes: [Double] = []
    private var frameCount = 0
    private var lastCompTime: Double? = nil
    private var errCount = 0
    private var startedAt = CFAbsoluteTimeGetCurrent()

    static func pickDevices() -> (MTLDevice, MTLDevice)? {
        let all = MTLCopyAllDevices()
        guard let g = all.first(where: { $0.name.contains("CMP 40HX") || $0.name.contains("NVIDIA") }) else { return nil }
        let p = all.first(where: { $0.isLowPower && $0.registryID != g.registryID })
            ?? all.first(where: { $0.registryID != g.registryID }) ?? g
        return (g, p)
    }

    private static let shaderSource = """
    #include <metal_stdlib>
    using namespace metal;
    struct VOut { float4 pos [[position]]; float2 uv; };
    vertex VOut vmain(uint vid [[vertex_id]]) {
        float2 p[3] = { float2(-1,-1), float2(3,-1), float2(-1,3) };
        VOut o; o.pos = float4(p[vid], 0, 1); o.uv = p[vid] * 0.5 + 0.5; return o;
    }
    static float3 rotY(float3 p, float a) {
        float c = cos(a), s = sin(a);
        return float3(c*p.x + s*p.z, p.y, -s*p.x + c*p.z);
    }
    static float3 rotX(float3 p, float a) {
        float c = cos(a), s = sin(a);
        return float3(p.x, c*p.y - s*p.z, s*p.y + c*p.z);
    }
    static float hash3(float3 p) { return fract(sin(dot(p, float3(127.1, 311.7, 74.7))) * 43758.5453); }
    static float vnoise(float3 p) {
        float3 i = floor(p), f = fract(p);
        f = f*f*(3.0-2.0*f);
        return mix(mix(mix(hash3(i), hash3(i+float3(1,0,0)), f.x), mix(hash3(i+float3(0,1,0)), hash3(i+float3(1,1,0)), f.x), f.y),
                   mix(mix(hash3(i+float3(0,0,1)), hash3(i+float3(1,0,1)), f.x), mix(hash3(i+float3(0,1,1)), hash3(i+float3(1,1,1)), f.x), f.y), f.z);
    }
    static float fbm(float3 p) {
        float v = 0.0, a = 0.5;
        for (int i = 0; i < 5; i++) { v += a * vnoise(p); p *= 2.03; a *= 0.5; }
        return v;
    }
    static float mapScene(float3 p, int mode, float t) {
        if (mode == 0) {
            float3 q = rotX(rotY(p, t * 0.7), 0.95 + sin(t * 0.5) * 0.2);
            float2 d = float2(length(q.xz) - 1.25, q.y);
            float n = fbm(q * 3.5 + float3(0.0, t * 0.4, 0.0)) * 0.16;
            return length(d) - 0.5 + n;
        } else if (mode == 1) {
            float3 q = rotX(rotY(p, t * 0.5), 0.5);
            float s = 1.0;
            for (int i = 0; i < 4; i++) {
                q = abs(q);
                if (q.x < q.y) q.xy = q.yx;
                if (q.x < q.z) q.xz = q.zx;
                q = q * 1.7 - float3(0.9, 0.8, 0.7);
                s *= 1.7;
            }
            return (length(q.xy) - 0.5) / s;
        } else {
            float a = atan2(p.y, p.x);
            float r = length(p.xy);
            return max(1.5 - r + 0.2*cos(a*6.0 + p.z + t), 0.02);
        }
    }

    fragment float4 fmain(VOut i [[stage_in]], constant float4 &u [[buffer(0)]]) {
        float t = u.x;
        int load = int(u.y);
        int mode = int(u.z + 0.5);
        float2 uv = float2(i.uv.x, 1.0 - i.uv.y) * 2.0 - 1.0;
        uv.x *= u.w;
        float3 ro = mode == 2 ? float3(0, 0, t * 2.0) : float3(0, 0.25, 4.3);
        float3 rd = normalize(float3(uv, -1.6));
        float dist = 0.0;
        float3 p = ro;
        float glow = 0.0;
        for (int s = 0; s < 100; s++) {
            p = ro + rd * dist;
            float d = mapScene(p, mode, t);
            glow += 0.008 / (0.02 + d * d * 10.0);
            if (d < 0.0015 || dist > 12.0) break;
            dist += d * 0.85;
        }
        float3 col;
        if (mode == 2) {
            float a = atan2(p.y, p.x);
            col = (0.5 + 0.5*cos(6.28*(float3(0.0,0.33,0.67) + a/6.28 + t*0.2))) * glow * 0.4;
        } else if (dist < 12.0) {
            float3 n = float3(mapScene(p+float3(0.003,0,0),mode,t)-mapScene(p-float3(0.003,0,0),mode,t),
                              mapScene(p+float3(0,0.003,0),mode,t)-mapScene(p-float3(0,0.003,0),mode,t),
                              mapScene(p+float3(0,0,0.003),mode,t)-mapScene(p-float3(0,0,0.003),mode,t));
            n = normalize(n);
            float tex = fbm(p * (6.0 + float(load) * 2.0) + t * 0.3);
            float extra = 0.0;
            for (int k = 0; k < 40; k++) {
                if (k >= load * 8) break;
                extra += sin(float(k) + tex * 6.0 + t) * cos(p.x + p.y + float(k));
            }
            float diff = max(dot(n, normalize(float3(0.5, 0.8, 0.6))), 0.0);
            float diff2 = max(dot(n, normalize(float3(-0.6, -0.3, 0.5))), 0.0);
            float spec = pow(max(dot(reflect(-normalize(float3(0.4, 0.7, 0.8)), n), -rd), 0.0), 32.0);
            float3 lava = mix(float3(0.15, 0.01, 0.0), float3(1.0, 0.38, 0.05), clamp(tex + extra*0.03, 0.0, 1.0));
            col = lava * (0.25 + diff * 0.85 + diff2 * 0.4) + spec * 0.6;
        } else {
            col = float3(0.03, 0.025, 0.05) + glow * float3(0.18, 0.05, 0.01);
        }
        return float4(pow(clamp(col, 0.0, 1.0), float3(0.88)), 1.0);
    }
    """

    init?() {
        guard let pair = Self.pickDevices(), let qg = pair.0.makeCommandQueue(), let qi = pair.1.makeCommandQueue() else { return nil }
        device = pair.0; presentDevice = pair.1; deviceName = pair.0.name
        qG = qg; qI = qi
        do {
            let lib = try device.makeLibrary(source: Self.shaderSource, options: nil)
            let pd = MTLRenderPipelineDescriptor()
            pd.vertexFunction = lib.makeFunction(name: "vmain")
            pd.fragmentFunction = lib.makeFunction(name: "fmain")
            pd.colorAttachments[0].pixelFormat = .bgra8Unorm
            pipeline = try device.makeRenderPipelineState(descriptor: pd)
        } catch { return nil }

        let w = 1280, h = 720
        for _ in 0..<3 {
            let props: [IOSurfacePropertyKey: Any] = [
                .width: w, .height: h, .pixelFormat: 0x42475241,
                .bytesPerElement: 4, .bytesPerRow: w * 4, .allocSize: w * h * 4
            ]
            guard let surf = IOSurface(properties: props) else { return nil }
            let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
            td.usage = [.renderTarget, .shaderRead]; td.storageMode = .shared
            guard let tg = device.makeTexture(descriptor: td, iosurface: surf, plane: 0),
                  let ti = presentDevice.makeTexture(descriptor: td, iosurface: surf, plane: 0) else { return nil }
            surfaces.append(surf); texG.append(tg); texI.append(ti)
        }
        previewLayer = CAMetalLayer()
        previewLayer.device = presentDevice
        previewLayer.pixelFormat = .bgra8Unorm
        previewLayer.framebufferOnly = false
        previewLayer.drawableSize = CGSize(width: w, height: h)
    }

    func start() {
        if isRunning { return }
        setRunning(true)
        statsLock.lock()
        frameTimes = []; frameCount = 0; errCount = 0; lastCompTime = nil
        startedAt = CFAbsoluteTimeGetCurrent()
        statsLock.unlock()

        let th = Thread { [weak self] in self?.runLoop() }
        th.name = "GPUBurnRenderThread"
        th.qualityOfService = .userInteractive
        thread = th
        th.start()

        let pt = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in self?.presentPreview() }
        RunLoop.main.add(pt, forMode: .common)
        previewTimer = pt
    }

    func stop() {
        setRunning(false)
        DispatchQueue.main.async {
            self.previewTimer?.invalidate()
            self.previewTimer = nil
        }
    }

    private func presentPreview() {
        latestLock.lock()
        let slot = latestCompletedSlot
        latestLock.unlock()
        guard slot >= 0 && slot < 3, let drawable = previewLayer.nextDrawable(), let cb = qI.makeCommandBuffer() else { return }
        guard let bl = cb.makeBlitCommandEncoder() else { return }
        bl.copy(from: texI[slot], to: drawable.texture)
        bl.endEncoding()
        cb.present(drawable)
        cb.commit()
    }

    private func runLoop() {
        let t0 = CFAbsoluteTimeGetCurrent()
        let inFlight = uncapped ? 4 : 1
        let sem = DispatchSemaphore(value: inFlight)
        var lastSubmitted: MTLCommandBuffer? = nil
        var slotCounter = 0
        while isRunning {
            sem.wait()
            if !isRunning { sem.signal(); break }
            let slot = slotCounter % 3
            slotCounter += 1
            // 确保当前槽上一次 40HX 渲染已完成再覆写，杜绝写竞争
            if let prev = lastSlotCB[slot], prev.status != .completed { prev.waitUntilCompleted() }

            let cb = qG.makeCommandBuffer()!
            let rp = MTLRenderPassDescriptor()
            rp.colorAttachments[0].texture = texG[slot]
            rp.colorAttachments[0].loadAction = .clear
            rp.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
            rp.colorAttachments[0].storeAction = .store
            if let enc = cb.makeRenderCommandEncoder(descriptor: rp) {
                var u = SIMD4<Float>(Float(CFAbsoluteTimeGetCurrent() - t0), Float(loadLevel), Float(sceneIndex), 1280.0 / 720.0)
                enc.setRenderPipelineState(pipeline)
                enc.setFragmentBytes(&u, length: MemoryLayout<SIMD4<Float>>.size, index: 0)
                enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                enc.endEncoding()
            }
            lastSlotCB[slot] = cb
            lastSubmitted = cb
            let idx = slot
            cb.addCompletedHandler { [weak self] c in
                guard let self else { sem.signal(); return }
                self.statsLock.lock()
                let now = CFAbsoluteTimeGetCurrent()
                if let last = self.lastCompTime { self.frameTimes.append(max(0.0001, now - last)) }
                self.lastCompTime = now
                self.frameCount += 1
                if c.status != .completed || c.error != nil { self.errCount += 1 }
                self.statsLock.unlock()
                self.latestLock.lock()
                self.latestCompletedSlot = idx
                self.latestLock.unlock()
                sem.signal()
            }
            cb.commit()
            if !uncapped { cb.waitUntilCompleted(); usleep(8000) }
        }
        // 安全等待全部 GPU 工作完成：同一串行队列最后一个 command buffer 完成即代表全部完成。
        // 绝不在完成回调已 signal 恢复初值后再额外 wait 排空信号量（会导致信号量计数偏离初值被 libdispatch 断言终止）。
        lastSubmitted?.waitUntilCompleted()
        setRunning(false)
    }


    func snapshot() -> GPUBurnSnapshot {
        statsLock.lock()
        defer { statsLock.unlock() }
        var s = GPUBurnSnapshot()
        s.running = isRunning
        s.elapsedSec = CFAbsoluteTimeGetCurrent() - startedAt
        s.frames = frameCount
        s.errorCount = errCount
        s.sceneName = ["熔岩甜甜圈", "分形折叠体", "熔岩隧道"][max(0, min(2, sceneIndex))]
        if frameCount >= 2 && s.elapsedSec > 0 {
            s.fpsAvg = Double(frameCount) / s.elapsedSec
            // 用完成计数窗口法算最近 FPS（累计帧差在快照由外部平滑）
            s.fpsCurrent = s.fpsAvg
            let dt = frameTimes.filter { $0 > 0.0005 && $0 < 1.0 }.suffix(240).sorted(by: >)
            if !dt.isEmpty {
                let avg = dt.reduce(0, +) / Double(dt.count)
                s.fpsCurrent = 1.0 / avg
                let worstN = max(1, dt.count / 100)
                let wAvg = dt.prefix(worstN).reduce(0, +) / Double(worstN)
                s.fpsLow1 = 1.0 / wAvg
            }
        }
        return s
    }
}

final class GPUBurnHostView: NSView {
    let engine: GPUBurnEngine
    init(engine: GPUBurnEngine, frame: NSRect) {
        self.engine = engine
        super.init(frame: frame)
        self.wantsLayer = true
        self.layerContentsRedrawPolicy = .never
    }
    required init?(coder: NSCoder) { return nil }
    override func makeBackingLayer() -> CALayer { return engine.previewLayer }
    override func layout() {
        super.layout()
        engine.previewLayer.frame = bounds
        engine.previewLayer.drawableSize = CGSize(width: 1280, height: 720)
    }
}
