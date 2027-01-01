# Docs/archive — 历史归档

本目录收纳**过往版本 EFI、旧软件、旧版 README、工作底稿、日志与 SHA 校验清单**。当前交付物见主 README：[EFI v3.5](../../README.md) · [EFI v3.55Beta](../../README.md) · [控制面板 v1.05](../../README.md)。

> 说明：部分归档文件中的相对链接已自动修正为本归档路径；个别提及的旧文件（如已删除的早期截图）不再存在属正常。历史文档中的测试状态仅代表其当时节点。

## 1. 历史 EFI 版本

| 版本 | 说明 | 文件 |
|---|---|---|
| **v3.0**（历史正式版） | 首个打通 Metal 枚举与计算的版本 | [说明](EFI-v3.0-METAL-VERIFIED-README.md) · [目录](EFI-v3.0-METAL-VERIFIED/) · [zip](EFI-v3.0-METAL-VERIFIED.zip) |
| **v2.0**（历史正式版） | 打通真实 RM 门禁 `NV_OK` 与 GSP-RM `pass2-ok` | [说明](EFI-v2.0-RM-GSP-VERIFIED-README.md) · [目录](EFI-v2.0-RM-GSP-VERIFIED/) · [zip](EFI-v2.0-RM-GSP-VERIFIED.zip) |
| **v1.2**（本地验证基线） | 自研探针 / 早期 NVRM 闭环与核显加速修复基线 | [说明](EFI-v1.2-LOCAL-VERIFIED-README.md) · [目录](EFI-v1.2-LOCAL-VERIFIED/) |
| **v1.1-beta**（早期基线，未测试） | 早期 NVRM 部署基线 | [说明](EFI-v1.1-beta-UNTESTED-README.md) · [目录](EFI-v1.1-beta-UNTESTED/) · [zip](EFI-v1.1-beta-UNTESTED.zip) |
| **v1.0**（最早公开 EFI） | 最初公开的 `OC/` 模板（`-igfxvesa` 基线） | [目录](EFI-v1.0/) |

当前版本不在本目录：[EFI v3.5](../../EFI-v3.5-GEN2-GEN3-VERIFIED/) · [EFI v3.55Beta](../../EFI-v3.55Beta-VIDEO-UNLOCK-BETA/) · 实验显示解锁 EFI 审计 [40HX-DISPLAY-EFI-AUDIT.md](../40HX-DISPLAY-EFI-AUDIT.md)。

## 2. 旧软件：`40hxGen3`（控制面板前身）

| 内容 | 文件 |
|---|---|
| `40hxGen3` 源码（v0.1 图形界面工具箱，控制面板前身） | [`40hxGen3/`](40hxGen3/)（含 `README.md`、`Sources/`、构建脚本） |
| v0.1 完整功能与原理存档（九页签、IOKit/RUSD/RM ABI、B1–B13 踩坑） | [`40hxGen3-v0.1-完整说明存档.md`](40hxGen3-v0.1-完整说明存档.md) |
| v0.15Beta（v3.55Beta Release 附带，含信号切换页） | [Release v3.55Beta](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/v3.55Beta) · [详细说明存档](v3.55Beta-详细说明存档.md) |

`40hxGen3` v0.1 / v0.15Beta 的 DMG 仍可从 Release [`toolbox-v0.1`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/toolbox-v0.1) 与 [`v3.55Beta`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/v3.55Beta) 下载；后续功能已并入控制面板 v1.05。

## 3. 旧版 README 与说明存档

| 文件 | 内容 |
|---|---|
| [`README-历史完整版.md`](README-历史完整版.md) | 简化前的主 README 全文（含全部开发过程、Bug 记录、RM 研究、实验日志、v1.0 时代面板说明、英文与繁体全文） |
| [`v3.55Beta-详细说明存档.md`](v3.55Beta-详细说明存档.md) | v3.55Beta 历史详细说明 |
| [`40hxGen3-v0.1-完整说明存档.md`](40hxGen3-v0.1-完整说明存档.md) | 40hxGen3 v0.1 完整说明 |
| [`EFI-v1.1-beta-UNTESTED-README.md`](EFI-v1.1-beta-UNTESTED-README.md) · [`EFI-v1.2-LOCAL-VERIFIED-README.md`](EFI-v1.2-LOCAL-VERIFIED-README.md) · [`EFI-v2.0-RM-GSP-VERIFIED-README.md`](EFI-v2.0-RM-GSP-VERIFIED-README.md) · [`EFI-v3.0-METAL-VERIFIED-README.md`](EFI-v3.0-METAL-VERIFIED-README.md) | 各历史 EFI 版本说明 |

## 4. 工作底稿 / 日志 / 校验和

| 目录 | 内容 |
|---|---|
| [`workdrafts/`](workdrafts/) | 2026-12-25 项目工作底稿归档（`40hx_driver/` 历次审计、探针源码、NVRM 备份、12 份脱敏 `config.plist` 快照、旧截图 + `CMP40HX-project-archive-20261225.zip`）；见 [`workdrafts/README.md`](workdrafts/README.md) |
| [`logs/`](logs/) | 全部构建 / 部署 / 验证 / 七层审计日志（含 Metal 计算日志） |
| [`checksums/`](checksums/) | 各版本文件与 zip 的 SHA-256 清单（含 v3.5） |
