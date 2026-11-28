# EFI v1.1-beta-UNTESTED — 版本说明(v1.0 之后的增量,2026-11-28)

> **状态:⚠️ 新版本 · 未完整实机验证 · 仅供测试。** v1.0 的所有文件未被替换/修改,本目录为并列新增。

## 与 v1.0 的差异

| 项 | v1.0(已发布) | v1.1-beta-UNTESTED(本目录) |
|----|---------------|------------------------------|
| OpenCore.efi | 未随附 | 随附(1401 构建实测 SHA 未变更,见下表) |
| Drivers / BOOT | 未随附 | 随附(完整可引导树) |
| Kernel>Add | 11 项 | **13 项**(+AMFIPass,+CMP40HXAccelerator) |
| 探针 kext | 无 | **新增 CMP40HXAccelerator v0.3.1**(ProbeScore 40000) |
| boot-args | 相同 | 相同 |
| 隐私口径 | SMBIOS 清空 / 核显节点移除 | **同口径**(复刻) |

## 已测 / 未测矩阵

| 层 | 状态 | 级别 |
|----|------|------|
| ocvalidate / plist 结构 | ✅ 通过 | L1 |
| OC 注入探针 kext | ✅ Success(2026-11-28 实机) | L4 |
| 探针内核加载 → verdict | ⏳ **未定案**(取证中) | — |
| NullMoth 驱动层 | ❌ 未加载(签名政策问题,见 Bug 审计) | L4 |
| Metal / 计算 | ❌ NOT REACHED | — |

## 关键 SHA-256

| 文件 | SHA-256(前 16) |
|------|------------------|
| OC/OpenCore.efi | `61ed3a88de58858c`(完整值见 Checksums) |
| OC/config.plist(已清洗) | `7d52a9dd9e85a27e` |
| CMP40HXAccelerator | `451c55e96b6a3289` |

## 隐私

与 v1.0 相同口径:PlatformInfo 的 Serial/MLB/UUID/ROM 已清空为空串;核显 DeviceProperties 节点整条移除;树内全文扫描 0 敏感命中。

## 回滚

- 本目录仅是并列新增,不影响 v1.0 任何文件
- 使用方式:替换 U 盘/ESP 的 EFI 内容前务必备份;部署/回滚脚本见 Tools/(mac-99 / mac-99-revert)
