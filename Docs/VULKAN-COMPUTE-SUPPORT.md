# VULKAN-COMPUTE-SUPPORT — Vulkan 计算路径研究(v1.0,2026-11-28)

> 用途:厘清 macOS 上 Vulkan 的两条实现路径,以及 CMP 40HX 的 Vulkan 计算验证方法。
> 关键区分:**MoltenVK(Vulkan→Metal 转换层)≠ NVIDIA 原生 Vulkan 驱动**。

## 1. macOS 上 Vulkan 的两条路径

| 路径 | 本质 | 设备来源 | 对 CMP 40HX 的意义 |
|------|------|----------|--------------------|
| MoltenVK(Khronos) | Vulkan API → Metal API 转换 | 跟随 Metal 的 MTLDevice | **Metal 看不到 NVIDIA = MoltenVK 也看不到**;核显能跑 MoltenVK 不代表 CMP 40HX 能跑 |
| NullMoth NVK | Mesa NVK + metal2vulkan 翻译器(源码树内 `nvk/`、`translator/`) | 经 NullMoth 自己的 RM/NVK 栈直接驱动 NVIDIA | CUDA 类原生路径;依赖同一套 RM/GSP 初始化链 |

结论:**两条路径都汇聚到同一个前置条件——GPU 初始化成功**。MoltenVK 不会绕过驱动缺口,NVK 不会绕过 RM 门禁。

## 2. Vulkan 计算的关键接口(验证清单)

```
vkCreateInstance → vkEnumeratePhysicalDevices
  → vkGetPhysicalDeviceProperties  (看 deviceID 是否 0x1F0B / vendorID 0x10DE)
  → vkGetPhysicalDeviceFeatures
  → vkCreateComputePipelines → vkAllocateMemory → vkQueueSubmit
  → vkCmdDispatch                    (实际执行并校验结果)
```

规范依据:Khronos Vulkan Specification(compute shader / pipelines / memory model 章节)。

## 3. 当前状态

| 项 | 状态 |
|----|------|
| `VkPhysicalDevice` 出现 10DE:1F0B | ❌ NOT REACHED |
| MoltenVK 枚举(跟随 Metal) | ❌ 无 NVIDIA MTLDevice,预期同样看不到 |
| NullMoth NVK 路径 | 依赖 RM/GSP 链,NOT REACHED |

## 4. 防误读

1. "MoltenVK 能在 Intel Mac 上跑" 只证明转换层工作,**不证明任何特定 GPU 被原生驱动**(Khronos 官方 Portability 说明)。
2. Vulkan SDK(LunarG)在 macOS 上可用 ≠ 本机枚举出 NVIDIA 设备。
3. Vulkan Compute 能否用于 CMP 40HX,必须以 `vkGetPhysicalDeviceProperties` 的 deviceID 实测为准。

## 5. 参考

- Vulkan 规范: https://docs.vulkan.org/spec/latest/
- Compute Pipeline: https://docs.vulkan.org/spec/latest/chapters/pipelines.html
- MoltenVK: https://github.com/KhronosGroup/MoltenVK
- MoltenVK User Guide: https://github.com/KhronosGroup/MoltenVK/blob/main/Docs/MoltenVK_Runtime_UserGuide.md
- Vulkan Portability: https://www.vulkan.org/porting
- Vulkan-Samples: https://github.com/KhronosGroup/Vulkan-Samples
