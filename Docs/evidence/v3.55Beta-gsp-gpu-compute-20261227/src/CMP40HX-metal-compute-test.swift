import Metal
import Foundation

guard let devs = MTLCopyAllDevices().filter({ $0.name.contains("CMP 40HX") }).first else { print("NO CMP40HX DEVICE"); exit(2) }
print("device:", devs.name)
print("registryID:", devs.registryID)
print("maxBufferLength:", devs.maxBufferLength)
print("recommendedMaxWorkingSetSize:", devs.recommendedMaxWorkingSetSize)
print("hasUnifiedMemory:", devs.hasUnifiedMemory)
guard let q = devs.makeCommandQueue() else { print("QUEUE FAIL"); exit(3) }
print("commandQueue OK")
let src = """
#include <metal_stdlib>
using namespace metal;
kernel void addone(device uint *out [[buffer(0)]], uint id [[thread_position_in_grid]]) {
    out[id] = id * 3 + 7;
}
"""
let opts = MTLCompileOptions()
do {
    let lib = try devs.makeLibrary(source: src, options: opts)
    guard let fn = lib.makeFunction(name: "addone") else { print("NO FUNC"); exit(4) }
    let pso = try devs.makeComputePipelineState(function: fn)
    let n = 1024
    let buf = devs.makeBuffer(length: n * 4, options: .storageModeShared)!
    let cb = q.makeCommandBuffer()!
    let enc = cb.makeComputeCommandEncoder()!
    enc.setComputePipelineState(pso)
    enc.setBuffer(buf, offset: 0, index: 0)
    let w = pso.threadExecutionWidth
    let h = max(1, pso.maxTotalThreadsPerThreadgroup / w)
    enc.dispatchThreads(MTLSize(width: n, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: w, height: h, depth: 1))
    enc.endEncoding()
    cb.commit()
    cb.waitUntilCompleted()
    print("gpu commandBuffer status:", cb.status.rawValue, "error:", cb.error?.localizedDescription ?? "nil")
    let p = buf.contents().bindMemory(to: UInt32.self, capacity: n)
    var ok = true
    for i in 0..<n { if p[i] != UInt32(i * 3 + 7) { ok = false; print("MISMATCH at", i, p[i]); break } }
    print("compute readback:", ok ? "PASS (1024/1024)" : "FAIL")
    print("sample p[0],p[10],p[1023]:", p[0], p[10], p[1023])
    exit(ok ? 0 : 5)
} catch {
    print("COMPILE/PIPELINE ERROR:", error)
    exit(6)
}
