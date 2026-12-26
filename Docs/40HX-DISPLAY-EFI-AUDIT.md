# CMP 40HX 显示解锁 EFI（`40HXDISP.EFI`）Bug 审计与交叉测试指南

> 审计对象：Cyridd/cmpunlocker 官方 Release **v3.2.0** 中的 `40HXUNLK.EFI`（改名为 `40HXDISP.EFI` 使用）
> - 大小：`513,024` 字节
> - SHA-256：`f2fb02a6e8f8683e5709b4c92725b58cfda77d0dbf41825b89f59fe0c2e31c2f`
> - Git 核对：tag `v3.2.0` = commit `929d740`；此后 `main` 分支仅 1 个提交且只改 `patch_vbios.py`，**Rust EFI 源码与二进制完全同版**，且该二进制里的问题在 `main` 最新代码中**均未修复**。
> - 方法：源码逐行审查 + Capstone x86_64 二进制反汇编/常量扫描 + NVIDIA `gsp_tu10x.bin`（RISC-V）反汇编 + Linux nouveau 官方显示/AUX 驱动（`auxgm200.c`、`gm200.c`、`tu102.c`）交叉对照 + ASUS CMP 40HX（`10de:1f0b` / `1043:8804`）实机日志验证。

---

## 第一部分：结论速览——为什么“换别人机器大概率也点不亮”，不只是本机环境问题

这份 EFI **本身就没有完成显示输出的完整闭环**。它设计目标是“早期启动实验性探针”（源码注释原话：`experimental ... display-output probe ... not a general display-enable implementation`），而不是一个能点亮屏幕的显示驱动初始化器。

它在二进制里实际做的事是：
1. 解开部分熔丝 PLM 门并修改部分易失 shadow（同时修改 PCIe Gen3/TTU/TPC 等解锁参数）；
2. 脉冲复位一次 PDISP（`PMC_ENABLE` bit30）；
3. 回放一段 RTX 2070 的 DispPLL + UPHY 校准序列（66 项固定常数），并复制 `SW_SYS_CAP`；
4. 扫 7 路 AUX（7 路全部超时）、写 GPIO/HPD 路由、配置 J5 焊盘为 I2C 模式。

**它没做的事（二进制 `.text` 常量扫描为 0 次实锤）：**

| 必需环节 | 代表寄存器（BAR0 偏移） | 在 `40HXDISP.EFI` `.text` 中出现次数 |
|---|---|---|
| DVI 的 TMDS 编码器 PLL / 控制 / PADCTL | `0x61c00c`、`0x61c1b8`、`0x61c014`、`0x61c138`、`0x61c130`、`0x61c1b0` | **全部为 0** |
| 显示 Head 输出使能 / 掩码 / SOR 链路输出控制 | `0x611db0`、`0x611dac`、`0x611cf0`、`0x611cec`、`0x611ce8`、`0x610078`、`0x610010`、`0x612300`、`0x61c10c` | **全部为 0** |
| 对照组（EFI 确实访问的寄存器） | `0x610000`、`0x21c04`、`0xd958`、`0x61c000` | 20 / 20 / 5 / 11（正常） |

换句话说：**EFI 只把 PDISP“前端”从熔丝里放了出来，物理输出编码器（TMDS/DVI）和显示头（Head EN/MSK/SOR 输出）根本没被使能。** 这些在 Windows 上本来要靠 V16/V19 软件 VBIOS 的 BIT 脚本 + 驱动 `nvlddmkm` 链路训练共同完成。所以单跑这个 EFI 指望 DVI 或 DP 直接出画面，在 Windows 和 macOS 上原理上都不成立。

---

## 第二部分：确凿的代码与逻辑 Bug（任何机器都会存在）

### Bug 1【假阳性上报】`AUXSTAT` 状态位掩码写错，且 `probed=true` 不代表成功
- 硬件真实位定义（nouveau `i2c_auxgm200.c` `gm200_i2c_aux_xfer` 明确写出）：
  - bit28（`0x10000000`）：`SINK_DETECT`（是否检测到对端 DP 设备，无此位直接返回 `-ENXIO`）
  - bits `[19:16]`（`0x000f0000`）：**AUX 回复码**（`0x80000` / `0x20000` 为成功/ACK 类）
  - bit8（`0x100`）：**AUX 事务超时 `-ETIMEDOUT`**
  - bits `[11:9]`（`0xe00`）：**总线错误 `-EIO`**
- 官方 EFI 的错误写法（`core/src/fuse/display.rs` 第 638–683 行，二进制 `0x1400109d0–0x140011b00` 一致）：
  - `io.mmio_write(stat_addr, 0x0000_0f00);` —— 往超时/错误位（bit8–11）写清除掩码，而不是操作回复状态位。
  - 成功条件写成 `if !bad(st) && (st & 0x0000_0f00) == 0` —— **只判断“没超时、没报总线错”，完全不判断 bits `[19:16]` 的 AUX 回复码是否为 ACK**。在另一台显示器/主板上，如果链路回了 NACK 或 DEFER（不触发超时位），它会把无效数据当成功读取 DPCD。
  - `port.dpcd_probed = true;`（对应日志 `probed=true`）在二进制 `0x14001117d` 处**刚拿到 AUX 信号量、还没发第一笔事务就被置 `true`**。
- **实机后果**：作者本机日志里 7 路 AUX 的 `auxstat_post` 全部为 `0x100`（**全部超时，且 bit28 sink-detect 全为 0**），`dpcd_w0` 全为 0，日志却打印 7 行 `probed=true`、最后照样给 `CMPUNLOCKER-FUSE: RESULT Ok(())`。

### Bug 2【通道错位重大嫌疑】标称 J1 的 `AUX3` 没有 Sink 检测，真正有信号的是 `AUX5/AUX6`
- 本机多次冷启动日志一致显示：
  - 探测**之前**（未被 EFI 改配置前）`stat_pre`：只有 `i=5 (AUX5)` 和 `i=6 (AUX6)` 为 `0x10000000`（bit28 `SINK_DETECT=1`）；其余 5 路（**包括注释声称的 J1 `AUX3`，即 `i=3`**）`stat_pre` 全为 `0`。
  - 官方源码注释写 J1 = `AUX3`，而 `patch_vbios.py` 给 J1 写的 DCB `i2c` 字段却是 **`6`**（注释却写 `i2c=6/AUX3`）。
- 如果硬件上 J1 DP 的 PMGR AUX 通道实际是 index 6（或 5）而非 3，那么 EFI 从头到尾**没探测对通道**；而且探测完 AUX5/6 后，原本有 sink 信号的 AUX5/6 也变成了超时 `0x100`——说明 EFI 强写的 `pad`（`(pad & !0xc001) | 2`）和 `HPD_IRQ`（`(cfg & !0x1ffff) | 0xfa`）配置序列可能反而破坏了原本有信号的通道状态。
- 另外 nouveau `gm200.c` 标明 Turing/GM200 有 **8** 路 AUX（`.aux = 8`），官方 EFI 写死 `PMGR_DP_AUX_COUNT = 7`，漏掉 AUX7。

### Bug 3【J5 `ready=true` 假阳性】`status()` 检查的是配置字回读，根本没读引脚电平
- `display.rs` 第 699 行：`const HPD_A: u32 = 0xd740;` —— 这是 **HPD0 的 `GPIO_IN_CNTL` 配置寄存器**，不是 GPIO14 电平输入寄存器（电平在 `0xd610 + 14*4 = 0xd648`）。
- `status()` 判断 `self.hpd & !GPIO_INPUT_READ != HPD_A_GPIO14_INV`（`GPIO_INPUT_READ = 1 << 9`，且把它注释成“随输入采样变化而屏蔽掉”）：
  - 本机实测回读 `hpd = 0x30e`（bit9 被置 1），屏蔽 bit9 后正好等于配置写入值 `0x10e`。
  - 说明 **bit9 也是配置/状态位被作者当成采样噪声忽略了**。整个 `J5Status::Ready` 条件全部是“刚才写的配置值读回来是否一致”——**哪怕 DVI 口根本没插显示器、HPD 完全没电，它也永远返回 `ready=true`**。
- 再加上 EFI 从不写 TMDS PLL / Head EN 寄存器，`J5 ready=true` 对 DVI 是否能点亮**没有任何参考价值**。

### Bug 4【GPIO HPD 路由错位 + 引脚重复映射】
- 注释写 `// DCB v4.1 mapping: IN3/4/5 -> GPIO27/17/18`，代码却写：
  - `0xd748`（这是 **IN2**，因为基址 `0xd740` = IN0，步长 4）写 `0x11b`（GPIO27）
  - `0xd74c`（**IN3**）写 `0x111`（GPIO17）
  - `0xd750`（**IN4**）写 `0x112`（GPIO18）
- 差了一路（IN2/3/4 vs 注释 IN3/4/5），且在写之前 `0xd758`（**IN6**）原值本来就是 `0x21b`（GPIO27），结果导致 **GPIO27 同时被路由到 IN2 和 IN6 两路 HPD**，可能造成 PDISP 内部 HPD 中断/事件路由混乱。

### Bug 5【错误路径不回滚熔丝 shadow，直接把半成品锁死】
- `core/src/fuse.rs` 的 `run()`：
  - `let work_result = execute_body(...)` 在打开 PLM 门后写了大量易失 shadow（Gen3、TTU、TPC、`FUSE_OPT_DEVID_SW_OVR_DIS`/`PCIE_DEVIDA`、显示禁用 shadow 等）。
  - 如果 `execute_body` 中途任一步返回 `Err`（例如显示校验 `ShadowVerify`、`WdataNonZero`、PCIe policy 读失败），外层只执行 `restore_gates` **关闭 PLM 门**并直接 `return report`，**从不把修改过的 shadow 写回原值**。
  - 结果：GPU 带着“改了一半的熔丝值 + 已锁死的 PLM 保护”进入后续启动，软件再也无法补救，极易引发后续工具 `NOT_READY` 或驱动初始化异常（本机 L6 日志实测复现过）。

### Bug 6【PLM 恢复判定放水】`gate_closed` 只看 bit4，7 个门全恢复残次也算成功
- `gate_closed(v)` 只判断 `(v & 0x10) == 0`。
- 7 个 gate 的 `canonical_closed` 分别为 `0xffffff8f`（5 个）和 `0xffffffcf`/`0xffffffcc`（PMGR 三个门），但本机恢复后读回**全是 `0xffffffef`**（普遍差 `0x60` 位没恢复）。
- 代码把与 `before` 不等的情况标为 `GateRestoreStatus::RestoredPartial`，而 `restore_gates` 的 `gates_ok` **把 `RestoredPartial` 也算通过**，最终照样 `RESULT Ok(())`。在不同主板上 PLM 只读位/粘性位行为不同，`before` 不同导致 `restore` 分支不同（`restore = if gate_closed(v) { v } else { canonical_closed }`），还存在跨机器不可复现性。

### Bug 7【显示结果与 PCIe/Gen3 结果强行捆绑，显示本身成功也可能报失败，反之亦然】
- `display::run` 位于 `execute_body`（`core/src/fuse.rs:937`）**末尾**，前面必须先通过：
  - PCIe Gen3 链路配置与回读校验（`ShadowVerify`、`CapabilityNotPersistent`、`check_native_full`）、TTU/TPC 解锁校验、SM speed select、SCP debug mode 等；
  - 若别人主板因为 CPU PCIe 通道分配、BIOS 链路训练限制、槽位 bifurcation 或 ReBAR 设置导致 Gen3 熔丝/lcap 校验不过，**代码根本走不到 `display::run`**（`report.display.ran = false`），或即使显示了 `lcap & 0xf < 3` 也会把整体 `report.result` 判为 `Err`。
- 反过来，`report.result = Ok(())` 只要求 PDISP 寄存器写成功、`j5_ready`（假阳性）和 `wdata==0`，**不要求任何一路 AUX 成功，也不要求检测到显示器**。因此 `RESULT Ok(())` 和 `FUSE_DISPLAY_V2 READY`（本机日志确认会出现）**都完全不代表屏幕能亮**。

---

## 第三部分：换“别人主板 / 别人系统”最容易触发的环境门槛（本轮重点新增）

下面这些不是逻辑小错，而是决定“换台电脑能不能跑到显示代码”的环境硬限制。要让别人帮测，必须先核对这份清单，否则他们很可能**连 `display::run` 都没执行就被拒了**，或者执行完被你误判为“同样无效”。

### Env 1【Above 4G / BAR 未预分配直接拒绝】（`core/src/pci.rs:125–142`）
`enable_bar` 只做“使能现有窗口”，**绝不自己分配 BAR 地址**：
- `low & !15 == 0` → 返回 `BarError::Zero`（拒绝执行）。
- BAR0 为 64-bit 类型且高 32 位非零（位于 4GB 以上）→ 返回 `BarError::Above4G`（拒绝）。
- `base + 0x900000 > 4GB` → 返回 `BarError::InvalidWindow` / `Mmio::new` 返回 `Status::UNSUPPORTED`（`hardware.rs:412` 明确限制 `base: u32` 且 `base + 0x900000 <= 0x100000000`）。

**对测试者的影响**：
- 主板 BIOS 若因 `Above 4G Decoding` 关闭 + 开了 Resizable BAR/大显存窗口冲突，导致副卡 BAR0 在 POST 阶段未分配（或 Windows/Linux 下常见 Code 12 的环境），EFI 直接拒绝运行。
- 主板 BIOS 若设置“非主显卡不运行 Option ROM / CSM 关闭且 OpROM policy 限制”导致副卡 BAR 未就绪，同样直接失败。

### Env 2【VT-d / IOMMU / Pre-Boot DMA Protection 门禁】（`app/src/unlock.rs:303–325`）
- 修改 GPU 之前，对每个目标 GPU 调用 `IommuSession::open(...)`；失败则打印：
  `IOMMU_ERROR ... disable Intel VT-d / Pre-Boot DMA Protection in BIOS`
  并**直接中止整个程序**（`return Err(status)`）。
- Intel 12/13/14 代平台、部分笔记本以及开启 Windows 内核隔离/DMA 保护的主板，BIOS 默认开 VT-d + Pre-Boot DMA Protection，测试者不改 BIOS 设置就会卡在这一步（跟显示无关）。

### Env 3【严格板卡数量与 Subsystem ID 限制，不符则“静默退回无显示模式”】（`core/src/fuse.rs:168–173`，`app/src/unlock.rs:149–160`）
- `on_board(targets, subsystem)` 只有满足 **`targets == 1` 且 `subsystem == 0x88041043`（华硕 CG161P）** 才允许 `AsusDisplay` profile，否则返回 `Profile::Standard`。
- `targets` 只统计 PCI ID 为 `10de:1f0b` 的卡（插一张 RTX 显卡不会增加 `targets`，这点没问题；但**插两张 1F0B 的 40HX** 会让 `targets == 2`，静默跳过显示解锁）。
- 若卡被子系统 ID 不同（非华硕 8804）或者 **VBIOS 已经硬件改 ID 为 `1F06`/`1F07`**，则 `discover_all`（只认 `1F0B`）会找不到卡，直接 `GPU_NOT_FOUND`。
- 静默退回 `Standard` 时：日志打 `FUSE_DISPLAY_SKIPPED`（仅当 profile 有 expected_swap 时）或**连 `FUSE_DISPLAY_SKIPPED` 都不打印**（`display.ran == false` 且 `expected_swap` 为 `None` 时——看 `app/src/fuse.rs:203` 的 `else if` 分支，**普通 `AsusDisplay` 的 `expected_swap()` 是 `None`，所以 profile 退回 `Standard` 后日志里不会有任何 `FUSE_DISPLAY` 行，只有 `CMPUNLOCKER-FUSE: RESULT Ok(())`**！）。
  - **这是跨机测试最容易被坑的地方**：别人跑完看到满屏 `Ok(())` 和 `RESULT Ok(())`，以为跑了解锁，实际 `profile` 在入口就被降级成 `Standard` 根本没跑显示代码！
  - 辨别方法：必须看日志开头 **`CMPUNLOCKER-DISPLAY: targets=... subsystem=... profile=...` 这一行**！如果 `profile=Standard` 就是没跑显示解锁。

### Env 4【配置文件严格字节匹配 + V2 配置缺 swap 反噬】（`core/src/fuse.rs:199–238`）
- `\EFI\40HX\DISPLAY.CFG` 必须与下列字节**逐字节完全一致**（含末尾 `\n`，拒绝 Windows CRLF `\r\n`、拒绝 BOM、拒绝无末尾换行）：
  - `CMP40HX_DISPLAY_V1=1\n`
  - `CMP40HX_DISPLAY_V2=1F06\n` 或 `CMP40HX_DISPLAY_V2=1F07\n`
- 写 `V2` 时，若 `DEVID.CFG` 没有同时开启 `devid_swap=true`，`display_profile(options, policy, swap=false)` 会因 `requested.expected_swap().is_some() != swap` 为 true 而**直接返回 `Profile::Standard`（关闭显示初始化）**。
- 若找不到 `DISPLAY.CFG` 文件且命令行没传 `--experimental-display` 或 `--no-display` 误传，显示默认不启用。

### Env 5【参数与启动方式陷阱】
- **不传 `--return-to-bootloader` 会去找 Windows**：默认 `handoff::windows()` 去找 `\EFI\Microsoft\Boot\bootmgfw.efi`（`app/src/handoff.rs:12`）并 `boot::start_image` 启动 Windows。在没有装 Windows 的机器（纯黑苹果或 Linux 机）上会报 `WINDOWS_PREPARE_FAILED` 失败退出，或者意外启动别人机器上的 Windows。
- **从 UEFI Shell 运行 vs 从 OpenCore `Misc.Tools` 运行差异**：从 OC 启动有 OC 的 RootBridge/内存映射环境；从某些 BIOS 自带 UEFI Shell 启动时，`Pci::discover_all` 的 RootBridge 协议获取失败会回退 `CF8/CFC` 端口（仅 segment 0）。在多 PCIe 域或复杂总线下行为不同。
- **同一上电周期重复执行 / 冷热启动差异**：
  - 熔丝 shadow 与 PLM 是易失的，在暖重启（Reset）下**保持上次修改**，冷启动（完全断电）才从 OTP 重新加载。
  - 本机实测：先跑显示解锁 EFI、退回 OC 后再跑原版 v3.1.5 Gen3 EFI，后者会因熔丝状态已被改动而报 **`NOT_READY`** 中止并要求断电重来。
  - 测试者如果习惯性“点一下 EFI → 回 OC 又点 Gen3 EFI → 不行再点一次”，第二次必挂或状态混乱。**每次测试必须完全关机断电（建议关机后拔电源线或关电源开关等 10 秒）再开一次机，只运行一次 EFI 就进系统。**

### Env 6【macOS 特有的环境约束（如果测试者在 macOS 下测）】
- 官方这套显示解锁主要面向 Windows/Linux 非 GSP 路径设计。macOS 宿主 RM（NullMoth/L6 或黑苹果原生驱动）**必须开启 GSP** 才能提供 Metal 3D，且 macOS 的显示栈（NVKMS / NVRMFB）依赖 GSP 报告的显示头数（`numHeads`）和 DCB 连接器表。
- 实测在 macOS 下：
  - 即使 EFI 跑完显示初始化（`pdisp_cls=0xc5700400`、`0x21c04=0`），GSP 内部 `INTERNAL_DISPLAY_GET_IP_VERSION` 仍返回 `NV_ERR_NOT_SUPPORTED (0x56)`，host RM 会把显示引擎类 `0x73` 从类列表移除，`heads=0`。
  - 强行在驱动里绕过该检查会导致 `0x73` 对象创建失败（`0x56`）并可能干扰 40HX 的 Metal 加速（实测出现 Metal 设备掉成只剩 Intel 核显）。
  - 因此 **macOS 下验证显示解锁天然比 Windows 多一层 GSP/VBIOS 缓存墙**，如果目标是快速验证 EFI 本身的显示逻辑，应该优先让测试者在 **Windows 10/11 + 驱动层配合方案** 下测试。

---

## 第四部分：给协助测试者的标准化测试流程（怎么测才不冤枉它、不被假日志骗）

### 1. 测试前环境核对表（不满足条件先改 BIOS，不要急着下结论）
- 显卡确认是 ASUS CMP 40HX，PCI ID 为 `10DE:1F0B`，Subsys 为 `1043:8804`，且**只插一张 1F0B**（Windows 设备管理器或 GPU-Z 核对，不要用软件伪装后的 Device ID 判断）。
- 记录卡内 SPI ROM 是否为官方原版（`patch_vbios.py` 不修改版本号字段，所以 GPU-Z 看到 `90.06.67.00.06` **不能证明 ROM 是原版**；需要 dump ROM 算 SHA-256：原版应为 `980b52f4…` 或 `da1bf8b3…`；若刷过 V16 会变成 `15c77497…`、V19 为 `dfe7ed94…`/`b295b4ac…`）。**官方明确警告 V16/V19 不可刷入 SPI ROM**——如果测试者已经刷了 V16/V19 到 SPI，测试结果不可信（POST 时钟表异常 + 身份不一致）。
- BIOS 设置建议：
  - 主显示设备固定为 **IGFX（核显）** 或独立主显卡，核显显示器接好，保证 OC/BIOS 画面稳定。
  - `Above 4G Decoding` 开启（确保 BAR0 被正常分配且低于 4GB），`Resizable BAR` 可分别记录开/关状态（ReBAR 影响 BAR1/4GB 窗口布局）。
  - `VT-d` 和 `Pre-Boot DMA Protection`（Intel）或 `IOMMU`（AMD）暂时**关闭**以排除 Env 2 拦截。
  - 确认 `CMP40HX` 的 BAR0 在 UEFI 阶段已被分配且位于 4GB 以下。
- 命令行参数必须带 **`--return-to-bootloader --experimental-display`**（从 OpenCore `Misc.Tools` 运行时，退回 OC 后只选一次系统启动项，不要重复点击 EFI 工具）。

### 2. 验证判定标准（按“证据强度”从低到高，拒绝被 EFI 自报成功误导）
| 检查项 | 看什么文件/指标 | 真成功标准 | 假成功/无效标志 |
|---|---|---|---|
| ① 确实进入了显示 profile | 日志 `CMPUNLOCKER-DISPLAY:` 行 | `profile=AsusDisplay`（或对应 V2 profile）且 `targets=1` | `profile=Standard`（**后面根本没有显示解锁**，即便最后 `RESULT Ok(())` 也是假的） |
| ② PDISP 前端放出 | `post_pmc.pdisp_cls` / `post_gates.pdisp_cls` | 等于 `0xc5700400`（而非 `0xbadf1301` 或 `0`） | `0xbadf1301` 或 `pdisp_cls=0` |
| ③ DP AUX 真通（关键硬指标） | `FUSE_DISPLAY_AUX` 行的 `stat_post`、`stat_pre`、`dpcd` | **`stat_post` bit28（`0x10000000`）= 1**，bit8（`0x100` 超时）= 0，且 **`dpcd` 非全 0**（如 DPCD `0x00` 应为 `0x14`/`0x12` 等 DP 版本号） | 日志里 `probed=true` 但 `stat` = `0x100`（超时）或 `dpcd=00000000`（**本机目前全是这种情况，属于 AUX 未通**） |
| ④ 监控器 HPD 真触发 | 运行时实时读 GPIO 电平寄存器 `0xd610 + pin*4`（**不是** EFI 日志里的 `hpd`/`0xd740`） | 插拔 40HX 输出线时对应 GPIO 位发生电平翻转（GPIO17 对应 DP、GPIO14 对应 DVI） | `ready=true` / `hpd=0x30e`（只是配置字，不能证明插线） |
| ⑤ 真正的画面输出 | 操作系统是否枚举出显示连接器/模式（Windows 显示设置 / Linux `xrandr` / macOS `system_profiler SPDisplaysDataType`），物理口是否有 TMDS/DP 信号 | 系统识别到外接显示器 EDID 并点亮屏幕 | 只有 `FUSE_DISPLAY_V2 READY`（它只检查寄存器，没碰输出级） |

### 3. 给测试者收集诊断包的最小清单
让别人帮忙测试后，请他打包发回以下信息，就能立刻定位卡在哪一层，而不是只说一句“没亮”：
1. ESP 分区 `\EFI\40HX\LOGS\` 下**本次测试生成的最新 `.LOG` 全文**（注意区分文件名编号递增与时间，不要拿上次开机的旧日志）。
2. 使用的参数与配置文件内容：是否传了 `--return-to-bootloader --experimental-display`；`\EFI\40HX\` 目录下有没有 `DISPLAY.CFG` / `DEVID.CFG`（有的话发原始字节十六进制，检查是不是 CRLF）。
3. 卡的真实信息：PCI Device ID、Subsystem ID（`1043:8804` 还是其他）、当前 DCB/VBIOS 是否原版（或 ROM SHA-256）、用的 Windows/Linux/macOS 版本和显卡驱动版本。
4. 接线信息：显示器接的是 **J1（DP 梯形口）还是 J5（DVI-D 双排针口）**，是直连 DP 还是 DVI 转 HDMI 被动转接；显示器输入源是否手动切到对应口。
5. 测试结果一句话：EFI 屏幕输出最后一屏截图（看有没有 `IOMMU_ERROR`、`PROFILE=Standard`、`NOT_READY`、`ShadowVerify`、`CapabilityNotPersistent` 等中止原因）+ 进系统后设备管理器/`xrandr` 是否多出新连接器。

---

## 附：本机已实测确认的关键事实（供对照）
- 当前机器 PCI 硬件 ID 为 `10DE:1F0B`（macOS 下 OC `DeviceProperties` 注入的 `device-id=1F02` 仅为属性伪装，UEFI 下硬件配置空间 ID 仍是 `1F0B`，不影响 EFI 门禁）。
- 当前 SPI ROM 经 PROM 窗口实时导出验证：前 327,168 字节 SHA-256 = `da1bf8b337ccf3a45228dd22b2e6576adf3940f598bf2c9acf191c53acfb5981`，属于官方原版变体（**非 V16/V19**）。
- 当前 EFI 入口配置：OC `Misc.Tools` → `CMP40HX Display Unlock Test (EFI)`，`Path = 40HXDISP.EFI`，`Arguments = --return-to-bootloader --experimental-display`，`Enabled = true`。
