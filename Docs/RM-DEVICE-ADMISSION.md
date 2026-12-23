# RM-DEVICE-ADMISSION — NVIDIA Resource Manager 设备准入检查机制研究(v1.0,2026-11-28)

> 对象:NVIDIA open-gpu-kernel-modules **620.70.06**(本地 pristine 树逐行核验)+ NullMoth NVRM 包装层。
> 方法:源码实读(标注文件:行号)+ 目标机日志(L4)交叉验证。
> 结论分级:L1 静态分析 / L2 自动化测试 / L3 源码级可复现 / L4 目标机实测。

## 1. 一句话结论

**RM 的设备准入检查不是"设备 ID 表",而是活体检查**:映射 BAR0 首页 → 读 `PMC_BOOT_0/1/42` 硅片寄存器 → 全 0xFFFFFFFF 即判 GPU_IS_LOST(0xF)并放弃。只要卡应答寄存器读,TU106 的 HAL 存在,门禁必过。**2026-12-23 22:14 实机已坐实全 F 的机制(H7):内存解码未开时 BAR0 读即返回全 F,恢复解码后 PMC 立即复活**(见 [16 号计划](research/16-RM-GATE-3B-PLAN.md) §9)。

## 2. 门禁函数完整语义(620.70.06,L3)

`rm_is_supported_device` — `src/nvidia/arch/nvalloc/unix/src/osapi.c:3221`:

```
① osMapKernelSpace(BAR0 首页, uncached)
② 读 NV_PMC_BOOT_0 / NV_PMC_BOOT_1 / NV_PMC_BOOT_42
③ BOOT_0 == 0xFFFFFFFF && BOOT_42 == 0xFFFFFFFF
      → nv_printf "fallen off the bus and is not responding to commands"
      → return NV_ERR_GPU_IS_LOST                    ← 0x0000000F
④ rm_is_legacy_arch(BOOT_0, BOOT_42)
      → 旧架构 → return NV_ERR_NOT_SUPPORTED         ← 0x00000056
⑤ halmgrGetHalForGpu(pHalMgr, BOOT_0, BOOT_42, &halPublicID)
      → 无 HAL → "does not include the required GSP" → 拒绝
⑥ 有 HAL → NV_OK("this chip has a HAL and a GSP")
```

错误码原文(`src/common/sdk/nvidia/inc/nvstatuscodes.h`,620.70.06):

```
NV_STATUS_CODE(NV_ERR_GPU_IS_LOST,  0x0000000F, "GPU lost from the bus")
NV_STATUS_CODE(NV_ERR_NOT_SUPPORTED, 0x00000056, "Call not supported")
```

## 3. 与 L4 实机日志的逐行对应(L4,2026-11-01 首次安装)

```
os_map_kernel_space start=0xf6000000   ← 门禁函数①(NullMoth 的 os 层日志)
NVRM: GPU 0000:02:00.0 (10de:1f0b) has fallen off the bus
                                       ← 门禁函数③的 nv_printf
rm_is_supported_device -> 0xf          ← NullMoth 包装层(NVRM.cpp:1929)对 0xF 的翻译
auto-go: go(2) -> 0xe00002c7           ← 优雅降级,卡保持原样
```

**"fallen off the bus" 与 "-> 0xf" 出自同一函数同一代码路径**——两阶段认知修正的最终证据。

## 4. 认知演进(两阶段)

| 阶段 | 解释 | 状态 |
|------|------|------|
| 一 | 0xF = R615 支持表不含 CMP SKU,按 PCI ID 拒绝;DeviceProperties spoof 可绕 | ❌ 已证伪(L4:spoof 后 IORegistry 生效,RM 仍拒;且源码无 PCI-ID 表) |
| 二 | 0xF = NV_ERR_GPU_IS_LOST;活体检查;卡不应答寄存器读 | ✅ 源码逐行核验 + L4 吻合 |

## 5. 两张表的区别(常见误读来源)

| 表 | 位置 | 作用 | 1F0B |
|----|------|------|------|
| installer SUPPORTED_IDS(251 ID,源自 620.70.06) | package/install.sh | 安装时决定"装不装" | 不在表内,但 `device >= 0x1E00` 回退放行 |
| NVIDIA 官方 supportedchips | NVIDIA 文档站 | 纯查询参考 | 列出 "NVIDIA CMP 40HX 1F0B" |
| RM 运行时门禁 | osapi.c:3221(无表) | 运行时活体+HAL 检查 | 与 ID 无关,只看寄存器 |

## 6. 当前系统层面的新变量(2026-11-28,L4)

NullMoth 四件套(NVRM/NVAccel/NVRMFB/NVRMAGDC)在 11-28 起 kernelmanagerd 报:

```
error: tried to insert an invalid codeful kernel extension in the
restricted lookup table: Kext com.nullmoth.NVRM v2.6.5 ...
```

四件全部被拒 → personality 不注册 → NVRM/NVAccel/NVRMFB 不再匹配加载;仅 NVRMAGDC(无硬件匹配需求)仍加载。**此拦截发生在 RM 门禁之前**(驱动代码根本没运行)。11-21 同一批 kext 尚可正常加载,期间系统出现过 RSR graft(os.dmgs1/app.dmgs1)与 MacSoftwareUpdate 载荷暂存——具体触发源待查(v1.2 取证:H 节签名对照 + dmesg)。

## 7. 验证路径与状态

| 步骤 | 工具 | 状态 |
|------|------|------|
| 卡是否应答 PMC 寄存器读(绕过 RM) | 自研探针 0.4.3 + 自研 `NVRM.kext 0.1.0` | ✅ **L4 已证实**：2026-12-23 `PMC_BOOT_0=0x165F0001`、`PMC_BOOT_42=0x166A0000`、`PMC_ALIVE` / `GPU_ALIVE`、`is-tu106 = true` |
| 显示寄存器读是否杀卡(H9 / 21.5 假设) | 自研 `NVRM.kext v0.2.0` `-cmpprobedisp` | ❌ **已证伪（2026-12-23 21:55）**：`disp-reg-value = 0xbadf1301`，PMC 前后不变，`disp-read-kills-card = No`；见 [16 号计划](research/16-RM-GATE-3B-PLAN.md) §8 |
| 门禁读 PMC 时内存解码是否关闭(H7) | 自研 `NVRM.kext v0.3.0` `-cmpprobedecode` + `Tools/CMP40HX-disp-test.command` | ✅ **L4 实机确认（2026-12-23 22:14）**：`cmd 0x6→0x4` 时 `PMC_BOOT_0/42 = 0xFFFFFFFF/0xFFFFFFFF`，恢复 `cmd=0x6` 后 `0x165F0001 / 0x166A0000`，`NVRM,decode-off-explains-allF = Yes`；见 [16 号计划](research/16-RM-GATE-3B-PLAN.md) §9 |
| headless 0302 跳过门禁前显示读 | 自研 NVRM 补丁 `0001-headless-3d-skip-raster`(已入源码树) | 未构建；上游 v3.1 无同类修复 |
| 门禁前 PMC 取证 | 同上补丁(`nvrmLogPmcRegisters`) | 未构建；自研 NVRM 已独立实现 PMC 活体取证 |

## 8. 参考

- osapi.c(620.70.06): https://github.com/NVIDIA/open-gpu-kernel-modules/blob/620.70.06/src/nvidia/arch/nvalloc/unix/src/osapi.c
- nvstatuscodes.h(620.70.06): https://github.com/NVIDIA/open-gpu-kernel-modules/blob/620.70.06/src/common/sdk/nvidia/inc/nvstatuscodes.h
- NullMoth 包装层:kexts/NVRM/NVRM.cpp:1927-1933(源码树 87e524ab)
- 本项目日志:Docs/RESEARCH-LOG-NVRM-GATE.md · Docs/INSTALL-LOG.md
