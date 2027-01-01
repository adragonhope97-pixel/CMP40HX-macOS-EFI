# EFI v3.0 — L6 Metal / Vulkan 计算栈正式打通（2026-12-25 20:24 实机验收）

> **状态：✅ 正式版（v3.0）。** 本版本在 v2.0（真实 RM 门禁 `NV_OK` + GSP-RM `pass2-ok` + `NVRMDisplay` / 8 GB VRAM）基础上，补齐 L6 辅助栈（AuxKC 三件套 + Metal 用户态 + `nvaccel=1 nvfb=1`），**七层（L1–L7）实机全 PASS**：macOS 把 CMP 40HX 枚举为第二个 Metal 设备并成功执行计算。
> 本项目**第一阶段（识别 → RM 门禁 → GSP → GPU 初始化 → Metal 计算）至此收尾**；下一阶段（PCIe 2.0/3.0 链路解锁、DP 接口限制）见文末与 [Docs/ROADMAP-PHASE2.md](../ROADMAP-PHASE2.md)。
> 本目录与 v1.0 / v1.1-beta / v1.2 / v2.0 并列新增，不替换历史版本文件。

![系统信息 · 图形卡/显示器](../images/v3.0-system-info-metal4.png)
![系统信息 · PCI](../images/v3.0-system-info-pci.png)

## 1. 正式结论（L1–L7 全 PASS）

| 里程碑 | 结论 | 实机证据（2026-12-25 20:24，macOS 26.7.2 / iMac20,1） |
|---|---|---|
| L1 PCI 枚举 | ✅ PASS | 真实硬件 `10DE:1F0B`（子系统 `1043:8804`，Rev `0x00A1`；NVIDIA 官方支持表条目）；本配置 `DeviceProperties` 注入 `device-id=0x1F02`，故 macOS 系统信息显示 `0x1f02`。`Link Width: x16` / `Link Speed: 2.5 GT/s` / `Link up` |
| L2 设备名称 | ✅ PASS | 系统信息 → PCI / 图形卡：**NVIDIA CMP 40HX**，`VRAM (Total): 8 GB`，**Metal 支持: Metal 4** |
| L3 内核驱动 | ✅ PASS | **4/4 已加载**：`com.cmp40hx.nvrm7`（OC 注入）+ `com.cmp40hx.NVAccel` / `NVRMFB` / `NVRMAGDC`（AuxKC） |
| L3b RM 门禁 | ✅ PASS | `nvrm-diag-gate-status = 0 (NV_OK)`、`passdone = 2`、`stage = pass2-ok` |
| L4 GSP 固件 | ✅ PASS | 真实 GSP-RM 启动（`rm_init_adapter()` OK），`nvrm-autogo = up`，无 panic |
| L5 GPU 初始化 | ✅ PASS | `NVRMDisplay` nub 已发布，`VRAM 8 GB` |
| **L6 Metal/Vulkan/OpenCL** | ✅ **PASS** | Metal 枚举 **2** 台设备：`Intel(R) UHD Graphics 630` + **`NVIDIA CMP 40HX (NVMTL over NVIDIA CMP 40HX (NVK TU106-A))`**，`command-queue-OK`；`NVAccel` registered/matched/active，`MetalPluginName=../../../Library/GPUBundles/NVMTLDriver`、`IOAccelRevision=2`、`NVAccelEnabledFrom=start` |
| L7 显示输出 | ✅ PASS | 核显 P630 负责显示：2560×1440 @ 60Hz（CMP 40HX 无物理输出接口） |

**Metal 真实计算验证**（`Tools/CMP40HX-metal-compute-test.swift`，非仅枚举）：在 CMP 40HX 上运行时编译 Metal kernel（`out[id] = id*3+7`）、dispatch 1024 线程、回读 GPU 缓冲 —— **`commandBuffer status = 4 (completed)`，`compute readback: PASS (1024/1024)`**，样例 `p[0]=7, p[10]=37, p[1023]=3076`；`maxBufferLength = 4294967295`、`recommendedMaxWorkingSetSize = 6098853587`、`hasUnifiedMemory = false`。日志：[Logs/CMP40HX-metal-compute-20261225-202653.log](logs/CMP40HX-metal-compute-20261225-202653.log)。

七层审计原始输出：[Logs/CMP40HX-audit-20261225-202443.log](logs/CMP40HX-audit-20261225-202443.log)（113 行）。
**边界**：L6 的「PASS」指 Metal 枚举 + Metal compute 实测；Vulkan（`nvmtl` 内 `libvulkan_nouveau.dylib` / `nvk_icd.json`）与 OpenCL 尚未单独跑计算验证，标注 NOT TESTED；板载音频 / USB 定制 / 睡眠同样未测。

## 2. 与 v2.0 的差异

| 项 | v2.0 | **v3.0（本版本）** |
|---|---|---|
| 七层结果 | L1–L5 PASS，L6 NOT TESTED | **L1–L7 全 PASS（L6 Metal 计算实测）** |
| `boot-args` | `-v debug=0x100 keepsyms=1 igfxonln=1 revpatch=sbvmm` | 追加 **`nvaccel=1 nvfb=1`**（`NVAccel::start()` / `NVRMNVDAFramebuffer::start()` 的 boot-loop guard，源码级必填） |
| `NVRM.kext` | `com.cmp40hx.nvrm7`（`e2c7a02f…`） | 不变 |
| `Kernel>Add` | 10 项 | 不变（辅助 kext **不走 OC 注入**） |
| L6 辅助 kext | 无 | **AuxKC 三件套**：`com.cmp40hx.NVAccel` / `NVRMFB` / `NVRMAGDC`（源码版 3.1，clang 21 编译，显式 `__DATA,__kmod_info`） |
| Metal 用户态 | 本机 `/Library/GPUBundles` 仍 2.6.5 | **NullMoth 3.1 `GPUBundles`**（`NVMTLDriver.bundle` + `nvmtl` + `nvmtl-allow.txt`，177 MB） |
| SIP | `csr-active-config = 0x0A43`（NVRAM Add+Delete） | 不变（AuxKC 与 `/Library/GPUBundles` 需要它可写） |
| 已知冲突处理 | — | 旧 `/Library/Extensions/NVRM.kext`（`com.nullmoth.NVRM` 2.6.5）移入备份目录，否则会被编进 AuxKC 与 `nvrm7` 抢 PCI 设备 |

## 3. 关键 SHA-256

| 文件 | SHA-256 |
|---|---|
| `OC/Kexts/NVRM.kext/Contents/MacOS/NVRM` | `e2c7a02f224a3949a2a920b922499e19a5250484a8ede9d66f290df341519b32` |
| `OC/Kexts/CMP40HXAccelerator.kext/.../CMP40HXAccelerator` | `35e050c8136be8ce8302e93247e3503921560ba7508845638e6d627a91a38af0` |
| `OC/OpenCore.efi` | `9ef21f9d846a992c030fa5858736a6d9efa70a3b4ad88b8d747338bb457b14d4` |
| `L6/Kexts/NVAccel.kext/.../NVAccel` | `36e4457cf480549795bf92eda0e6992464c7b0b12d915a7e84fe471c8ef0420c` |
| `L6/Kexts/NVRMFB.kext/.../NVRMFB` | `848de9d23b20d390ed3985e91a8d8cb14b468cb4a86d6f4de41d8c23ab49b50d` |
| `L6/Kexts/NVRMAGDC.kext/.../NVRMAGDC` | `60504ca4709afe2ff24665c9a6f335213be16f939c721b686b325119027d5a23` |
| AuxKC（实机 `/Library/KernelCollections/AuxiliaryKernelExtensions.kc`，1.72 MB） | `db615456b20f18ce5b7c3165a4b1e7a4ca9a12f83818e6dd5455a3dc75a6ffd4` |
| `GPUBundles/NVMTLDriver.bundle/Contents/MacOS/NVMTLDriver`（3.1） | `f11b3a1c522c8439149e26ecbc439c4c253e6467b00c4f291dd5217cac1beedc` |

完整清单：[Checksums/CMP40HX-v3.0-20261225-files.sha256](checksums/CMP40HX-v3.0-20261225-files.sha256)。
打包下载：[EFI-v3.0-METAL-VERIFIED.zip](EFI-v3.0-METAL-VERIFIED.zip)（仓库内或 Release 资产）；Metal 用户态单独资产：`CMP40HX-L6-GPUBundles-3.1.tar.gz`（Release）。

## 4. 目录结构

```
EFI-v3.0-METAL-VERIFIED/
├── BOOT/
├── OC/                      # 与 v2.0 同构；config.plist 已脱敏，boot-args 含 nvaccel=1 nvfb=1
│   ├── config.plist
│   ├── Kexts/ (18 个，含 NVRM.kext = com.cmp40hx.nvrm7)
│   └── ...
└── L6/
    ├── Kexts/{NVAccel,NVRMFB,NVRMAGDC}.kext   # 源码版 3.1 辅助 kext（编译产物，com.cmp40hx.*）
    ├── install-l6-auxkc.command               # AuxKC 安装 / 回滚 / 状态（sudo bash ... install）
    └── README.md                              # 安装、验证、回滚细则
```

**加载架构（为什么分两路）**：

| 组件 | 机制 | 原因 |
|---|---|---|
| `NVRM.kext`（真实 RM + GSP） | OpenCore `Kernel>Add` 注入（ESP） | 不依赖 Apple 图形 vtable；已验证 L4/L5 |
| `NVAccel` / `NVRMFB` / `NVRMAGDC` | **AuxKC**（`kmutil create -n aux --repository /Library/Extensions`） | 继承 `IOAcceleratorFamily2` / `IOGraphicsFamily` / `AppleGraphicsDeviceControl`，OC prelink 的 `InternalPatchByVtables` 在 Boot KC 找不到 vtable 会报 `OCAK: Vtable patching failed`；Apple `kxld` 能正确链接 |
| `NVMTLDriver.bundle` + `nvmtl` | `/Library/GPUBundles`（官方路径） | `NVAccel` 的 `MetalPluginName = ../../../Library/GPUBundles/NVMTLDriver`（相对 `/Library/Extensions/NVAccel.kext/Contents/MacOS/`） |

## 5. 安装步骤（从 v2.0 / 干净系统升级）

1. 将 `EFI-v3.0-METAL-VERIFIED/BOOT` 与 `OC` 放入 ESP（替换 v2.0 树；首次启动会自动写入 `csr-active-config=0x0A43`，因此请先保留 `NVRAM->Delete` 的 `csr-active-config` 项）。
2. 启动一次；进系统后确认 `csrutil status` 为 `Custom Configuration`、`nvram csr-active-config` = `430a0000`。
3. 把 Release 资产 `CMP40HX-L6-GPUBundles-3.1.tar.gz` 解压到 `EFI-v3.0-METAL-VERIFIED/L6/`，得到 `L6/GPUBundles/{NVMTLDriver.bundle,nvmtl,nvmtl-allow.txt}`；或从官方 NullMoth 3.1 包复制同名目录。
4. 执行：
   ```bash
   cd EFI-v3.0-METAL-VERIFIED/L6
   sudo bash install-l6-auxkc.command install
   ```
   脚本自动备份 → 安装三件套到 `/Library/Extensions` 与 `/Library/NullMoth/l6-aux-repo`（移走旧 `com.nullmoth.NVRM`）→ 安装 3.1 用户态到 `/Library/GPUBundles` → 以 `--repository /Library/Extensions` 重建 AuxKC（校验三 ID、拒绝 `com.nullmoth.*` 混入）→ 发布。
5. 重启；**等待约 1–3 分钟**（`nvrm-autogo` settle 延迟 100 s + `NVAccel` headless 回填 `MetalPluginName` 最长 60+100 s；本机实测约 1 分钟内出现设备）。
6. 验证：
   ```bash
   kmutil showloaded | grep -i cmp40hx
   ioreg -r -c NVAccel -l -w0 | grep -E 'MetalPluginName|IOAccelRevision|NVAccelEnabledFrom'
   bash CMP40HX-7layer-audit.command
   swift Tools/CMP40HX-metal-compute-test.swift
   ```

**回滚**：`sudo bash L6/install-l6-auxkc.command rollback`（恢复备份的 AuxKC / `/Library/GPUBundles` / `/Library/Extensions`；重启后回到仅 L4/L5 状态，v3.0 EFI 依然可用）。

## 6. 硬件平台

| 阶段 | 主板 | CPU |
|---|---|---|
| EFI v1.1-beta 之前（旧硬件） | ASUS ROG STRIX Z370-F GAMING | Intel Xeon E-2124G（Coffee Lake-S） |
| **EFI v1.1-beta 起（当前，v3.0 实测平台）** | **ASUS PRIME Z370M-PLUS II** | **Intel Xeon E-2174G（Coffee Lake-S）** |

GPU：NVIDIA CMP 40HX（真实硬件 ID `10DE:1F0B`，Rev `0x00A1`，Subsystem `1043:8804`；`IOPCIPrimaryMatch` 以 vendor `10DE` 匹配，PCI id 表不参与；本配置注入 `device-id=0x1F02` 使系统信息显示 `0x1f02`）；PCIe 链路现状：**x16 @ 2.5 GT/s（Gen1 速率）** —— 见截图与 [Docs/ROADMAP-PHASE2.md](../ROADMAP-PHASE2.md)。
脱敏 `config.plist` 的 CMP 40HX `DeviceProperties` 注入路径为当前主板 `PciRoot(0x0)/Pci(0x1,0x0)/Pci(0x0,0x0)`；换板须按 [Docs/pci-path-verification.md](../pci-path-verification.md) 复核。其余见 [HARDWARE.md](../../HARDWARE.md)。

## 7. 隐私口径

- `PlatformInfo>Generic` 的 `SystemSerialNumber` / `MLB` / `SystemUUID` / `ROM` 全部清空；`DeviceProperties>Add` 仅保留 CMP 40HX 节点（移除核显/音频布局节点）。
- 本版本同时修复了历史上两份 OpenCore 调试日志（`Logs/OpenCore-debug-20261224-*.txt`）中残留的 SMBIOS 值；桌面证据归档（`CMP40HX-project-archive-20261225.zip`）内 12 份 config 快照 + 日志 + 旧 zip 内文本全部脱敏，原始字节与压缩包双重扫描 0 命中；明文替换记录见 `Archive/README.md`（不写回原值）。
- **未纳入上传**：上游 NullMoth 2.6.5 官方包（`nullmoth-nvidia-2.6.5.tar.gz` 252 MB 与其解压 `pkgroot/` 643 MB，第三方二进制、可上游复现）及本机 root 权限锁定的中间备份（ESP 快照、5 个 NVRM 中间 kext 备份、2 个 config 快照）——清单见 `Archive/README.md`。

## 8. 复盘与下一阶段

- **全部曲折与思路**（从 NullMoth 2.6.5 → `invalid codeful` → 自研探针/NVRM → vtable 失败 → CET thunk NX fault → AuxKC → `nvaccel=1 nvfb=1`）：
  [Docs/research/17-L6-METAL-JOURNEY.md](../research/17-L6-METAL-JOURNEY.md)
- **第一阶段收尾 + 第二阶段企划**（尝试解锁 PCIe Gen2/Gen3 链路速率、解除 DP 接口/显示限制）：
  [Docs/ROADMAP-PHASE2.md](../ROADMAP-PHASE2.md)

## 9. 许可（2026-12-25 起）

项目文件采用 **CC BY-NC-SA 4.0**（Attribution-NonCommercial-ShareAlike 4.0 International，[LICENSE](../../LICENSE)；官方全文 https://creativecommons.org/licenses/by-nc-sa/4.0/legalcode.txt ）：允许个人/研究/非商业使用、修改与二次开发（衍生作品须以 CC BY-NC-SA 4.0 相同方式共享并保留声明）、自由参考本项目思路与方法；公开分享或个人宣传引用须显著署名（项目名 + 仓库链接 + 如修改注明）；**禁止任何商业使用**，以及未经书面许可的商业广告/推广/带货/包装/融资/商业案例引用或暗示背书。随包分发的第三方 kext/组件仍适用各自许可（见 [NOTICE](../../NOTICE)）。
