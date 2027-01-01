# EFI v2.0 — RM 门禁与 GSP 正式解完（2026-12-25 实机验收）

> **状态：✅ 正式版（v2.0）。** 本版本为 2026-12-25 16:42 实机通过真实 RM 设备门禁与 GSP-RM 启动的那一版 EFI（L6 三件套部署之前的稳定树），**正式宣告 RM 门禁（`rm_is_supported_device`）与 GSP 固件加载／GPU 初始化全部解完**。
> 本目录与 v1.0 / v1.1-beta / v1.2 并列新增，不替换历史版本文件。

## 1. 正式结论（L4 / L5）

| 里程碑 | 结论 | 实机证据（2026-12-25 16:42，macOS 26.7.2 / iMac20,1） |
|---|---|---|
| **RM 设备门禁（3b）正式解完** | ✅ NV_OK | `nvrm-diag-gate-status = 0`、`nvrm-diag-decode-fixed = Yes`、`nvrm-diag-pmc0 = 375390369`、`nvrm-diag-pmc42 = 376049664`；H7 解码修复在真实 RM 生效 |
| **GSP 固件加载（L4）正式解完** | ✅ PASS | `nvrm-diag-stage = pass2-ok`（`rm_init_adapter()` 成功，GSP-RM 启动）、`nvrm-autogo = up`、无 Kernel NX fault / 无 panic |
| **GPU 初始化（L5）正式解完** | ✅ PASS | `NVRMDisplay` nub 已 registered / matched / active；`system_profiler` 读到 `VRAM (Total): 8 GB` |
| 显示输出（L7） | ✅ 正常 | 核显 P630 负责显示，2560×1440 @ 60Hz（CMP 40HX 无物理输出接口） |
| **Metal / Vulkan / OpenCL（L6 计算）** | ❌ **NOT TESTED，未包含** | 本版本不含 L6 辅助 kext 与用户态；Metal 仅枚举到 Intel UHD Graphics 630 |

原始实机输出见 [Logs/CMP40HX-audit-20261225-164256.log](logs/CMP40HX-audit-20261225-164256.log)（该日志记录于审计脚本接入 `pass2-ok`→L4 PASS 判定之前，故表内仍印 NOT TESTED；以 `nvrm-diag-stage = pass2-ok` / `NVRMDisplay` / `VRAM 8 GB` 原始证据为准）。完整排障与根因链见 [Docs/research/16-RM-GATE-3B-PLAN.md](../research/16-RM-GATE-3B-PLAN.md) §10.8。

## 2. 与 v1.2 的差异

| 项 | v1.2-LOCAL-VERIFIED | **v2.0（本版本）** |
|---|---|---|
| 定位 | stage1：`GPU_ALIVE` / `PMC_ALIVE`，自研 NVRM 0.4.0 | **真实 GSP-RM 栈：RM 门禁 NV_OK + GSP `pass2-ok` + `NVRMDisplay`** |
| `NVRM.kext` | `com.cmp40hx.nvrm`（自研 v0.4.0，`51d49fa9…`） | **`com.cmp40hx.nvrm7`（上游 620.70.06 + 补丁链 0001–0005，`e2c7a02f…`）** |
| `IOProbeScore` | 40000（探针） | **60000**（压过自研探针 40000，由真实 RM 接管 PCI 设备） |
| GSP 固件 | 未启用 | **依赖 `/Library/NullMoth/nvfw/nvidia/620.70.06/` 同版本固件**（见 §4） |
| `Kernel>Add` | 10 项 | 10 项（条目不变，NVRM 换为真实 RM） |
| `boot-args` | `-v debug=0x100 keepsyms=1 igfxonln=1 revpatch=sbvmm` | 相同（无实验开关） |
| OpenCore Debug Target | 3 | 3 |

## 3. 关键 SHA-256

| 文件 | SHA-256 |
|---|---|
| `OC/Kexts/NVRM.kext/Contents/MacOS/NVRM` | `e2c7a02f224a3949a2a920b922499e19a5250484a8ede9d66f290df341519b32` |
| `OC/Kexts/CMP40HXAccelerator.kext/Contents/MacOS/CMP40HXAccelerator` | `35e050c8136be8ce8302e93247e3503921560ba7508845638e6d627a91a38af0` |
| `OC/OpenCore.efi` | `9ef21f9d846a992c030fa5858736a6d9efa70a3b4ad88b8d747338bb457b14d4` |
| `OC/config.plist`（脱敏版） | `dcc829f717c074c892fb12c66d28ce782f4312080f02333bcfe97867a05b553f` |

完整 116 项清单：[Checksums/CMP40HX-v2.0-20261225-files.sha256](checksums/CMP40HX-v2.0-20261225-files.sha256)。打包下载：[EFI-v2.0-RM-GSP-VERIFIED.zip](EFI-v2.0-RM-GSP-VERIFIED.zip)。

## 4. 安装依赖（重要）

`NVRM.kext` 必须与 **620.70.06 同版本 GSP 固件**配套：

| 固件文件 | 路径 | SHA-256 |
|---|---|---|
| `gsp_tu10x.bin` | `/Library/NullMoth/nvfw/nvidia/620.70.06/gsp_tu10x.bin` | `92af243e48c22325568ce24ef2edf5fa257b9bacc10a18fd38342cddeaf83fd8` |
| `ucodes_tu10x.bin` | `/Library/NullMoth/nvfw/nvidia/620.70.06/ucodes_tu10x.bin` | `db482009e834e26e901bfdf1f3428d1ab54b59b645ea9b987d0f6f14f4567a4f` |

固件来源与一键部署见 [Tools/CMP40HX-deploy-h7-nvrm.command](../../Tools/CMP40HX-deploy-h7-nvrm.command) 与 [Tools/nvrm-patch/README.md](../../Tools/nvrm-patch/README.md)。

**根因备忘**：此前 `NVRM::go() → _nv_vasprintf` 的 Kernel NX fault 并非固件 ABI 问题，而是 NVIDIA Linux Makefile 的 `-fcf-protection=full -mfunction-return=thunk-extern`（Intel CET external thunk）在 XNU 下引用 `__x86_return_thunk`。`0003-drop-cet-thunk.patch` 在 `build_rm620.sh` / `build_kms620.sh` 末尾覆盖为 `-fcf-protection=none -mfunction-return=keep -mno-retpoline`，从源头清除 thunk。补丁链 `0001`–`0005` 零 fuzz EXACT。

## 5. 硬件平台

| 阶段 | 主板 | CPU |
|---|---|---|
| EFI v1.1-beta 之前（旧硬件） | ASUS ROG STRIX Z370-F GAMING | Intel Xeon E-2124G（Coffee Lake-S） |
| **EFI v1.1-beta 起（当前，v2.0 实测平台）** | **ASUS PRIME Z370M-PLUS II** | **Intel Xeon E-2174G（Coffee Lake-S）** |

NVIDIA GPU 为 CMP 40HX（`10DE:1F0B`，Rev `0x00A1`，Subsystem `1043:8804`）；其余硬件口径见 [HARDWARE.md](../../HARDWARE.md)。注意：v2.0 脱敏 `config.plist` 中 CMP 40HX 的 `DeviceProperties` 注入路径为当前主板的 `PciRoot(0x0)/Pci(0x1,0x0)/Pci(0x0,0x0)`；换板时须按 [Docs/pci-path-verification.md](../pci-path-verification.md) 复核。

## 6. 隐私口径与回滚

- `PlatformInfo>Generic` 的 `SystemSerialNumber` / `MLB` / `SystemUUID` / `ROM` 全部清空；`DeviceProperties>Add` 仅保留 CMP 40HX 节点，移除核显与音频布局节点；全文敏感串扫描 0 命中。
- 安装前备份原 ESP；回滚到 v1.2 稳定基线可使用 U 盘上的 `CMP40HX-restore-efi-from-usb.command`（或 `Tools/CMP40HX-restore-efi-from-usb.command`）；仅回滚 NVRM 可用 `CMP40HX-deploy-h7-nvrm.command` 的 `rollback`。
