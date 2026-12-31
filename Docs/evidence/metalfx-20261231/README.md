# CMP40HX MetalFX 超分实测（2026-12-31，macOS 26.7.2）

**结论**：Apple `MetalFX.framework` 的 **Spatial（空间放大）** 与 **Temporal（时域放大）** 在 CMP 40HX（Metal 设备 `NVIDIA CMP 40HX (NVMTL over NVIDIA CMP 40HX (NVK TU106-A))`）上真机可用；`Frame Interpolator` 与 `Denoised Scaler` 的 `supportsDevice` 返回 **不支持**（控制面板如实置灰）。

## 1. 环境
- macOS 26.7.2（25G332），CMP 40HX 在 EFI v3.5 解锁后的 Gen3 x16 链路下运行：`LCAP=0x00454d03`、`LNKSTA=0x11030140`、`genInfo=0x00022000`（冷启动 17:25:38，`gen3auto` 17:27:31 报 `SUCCESS Gen3 x16`）。
- 控制面板 v1.0 新增「3D / 计算设置 › MetalFX 超分」页（源码 `Tools/CMP40HX-ControlPanel/Sources/MetalFXEngine.swift` + `MetalFXViews.swift`）。

## 2. 能力探测（`MTLFX*Descriptor.supportsDevice` 真机查询）
- `MTLFXSpatialScalerDescriptor.supportsDevice` = **true**
- `MTLFXTemporalScalerDescriptor.supportsDevice` = **true**，`supportedInputContentMinScale = 1.0`，`MaxScale = 2.0`
- `MTLFXFrameInterpolatorDescriptor.supportsDevice` = false
- `MTLFXTemporalDenoisedScalerDescriptor.supportsDevice` = false

原始输出见 `probe-40hx.txt`。

## 3. 管线
- 场景：天空 + 256×256 高频棋盘/斜纹纹理地面 + 扭转方截面旋涡（约 484 顶点），离屏渲染到 `bgra8Unorm`。
- 输入 960×540，输出 1920×1080（2×）。
- Spatial：`MTLFXSpatialScalerDescriptor`（perceptual 色彩处理）。
- Temporal：MRT 同时输出颜色 + 运动矢量（`rg16Float`，屏幕像素位移 = `prevPixel - curPixel`，由 `prevMVP/curMVP` 逐顶点计算），深度 `depth32Float`（渲染 pass 直接输出），每帧 Halton(2,3) 亚像素 jitter（±0.5 px），`motionVectorScale = 1.0`，首帧 `reset`，之后累积 40 帧历史再采图。
- 像素着色负载（`work`）：每像素一条真实依赖的 ALU 迭代链（`x = fract(sin(x*12.9898 + i*0.731)*43758.5453)` 累加后以 `1e-7` 量级叠加，不改变画面语义），用来把场景从"提交受限"推到"着色受限"，使低分辨率渲染 + 超分相对原生 1080p 的收益可测。

## 4. 基准结果（面板内真实运行；work = 1024；`report.txt`）
| 模式 | FPS | GPU ms/帧 | 相对原生 | PSNR（work=0 采图） |
|---|---:|---:|---:|---:|
| 原生 1920×1080 | 193.1 | 4.80 | 1.00× | — |
| 低分辨率 960×540 直出 | 662.0 | 1.27 | 3.43× | — |
| **MetalFX Spatial 2×** | **481.0** | **1.72** | **2.49×** | **29.30 dB** |
| **MetalFX Temporal 2×** | **217.2** | **4.28** | **1.13×** | **30.41 dB** |

RUSD 遥测（基准全程采样）：Spatial 段 `P_avg 157.5 W / P_max 162.6 W · util 99% · 1935 MHz · 48 °C`；Temporal 段 `P_avg 161.5 W / P_max 163.9 W · util 99% · 1920 MHz · 49 °C`。

命令行 harness（`harness-work512.txt`，work = 512）交叉验证：原生 410.9 FPS / 2.40 ms，低分辨率 1509.3 FPS / 0.64 ms，Spatial 889.3 FPS / 1.09 ms（2.16×），Temporal 271.3 FPS / 3.62 ms（0.66×）。

## 5. 如实说明
- Temporal 缩放器在本栈上每帧固定开销约 3 ms（`gpu_ms(低分辨率) 1.27 → temporal 4.28`），在轻/中等着色负载下可能比原生 1080p 更慢；只有着色负载足够重（如上表 work=1024）时才转为正收益。面板表格与报告如实显示，不修饰。
- PSNR 为 `work=0` 干净画面下 2× 超分结果与原生 1080p 的逐像素 PSNR（RGB）；不代表所有内容类型。
- `Frame Interpolator` / `Denoised Scaler` 在该驱动栈不支持，界面置灰、无假开关。
- 结果依赖当前机器负载与驱动栈版本；每次运行覆盖同一目录下的同名 PNG 与 `report.txt`。

## 6. 文件清单
| 文件 | 说明 |
|---|---|
| `probe-40hx.txt` | 能力探测原始输出（spatial/temporal true，frameInterpolator/denoised false） |
| `report.txt` | 面板内基准生成的报告（work=1024，含遥测与 PSNR） |
| `harness-work512.txt` | 同一基准引擎命令行 harness 输出（work=512） |
| `01_native_1920x1080.png` | 原生 1080p 参考帧（`work=0`，角度 37×0.02 rad） |
| `02_low_960x540.png` | 960×540 输入帧 |
| `03_spatial_960x540_to_1920x1080.png` | MetalFX Spatial 2× 输出（PSNR 29.30 dB） |
| `04_temporal_960x540_to_1920x1080.png` | MetalFX Temporal 2× 输出（40 帧历史后采图，PSNR 30.41 dB） |
| 界面截图 | `Docs/images/controlpanel-v1.0/05-metalfx-live.png`（真实 App 实时预览 Temporal 2×）、`06-metalfx-bench.png`（基准结果表） |
