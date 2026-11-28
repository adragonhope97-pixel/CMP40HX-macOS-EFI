# GSP-FIRMWARE-LOADING — GSP 固件加载与启动流程研究(v1.0,2026-11-28)

> 对象:open-gpu-kernel-modules **620.70.06** Turing GSP 启动源码(本地 pristine 树实读)+ NVIDIA 官方 GSP 文档。
> 用途:理解 `gsp_tu10x.bin` 从加载到 GSP-RM 就绪的完整链条,为 CMP 40HX(TU106)的初始化研究提供对照。

## 1. GSP 是什么

GPU System Processor:GPU 内部的独立处理器(RISC-V 核心,由 Falcon 微控制器引导),Turing 起默认承载 GPU 初始化与管理(RM 的大部分工作在 GSP 上运行)。官方文档(615.78.08 README 第 43 章)明确:

- **Turing 及之后架构默认启用 GSP**,固件按架构命名:GSP 固件 `gsp_tu10x.bin` 对应 Turing(TU10x 系列,TU106 在内);
- 固件文件随驱动分发,不做修改;
- 可用 `NVreg_EnableGpuFirmware=0` 关闭(旧卡路径),NullMoth 场景不可用(依赖 GSP)。

## 2. 本项目机器上的固件事实

| 项 | 值 | 级别 |
|----|----|------|
| NullMoth 2.6.5 安装的固件目录 | `/Library/NullMoth/nvfw/nvidia/615.78.08/`(含 gsp_tu10x.bin) | L4 |
| 当前上游(v3.1 / 树 87e524ab)固件基线 | **620.70.06**(PROVENANCE.md P7:615.78.08 为旧文档过期表述) | L3 |
| GSP 加载状态 | **NOT REACHED** —— RM 门禁未通过,固件加载未开始 | L4 |

## 3. Turing GSP 启动序列(源码实读,620.70.06)

`kgspBootstrap_TU102` — `src/nvidia/src/kernel/gpu/gsp/arch/turing/kernel_gsp_tu102.c:349`:

```
1  kgspExecuteScrubberIfNeeded_HAL            (按需执行 Scrubber)
2  [NORMAL] FWSEC → FRTS 区建立
     kvbiosExecuteFwsecFrtsCmd_HAL             (VBIOS FWSEC 命令)
3  kflcnResetIntoRiscv_HAL                     (Falcon 复位进 RISC-V)
4  kgspProgramLibosBootArgsAddr_HAL            (init args 写入 mailbox 寄存器)
5  kgspExecuteBooterLoad_HAL          (:387)   (Booter 微码加载)
6  写 NV_PFALCON_FALCON_OS = appVersion        (FALCON_OS 编程)
7  kflcnIsRiscvActive_HAL 校验
     → 失败: "Failed to boot GSP" → NV_ERR_NOT_READY
8  GspStatusQueueInit                 (:420 → message_queue_cpu.c:342)
                                              (状态队列/消息队列链接)
9  kgspSendInitRpcs                   (:424 → kernel_gsp.c:6371)
                                              (发送 GSP_INIT:系统信息入,静态信息出)
10 "GSP FW RM ready."
```

关键数据结构:`kgspPopulateWprMeta_TU102`(同文件 :558)构造 WPR(Write-Protected Region)元数据,决定固件镜像在显存中的布局;Booter 微码(`kernel_gsp_booter_tu102.c`)负责把 GSP-RM 主镜像搬入 WPR 并跳转。

## 4. 与本项目阻断点的关系

```
RM 准入检查(osapi.c:3221)  ← 当前阻断点(0xF, GPU_IS_LOST)
        ↓ 未到达
rm_init_private_state
        ↓ 未到达
kgspBootstrap_TU102(GSP 启动)  ← 本文档描述的链条,全部 NOT REACHED
        ↓ 未到达
GSP_INIT RPC → GSP-RM 就绪 → GPU 初始化
```

注意:即使宿主侧放行,GSP 固件内部是否校验设备身份,官方文档未记载——这是补丁路径的剩余未知项,但不改变"先过门禁"的前提。

## 5. 验证标准(到达 GSP 阶段时的判据)

| 判据 | 来源 |
|------|------|
| `kgspExecuteBooterLoad_HAL` 返回 NV_OK | 内核日志 |
| "GSP ucode loaded and RISCV started." | 内核日志 |
| "GSP FW RM ready." | 内核日志 |
| NullMoth 侧:`nvrm-boot-hold` 状态从 "go(2) failed" 变为 "up" | ioreg |

## 6. 参考

- 官方 GSP 文档: https://download.nvidia.com/XFree86/Linux-x86_64/615.78.08/README/gsp.html
- Turing GSP 启动: https://github.com/NVIDIA/open-gpu-kernel-modules/blob/615.78.08/src/nvidia/src/kernel/gpu/gsp/arch/turing/kernel_gsp_tu102.c
- Turing Falcon 启动: https://github.com/NVIDIA/open-gpu-kernel-modules/blob/615.78.08/src/nvidia/src/kernel/gpu/gsp/arch/turing/kernel_gsp_falcon_tu102.c
- 固件布局/提取(nouveau 侧): https://github.com/NVIDIA/open-gpu-kernel-modules/blob/main/nouveau/extract-firmware-nouveau.txt
