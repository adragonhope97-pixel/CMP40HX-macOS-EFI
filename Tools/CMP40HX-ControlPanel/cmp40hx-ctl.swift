// cmp40hx-ctl.swift — CMP 40HX macOS NVMTL 驱动控制 CLI
// 直接读写 /Library/GPUBundles/nvmtl/nvrm610.conf 的用户块，与控制面板「应用」写入格式完全兼容
//（用户块标记：# --- my settings, kept on update --- ... # --- end my settings ---）。
//
// 用法：
//   cmp40hx-ctl list                  列出全部受支持的 NVMTL 键与注释
//   cmp40hx-ctl status                显示用户块当前内容（逐键带注释）与 shipped 保留段
//   cmp40hx-ctl get KEY [KEY...]      读取键（用户块优先，其次 shipped 默认段）
//   cmp40hx-ctl set KEY=VALUE [...]   写入用户块（需 sudo；KEY=VALUE 可多对）
//   cmp40hx-ctl unset KEY [KEY...]    从用户块删除键（需 sudo）
//   cmp40hx-ctl reset                 清空用户块（保留 shipped 段；需 sudo）
//   cmp40hx-ctl diff                  用户块与 shipped 段的差异
//   cmp40hx-ctl backup [路径]         备份整个 nvrm610.conf（默认 /Library/NullMoth/nvrm610.conf.bak-ctl-时间戳）
//   cmp40hx-ctl restore 路径          从备份恢复整个 conf（需 sudo）
//
// 版本 1.0（2027-01-01）；许可遵循仓库 LICENSE（CC BY-NC-SA 4.0）。

import Foundation

let confPath = "/Library/GPUBundles/nvmtl/nvrm610.conf"
let markerStart = "# --- my settings, kept on update ---"
let markerEnd = "# --- end my settings ---"

// 受支持键与注释（与控制面板「管理 3D 设置」29 项映射一致）
let keyDocs: [String: String] = [
    "NVMTL_FPS_LIMIT": "最大帧速率（等价 Windows Max Frame Rate）。0=不限；程序级格式: progA=60,progB=120,*=30。实测 30/60 档精确生效。",
    "NVMTL_GSUB_INFLIGHT": "CPU→GPU 提交在途上限（低延时模式 / VR 预渲染帧数共用）：16=驱动默认（低延时关）、2=低延时开、1=低延时超高；与 NVMTL_COMMIT_AHEAD 配合。",
    "NVMTL_COMMIT_AHEAD": "提交提前开关（低延时开/超高=1 提前提交；驱动默认也写 1）。",
    "NVMTL_PRESENT_INLINE": "Vulkan/OpenGL 呈现方式：1=内联立即呈现、0=串行呈现队列；未设=驱动自动。",
    "NVMTL_SPVCACHE_OFF": "1=禁用 SPIR-V 着色器缓存（排查缓存损坏用）。",
    "NVMTL_SPVCACHE_MAX_MB": "着色器缓存上限 MB（默认 2048，自动裁剪到 80%）；0=无限制。",
    "NVMTL_PIPELINE_THREADS": "管线后台编译线程数（1-64，默认按物理核心）。",
    "NVMTL_PRETRANSLATE_THREADS": "着色器预翻译线程池大小（1-4）。",
    "NVMTL_DLSS": "1=应用的 MetalFX 调用转交 NVIDIA DLSS 原生管线；需要 /Library/NullMoth/dlss 运行时（ngx/ + snippets/），未安装时驱动回落系统 MetalFX。",
    "NVMTL_DLSS_FG": "1=叠加帧生成（DLSS Frame Generation）；需 NVMTL_DLSS=1。",
    "NVMTL_DLSS_RR": "1=叠加时域降噪（DLSS Ray Reconstruction）；需 NVMTL_DLSS=1。",
    "NVMTL_PROCESS_ENV": "1=控制面板「以此程序配置启动」按程序环境注入（NVMTL_PROCESS_ENV=1）。",
]

func usage() -> Never {
    print("""
    cmp40hx-ctl — CMP 40HX macOS NVMTL 驱动控制 CLI（v1.0）

    用法: cmp40hx-ctl <子命令> [参数]
      list                 列出全部受支持的 NVMTL 键与注释
      status               显示用户块当前内容（逐键带注释）与 shipped 保留段
      get KEY [KEY...]     读取键（用户块优先，其次 shipped 默认段）
      set KEY=VALUE [...]  写入用户块（需 sudo）
      unset KEY [KEY...]   从用户块删除键（需 sudo）
      reset                清空用户块（保留 shipped 段；需 sudo）
      diff                 用户块与 shipped 段差异
      backup [路径]        备份整个 nvrm610.conf
      restore 路径         从备份恢复整个 conf（需 sudo）

    配置文件: \(confPath)
    """)
    exit(2)
}

struct Conf {
    var lines: [String]
    var userStart: Int? = nil
    var userEnd: Int? = nil

    init(path: String) {
        let text = (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
        lines = text.components(separatedBy: "\n")
        for (i, ln) in lines.enumerated() {
            if ln.trimmingCharacters(in: .whitespaces).hasPrefix(markerStart) { userStart = i }
            if ln.trimmingCharacters(in: .whitespaces).hasPrefix(markerEnd) { userEnd = i }
        }
    }

    /// 用户块键值（键 → 值）
    var userKV: [String: String] {
        var kv: [String: String] = [:]
        guard let s = userStart, let e = userEnd, e > s else { return kv }
        for i in (s + 1)..<e {
            let ln = lines[i].trimmingCharacters(in: .whitespaces)
            if ln.isEmpty || ln.hasPrefix("#") { continue }
            let parts = ln.split(separator: "=", maxSplits: 1)
            if parts.count == 2 { kv[parts[0].trimmingCharacters(in: .whitespaces)] = parts[1].trimmingCharacters(in: .whitespaces) }
        }
        return kv
    }

    /// shipped（非用户块）键值
    var shippedKV: [String: String] {
        var kv: [String: String] = [:]
        for (i, ln) in lines.enumerated() {
            if let s = userStart, let e = userEnd, i >= s && i <= e { continue }
            let t = ln.trimmingCharacters(in: .whitespaces)
            if t.isEmpty || t.hasPrefix("#") { continue }
            let parts = t.split(separator: "=", maxSplits: 1)
            if parts.count == 2 { kv[parts[0].trimmingCharacters(in: .whitespaces)] = parts[1].trimmingCharacters(in: .whitespaces) }
        }
        return kv
    }

    /// 重建文件文本：保留用户块之外的内容，用户块按键名排序重写
    func rebuilt(userKV kv: [String: String]) -> String {
        var head: [String] = []
        if let s = userStart, let e = userEnd, e > s {
            head = Array(lines[0..<s])
        } else {
            head = lines
        }
        while head.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { head.removeLast() }
        var out = head
        if !out.isEmpty { out.append("") }
        out.append(markerStart)
        for k in kv.keys.sorted() { out.append("\(k)=\(kv[k]!)") }
        out.append(markerEnd)
        return out.joined(separator: "\n") + "\n"
    }
}

func requireRoot() {
    if geteuid() != 0 {
        fputs("错误：写操作需要 root 权限，请用 sudo 运行：sudo cmp40hx-ctl \(CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "")\n", stderr)
        exit(3)
    }
}

func save(_ conf: Conf, userKV kv: [String: String]) {
    let text = conf.rebuilt(userKV: kv)
    let tmp = "/tmp/nvrm610.conf.ctl-new"
    try? text.write(toFile: tmp, atomically: true, encoding: .utf8)
    let fm = FileManager.default
    // 保持原权限/属主（root:wheel 644）
    try? fm.removeItem(atPath: tmp + ".dst")
    try? fm.copyItem(atPath: tmp, toPath: tmp + ".dst")
    let attrs: [FileAttributeKey: Any] = [.posixPermissions: 0o644]
    try? fm.setAttributes(attrs, ofItemAtPath: tmp + ".dst")
    let mv = Process()
    mv.executableURL = URL(fileURLWithPath: "/bin/mv")
    mv.arguments = ["-f", tmp + ".dst", confPath]
    try? mv.run(); mv.waitUntilExit()
    if mv.terminationStatus != 0 {
        fputs("错误：写入 \(confPath) 失败\n", stderr)
        exit(4)
    }
    print("✅ 已写入 \(confPath)（用户块 \(kv.count) 键；对新启动的 NVMTL 进程生效）")
}

let args = Array(CommandLine.arguments.dropFirst())
guard let cmd = args.first else { usage() }
let rest = Array(args.dropFirst())

let fm = FileManager.default
guard fm.fileExists(atPath: confPath) else {
    fputs("错误：未找到 \(confPath)（NVMTL 驱动未安装？）\n", stderr)
    exit(5)
}
var conf = Conf(path: confPath)

switch cmd {
case "list":
    print("受支持的 NVMTL 键（\(keyDocs.count)）：")
    for k in keyDocs.keys.sorted() {
        print("  \(k)\n      \(keyDocs[k]!)")
    }

case "status":
    print("配置文件: \(confPath)")
    let kv = conf.userKV
    print("── 用户块（\(kv.count) 键）──")
    if kv.isEmpty { print("  （空）") }
    for k in kv.keys.sorted() {
        let doc = keyDocs[k].map { "  # \($0)" } ?? ""
        print("  \(k)=\(kv[k]!)\(doc)")
    }
    let sh = conf.shippedKV
    print("── shipped 保留段（\(sh.count) 键）──")
    for k in sh.keys.sorted() { print("  \(k)=\(sh[k]!)") }

case "get":
    guard !rest.isEmpty else { usage() }
    let user = conf.userKV, shipped = conf.shippedKV
    for k in rest {
        if let v = user[k] { print("\(k)=\(v)  [user-block]\(keyDocs[k].map { "  # " + $0 } ?? "")") }
        else if let v = shipped[k] { print("\(k)=\(v)  [shipped]") }
        else { print("\(k)=<未设置>"); }
    }

case "set":
    requireRoot()
    guard !rest.isEmpty else { usage() }
    var kv = conf.userKV
    var applied = 0
    for pair in rest {
        let parts = pair.split(separator: "=", maxSplits: 1)
        guard parts.count == 2 else { fputs("跳过（格式应为 KEY=VALUE）：\(pair)\n", stderr); continue }
        let k = parts[0].trimmingCharacters(in: .whitespaces)
        guard keyDocs[k] != nil else { fputs("跳过（不受支持的键，用 list 查看）：\(k)\n", stderr); continue }
        kv[k] = parts[1].trimmingCharacters(in: .whitespaces)
        applied += 1
    }
    guard applied > 0 else { exit(6) }
    save(conf, userKV: kv)

case "unset":
    requireRoot()
    guard !rest.isEmpty else { usage() }
    var kv = conf.userKV
    var removed = 0
    for k in rest { if kv.removeValue(forKey: k) != nil { removed += 1 } }
    guard removed > 0 else { print("用户块中无待删除键"); exit(0) }
    save(conf, userKV: kv)

case "reset":
    requireRoot()
    save(conf, userKV: [:])

case "diff":
    let user = conf.userKV, shipped = conf.shippedKV
    var changed = false
    for k in user.keys.sorted() {
        let inShipped = shipped[k]
        if inShipped != user[k] {
            print("~ \(k): shipped=\(inShipped ?? "<无>")  user=\(user[k]!)")
            changed = true
        }
    }
    for k in shipped.keys.sorted() where user[k] == nil {
        print("+ shipped 独有: \(k)=\(shipped[k]!)")
    }
    if !changed { print("（用户块与 shipped 段无冲突差异）") }

case "backup":
    let ts = DateFormatter.localizedString(from: Date(), dateStyle: .short, timeStyle: .long)
        .replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: " ", with: "-").replacingOccurrences(of: ":", with: "")
    let dst = rest.first ?? "/Library/NullMoth/nvrm610.conf.bak-ctl-\(ts)"
    do { try fm.copyItem(atPath: confPath, toPath: dst); print("✅ 已备份到 \(dst)") }
    catch { fputs("错误：备份失败 \(error.localizedDescription)\n", stderr); exit(7) }

case "restore":
    guard let src = rest.first else { usage() }
    requireRoot()
    guard fm.fileExists(atPath: src) else { fputs("错误：备份不存在 \(src)\n", stderr); exit(8) }
    try? fm.removeItem(atPath: "/tmp/nvrm610.conf.ctl-restore")
    try? fm.copyItem(atPath: src, toPath: "/tmp/nvrm610.conf.ctl-restore")
    let mv = Process(); mv.executableURL = URL(fileURLWithPath: "/bin/mv")
    mv.arguments = ["-f", "/tmp/nvrm610.conf.ctl-restore", confPath]
    try? mv.run(); mv.waitUntilExit()
    print(mv.terminationStatus == 0 ? "✅ 已从 \(src) 恢复" : "错误：恢复失败")

default:
    usage()
}
