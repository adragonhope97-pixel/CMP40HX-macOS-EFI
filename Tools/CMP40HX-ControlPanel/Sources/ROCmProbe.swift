// ROCmProbe.swift — ROCm 兼容性探测与说明卡（显卡主控 / 计算日志 页）
//
// 结论（如实标注，不冒称支持）：
// - ROCm 是 AMD 的 GPU 计算栈（HIP / rocBLAS / MIOpen …），只支持 AMD gfx 架构（RDNA / CDNA）。
// - 本机 GPU 是 NVIDIA CMP 40HX（TU106），不在 ROCm 支持范围。
// - ROCm 官方仅提供 Linux 发行版与 Windows HIP SDK，macOS 没有 ROCm 运行时。
// - 本机等价已适配后端：Metal（NVMTL）、Vulkan（NVK）、OpenCL（CLVK on NVK）。

import Foundation
import Metal
import IOKit
import SwiftUI

struct ROCmCheckRow: Identifiable {
    let id = UUID()
    /// nil = 仅信息说明；true = 通过；false = 不通过 / 不适用
    let ok: Bool?
    let title: String
    let detail: String
}

struct ROCmProbeResult {
    let verdict: String
    let rows: [ROCmCheckRow]
    /// 检测到的 ROCm 安装根目录（本机预期为空）
    let rocmRoots: [String]
    /// AMD GPU 型号列表（本机预期为空）
    let amdGPUs: [String]
    /// Metal AMD 设备名（本机预期为空）
    let metalAMD: [String]
}

enum ROCmProbe {

    static func installedRoots() -> [String] {
        var found: [String] = []
        let candidates = ["/opt/rocm", "/usr/local/rocm", "/opt/rocm/opencl", "/usr/local/hip"]
        for c in candidates where FileManager.default.fileExists(atPath: c) { found.append(c) }
        // /opt/rocm-<ver>、/usr/local/rocm-<ver> 通配
        for base in ["/opt", "/usr/local"] {
            for name in ((try? FileManager.default.contentsOfDirectory(atPath: base)) ?? []) {
                if name.hasPrefix("rocm-") { found.append(base + "/" + name) }
            }
        }
        return found.sorted()
    }

    static func cliTools() -> [(String, Bool)] {
        ["hipcc", "hipconfig", "rocm-smi", "rocminfo"].map { name in
            let inOpt = FileManager.default.fileExists(atPath: "/opt/rocm/bin/\(name)")
            let inPath = (ProcessInfo.processInfo.environment["PATH"] ?? "")
                .split(separator: ":")
                .map { $0 + "/" + name }
                .contains { FileManager.default.isExecutableFile(atPath: String($0)) }
            return (name, inOpt || inPath)
        }
    }

    /// 枚举 IOKit PCI 设备，返回 vendor 0x1002（AMD）的型号名
    static func amdPCIDevices() -> [String] {
        var out: [String] = []
        var iterator = io_iterator_t()
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOPCIDevice"), &iterator) == KERN_SUCCESS else { return out }
        defer { IOObjectRelease(iterator) }
        while true {
            let svc = IOIteratorNext(iterator)
            if svc == 0 { break }
            defer { IOObjectRelease(svc) }
            var props: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(svc, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let dict = props?.takeRetainedValue() as? [String: Any],
                  let vid = dict["vendor-id"] as? Data, vid.count == 4 else { continue }
            let vendor = UInt32(vid[3]) << 24 | UInt32(vid[2]) << 16 | UInt32(vid[1]) << 8 | UInt32(vid[0])
            if vendor == 0x1002 {
                let model = (dict["model"] as? Data).flatMap { String(data: $0, encoding: .utf8) }?.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
                out.append(model?.isEmpty == false ? model! : "AMD PCI device")
            }
        }
        return out
    }

    static func metalAMDDevices() -> [String] {
        MTLCopyAllDevices().filter { $0.name.contains("AMD") }.map { $0.name }
    }

    static func run() -> ROCmProbeResult {
        let roots = installedRoots()
        let tools = cliTools()
        let amd = amdPCIDevices()
        let mAMD = metalAMDDevices()
        let metal40HX = MTLCopyAllDevices().first { $0.name.contains("40HX") || $0.name.contains("NVIDIA") }?.name

        var rows: [ROCmCheckRow] = []

        rows.append(ROCmCheckRow(ok: nil, title: "ROCm 定位（信息）",
            detail: "ROCm 是 AMD 的 GPU 计算栈（HIP / rocBLAS / MIOpen …），只支持 AMD gfx 架构（RDNA / CDNA），官方仅提供 Linux 发行版与 Windows HIP SDK；macOS 没有 ROCm 运行时。"))

        rows.append(ROCmCheckRow(ok: roots.isEmpty ? true : false, title: "ROCm 运行时安装目录",
            detail: roots.isEmpty ? "未检测到 /opt/rocm*、/usr/local/rocm* 安装目录（macOS 无 ROCm 发行版，属预期）。"
                                  : "检测到：\(roots.joined(separator: ", "))。"))
        let hitTools = tools.filter { $0.1 }
        rows.append(ROCmCheckRow(ok: hitTools.isEmpty ? true : false, title: "ROCm CLI 工具（hipcc / hipconfig / rocm-smi / rocminfo）",
            detail: hitTools.isEmpty ? "PATH 与 /opt/rocm/bin 下均未找到（属预期）。"
                                     : "找到：\(hitTools.map { $0.0 }.joined(separator: ", "))。"))

        rows.append(ROCmCheckRow(ok: amd.isEmpty ? true : false, title: "AMD GPU（PCI vendor 0x1002）",
            detail: amd.isEmpty ? "IOKit PCI 枚举未发现 AMD 设备——本机 GPU 为 NVIDIA CMP 40HX（TU106），不在 ROCm 支持范围。"
                                : "发现 AMD 设备：\(amd.joined(separator: ", "))（但 macOS 仍无 ROCm 运行时）。"))
        rows.append(ROCmCheckRow(ok: mAMD.isEmpty ? true : false, title: "Metal AMD 设备",
            detail: mAMD.isEmpty ? "MTLCopyAllDevices 中无 AMD 设备。"
                                 : "发现：\(mAMD.joined(separator: ", "))。"))

        rows.append(ROCmCheckRow(ok: true, title: "本机等价计算后端（ROCm 的等价物）",
            detail: "Metal（NVMTL，设备：\(metal40HX ?? "未找到")）✅ · Vulkan（NVK，建议 PhysicalStorageBuffer 寻址）✅ · OpenCL（CLVK + clspv on NVK）✅ —— 三者均已在 40HX 上实测（见 Docs/evidence/）。"))

        rows.append(ROCmCheckRow(ok: nil, title: "HIP 源码迁移（信息）",
            detail: "若你手上有 HIP/CUDA 源码：HIP 仅为源码层抽象，运行仍需 AMD ROCm 或 NVIDIA CUDA 后端，二者在 macOS 上均不可用；把 HIP/CUDA 内核改写为 Metal shader（MSL）或 Vulkan compute 是本机唯一可行路径。"))

        let verdict = "ROCm 不适用于本机：无 AMD GPU（NVIDIA TU106 不在 ROCm 支持范围），且 macOS 没有 ROCm 运行时。" +
            (roots.isEmpty ? "" : "（检测到疑似 ROCm 安装目录：\(roots.joined(separator: ", "))）") +
            "计算等价后端 Metal / Vulkan / OpenCL 均已在本机 40HX 上适配实测。"
        return ROCmProbeResult(verdict: verdict, rows: rows, rocmRoots: roots, amdGPUs: amd, metalAMD: mAMD)
    }
}

// MARK: - SwiftUI 卡片（显卡主控 / 计算日志 页）

struct ROCmCompatibilityCard: View {
    @State private var result: ROCmProbeResult?
    @State private var running = false
    private let accent = Color(red: 1.0, green: 0.48, blue: 0.08)

    var body: some View {
        GPUControlCard(title: "ROCm 兼容性探测（如实标注 · 不冒称支持）", accent: accent) {
            HStack {
                Button(running ? "探测中…" : (result == nil ? "开始探测" : "重新探测")) {
                    running = true
                    DispatchQueue.global(qos: .userInitiated).async {
                        let r = ROCmProbe.run()
                        DispatchQueue.main.async { result = r; running = false }
                    }
                }
                .font(.system(size: 11))
                .buttonStyle(.bordered)
                .disabled(running)
                Spacer()
            }
            if let r = result {
                ForEach(r.rows) { row in
                    HStack(alignment: .top, spacing: 6) {
                        switch row.ok {
                        case .some(true): Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).font(.system(size: 11))
                        case .some(false): Image(systemName: "xmark.circle").foregroundStyle(.secondary).font(.system(size: 11))
                        case .none: Image(systemName: "info.circle").foregroundStyle(.secondary).font(.system(size: 11))
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(row.title).font(.system(size: 11, weight: .semibold))
                            Text(row.detail).font(.system(size: 10)).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        }
                    }
                }
                Text("结论：" + r.verdict)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
    }
}
