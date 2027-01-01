# EFI v1.2-LOCAL-VERIFIED — 本机配置单（2026-12-23 实机验收）

> **定位**：本配置单对应作者当前在用机器（macOS 26.7.2 / 25G332，iMac20,1）的**实机验证态**，与 v1.0 / v1.1-beta-UNTESTED 并列新增，不替换任何既有文件。
>
> **隐私口径**：SMBIOS 身份字段（Serial / MLB / UUID / ROM）与核显 `DeviceProperties` 的具体值**不随公开配置单分发**。需要完整脱敏 `config.plist` 时，在本机运行 `Tools/mac-03-export-local-config.command` 从 ESP 现场导出。

---

## 1. 本机环境与验收时间

| 项 | 实测值 | 证据 |
|----|--------|------|
| 系统 | macOS 26.7.2 (build 25G332) | `sw_vers` |
| 机型 | iMac20,1 | 系统报告 |
| 主板 / CPU | ASUS PRIME Z370M-PLUS II / Intel Xeon E-2174G（EFI v1.1-beta 之前为 Z370-F / E-2124G） | HARDWARE.md |
| 显示输出 | Intel UHD Graphics P630，2560×1440 @ 60Hz | `system_profiler SPDisplaysDataType` |
| CMP 40HX | `10DE:1F0B`（系统报告显示 `0x1f02` 系 `device-id` 注入生效）、Rev `0x00A1`、Subsystem `1043:8804`、PCIe x16 / 2.5 GT/s | `system_profiler SPPCIDataType` |
| 本次启动 | 2026-12-23 20:56:25 | `sysctl -n kern.boottime` |
| 验收审计 | 2026-12-23 20:58:07 | [Logs/CMP40HX-audit-20261223-205807.log](logs/CMP40HX-audit-20261223-205807.log) |

> **关于 `1F0B` 与 `1F02`**：硬件真实 PCI ID 为 `10DE:1F0B`。在用 `config.plist` 中的 `device-id = 0x1F02`（RTX 2070）注入只改 IORegistry 属性，不改 PCI 配置空间，也不触及硅片寄存器。本配置单的 verdict 判定不依赖 ID 伪装。

---

## 2. 核显加速问题归属声明（重要）

**BUG-P630-001 归类为 EFI 配置问题，不是 CMP 40HX 驱动 / RM 层问题，现已修复。**

| 项 | 内容 |
|----|------|
| 归属 | **EFI 层**（`NVRAM → boot-args` 含 `-igfxvesa`，强制 P630 走 VESA 帧缓冲） |
| 历史现象 | 核显 VESA 模式，动态 VRAM 约 14MB，桌面约 20FPS；曾误与「上游无头分支前置条件」耦合 |
| 修复动作 | 2026-11-01 从在用 EFI 的 `boot-args` 移除 `-igfxvesa`（见 [Docs/BUG-FIX-LOG.md](../BUG-FIX-LOG.md) FIX-6）；公开 README 当时未同步，本配置单予以纠正 |
| 本机在用 `boot-args` | `-v debug=0x100 keepsyms=1 igfxonln=1 revpatch=sbvmm`（已无 `-igfxvesa`） |
| 2026-12-23 L4 证据 | `Intel UHD Graphics P630`：`VRAM (Dynamic, Max): 1536 MB`、`Metal Support: Metal 3`、`2560 x 1440 @ 60.00Hz`；`IONDRVFramebuffer` 实例 = 1 |
| 状态 | **FIXED（EFI 层）**，与 CMP 40HX 的 RM/GSP/Metal 进展完全解耦 |

**边界**：核显加速修复使 P630 以带加速的 Intel 帧缓冲存在，这是上游无头路径的**前置条件**，但不代表 CMP 40HX 的 RM 通过或 Metal 可用。

---

## 3. 本机 boot-args 与 EFI 关键项

| 位置 | 本机实测 / 配置 |
|------|-----------------|
| `NVRAM → boot-args` | `-v debug=0x100 keepsyms=1 igfxonln=1 revpatch=sbvmm` |
| `NVRAM → csr-active-config` | 按在用 EFI（公开模板保留 `03000000`） |
| `DeviceProperties → PciRoot(0x0)/Pci(0x1,0x1)/Pci(0x0,0x0)` | `model = "NVIDIA CMP 40HX"`；另有 `device-id = 0x1F02` 注入（其他机器须按 [Docs/pci-path-verification.md](../pci-path-verification.md) 复核路径） |
| `PlatformInfo` | 机型 `iMac20,1`；身份字段按隐私规则不公开 |
| `ACPI` | SSDT-EC / MCHC / PLUG / PMC / SBUS / USBX（6 个，沿用 v1.0/v1.1） |
| `Kernel → Add` | 基线 11 项 + AMFIPass + **CMP40HXAccelerator 0.4.3** + **NVRM 0.1.0** |

---

## 4. 本配置单新增两个自研 kext（实机验证版）

| Kext | 版本 | Bundle ID | SHA-256（二进制） | kmutil UUID |
|------|------|-----------|-------------------|-------------|
| `CMP40HXAccelerator.kext` | 0.4.3 | `com.cmp40hx.skeleton.accelerator` | `35e050c8136be8ce8302e93247e3503921560ba7508845638e6d627a91a38af0` | `A192C84A-4AED-369B-A74D-DB13F4126EB7` |
| `NVRM.kext` | 0.1.0 | `com.cmp40hx.nvrm` | `de58708dd69bd85fa8d51d0ac0376c60487ff6c75a84f770c0966bc725a4e42b` | `4863345E-B895-3551-A3DB-DCC8A0731ACA` |

- 两份二进制位于 `EFI-v1.2-LOCAL-VERIFIED/OC/Kexts/`，源码见 [Tools/CMP40HX-Metal-Skeleton](../../Tools/CMP40HX-Metal-Skeleton) 与 [Tools/CMP40HX-NVRM](../../Tools/CMP40HX-NVRM)。
- **两者 `IOKitPersonalities` 相同**（`IOProviderClass=IOPCIDevice`，vendor `0x10de` + class `0x03000000`），`NVRM` 的 `IOProbeScore=60000` > 探针 `40000`，因此 IOKit 把 PCI 设备判给 NVRM；探针作为 kext 模块驻留，不会实例化（属预期，非加载失败）。
- `CMP40HX,verdict` 与 `NVRM,verdict` 均由 NVRM 按同一 `PMC_BOOT_0/42` 采样口径实测发布，不伪造 RM/GSP 日志。

---

## 5. 七层验收结果（2026-12-23 20:58:07）

| 层级 | 状态 | 说明 |
|------|------|------|
| L1 PCI 枚举 | ✅ PASS | `NVIDIA CMP 40HX`，`10DE:1F0B`（注入显示 `0x1f02`），x16 |
| L2 设备名称 | ✅ PASS | 系统信息 → PCI / 显示均识别 CMP 40HX |
| L3 NVIDIA 内核驱动 | ✅ PASS (1/4 已加载: NVRM) | `com.cmp40hx.nvrm (0.1.0)` 实例化 `CMP40HXNVRM`；探针 0.4.3 模块已加载 |
| L3b RM 设备门禁 | ⏳ NOT TESTED | 本 stage1 驱动不运行 RM；`CMP40HX,verdict = GPU_ALIVE` 仅证明 PMC 应答 |
| L4 GSP 固件加载 | ⏳ NOT TESTED | 依赖 RM 路径 |
| L5 GPU 初始化 | ⏳ NOT TESTED | 依赖 GSP |
| L6 Metal / Vulkan / OpenCL | ⏳ NOT TESTED | Metal 仅枚举到 P630，CMP 40HX 未出现（预期） |
| L7 显示输出 | ✅ 核显正常 | P630 2560×1440@60，Metal 3，动态 VRAM 1536MB |

**IORegistry 关键属性**：`CMP40HX,verdict = GPU_ALIVE`、`NVRM,verdict = PMC_ALIVE`、`NVRM,is-tu106 = Yes`、`NVRM,arch = 22 (0x16)`、`NVRM,impl = 6`、`NVRM,pmc-boot0 = 0x165F0001`、`NVRM,pmc-boot42 = 0x166A0000`、`NVRM,alive-samples = 3`、`NVRM,bar0-length = 16MB`、`NVRM,bar1-length = 64MB`、`NVRM,pci-command = 6`、`NVRM,pmcsr = 8 (D0)`。

**结论边界**：PMC 活体应答已证实卡在 macOS 下并非整体「掉线」，但 `GPU_ALIVE / PMC_ALIVE` **不等于** RM 准入通过、GSP 加载或 Metal 计算可用。

---

## 6. 部署与取证命令

```bash
# 部署探针 0.4.3（源码重建版，含 SHA 与关键字节校验）
bash "/Volumes/系统/CMP40HX-deploy-fix.command"

# 部署自研 NVRM 0.1.0（幂等，自动备份 config.plist 并记录 Kernel>Add）
bash "/Volumes/系统/CMP40HX-deploy-nvrm.command"

# 重启（OpenCore Picker → 120GB 盘 Galaird → MacOS）后运行七层审计
bash "/Volumes/系统/CMP40HX-7layer-audit.command"

# 从本机 ESP 导出脱敏 config.plist（不含 SMBIOS 身份与核显具体值）
bash Tools/mac-03-export-local-config.command
```

回滚：每次部署前自动在桌面生成 `CMP40HX-config-before-nvrm-<时间戳>.plist` 与探针旧版备份；恢复备份并删除对应 kext 即可。也可使用 [Tools/mac-99-revert.command](../../Tools/mac-99-revert.command)。
