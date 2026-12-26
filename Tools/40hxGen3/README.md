# 40hxGen3 v0.1（CMP 40HX 多功能工具箱）

面向 CMP 40HX（PCI ID `10de:1f0b`，macOS 侧经 OpenCore 注入 `device-id=0x1f02`）+ NullMoth NVRM（`com.cmp40hx.nvrm7`）+ 620.70.06 GSP 固件组合的 macOS 原生 SwiftUI 图形工具。

- 应用名 / 可执行文件：`40hxGen3`（打包后为 `40hxGen3.app`，Bundle ID `com.cmp40hx.gen3switch`）。
- 遵循仓库根目录 `LICENSE`（CMP40HX-NCAL-1.0，非商业使用、保留署名，商业使用需书面许可）。不含第三方硬件工具品牌字样。

## 九个页签
| # | 页签 | 功能 |
|---|---|---|
| 1 | Gen2 → Gen3 切换 | 实时读取 `LNKSTA / LCAP / GEN_INFO`，一键 2→3、仅 Gen2、回落 Gen1，导出报告 |
| 2 | 开机自动 Gen3 | 安装/卸载 LaunchDaemon（`com.cmp40hx.gen3auto`），登录后自动下发调速并写日志 |
| 3 | 带宽基准 | Metal blit 256MiB×5 测量 H2D / D2H / D2D 带宽 |
| 4 | 环境体检 | 7 项只读检查 ESP/NVRM/40HXUNLK/OC 配置与本次启动日志；一键备份修复 `config.plist` |
| 5 | 温度与风扇 | 实时温度/转速/PWM/利用率，手动风扇滑块、温度保护阈值、可拖拽自定义风扇曲线 |
| 6 | 40HX 专属渲染 | 40HX 渲染到 `IOSurface` → 核显采样上屏；跨 GPU 像素自检；指定程序启动/环境变量与 40HX 负载观察 |
| 7 | 显卡主控面板 | P1–P5 配置档、核心/显存频率圆盘、Auto/Manual/Curve 风扇切换、实时功耗温度占用监控 |
| 8 | 硬件监控与日志 | 多通道历史曲线叠加、RUSD 轮询间隔设置、CSV 硬件日志记录、免屏幕录制权限的 PNG 报告快照、置顶悬浮监控窗设置 |
| 9 | 满载烤机与基准 | 3 种光线步进 Metal 烤机场景（40HX 离屏满载 + 核显 30Hz 预览）、PASS/FAIL 稳定性报告、PCIe 带宽测试入口 |

全局：顶部横幅常驻实时温度与风扇转速；Carbon 全局热键（`⌃⌥⌘H` 悬浮窗、`⌃⌥⌘1–5` 配置档、`⌃⌥⌘B` 烤机、`⌃⌥⌘L` CSV、`⌃⌥⌘S` 快照）无需辅助功能权限。

## 构建与打包 DMG
依赖：macOS 15+、Xcode Command Line Tools（`xcode-select --install`），无需完整 Xcode 工程。

```bash
bash build.sh      # 生成 dist/40hxGen3.app（x86_64，ad-hoc 签名，版本 0.1）
bash make-dmg.sh   # 生成 dist/40hxGen3-v0.1.dmg（含 Applications 链接与安装说明）
```

## 目录说明
- `Sources/cmp40hx-gen3-helper.c`、`fanthermal.h`：内置 C helper（IOKit 直连 RM；`status` / `speed` / `gen2` / `gen3` / `auto` / `sensors` / `fanset` / `fanreset` / `fanmon`）。
- `Sources/RMBridge.swift`：用户态 Swift IOKit RM 通道与只读链路查询。
- `Sources/RUSDBridge.swift`：RUSD（class `0xde`）共享内存只读映射与实时遥测解码、串行轮询器。
- `Sources/ThermalFan.swift`、`FanFeature.swift`、`FanRenderTabs.swift`：温度/风扇读写、风扇守护管理与曲线编辑器。
- `Sources/CrossGPURenderer.swift`：跨 GPU `IOSurface` 渲染桥与像素一致性自检。
- `Sources/GPUBurnEngine.swift`：3 槽 `IOSurface` 烤机引擎（离屏满载渲染 + 核显独立预览）。
- `Sources/GPUControlFeature.swift`、`GPUControlViews.swift`：配置档、CSV/快照、热键与新增三页界面。
- `Sources/HUDWindow.swift`、`GlobalHotKeys.swift`、`Bandwidth.swift`、`main.swift`：悬浮面板、Carbon 热键、Metal 带宽测试与主界面。
- `Resources/`：`AppIcon.icns` 与随包分发的 `gen3auto-install.sh` / `gen3check.sh` / `gen3repair.sh`。

完整原理、实测 Bug 复盘与排障思路见仓库根 `README.md` 第二十四章（`#toolbox-v0-1`）。
