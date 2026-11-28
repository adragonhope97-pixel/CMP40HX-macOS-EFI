# GPU-INITIALIZATION — RM 生命周期与 GPU 初始化研究(v1.0,2026-11-28)

> 对象:open-gpu-kernel-modules **620.70.06**(`src/nvidia/src/kernel/gpu/gpu.c` 本地实读)+ NullMoth 移植层(NVRM.cpp)。
> 用途:把 NullMoth 的 go(pass) 序列与上游 RM 的 OBJGPU 生命周期对齐,明确 CMP 40HX 卡在哪一环。

## 1. 上游 RM 的 GPU 对象生命周期

`src/nvidia/src/kernel/gpu/gpu.c`(620.70.06 实读行号):

| 阶段 | 函数 | 行号 | 内容 |
|------|------|------|------|
| 预初始化 | `gpuStatePreInit_IMPL` | :2182 | OBJGPU 基础状态;:2193 调 `gpuInitBranding`(品牌/命名) |
| 初始化 | `gpuStateInit_IMPL` | :2385 | 子对象创建、HAL 绑定、资源管理器挂接 |
| 加载 | `gpuStateLoad_IMPL` | :2616 | 引擎加载、GSP 启动触发 |

HAL 选择不由 PCI ID 决定,而由硅片身份决定:`halmgrGetHalForGpu(pHalMgr, pmc_boot_0, pmc_boot_42, ...)`(见 RM-DEVICE-ADMISSION.md 第 2 节)从 PMC 寄存器解码 ARCH/IMPL,TU106 = ARCH 0x16 / IMPL 6,620.70.06 内含对应 HAL(合理推断 + 源码表:L3)。

## 2. NullMoth 移植层的 go(pass) 序列(源码树 87e524ab,NVRM.cpp 实读)

```
go(1):
  rm_init_rm()                          → "rm_init_rm OK"          (L4 已见 ✅)
  rm_init_event_locks(ctl / gpu)
  registry: RmMsg / ResmanDebugLevel / RmGspTimeoutClassification
  PreserveVideoMemoryAllocations=1
  nvrmLogPmcRegisters(nv)               ← 我们的补丁新增(门禁前 PMC 取证)
  rm_is_supported_device(NULL, nv)      ← 阻断点(0xF)             (L4 ❌)
  rm_init_private_state
  rm_set_rm_firmware_requested          → "PASS 1 REACHED ... GSP firmware requested"
go(2):
  setMemoryEnable + setBusMasterEnable
  MSI 检查(无 MSI 源则拒绝)
  中断源注册 → GSP 固件加载(kgspBootstrap)→ 引擎初始化
auto-go: 系统自动执行 go(2),失败则释放 boot hold(优雅降级)
```

## 3. L4 实机轨迹与生命周期对照(2026-11-01)

| 生命周期阶段 | 实机状态 | 证据 |
|--------------|----------|------|
| rm_init_rm | ✅ OK | 内核日志 |
| 门禁(PMC 活体检查) | ❌ 0xF GPU_IS_LOST | 内核日志 + osapi.c 源码逐行对应 |
| rm_init_private_state | NOT REACHED | — |
| GSP 固件请求/加载 | NOT REACHED | — |
| gpuStateInit(引擎级) | NOT REACHED | — |
| 计算后端(Metal/Vulkan/OpenCL) | NOT REACHED | — |

## 4. 研究结论

1. **阻断点在生命周期最前端**:不是 GSP、不是 HAL、不是引擎初始化,而是"卡应不应答寄存器读"。
2. 两个待验假设:
   - F9:NullMoth 旧版(2.6.5)在门禁前读显示寄存器(0x616330 等),无显示引擎的 0302 卡可能因此掉线 → 自研补丁跳过(见 RM-DEVICE-ADMISSION.md 第 7 节);
   - 卡侧原因:PCIe Gen1 ×4 / 供电 / VBIOS 行为 → 探针 verdict = GPU_NOT_RESPONDING 时转入硬件链路排查。
3. 一旦门禁通过,上游生命周期与 HAL 均为开源可查、可对照的确定路径——不确定性集中在门禁之前。

## 5. 参考

- gpu.c(620.70.06): https://github.com/NVIDIA/open-gpu-kernel-modules/blob/615.78.08/src/nvidia/src/kernel/gpu/gpu.c
- RM 核心: https://github.com/NVIDIA/open-gpu-kernel-modules/tree/615.78.08/src/nvidia/src/kernel
- HAL 架构: https://github.com/NVIDIA/open-gpu-kernel-modules/tree/615.78.08/src/nvidia/arch/nvalloc
