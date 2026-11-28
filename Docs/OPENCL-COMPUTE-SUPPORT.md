# OPENCL-COMPUTE-SUPPORT — OpenCL 计算路径研究(v1.0,2026-11-28)

> 用途:历史参考 + 验证方法。定位:**最不可能先行打通的路径**,但保留判据以便完整验证。

## 1. 现状定位

- Apple 自 macOS 10.14 起弃用 OpenCL(官方文档明确),建议迁移 Metal;macOS 26 中 OpenCL 框架仍存在(兼容层)。
- OpenCL API 存在 ≠ 有能驱动特定 GPU 的 ICD/后端。macOS 的 OpenCL 后端由 Apple 内置实现(绑定 Metal/驱动栈),第三方 GPU 要出现在 `cl_device_id` 列表里,前提与 Metal 相同:驱动完成初始化并注册对应设备。
- NullMoth 当前栈(源码审计)不含 OpenCL 组件——kexts/plugin 清单里没有任何 OpenCL/ICD 相关模块。

## 2. 历史参考价值

旧 NVIDIA macOS 驱动(Kepler 时代,Web 驱动)曾提供完整 OpenCL + Metal 后端——说明"第三方 GPU 在 macOS 上提供计算后端"在架构上可行;但那是 Apple 与 NVIDIA 合作驱动的产物,与本项目的开源移植栈没有继承关系。

## 3. 验证方法(到达该阶段时)

```
clGetPlatformIDs → clGetDeviceIDs(CL_DEVICE_TYPE_GPU)
  → clGetDeviceInfo(CL_DEVICE_NAME / CL_DEVICE_VENDOR)
  → 期望出现 "NVIDIA CMP 40HX"(vendor NVIDIA)
  → clCreateContext + clCreateCommandQueue
  → clEnqueueNDRangeKernel 跑一个向量加法并校验结果
```

## 4. 当前状态与预期

| 项 | 状态 |
|----|------|
| `cl_device_id` 出现 NVIDIA 设备 | ❌ NOT REACHED |
| 预期 | 在 Metal 路径打通之前,OpenCL 路径同样不可达;若 NullMoth 永不提供 CL 后端,则永久不可达 |

## 5. 防误读

1. 系统报告里 OpenCL 框架存在、`clinfo`(如有)能列出平台,都不代表 NVIDIA 设备可用。
2. 核显出现在 OpenCL 设备列表 ≠ CMP 40HX 可用(两者后端相互独立)。

## 6. 参考

- Apple OpenCL(弃用说明): https://developer.apple.com/opencl/
- OpenCL Programming Guide(archive): https://developer.apple.com/library/archive/documentation/Performance/Conceptual/OpenCL_MacProgGuide/
- Khronos OpenCL 规范: https://registry.khronos.org/OpenCL/specs/unified/html/OpenCL_API.html
- OpenCL-Headers: https://github.com/KhronosGroup/OpenCL-Headers
- OpenCL-ICD-Loader: https://github.com/KhronosGroup/OpenCL-ICD-Loader
