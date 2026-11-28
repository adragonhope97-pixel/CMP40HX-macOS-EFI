# GPU-COMPUTE-VALIDATION — 端到端验证总表(v1.0,2026-11-28)

> 目标分解:把"CMP 40HX 成为 macOS 计算卡"拆成可逐级验证的九层,每层给出成功标准、本机当前状态(L 级)与验证手段。
> 铁律:**Metal / Vulkan / OpenCL 是三条不同的 API 路径,不是 RM 初始化成功后自动获得的功能**。
> 研究顺序:**RM 准入 → MMIO → GSP → HAL → GPU 初始化 → 计算后端**。

## 1. 九层验证表(本机实测状态)

| # | 验证层 | 成功标准 | 本机状态 | 级别 | 验证手段 |
|---|--------|----------|----------|------|----------|
| 1 | PCIe | 系统识别 10DE:1F0B,链路 Up | ✅ 枚举/命名/Gen1×4 | L4 | ioreg / system_profiler |
| 2 | MMIO | GPU 寄存器有效响应(非全 F) | ⏳ **探针 v0.3.1 已部署,待内核加载** | — | 探针 `CMP40HX,verdict` |
| 3 | RM | rm_is_supported_device 返回 NV_OK;go(1) PASS 1 | ❌ 0xF = GPU_IS_LOST(11-01);11-28 起驱动本体未加载(见第 3 节) | L4 | 内核日志 |
| 4 | GSP | Booter→RISC-V 启动,GSP_INIT RPC 完成 | ⏳ NOT REACHED | — | "GSP FW RM ready." 日志 |
| 5 | HAL | TU106(ARCH 0x16/IMPL 6)匹配 HAL | ✅(源码确认 620.70.06 含 TU106 HAL)| L3 | halmgrGetHalForGpu 源码 |
| 6 | GPU 初始化 | 引擎/通道/显存管理就绪 | ⏳ NOT REACHED | — | go(2) Success |
| 7 | Metal | `MTLCopyAllDevices()` 含 NVIDIA 设备 | ⏳ NOT REACHED | — | swift 一行脚本 + registryID 对照 |
| 8 | Vulkan | `VkPhysicalDevice` 含 10DE:1F0B | ⏳ NOT REACHED | — | vkEnumeratePhysicalDevices |
| 9 | OpenCL | `cl_device_id` 含 NVIDIA 设备 | ⏳ NOT REACHED | — | clGetDeviceIDs |
| 10 | Compute | 实际 dispatch 并校验结果 | ⏳ NOT REACHED | — | add-kernel 结果回读 |

## 2. 当前三个真实阻断点(按优先级)

1. **MMIO 活性未知**(第 2 层):卡在 macOS 下是否响应寄存器读,是全链条的地基。
   工具:自研探针 kext(绕过 RM 直读 PMC_BOOT_0/1/42,12 秒轮询,verdict 写 ioreg)。部署二进制 v0.3.1;泛化版源码 v0.4.0(任意 NVIDIA 显示类设备,为换卡准备)已就绪待构建。
   当前状态:OC 注入 Success,内核未加载——加载原因待查(v1.2 取证中)。
2. **驱动本体未加载**(第 3 层前置):kernelmanagerd 以 "invalid codeful kernel extension" 拒绝 NullMoth 四件套进入 restricted lookup table(11-28 起;11-21 前正常)。发生在 RM 门禁之前,与 GPU 无关,是 macOS 侧代码签名策略问题(11-21→11-28 之间系统出现 RSR graft 与更新载荷,触发源待查)。
3. **门禁前显示寄存器读风险**(F9 假设,L3 未验证):NullMoth 旧版在准入检查前读显示光栅寄存器,0302 无显示引擎卡可能因此掉线 → 自研补丁 `0001-headless-3d-skip-raster`(class 0302 跳过 + 门禁前 PMC 取证),待构建。

## 3. 层间关系(防混同)

```
第 2 层 MMIO ──决定──→ 第 3 层 RM ──放行──→ 第 4 层 GSP ──就绪──→ 第 6 层 GPU 初始化
                                                      (第 5 层 HAL 在门禁后半段静态匹配)
第 6 层就绪 ──分别独立──→ 第 7 层 Metal / 第 8 层 Vulkan(NVK 或 MoltenVK)/ 第 9 层 OpenCL
```

- 第 7/8/9 层互相独立,**任何一层的 API 存在都不证明其他层可用**;
- MoltenVK 跟随 Metal 设备,不构成独立证据;
- 第 10 层(实际计算)是唯一终点判据:跑一个 kernel、回读结果、数值正确。

## 4. 里程碑与当前进度

| 里程碑 | 日期 | 结果 |
|--------|------|------|
| PCI 枚举 + 设备命名 | 2026-10-31 | ✅ |
| NullMoth 2.6.5 安装 + 四件套加载 | 2026-11-01 | ✅(当时) |
| RM 门禁 0xF(活体检查定性) | 2026-11-01 → 11-28 源码定性 | ✅ 定性完成 |
| 设备 ID spoof 证伪 | 2026-11-01 | ✅ 教训入库 |
| 探针 v0.2 OC 注入 Invalid Parameter | 2026-11-21 | ✅ 根因(缺 `_kmod_info` 符号) |
| 探针 v0.3.1 构建部署 + OC 注入 Success | 2026-11-28 | ✅ |
| 探针 v0.4.0 泛化源码(换卡适配)+ RM 补丁 118 项审查 | 2026-11-28 | ✅ |
| 探针内核加载 → verdict | 待定 | ⏳ v1.2 取证中 |
| NullMoth 签名拒绝根因 | 待定 | ⏳ v1.2 取证中 |
| 补丁版 NVRM 构建 | 待定 | ⏳ 等 verdict |

## 5. 证据索引

- 实机日志:Docs/INSTALL-LOG.md · Docs/RESEARCH-LOG-NVRM-GATE.md
- 源码定性:Docs/RM-DEVICE-ADMISSION.md(逐行核验)
- GSP 链条:Docs/GSP-FIRMWARE-LOADING.md · 生命周期:Docs/GPU-INITIALIZATION.md
- API 三路径:Docs/METAL-COMPUTE-SUPPORT.md · VULKAN-COMPUTE-SUPPORT.md · OPENCL-COMPUTE-SUPPORT.md
