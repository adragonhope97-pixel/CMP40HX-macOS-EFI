# PCIe Gen2 / Gen3 x16 解锁与实测（2026-12-26，EFI v3.5）

本目录归档 CMP 40HX 在 macOS 26.7.2 上把 PCIe 链路从开机空闲 Gen1 提升到 **Gen2 x16 / Gen3 x16** 的实测报告与脱敏证据。

- **实测报告（总入口）**：[`PCIe-Gen3-Verification-Report-20261226.md`](PCIe-Gen3-Verification-Report-20261226.md)
- **对应 EFI 发行版**：[`EFI-v3.5-GEN2-GEN3-VERIFIED/`](../../EFI-v3.5-GEN2-GEN3-VERIFIED) · [说明](../../EFI-v3.5-GEN2-GEN3-VERIFIED-README.md) · [zip](../../EFI-v3.5-GEN2-GEN3-VERIFIED.zip) · [校验清单](../archive/checksums/CMP40HX-v3.5-20261226-files.sha256)
- **调速 / 读回工具（CLI）**：[`Tools/CMP40HX-gen3-pcie-tool.c`](../../Tools/CMP40HX-gen3-pcie-tool.c) · [`.command`](../../Tools/CMP40HX-gen3-pcie-tool.command) · 安装脚本 [`Tools/CMP40HX-install-gen3-efi.command`](../../Tools/CMP40HX-install-gen3-efi.command) · NVRM 修复补丁 [`Tools/nvrm-patch/0006-os-strtoul-registry-dword.patch`](../../Tools/nvrm-patch/0006-os-strtoul-registry-dword.patch)

## 结论一句话

冷启动 → OpenCore 选择器运行 `CMP40HX Gen3 Unlock (EFI)`（易失熔丝 shadow 解锁，不写 OTP）→ macOS 内以 **root** 下发 `NV2080_CTRL_CMD_BUS_SET_PCIE_SPEED(2)` 再 `(3)` → 链路训练到 **Gen3 x16（8.0 GT/s）**，Gen3 下 Metal compute **PASS（1024/1024）**，空闲后保持；单独 `(2)` 时到达 **Gen2 x16（5.0 GT/s）**。

## 关键实测值

| 阶段 | `LCAP` | `LNKSTA` | `genInfo` |
|---|---|---|---|
| EFI 解锁后 / 调速前（root 之前） | `0x00453d03`（max Gen3 x16） | `0x11010140`（Gen1 x16） | `0x00002000`（cap=Gen3 cur=Gen1） |
| root `SET_PCIE_SPEED(2)` 后 | `0x00453d03` | `0x11020140`（Gen2 x16 · 5.0 GT/s） | `0x00012000`（cap=Gen3 cur=Gen2） |
| **root `SET_PCIE_SPEED(3)` 后** | **`0x00454d03`**（max Gen3 x16） | **`0x11030140`**（Gen3 x16 · 8.0 GT/s） | **`0x00022000`**（cap=Gen3 cur=Gen3） |

权限：普通用户调 `SET_PCIE_SPEED` 返回 `0x1b NV_ERR_INSUFFICIENT_PERMISSIONS`；root 才可调速。
字段解码：`LNKSTA` 的 `(val>>16)&0xF` = 当前代（3=Gen3），`(val>>20)&0x3F` = 当前宽度（16）；`genInfo` 的 `gpu` 字段不是当前速度。

## 目录

```
Docs/PCIe-Gen3/
├── README.md                                    # 本文件（入口/摘要）
├── PCIe-Gen3-Verification-Report-20261226.md    # 脱敏后的完整实测报告（平台/原理/时间线/证据/复现/边界/脱敏说明）
└── evidence/                                    # 脱敏证据（SHA-256 见 evidence/SHA256SUMS.txt）
    ├── efi-logs/    L0000001..4.LOG             # 40HXUNLK 运行日志（第 2、3 轮冷启动；v3.1.5）
    ├── efi-kext/    sha256 / Info.plist / codesign / oc-config-excerpt（脱敏）
    ├── system/      host-os / nvrm-loaded / pcie-host-view
    ├── outputs/     gen3-root-run / metal-compute-and-link / status-* / round2-before-fix-transcript
    └── build/       0006-os-strtoul-registry-dword.patch / build-and-verify
```

## 复现要点（每次完全关机后）

```bash
# 1) 开机 → OpenCore 选择器选「CMP40HX Gen3 Unlock (EFI)」（屏幕可能无输出，以 EFI/40HX/LOGS/L*.LOG 为准）→ 回选择器进 macOS
# 2) 只读状态（无需 root）
bash Tools/CMP40HX-gen3-pcie-tool.command status
# 3) 管理员下发 Gen2 → Gen3 并读回（弹密码框）
osascript -e 'do shell script "bash '"$PWD"'/Tools/CMP40HX-gen3-pcie-tool.command gen3 2>&1" with administrator privileges'
```

成功判据：`SET_PCIE_SPEED(2) -> status=0x0`、`SET_PCIE_SPEED(3) -> status=0x0`，`after` 行 `LNKSTA=0x11030140`、`genInfo cap=Gen3 cur=Gen3`。失败码：`0x1b` = 权限不足；`0x56` = RM 未承认 Gen3（未走 EFI 解锁，或 NVRM 未解析 `nvregdwords`）。

## 两处关键修复（否则失败）

1. **OpenCore `Misc->Tools` 条目必须 `RealPath=true`** —— 否则 OC 1.0.8 传给工具的 `LoadedImage.DeviceHandle` 是只有 DevicePath 协议的虚拟存储句柄，`40HXUNLK` 写日志打不开卷 → `LOG_FAILED`，在写任何 GPU 寄存器前退出，屏幕表现为“无输出秒回选择器”。
2. **NVRM `os_strtoul` 不能是 `return 0` 弱桩** —— 否则 `boot-args` 里的 `nvregdwords=EnablePCIeGen3=1;RMPcieLinkSpeed=0x5` 值被解析成 0，`RMPcieLinkSpeed=0` → RM 把能力钳回 Gen2 → `SET_PCIE_SPEED(3)` 返回 `0x56`。已由补丁 `0006` 实现真实解析器并重建 NVRM（SHA `2dca2511…`，随 v3.5 发布包提供）。

## 脱敏与边界

- 证据仅保留验证所需内容：SMBIOS 值、主机名、本机用户名/路径、ESP 卷标已清除；`opencore-*.txt` 文本日志与含真实 SMBIOS 的 `config-*.plist` 备份**未上传**（详见报告 §6、§9 与 `evidence/SHA256SUMS.txt`）。
- 熔丝 shadow 与调速均为**易失**（不写 OTP），每次冷启动都需重做 EFI 解锁 + root 调速；未做开机自动化；带宽量化与 Vulkan/OpenCL 在 Gen3 下未单独实测。图形化工具不在本次仓库发布范围。
- 借用的项目与致谢见报告与 [`EFI-v3.5-GEN2-GEN3-VERIFIED-README.md`](../../EFI-v3.5-GEN2-GEN3-VERIFIED-README.md) §11（[Cyridd/cmpunlocker](https://github.com/Cyridd/cmpunlocker)、[NullMoth/nvidia-macos-driver](https://github.com/nullmoth/nvidia-macos-driver)、[Acidanthera/OpenCorePkg](https://github.com/acidanthera/OpenCorePkg) 等）。许可沿用 **CC BY-NC-SA 4.0**（[LICENSE](../../LICENSE)）。
