# NVMTL 驱动键速查（CMP 40HX macOS）

适用：`/Library/GPUBundles/nvmtl/nvrm610.conf`（NVIDIA macOS 驱动 NVMTL，底座 NVK / open-gpu-kernel-modules 620.70.06）。
写入位置：文件中的**用户块**（`# --- my settings, kept on update ---` 与 `# --- end my settings ---` 之间）；驱动在每次 NVMTL 进程启动时读取，**只对新启动的进程生效**。

写入方式（三选一，互相兼容）：
1. 控制面板「管理 3D 设置 → 应用」（写入前自动备份到 `/Library/NullMoth/nvrm610.conf.bak-cmp40hx-cp`）
2. `sudo cmp40hx-ctl set KEY=VALUE ...` / `unset` / `reset`（`status`/`get`/`diff` 只读）
3. 手动编辑（保持用户块标记完整；shipped 段不要动）

| 键 | 含义 | 合法值 | Windows 对应 | 实测结论（40HX 真机） |
|---|---|---|---|---|
| `NVMTL_FPS_LIMIT` | 最大帧速率（在 drawable 呈现处生效） | `0`=不限；`30/60/120/…`；程序级 `progA=60,progB=120,*=30` | Max Frame Rate | 30 档实测 30.00 FPS，60 档 59.98 FPS，不限 120.22 |
| `NVMTL_GSUB_INFLIGHT` | CPU→GPU 提交在途上限 | `16`（默认）/`2`/`1`/`4`/`8` | 低延时模式 / VR 预渲染帧数（同一键，与 `NVMTL_COMMIT_AHEAD` 配合） | 驱动日志可见 G-SUB 在途上限回执 |
| `NVMTL_COMMIT_AHEAD` | 提交提前 | `1`（开） | 低延时模式配套 | 与 GSUB_INFLIGHT 一起写 |
| `NVMTL_PRESENT_INLINE` | Vulkan/OpenGL 呈现调度 | `1`=内联立即 / `0`=串行队列 / 不设=自动 | Vulkan/OpenGL present method | — |
| `NVMTL_SPVCACHE_OFF` | 禁用 SPIR-V 着色器缓存 | `1`=禁用 | 着色器缓存「禁用」 | — |
| `NVMTL_SPVCACHE_MAX_MB` | 着色器缓存上限 | MB 数（默认 2048，裁剪阈值 80%）；`0`=无限制 | 着色器缓存大小 | 源码对应：0 表示不自动裁剪 |
| `NVMTL_PIPELINE_THREADS` | 管线后台编译线程 | 1–64（默认按物理核心） | 线程优化 | 8 线程=「开」 |
| `NVMTL_PRETRANSLATE_THREADS` | 预翻译线程池 | 1–4 | 线程优化 | 4=「开」 |
| `NVMTL_DLSS` | MetalFX 转交 DLSS 原生管线 | `1`；需 `/Library/NullMoth/dlss`（ngx/ + snippets/） | DLSS（驱动钩子） | 未装运行时驱动打印 `dlss: NVMTL_DLSS=1 but the files are not installed` 并回落系统 MetalFX |
| `NVMTL_DLSS_FG` | 叠加帧生成（DLSS FG） | `1`；需 `NVMTL_DLSS=1` | DLSS Frame Generation | — |
| `NVMTL_DLSS_RR` | 叠加时域降噪（DLSS RR） | `1`；需 `NVMTL_DLSS=1` | DLSS Ray Reconstruction | — |
| `NVMTL_PROCESS_ENV` | 按程序环境注入 | `1`（面板「以此程序配置启动」） | 每程序设置 | 仅该进程生效 |

注意：
- 该文件中**不属于用户块**的行是驱动 shipped 默认，升级时可能被覆盖——所以面板与 CLI 只写用户块。
- 修改后对之后新启动的 NVMTL 进程生效；已运行的 App 需重启。
- `NVMTL_FPS_LIMIT` 的程序级合并格式由控制面板生成（`程序名=帧率` 逗号分隔，`*=全局默认`）。
