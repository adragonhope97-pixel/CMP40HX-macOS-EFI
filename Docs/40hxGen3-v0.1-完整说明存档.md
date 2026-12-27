# 40hxGen3 v0.1 工具箱完整说明存档

> 本文档由根目录 README 原第二十四章完整迁移而来，保留全部功能表、使用教程、ABI 实现细节与 B1–B13 Bug 复盘；根 README 仅保留精简介绍以方便阅读。

<a id="toolbox-v0-1"></a>
## 二十四、40hxGen3 图形界面工具箱（macOS，v0.1）

面向本仓库 EFI v3.5 + 修复版 NVRM（`com.cmp40hx.nvrm7`）+ CMP 40HX 组合的 macOS 原生 SwiftUI 工具箱。**源码完全开源**：[`Tools/40hxGen3/`](Tools/40hxGen3/)。

- **成品下载（DMG 安装包）**：[GitHub Releases · `toolbox-v0.1`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/toolbox-v0.1) → 下载 **`40hxGen3-v0.1.dmg`**（附 `.sha256` 校验文件）。
- **版本与运行环境**：应用版本 **v0.1**（Bundle ID `com.cmp40hx.gen3switch`），`x86_64`、macOS 15+（作者在 macOS 26.7.2 实测），SwiftUI + C helper，ad-hoc 签名，不依赖 Xcode 工程。
- **许可与边界**：遵循本仓库 [`LICENSE`](LICENSE)（CMP40HX-NCAL-1.0）。界面与代码均不使用任何第三方硬件工具品牌名称；所有读数来自驱动/固件真实返回，不做假读数、假滑块。硬件锁死的功能（频率偏移、电压、功耗墙写入、强制 P-State 等）经实测确认无效后**直接从界面删除**，不展示不可用控件。

### 24.1 功能总览（九个页签）

| 页签 | 主要功能 | 是否需要管理员权限 |
|---|---|---|
| **Gen2 → Gen3 切换** | 实时读取 `LNKSTA / LCAP / GEN_INFO`；一键 2→3、仅 Gen2、回落 Gen1；四步状态卡、导出报告 | 读取免密码；调速需 root |
| **开机自动 Gen3** | 安装/卸载 `com.cmp40hx.gen3auto` LaunchDaemon，开机后自动下发 Gen3 并记录日志；查看最近自动调速结果 | 安装/卸载需 root |
| **带宽基准** | Metal blit 256MiB×5 测量 H2D / D2H / D2D 带宽（实测 Gen1≈3.2、Gen2≈6.4、Gen3≈11 GB/s） | 免密码 |
| **环境体检** | 7 项只读检查（NVRM 加载与 SHA、40HXUNLK、OC `RealPath`、boot-args 许可、日志位、本次启动解锁日志）；一键备份修复 `config.plist` | 挂载/修复 ESP 需 root |
| **温度与风扇** | 实时温度（°C）、转速 RPM、level%/PWM%、GPU 利用率；手动转速滑块、温度保护阈值；**可拖拽多点风扇曲线**（线性/阶梯插值、4 组预设） | 读取免密码；手动/曲线首次启动守护一次授权，之后免密码 |
| **40HX 专属渲染** | 40HX 渲染到 `IOSurface` 共享纹理 → 核显采样上屏（内嵌预览/独立大窗口、1–5 档负载）；跨 GPU 像素一致性自检；添加指定 `.app`/程序并以自定义环境变量启动、观察 40HX 负载 | 免密码（不注入第三方进程） |
| **显卡主控面板** | P1–P5 配置档保存/切换/启动自动应用；核心与显存频率圆盘仪表；Auto / Manual / Curve 风扇切换与滑块；实时功耗/温度/占用/P-State/链路监控 | 风扇手动/曲线同上 |
| **硬件监控与日志** | 6 通道历史曲线叠加；RUSD 轮询间隔（100ms–1s）设置；CSV 硬件日志；免屏幕录制权限的 PNG 监控快照；**置顶悬浮监控窗**（透明度、紧凑、鼠标穿透锁定、位置记忆） | 免密码 |
| **满载烤机与基准** | 3 种光线步进场景（熔岩环体 / 分形结构 / 熔岩隧道）、负载档位 1–5、极限无同步满载 / 平稳限帧、定时停止并生成 PASS/FAIL 稳定性报告；复用 PCIe 带宽基准 | 免密码 |

全局特性：窗口顶部横幅在任意页签常驻显示实时温度与风扇转速；内置 Carbon 全局热键；界面与导出文件均不含第三方工具品牌字样。

**界面截图**（本机真实窗口截取，已脱敏）：

| Gen2 → Gen3 切换 | 温度、风扇与自定义曲线 |
|---|---|
| ![切换页](Docs/images/toolbox-v0.1/01-switch-gen3.png) | ![温度与风扇](Docs/images/toolbox-v0.1/02-temp-fan-curve.png) |
| **显卡主控面板** | **满载烤机与基准** |
| ![显卡主控面板](Docs/images/toolbox-v0.1/03-control-panel.png) | ![满载烤机](Docs/images/toolbox-v0.1/04-gpu-burn.png) |

### 24.2 使用教程

#### A. 安装 DMG
1. 从 [Release `toolbox-v0.1`](https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI/releases/tag/toolbox-v0.1) 下载 `40hxGen3-v0.1.dmg`，双击挂载。
2. 把 `40hxGen3.app` 拖入窗口中的 **Applications** 文件夹。
3. 首次打开若提示「无法验证开发者」：右键应用图标 → **打开** → 再点一次**打开**（或到「系统设置 → 隐私与安全性」点「仍要打开」）。原因：这是 ad-hoc 本地签名，未做 Apple 公证；可完全信任源码的话也可自行 `bash build.sh` 从源码构建。
4. 校验下载完整性（可选）：`shasum -a 256 -c 40hxGen3-v0.1.dmg.sha256`。

#### B. 开始前的前置条件
- 已使用本仓库 **EFI v3.5**（或同等配置：`40HXUNLK.EFI` 在 OC `Misc → Tools` 且 `RealPath=true`、NVRM 为带 `os_strtoul` 修复的 `com.cmp40hx.nvrm7`）。
- **每次完全冷启动**都须先在 OpenCore 选择器运行 `CMP40HX Gen3 Unlock (EFI)`（熔丝 shadow 掉电/重启即失效）。未跑 EFI 解锁时，调速通常只能到 Gen1/Gen2，工具四步状态卡会直接指出卡在哪一步。

#### C. 常用操作流程
- **手动解锁 Gen3**：进入「Gen2 → Gen3 切换」→ 点「重新下发：Gen2 → Gen3（管理员）」→ 输入密码 → 看到 `LNKSTA=0x1103xxxx · Gen3 x16` 与绿色四步 PASS 即成。
- **免手动开机自动 Gen3**：切到「开机自动 Gen3」→ 安装 LaunchDaemon → 以后每次冷启动（仍需先在 OC 跑 EFI 解锁）进入系统会自动下发调速；可在该页查看日志。
- **手动风扇与自定义曲线**：「温度与风扇」页 → 点「开启手动控制…」并输入一次管理员密码 → 之后拖滑块松手立即生效，**不再弹密码**。想按温度自动调速：直接在曲线图上拖动圆点（或点「加点/减点」与预设）→ 点「应用这条风扇曲线」。保护温度默认 85°C，达到阈值或 App 崩溃停租超过 22 秒都会自动恢复 VBIOS 默认风扇策略。
- **监控悬浮窗与快捷键**：任何界面下按快捷键即可全局触发（无需先切到本应用，无需辅助功能授权）：

| 快捷键 | 功能 |
|---|---|
| `⌃⌥⌘ H`（Control+Option+Command+H） | 打开/关闭置顶悬浮监控窗 |
| `⌃⌥⌘ 1` ~ `⌃⌥⌘ 5` | 应用 P1–P5 配置档（P1 静音曲线、P2 均衡曲线、P3 手动 60%、P4 激进散热、P5 自动） |
| `⌃⌥⌘ B` | 开始 / 停止 GPU 满载烤机（停止时自动生成 PASS/FAIL 报告） |
| `⌃⌥⌘ L` | 开始 / 停止 CSV 硬件遥测记录 |
| `⌃⌥⌘ S` | 导出一张 PNG 硬件监控报告（直接绘图生成，无需屏幕录制权限） |

CSV 与 PNG 默认保存在 `~/CMP40HX-Logs/`（「硬件监控与日志」页可自选目录并在 Finder 中定位）。
- **关于「指定程序完全用 40HX 渲染」**：macOS 桌面合成由核显完成且 SIP 禁止注入第三方闭源进程，系统没有公开 API 强制任意第三方 App 改用无头 40HX。因此本工具提供两条真实路径：① 内置跨 GPU 渲染视窗（40HX 100% 渲染 + 核显采样上屏，代码可直接借用到自研 Metal 程序）；② 添加目标程序并支持自定义环境变量启动，同时实时显示 40HX GPU 利用率帮你核实它有没有真的用上 40HX。

### 24.3 如何实现（架构与底层 ABI）

整体结构：SwiftUI 界面（`SwitchViewModel` 集中状态）→ 进程内 Swift IOKit 会话 / 内置 C helper（root 或普通权限）→ `IOServiceOpen("NVAccel" / "NVRM")` → `SEL_ESC` 透传 RM ioctl → GSP/RM 固件。

1. **IOKit 用户客户端通道与 RM 对象模型**（`RMBridge.swift`、`cmp40hx-gen3-helper.c`）
   - 优先匹配 `NVAccel`（`IOServiceOpen` type = `0x4E560000 | t`），失败回退 `NVRM`（type = `t`）；`t=0` 控制连接、`t=1` 设备连接。
   - 每个连接打开后 `open("/dev/null")` 得到 fd，用 `SEL_BINDFD=3` 绑定；后续通过 `SEL_ESC=1` 发送 `NV_ESC_RM_ALLOC (0x2B)` / `NV_ESC_RM_CONTROL (0x2A)` / `NV_ESC_RM_FREE (0x29)`。
   - 依次分配 `NV01_ROOT_CLIENT (0x41)` → 附挂 GPU（`0x215`/`0x201`/`0x202` 获取 PCI 位置与 deviceInstance）→ `NV01_DEVICE_0 (0x80)` → `NV20_SUBDEVICE_0 (0x2080)`，在其句柄上做 `rm_ctrl`。
   - 链路查询 `NV2080_CTRL_CMD_BUS_GET_INFO_V2 = 0x20801823`（索引 `0x03` LCAP、`0x07` LNKSTA、`0x2D` genInfo）；调速 `BUS_SET_PCIE_SPEED = 0x20801805`。**调速必须 root**：非 root 返回 `0x1b`；Gen2→Gen3 按 `(2)` 训练再 `(3)` 顺序下发。
   - `genInfo` 里的 `gpu=` 不是当前速度，判据只看 `(LNKSTA >> 16) & 0xF`（代）与 `(LNKSTA >> 20) & 0x3F`（宽）。

2. **实时遥测：RUSD 共享内存直读（免 root）**（`RUSDBridge.swift`，字段偏移由 620.70.06 官方 `cl00de.h` 编译器导出到 `RUSDOffsets.h`）
   - 在 subdevice 上分配 class `0xde`（`RM_USER_SHARED_DATA`）对象，`NV00DE_ALLOC_PARAMETERS.polledDataMask = 0x7f`（clock/perf/memory/power/thermal/pci/fan）。
   - 内存映射走 `NV_ESC_RM_MAP_MEMORY (0x4E)`：**56 字节 `nv_ioctl_nvos33_parameters_with_fd`**（`NVOS33_PARAMETERS` 本体 48B，`fd` 在偏移 48），`flags = 1`（`NVOS33_FLAGS_ACCESS_READ_ONLY`，因为 RUSD 内存只分配给只读保护）。
   - 映射上下文挂在**新开的 `type=0` 控制连接**自己的 fd 下，随后在该 `type=0` 连接上调用 `IOConnectMapMemory64(type=0, kIOMapAnywhere)` 得到 `NV00DE_SHARED_DATA`（总大小 **3184 字节**）指针。之后读遥测就是普通内存读取，无 ioctl 开销。
   - 读到的真实数据：核心/显存/视频实际频率（`actualClkKHz`）、瞬时功耗（mW）、功耗墙（本机 184 W）、1/256 °C 定点温度、GPU/显存控/NVENC/NVDEC 占用、降频原因位掩码、风扇转速、P-State 位掩码（`0x1` = P0、`0x100` = P8，注意是位掩码不是编号）。
   - 当风扇守护运行时，守护会持有 `0xde0002` 请求把 RUSD 轮询间隔设为 **100 ms**，守护退出释放句柄即自动恢复固件默认间隔。

3. **温度与风扇 ABI 与 root 守护 `fanmon`**（`fanthermal.h`、`ThermalFan.swift`、`FanFeature.swift`）
   - 温度：`NV2080_CTRL_CMD_THERMAL_SYSTEM_EXECUTE_V2 = 0x20800513`，`th_instr` **步长 44 字节**（`result, executed, opcode, op[8]`），每次 4 条指令 `0x520`（sensor→target）、`0x510`（sensor→provider）、`0x540`（量程上下限）、`0x1500`（读取温度，结果在 `op[1]`）。读数须校验 `executed` 与 `result` 并落在量程内。普通用户可读。
   - 风扇：现代接口 `0x2080052e/2f/30` 在本卡 GSP 上返回 `0x56`（未转发），实测可用的是 **legacy `0x85` 接口**（参数尺寸与偏移经 NVML 620 反汇编与实机交叉核对）：
     - `FAN_COOLER_GET_INFO = 0x2080852e`（1432B）：`coolerMask` 在偏移 `0`。
     - `FAN_COOLER_GET_STATUS = 0x2080852f`（844B）：入参掩码在偏移 `4`；`coolers` 在 `0x0c`、每项 52B；`rpm` 在项内 `+0x08`、`levelCur` 在 `+0x14`（UFXP16_16，`×100 >> 16` 四舍五入）、`pwmCurr` 在 `+0x1c`。
     - `FAN_COOLER_GET_CONTROL = 0x20808530`（980B）：`coolerMask` 在 `0x0c`，`bDefault` 字节在 `0x10`；`coolers` 在 `0x14`、每项 60B，`rpmMin/rpmMax` 在项内 `+0x08/+0x0c`，`bLevelSimActive` 字节在项内 `+0x10`，`levelSim` 在项内 `+0x14`。
   - 写入：手动/曲线用 `SET_CONTROL = 0x2080c531`（root、flags=0），设置对应项 `levelSim = round(pct×65536/100)` 并置 `bLevelSimActive=1`（其余 `pwmSim/rpmSim` 覆写关闭）。恢复默认：先置 `bDefault=1` 调 `GET_CONTROL` 取回默认参数块，再原样调 `0x2080c531` 写回（非 root 写入返回 `0x1b`）。
   - 守护 IPC：App 只通过 `/tmp/cmp40hx-fan-<uid>/cmd.conf`（原子写临时文件后 `rename`）下发指令，字段 `seq / mode(auto|manual|curve) / pct / tempMax / interp / pts / lease / stop`。守护每 150ms 轮询：
     - `seq` 变化才执行切换/写入；曲线模式带 2% 死区、400ms 最小写间隔与 3s 保活同步；
     - **三重安全保护**：温度达到 `tempMax` 自动恢复默认、租约过期（App 每 4s 续租 22s，App 崩溃即停租）自动恢复默认、收到 `stop=1` 或退出信号先恢复默认再退出。
     - 管理员授权通过 `osascript ... with administrator privileges` 完成；守护后台启动时**不用 macOS BSD `nohup`**（见 Bug 复盘），改用全 fd 重定向 + `&`。

4. **跨 GPU 渲染与烤机引擎**（`CrossGPURenderer.swift`、`GPUBurnEngine.swift`）
   - 共享层是 1280×720 `BGRA` `IOSurface`，两侧 Metal device 分别用 `makeTexture(descriptor:iosurface:plane:)`（`storageMode = .shared`）包装同一块 surface。40HX 每帧渲染到纹理，核显（`presentDevice`）把纹理采样/ blit 到 `CAMetalLayer` drawable 上屏。
   - 方向校准：40HX 输出纹理的第 0 行对应核显采样的 `v = 0`，而 `CAMetalLayer` 全屏三角形 `uv.y=0` 在底部，因此核显采样必须用 `sample(s, float2(uv.x, 1.0 - uv.y))`，已用四角纯色像素逐点验证误差为 0。
   - 烤机为减轻显示同步对 40HX 吞吐的影响，采用 **3 槽 `IOSurface` 环**：40HX 离屏无同步 4 帧在飞连续渲染重型光线步进着色器；核显独立 30Hz 定时器从最近完成的槽位做 `blit` 上屏（预览流畅且完全不影响 40HX 满载吞吐）。FPS/1% Low 按真实 command buffer 完成时间戳统计，退出前 `lastSubmitted.waitUntilCompleted()` 保证全部在飞帧完成。

5. **其他模块**
   - 开机自动 Gen3：LaunchDaemon `/Library/LaunchDaemons/com.cmp40hx.gen3auto.plist` 调用 helper `auto` 模式（带超时重试与日志 `/Library/Logs/CMP40HX-gen3auto.log`）。
   - 环境体检与修复：只读挂载 ESP，检查 NVRM 哈希、OC 配置与 FAT32 日志文件时间，再决定 PASS/FAIL；修复前自动备份 `config-before-repair-*.plist`。
   - 悬浮窗：`NSPanel`（`.nonactivatingPanel`）+ 全 Space 行为，可设 `.screenSaver` 级置顶与 `ignoresMouseEvents` 鼠标穿透，避免抢输入焦点。
   - PNG 快照：直接用 `NSBitmapImageRep` + `NSGraphicsContext` 绘制卡片与折线导出 PNG（非截屏 API，因此不需要屏幕录制权限，也不会拍到用户隐私）。

### 24.4 Bug、踩坑记录与解决思路

本工具从「一个命令行 Gen3 调速脚本」长成现在的图形工具，下面每个问题都在本机真实发生过并附根因与修法，供后续维护者参考：

| # | 现象 | 根因定位过程与结论 | 最终解决方案 / 经验 |
|---|---|---|---|
| B1 | 在 OC 菜单选了 `40HXUNLK.EFI` 后瞬间退回选项，没有日志输出 | 对比 OC 日志发现工具写 `LOG_FAILED`；追到 `OcStorageGetInfo`：当 OC `Misc->Tools` 条目 `RealPath=false` 时拿到的是 dummy storage handle | OC 工具条目必须 `RealPath=true`；「环境体检」专门加了这一项检查，可一键修复 |
| B2 | EFI 明明跑过解锁，`SET_PCIE_SPEED(3)` 仍返回 `0x56`，链路卡在 Gen2 | `nvregdwords` 写进去却是 0。反汇编本机 NVRM 发现 `_os_strtoul` 是弱桩 `return 0`，导致 `RMPcieLinkSpeed=0x5` 被解析成 0，RM 主动钳在 Gen2 | 给 NVRM 写真实 `os_strtoul`（支持 base 0/8/10/16 与 `0x` 前缀），补丁 `Tools/nvrm-patch/0006-...patch`，新 NVRM SHA `2dca2511…` |
| B3 | `ioreg` / `system_profiler` 明明显示 2.5 GT/s，工具却报 Gen3 x16 | 两者读的是 `IOPCIExpressLinkStatus` 等 IORegistry 开机枚举属性，PCIe 链路训练中变化不会回写这些属性 | 一律用 RM `BUS_GET_INFO_V2` 读实时 `LNKSTA` 做判据；界面底部明确提示缓存区别 |
| B4 | 刚开机运行 EFI 解锁，体检却提示「未找到本次启动的解锁日志」 | ESP 是 FAT32，`L*.LOG` 时间戳没有时区字段，而工具直接拿本地 `mtime` 和开机时间比较，跨时区差出数小时 | 判断条件改为 `mtime` 或 `mtime + tzOffset` 落在 `[bootTime - 600, now + 600]` 区间 |
| B5 | 点「开启手动风扇」授权成功，但守护进程根本没起来，日志报 `nohup: can't detach from console` | macOS 自带 BSD `nohup` 在非交互 shell 没有控制终端时会报错并拒绝执行后面的命令 | 去掉 `nohup`，改用标准 `cmd </dev/null >out.log 2>&1 &` 由 launchd 收养子进程 |
| B6 | 温度读取从第二次采样开始全是乱码/错位值 | 手写 `th_instr` 时按 `op[8]` 数成 44 字节结构却给 `sizeOf` 填了 56，第二条以后的指令 stride 错位 | 统一以 `sizeof(struct th_instr)`（**44**）同时赋值步长和 `sizeOf`；所有结构偏移都改用编译器 `offsetof` 生成，杜绝手算 |
| B7 | 调现代风扇接口 `0x2080052e/2f/30` 全返回 `0x56`；legacy 接口一开始也返回 `0x1f` | `0x05` 现代风扇接口在 GSP 未开放转发；`0x85` legacy `GET_STATUS` 真实尺寸是 844B（之前只扫 ≥1400B 漏掉了），且入参掩码在偏移 `4` 而不是 `0`；乱传 `0xffffffff` 越界位也会失败 | 用 `GET_INFO` 返回的真实 `coolerMask` 作为掩码；参数尺寸与 NVML 620 反汇编逐指令交叉核对 |
| B8 | 非 root 调风扇 `SET_CONTROL` 返回 `0x1b`，legacy `0x20808531` 返回 `0x56` | 风扇覆写属于特权操作，只能走 `0x2080c531` 且进程 euid 必须为 0 | 做成「一次授权常驻 root 守护 + 普通用户文件 IPC」架构，避免每次拖滑块都弹密码框，同时保留温度/租约双看门狗兜底安全 |
| B9 | 自定义风扇曲线「阶梯模式」在温度刚好等于某控制点温度时仍保持上一档 | 区间判断 `t0 <= temp <= t1` 在边界点先命中左段，提前返回了左点的值 | 阶梯模式改为独立线性扫描「所有 `temp >= pt.temp` 的最高点」；抽取生产 C 函数直接编译跑了 18 组线性/阶梯单测全部通过 |
| B10 | 烤机停止时应用直接崩溃退出（退出码 132 / SIGILL），系统报告 `Semaphore object deallocated while in use` | 在飞帧的完成回调已经 `signal` 把 `DispatchSemaphore` 计数恢复到了初值 4，渲染线程退出前又写了一个 `for _ in 0..<4 { sem.wait() }`「排空」循环，把计数扣成负数偏离初值，释放信号量触发 libdispatch 断言 | **删掉信号量排空循环**，改为等待串行队列 `lastSubmitted.waitUntilCompleted()`（最后一个 CB 完成即代表此前全部完成）。修后连续 3 轮热键开关烤机零崩溃 |
| B11 | 跨 GPU 自检第一版颜色全错/全透明；采样画面上下颠倒 | ① 自检脚本把「输出纹理」也包装成同一个 `IOSurface`，输入输出指向同一块纹理自写自覆盖；② Metal 纹理行序与全屏三角形 UV 方向相反 | 自检输出改用独立普通纹理；实测得出核显采样公式 `float2(u, 1 - v)`，四角像素差为 0 |
| B12 | 连续快速点按钮弹出多个管理员密码框；授权慢时刚启动的守护因租约到期立刻恢复默认 | ① `async` 任务里设置 `busy` 前存在竞态窗口；② 初始租约只有 25 秒，用户输入密码耗时超过租约就会立刻触发看门狗 | 所有 `busy` 标志在进入 `Task` **之前同步置位**；守护端对过期租约给初始宽限、授权成功后立即重写 22 秒租约并续期 |
| B13 | 曾想照搬游戏本工具做核心/显存超频与电压滑块 | 实测 `SET_CLOCK_OFFSET` 连 0 MHz 都返回 `0x56`，电压与功耗墙写入在 root 下也返回 `0x1b/0x56/0x1f`；强制锁 P0 虽返回 `0x0` 但 RUSD 频率纹丝不动 | 本卡 GSP 固件锁死这些写入通道。按项目原则**不做假超频滑块**，并在后续版本中把禁用控件和对照表直接全部删干净 |

**思路小结**：① 黑苹果驱动栈很多接口没有现成头文件可用，**反汇编厂商 NVML 提取命令号、结构尺寸与字段偏移 + 官方开源 RM 头文件编译器 `offsetof` 交叉验证**是最高效可靠的路径；② 遇到 `0x1f/0x56/0x1b` 不要盲试写值，先分清是「尺寸不对」「掩码/权限不对」还是「GSP 固件根本没注册该命令」（解析 GSP ELF 的 32B 命令表项 `<cmd, paramSize, ...>` 可直接列出固件支持的全部命令与精确尺寸）；③ 涉及风扇这类硬件安全的写操作，必须默认假设上层 GUI 会崩溃或被强杀，用**独立守护 + 租约 + 温度上限 + 退出恢复**保证任何时候都退回安全曲线。

### 24.5 从源码构建、目录与致谢

```bash
# 方式一：克隆仓库后直接构建（只需 Xcode Command Line Tools）
cd Tools/40hxGen3
bash build.sh          # 输出 dist/40hxGen3.app（v0.1）
bash make-dmg.sh       # 输出 dist/40hxGen3-v0.1.dmg

# 运行自定义体检/修复脚本测试
xcrun clang -O2 -Wall -Wextra Sources/cmp40hx-gen3-helper.c -framework IOKit -framework CoreFoundation -o /tmp/gen3-helper
/tmp/gen3-helper status    # 只读查看链路
/tmp/gen3-helper sensors   # 只读查看温度与风扇
```

代码目录与模块对应关系见 [`Tools/40hxGen3/README.md`](Tools/40hxGen3/README.md)。图标为项目定制的黑苹果风格/涡轮风格图形素材，代码中的全部品牌字样已清理。

**借用与致谢**：
- **NullMoth**（macOS NVIDIA 驱动适配与 `nvmtl-smi`/RUSD 思路启发）：本工具读取的 NVRM 栈来自 NullMoth 移植，RUSD 通道与 macOS 用户态 RM 桥接方式参考了开源 RM / NullMoth 社区实现。
- **Cyridd / cmpunlocker**（`40HXUNLK.EFI` v3.1.5 FULL）：提供冷启动熔丝 shadow 解锁。
- **NVIDIA `open-gpu-kernel-modules` 620.70.06 公开头文件**（`cl00de.h`、`ctrl00de.h`、`ctrl2080perf.h`、`nv_escape.h` 等）：RUSD 布局、映射结构与命令常量来源；NVML 公开 `nvml.h` 接口语义参考。
- **Apple IOKit / Metal / SwiftUI 文档与公开 ABI**：用户客户端通信、`IOSurface` 跨设备纹理共享与图形渲染基础。


