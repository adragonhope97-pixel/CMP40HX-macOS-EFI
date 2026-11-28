# METAL-COMPUTE-SUPPORT — macOS Metal GPU 计算路径研究(v1.0,2026-11-28)

> 用途:厘清"第三方 GPU 如何成为 macOS 的 Metal 计算设备",以及 CMP 40HX 到达 Metal 层的条件。
> 原则:API 存在 ≠ 本机有对应后端;一切以 `MTLDevice` 实例为准。

## 1. Metal 计算栈的关键接口

| 接口 | 作用 | 研究意义 |
|------|------|----------|
| `MTLCreateSystemDefaultDevice()` | 取默认 GPU 设备 | 默认设备 = WindowServer 所在 GPU(本机 = P630) |
| `MTLCopyAllDevices()` | 枚举全部 Metal 设备 | **验证 NVIDIA 是否入列的第一手段** |
| `MTLDevice` | 设备句柄(name / registryID / maxBufferLength) | registryID 可回查 ioreg,确认对应哪块 PCI 设备 |
| `MTLComputePipelineState` | 计算管线 | 计算能力入口 |
| `MTLCommandQueue` / `MTLCommandBuffer` | 提交机制 | — |
| `MTLComputeCommandEncoder` | dispatch 执行 | 实际跑一个 kernel 验证结果 |

## 2. 防误读(重要)

1. **Metal Feature Set Tables 按厂商家族列表,不代表某块具体卡被驱动**。表中没有 CMP 40HX 的条目;有 Intel 家族条目只说明 Apple 的 Intel 后端覆盖范围。
2. **OpenCL/Metal API 在系统里存在 ≠ 本机有能驱动 CMP 40HX 的后端**。必须有:可加载的驱动 → 完成的 GPU 初始化 → 注册的 IOAccelerator/Metal 插件 → 应用可见的 MTLDevice。
3. `MTLCopyAllDevices()` 里出现 "NVIDIA CMP 40HX" 是 Metal 层可用的**必要非充分**证据,还需跑通一次 dispatch 并校验结果。

## 3. 第三方 GPU 成为 Metal 设备的机制(NullMoth 路径,L3)

依据源码审计(Docs/research/02):

```
NVAccel(IOAccelerator 家族)start
  └─ headlessCheck():要求 Intel IOFramebuffer 存在(无头模式前提)
       ├─ 通过 → 设置 MetalPluginName → NVMTLDevice.m 暴露 NVIDIA Metal 设备
       │         (应用拿到 NVIDIA 的 MTLDevice;WindowServer 留在显示 GPU)
       └─ 不通过 → MetalPluginName 保密 → 应用看不到 NVIDIA 设备
```

对本项目的含义:
- **P630 必须以带加速的 Intel 帧缓冲存在**(当前 `-igfxvesa` 强制 VESA,是已知待修项);
- CMP 40HX 无显示输出 → 走 headless 路径,设计上可行(上游源码显式支持);
- 前置链:RM 门禁 → GSP → GPU 初始化 → NVAccel start → MetalPluginName → MTLDevice。

## 4. 当前状态与验证方法

| 项 | 状态 |
|----|------|
| NVIDIA 出现在 `MTLCopyAllDevices()` | ❌ NOT REACHED(L4) |
| 验证脚本 | `swift -e 'import Metal; print(MTLCopyAllDevices().map{$0.name})'` + registryID 对照 ioreg |
| dispatch 结果校验 | 小型 add-kernel,结果回读比对(到达该阶段后提供) |

## 5. 参考

- Metal 官方: https://developer.apple.com/metal/
- GPU 计算: https://developer.apple.com/documentation/metal/performing-calculations-on-a-gpu
- MTLDevice: https://developer.apple.com/documentation/metal/mtldevice
- Compute Pipeline State: https://developer.apple.com/documentation/metal/mtlcomputepipelinestate
- Feature Set Tables: https://developer.apple.com/metal/Metal-Feature-Set-Tables.pdf
