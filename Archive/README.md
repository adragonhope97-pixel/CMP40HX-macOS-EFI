# CMP40HX 项目工作底稿归档（2026-12-25，已脱敏）

来源：作者本机桌面（`Desktop/40hx_driver/`、`Desktop/CMP40HX-NVRM/`、`Desktop/CMP40HX-backup-20261223-180213/`、`Desktop/截屏2026-12-25 20.31.*.png`）。
整理日期：2026-12-25。文件数：129（另加本说明与 `manifest-sha256.txt`），体积约 9.5 MB。

## 内容

| 目录 | 内容 |
|---|---|
| `40hx_driver/` | 11-01 ~ 12-25 的工作底稿：`CMP40HX-audit-*.log`（历次七层审计）、`CMP40HX-ALLINONE-*.txt` / `SKELETON-*.txt` / `VERIFY-*.txt`、`P630-DIAG-*.txt`、12 份 `CMP40HX-config-before-*.plist` 快照、`CMP40HX-Metal-Skeleton/` 探针源码与构建、NVRM 备份 kext（2.6.5-era 2 个可读备份 + v0.4.0）、历史 zip（已重打脱敏）、旧终端截图 5 张 |
| `CMP40HX-NVRM/` | 自研 stage1 NVRM 0.1.0 源码与构建脚本（`src/NVRM.cpp`、`build.sh`） |
| `CMP40HX-backup-20261223-180213/` | 自研探针 kext 备份（`CMP40HXAccelerator.kext`） |
| `screenshots/` | `v3.0-system-info-pci.png`（系统信息 → PCI，x16 @ 2.5 GT/s）、`v3.0-system-info-metal4.png`（图形卡/显示器：VRAM 8 GB、Metal 4） |

## 脱敏规则（已执行，原始文件不改动）

1. **12 份 `config.plist` 快照**：按结构清空 `PlatformInfo>Generic` 的 `SystemSerialNumber` / `MLB` / `SystemUUID` / `ROM`；`DeviceProperties>Add` 仅保留 CMP 40HX 节点 `PciRoot(0x0)/Pci(0x1,0x0)/Pci(0x0,0x0)`（核显/音频布局节点移除）。其余字段（`Kernel>Add` 10 项、`boot-args`、`Target` 等）原样保留，便于对照各次实验。
2. **文本文件（.txt/.log/.md/.sh/.py/.c/.cpp/.h/.hpp/.json/.plist 等）** 与 **zip 内文本**（`CMP40HX-Audit.zip`、`40hx新测试.zip`、`实验.zip`、`归档.zip`）：
   - 当前机器与历史机器（iMac19,1）的 Serial、MLB、Platform UUID、System UUID、ROM MAC 全部替换为占位符（如 `REDACTED-SERIAL-CURRENT` / `REDACTED-MLB-CURRENT` / `REDACTED-SERIAL-OLD` / `REDACTED-MLB-OLD` / `00000000-0000-0000-0000-000000000000` / `00000000-0000-0000-0000-000000000001` / `00:00:00:00:00:00`）。
   - `40hx_driver/CMP40HX-Audit.zip` 解包 → 脱敏 → 重打；其余 zip 同样处理。
3. **保留项说明**：日志中的本地用户名路径 `/Users/macos_dragon/...` 与既有仓库 `Logs/` 口径一致，未做替换；`截屏2026-12-23 *.png` 为终端/编译报错截图，未做裁剪（其中系统通知为 macOS 功能提示，不含个人信息）。
4. **校验**：对归档目录与 zip 内部文本做原始字节扫描（Serial/MLB/UUID/MAC），命中 0；`manifest-sha256.txt` 可校验全部文件。

## 未纳入本归档（及原因）

| 项目 | 体积 | 原因 |
|---|---|---|
| `40hx_driver/pkgroot/` | 643 MB | 官方 NullMoth 2.6.5 包（`nullmoth-nvidia-2.6.5.tar.gz`）的解压副本，第三方二进制、可由上游包复现，本项目未做修改，不重复分发 |
| `40hx_driver/nullmoth-nvidia-2.6.5.tar.gz` | 252 MB | 同上；原包 SHA-256：`cca98ce4255e6a0e11e8bd78158f6c288e4def92d100941e0b6b1cfe73a3c3c1` |
| `ESP-OC-backup-20261225-161508/` | 46 MB | root 权限（`drwx------`）锁定的 ESP 中间快照；`sudo` 授权在本轮未响应，未纳入；可用管理员手工复制补齐 |
| 5 个 `CMP40HX-NVRM-backup-{h7-probe1000-20261224-071657,h7-probe60k-20261224-073414,h7diag-20261224-065937,h7old-20261224-070841,v040-20261223-232807}.kext` | ～51 MB | 同上，root 权限（`drwx------`）锁定，未纳入 |
| `CMP40HX-backup-20261223-192742` / `-193348` / `-204746`（内层 `CMP40HXAccelerator.kext`） | < 1 MB | 子目录 root 权限锁定，未纳入（可读的两个 NVRM 备份 `…222744` / `…224327` 已保留在归档） |
| `CMP40HX-config-before-nvrm-20261223-193525.plist`、`...-205434.plist` | 104 KB | root 权限（`-rwx------`）锁定，未纳入 |
| `.DS_Store` / `._*` / `__MACOSX` | — | 系统垃圾与 AppleDouble，已剔除 |

> 上述 root 锁定文件与 NullMoth 2.6.5 原始包（9.5 MB 归档之外的部分）均为中间态或第三方来源；如需完整纳入，`sudo cp -R` 到归档目录后重打 zip 即可（脱敏脚本规则同步适用）。

## 校验方法

```bash
shasum -a 256 -c manifest-sha256.txt
```
