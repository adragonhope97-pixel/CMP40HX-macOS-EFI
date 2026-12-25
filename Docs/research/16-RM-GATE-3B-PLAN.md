# 16. RM 设备门禁（3b）主线计划：从「0xF 归因」到单点受控实验

> 状态：**H7 根因已由 22:14 实机确认（`decode-off-explains-allF = Yes`）；上游 17.4MB 修复版经 OC 注入未加载（23:19 审计），23:20 已回滚至自研 NVRM v0.3.0 基线，待换路径验证 RM 门禁**
> 日期：2026-12-23
> 关联：`11-RM-GATE-CORRECTION.md`、`Docs/RM-DEVICE-ADMISSION.md`、
> `Tools/nvrm-patch/0001-headless-3d-skip-raster.patch`、`Tools/CMP40HX-NVRM/README.md`

## 1. 一句话结论

2026-12-23 的自研 NVRM 实测已经把「RM 门禁过不了」拆解为**唯一未决变量**：
**在内存解码与 D0 已就绪、PMC 活体可读且 TU106 HAL 匹配的前提下，读一次 PDISP 显示
寄存器（`BAR0 + 0x616330`）是否会把卡打掉。**

若被打掉 → 11-01 的 `0xF = NV_ERR_GPU_IS_LOST` 归因坐实，补丁
`0001-headless-3d-skip-raster` 方向正确；若存活 → 排除显示寄存器，转向 RM 自身路径
与签名政策。

## 2. 为什么「不支持 CMP」已被彻底证伪

`rm_is_supported_device()`（open-gpu-kernel-modules 620.70.06，`osapi.c:3221`）不查 PCI ID
表，只做三件事：映射 BAR0 首页 → 读 `PMC_BOOT_0 / BOOT_1 / BOOT_42` → 两者全
`0xFFFFFFFF` 返回 `0xF`（`NV_ERR_GPU_IS_LOST`）；否则用 `BOOT_0/42` 查 HAL
（`hal_mgr.c` 按 `ARCH=0x16, IMPL=6` 匹配 TU106）。

2026-12-23 20:58 实机审计（自研 `NVRM.kext 0.1.0`，日志
`Logs/CMP40HX-audit-20261223-205807.log`）给出活体基线：

| 门禁输入 | 实测值 | 判定 |
|---|---|---|
| `PCI command` | `0x0006`（内存解码 + 总线主控） | H1（解码未开）已排除 |
| `PMCSR` | `0x0008`（D0） | H2（D3hot）已排除 |
| `PMC_BOOT_0` | `0x165F0001` | 非全 F，卡应答寄存器读 |
| `PMC_BOOT_42` | `0x166A0000` | 非全 F |
| `arch / impl` | `0x16 / 0x6` → `is-tu106 = true` | TU106 HAL 存在 |
| `NVRM,verdict` / `CMP40HX,verdict` | `PMC_ALIVE` / `GPU_ALIVE` | 活体基线成立 |

因此，**在干净状态下 RM 门禁的两个条件（活体 + HAL）全部满足**。11-01 之所以读到
全 F，一定是自研 NVRM 没做、而 NullMoth 做了的某个动作把卡打掉了。

## 3. 二进制级静态取证（本轮新增，L3）

从已校验的 `nullmoth-nvidia-2.6.5.tar.gz` 解包 `NVRM.kext`，
SHA-256 `51621ea4ae7ff09d829da64fec9d62ada2589e54b7c91e25bc39c9f1d4d47b2e`
（与 `15-BINARY-LEVEL-BUG-AUDIT.md` 官方值吻合）。在 `__TEXT` 中检索 32 位立即数
`0x00616330`（小端 `30 63 61 00`），并按 `LC_SYMTAB` 归属到符号：

| 文件偏移 | 归属函数 | 函数内偏移 | 指令字节（节选） | 含义 |
|---|---|---|---|---|
| `0xbc90` | `NVRM::measureBootRaster()` | `+0x160` | `44 8b b4 01 30 63 61 00` | `mov r14d, [rcx + rax + 0x616330]` |
| `0xbc9e` | `NVRM::measureBootRaster()` | `+0x16e` | `8b 9c 01 30 63 61 00` | `mov ebx, [rcx + rax + 0x616330]` |
| `0xbd75` | `NVRM::measureBootRaster()` | `+0x245` | `8b 8c 11 30 63 61 00` | `mov ecx, [rcx + rdx + 0x616330]` |
| `0xc334` | `NVRM::headWatch(void *)` | `+0x174` | `41 8b 85 30 63 61 00` | `mov eax, [r13 + 0x616330]` |
| `0x17dd27` | `_kdispReadRgLineCountAndFrameCount_v03_00_KERNEL` | `+0x37` | `81 c2 30 63 61 00` | `add edx, 0x616330` |

**结论（L3）**：NullMoth 2.6.5 在 `autoGo()` 调度的 `measureBootRaster()` 和
`headWatch` 中，**4 次直接读 `BAR0 + 0x616330`**（PDISP vline, head 0）。CMP 40HX 是
PCI class `0302` 的 headless 3D 控制器，没有显示引擎；该地址本不该存在。
这与 `0001-headless-3d-skip-raster.patch` 跳过这两个函数的目标完全吻合，
也与探针 `-cmpprobedisp` 使用的地址一致。

## 4. 因果链（待最后一步实验坐实）

```
NullMoth 2.6.5 加载（11-01 时签名政策尚未拦截）
  └─ autoGo() → measureBootRaster() + headWatch()
       └─ 4 次读 BAR0 + 0x616330（PDISP 显示寄存器，headless 卡无此引擎）
            └─ [假设 H9] 读操作把卡打掉 / 拉离总线
                 └─ go(2) → rm_is_supported_device()
                      └─ PMC_BOOT_0/42 读出全 F
                           └─ "fallen off the bus" → 0xF = NV_ERR_GPU_IS_LOST
                                └─ "RM will not drive device 0x1f0b - stopping, card untouched"
```

对照：自研 NVRM 0.1.0 不读显示寄存器，只开内存解码 + D0 + 读 PMC → `PMC_ALIVE`。

> 旁证（11-28 起）：NullMoth 四件套被 `invalid codeful kernel extension` 政策拦截，
> RM 代码根本没运行。因此当前不能直接用 NullMoth 复现 11-01 的 0xF，
> 必须先解决签名政策或改用受控自研驱动做单点实验。

## 5. 决定性实验：`-cmpprobedisp`（自研 NVRM v0.2.0）

由于探针 `CMP40HXAccelerator` 的 `IOProbeScore=40000` 低于 NVRM `60000`，
探针不会被实例化，原 `-cmpprobedisp` 开关无法触发。已在自研 `NVRM.cpp` v0.2.0
中移植同款受控测试（**默认关闭**，仅显式传入 `-cmpprobedisp` 时执行）：

1. 读 `PMC_BOOT_0` → `fPmcBeforeDisp`
2. 读 `BAR0 + 0x616330` → `fDispValue`（与 NullMoth 同地址）
3. `IOSleep(100)`
4. 再读 `PMC_BOOT_0`、`PMC_BOOT_42` → `fPmcAfterDisp`、`fPmc42AfterDisp`
5. 发布 `NVRM,disp-test` / `NVRM,disp-read-kills-card` / 前后 PMC 值到 IORegistry

判据：

| `NVRM,disp-read-kills-card` | 结论 | 下一步 |
|---|---|---|
| `true`（读前活、读后 `BOOT_0` 与 `BOOT_42` 均全 F） | **H9 坐实**：显示寄存器读杀卡 | 构建/部署 `0001-headless-3d-skip-raster`，或自研驱动继续沿 RM 准入路线推进 |
| `false`（读后仍活） | 排除显示寄存器读 | 转向 RM 自身路径、11-28 签名政策、ASPM/时序等假设 |

操作步骤、风险与回滚见 `Tools/CMP40HX-NVRM/README.md` 的「v0.2.0：3b 受控实验」节。
**注意**：实验完必须立即移除 `-cmpprobedisp`，避免每次启动都读该寄存器。

> 2026-12-23 实机补充：本机 SIP 全开，`sudo nvram boot-args=...` 会报
> `(iokit/common) not permitted`。本机 boot-args 由 OpenCore 从 ESP
> `config.plist` 的 `NVRAM → Add → 7C436110-…:boot-args` 注入（`Delete` 含
> `boot-args`，每次启动都会重写），因此改用一键脚本
> `Tools/CMP40HX-disp-test.command`（`on` / `off` / `status`，无需 sudo，自动备份并 lint）：
>
> ```bash
> bash "/Volumes/系统/CMP40HX-disp-test.command" on     # 重启后生效
> bash "/Volumes/系统/CMP40HX-7layer-audit.command"
> bash "/Volumes/系统/CMP40HX-disp-test.command" off    # 实验后移除
> ```
>
> 分支 C 的回滚因此也改为：恢复模式终端删除/编辑 ESP `config.plist` 中该参数，
> 或在重启进系统后执行 `CMP40HX-disp-test.command off`。

## 6. 分支与 Exit Criteria

| 分支 |  Exit Criteria |
|---|---|
| A. H9 成立 | 拿到 `disp-read-kills-card=true` 的 IORegistry 证据；3b 根因定案；进入 NullMoth 补丁构建 + 签名政策复验 |
| B. H9 不成立 | 拿到 `disp-read-kills-card=false`；排除显示寄存器，重新排序 H1–H6 与 RM/GSP 路径 |
| C. 实验触发 panic / 无法进系统 | 恢复模式 `nvram -d boot-args` 回滚；这本身也是「该寄存器不可读」的强证据，转分支 A |

## 7. 证据分级

| 证据 | 等级 |
|---|---|
| `0xF = NV_ERR_GPU_IS_LOST`、`osapi.c` 无 PCI ID 表、`hal_mgr.c` 按 ARCH/IMPL 匹配 | L3（源码） |
| NullMoth 2.6.5 二进制 4 处读 `BAR0+0x616330`（`measureBootRaster`/`headWatch`） | **L3（本轮二进制反汇编取证）** |
| 自研 NVRM 0.1.0 `PMC_ALIVE` / `GPU_ALIVE` / `is-tu106=true` / `PCI command=6` / `D0` | L4（实机，2026-12-23 20:58） |
| 「读 `0x616330` 会把卡打掉」 | **待 L4 受控实验** |

> 结论边界：`PMC_ALIVE` 只证明卡在 macOS 下响应 PMC 寄存器读，
> **不等于 RM 通过、GSP 加载或 Metal 可用**。

## 8. 实机结果（2026-12-23 21:55，分支 B）与主线转向

审计日志：`Logs/CMP40HX-audit-20261223-215513.log`（本机原件
`~/Desktop/CMP40HX-audit-20261223-215513.log`）。`com.cmp40hx.nvrm (0.2.0)` 加载并实例化，
`-cmpprobedisp` 确实执行：

| 属性 | 实测值 | 含义 |
|---|---|---|
| `NVRM,disp-test` | `ran (-cmpprobedisp)` | 实验命中 |
| `NVRM,disp-reg-value` | `0xbadf1301`（低 32 位） | `BAR0+0x616330` 可读，非全 F |
| `NVRM,pmc-before-disp` | `0x165F0001` | 读前活 |
| `NVRM,pmc-after-disp` | `0x165F0001` | 读后不变 |
| `NVRM,pmc42-after-disp` | `0x166A0000` | 读后不变 |
| `NVRM,disp-read-kills-card` | `No` | **H9 证伪** |
| `NVRM,verdict` / `CMP40HX,verdict` | `PMC_ALIVE` / `GPU_ALIVE` | 卡存活，无 panic，无 `fallen off the bus` |

**判定：走分支 B。** 「在内存解码 + D0 就绪时单次读 `0x616330` 把卡打掉」不成立。
（边界：这不能排除 NullMoth 完整 `measureBootRaster()`/`headWatch()` 序列中其他读/写或
持续轮询的副作用；只否定了单点读这一具体机制。）

### 8.1 新的头号假设 H7：RM 门禁在内存解码未开时读 BAR0

`Tools/nvrm-patch/0001-headless-3d-skip-raster.patch` 中 `nvrmLogPmcRegisters()` 的源码注释
已给出与全部实测自洽的机制（L3）：

> `osapi.c` 映射 BAR0 窗口时不碰 PCI command 寄存器，而 `go(2)` 要到 pass 1 之后才开内存解码；
> 解码关闭时 BAR 读返回全 F，与「卡掉线」不可区分，门禁因此报 `NV_ERR_GPU_IS_LOST (0xF)`。

对照表（12-23 双次实测）：

| 路径 | 内存解码 | PMC_BOOT_0 / BOOT_42 | 结果 |
|---|---|---|---|
| 自研 NVRM 0.1.0 / 0.2.0（`setMemoryEnable(true)` + D0 在前） | 开（`cmd=0x6`） | `0x165F0001` / `0x166A0000` | `PMC_ALIVE` |
| NullMoth 11-01（门禁在 `go(2)` pass 1 之前读 PMC） | 未确认，疑关 | 全 F | `0xF GPU_IS_LOST` |

H7 同时也是「为什么不需要卡物理损坏就能解释 0xF」的最简解释，且**不依赖显示寄存器读**。

### 8.2 下一步（按投入产出排序）

1. ~~**复验 H7 机制（低成本，1 次受控重启）**~~ → **已完成，见 §9**：22:14 实机 `decode-off-explains-allF = Yes`，H7 由 L3 升为 L4 实机证据。
2. **让 NullMoth 的 RM 真正跑起来（L4→L3b 闭环的前提）**：11-28 起 `/L/E` 的 ad-hoc
   kext 被 `invalid codeful kernel extension` 政策拦截；自研 kext 走 OC 注入可加载，但
   NullMoth NVRM 二进制缺 `__DATA,__kmod_info` 段（15 号 A4），不能简单照搬。
   需以 `0001-headless-3d-skip-raster.patch` 为基础构建带 `__kmod_info` 段的版本，
   或在自研驱动侧继续沿 RM 准入等价检查推进。
3. **重新排序其余假设**：H3（上电稳定期，已被 12s 轮询部分覆盖）、H5（ASPM/L1 子状态，
   长时间负载下链路掉）、H6（矿卡 BIOS 上电序列）仍在待验队列；H1/H2/H9 已排除或证伪。

## 9. 实机结果（2026-12-23 22:14，H7 确认，3b 根因定案）

审计日志：`Logs/CMP40HX-audit-20261223-221457.log`（本机原件
`~/Desktop/40hx_driver/CMP40HX-audit-20261223-221457.log`）。`nvram boot-args` 确认
`-cmpprobedecode` 已注入，`com.cmp40hx.nvrm (0.3.0)` 加载并实例化：

| 属性 | 实测值 | 含义 |
|---|---|---|
| `NVRM,decode-test` | `ran (-cmpprobedecode)` | 实验命中 |
| `NVRM,decode-off-cmd` / `NVRM,decode-restored-cmd` | `4` / `6` | 清/复 PCI command bit1（内存解码） |
| `NVRM,decode-off-pmc0` / `NVRM,decode-off-pmc42` | `18446744073709551615` (`0xFFFFFFFFFFFFFFFF`，低 32 位 `0xFFFFFFFF`) | **解码关闭 → BAR0 读全 F** |
| `NVRM,decode-restored-pmc0` / `NVRM,decode-restored-pmc42` | `375390369` (`0x165F0001`) / `376049664` (`0x166A0000`) | **解码恢复 → PMC 立即复活** |
| `NVRM,decode-off-explains-allF` | **`Yes`** | **H7 由 L3 升为 L4 实机证据** |
| `NVRM,verdict` / `CMP40HX,verdict` | `PMC_ALIVE` / `GPU_ALIVE` | 卡存活，无 panic，无 `fallen off the bus` |

**判定：H7 成立。** 11-01 日志中的 `fallen off the bus` + `rm_is_supported_device -> 0xf`
可由「`osapi.c` 映射 BAR0 时内存解码未开 → BAR 读全 F → 门禁误判 GPU_IS_LOST」完整解释，
**不依赖显示寄存器读、也不需要卡物理损坏**。这直接命中
`Tools/nvrm-patch/0001-headless-3d-skip-raster.patch` 中 `nvrmLogPmcRegisters()` 在
`rm_is_supported_device()` 之前 `setMemoryEnable(true)` 的修复点。

### 9.1 下一步（进入修复落地）

1. ~~**构建/部署带 H7 修复的 NullMoth NVRM**~~ → **已完成（22:27）**：上游
   `nullmoth/nvidia-macos-driver` @ `87e524ab` + `open-gpu-kernel-modules` @ `620.70.06`
   应用 `Tools/nvrm-patch/0001-headless-3d-skip-raster.patch`（门禁前 `setMemoryEnable(true)` +
   headless 0302 跳过 raster/headWatch）与 `0002-oc-kmod-info.patch`（替换 clang 21 下不生成
   段的 `KMOD_EXPLICIT_DECL`，显式 `__DATA,__kmod_info` 196B + `_kmod_info` 符号）。
   RM 1121/1121、KMS 225/225、NVRM 链接 0 warnings，ad-hoc 签名后 SHA
   `4fa63ba5…f8fde8`；`Tools/CMP40HX-deploy-h7-nvrm.command deploy` 已部署至 ESP，
   原自研 NVRM 备份 `~/Desktop/CMP40HX-NVRM-backup-20261223-224327.kext`。
   **待重启验证 L3b**。
2. **突破签名政策**：22:35 实机证明沿用 `com.nullmoth.NVRM` 时 OC 注入同样被挡
   （`/L/E` 同名 2.6.5 被 `kernelmanagerd` 反复 `Authenticating extension failed`，
   受限查找表连带拦截同 ID kext）；22:43 改为全新等长 bundle ID `com.cmp40hx.nvrm7`
   （Info.plist 两处 + `__kmod_info.name`）重新出包部署，经三遍核查一致，
   重启后以 `kmutil showloaded | grep -i nvrm7` 验证。
3. **闭环验证**：NullMoth 加载后跑七层审计，目标 `L3b PASS`（出现 `pmc: BOOT_0=0x165f0001
   cmd=0x0006`，无 `0xf`）→ 再补齐同版本 `NVAccel`/`NVRMFB`/`NVRMAGDC` 与用户态冲 `L4 GSP` → `L5/L6`。
4. ~~**回滚实验开关**~~ → **已完成（22:21）**：`Tools/CMP40HX-disp-test.command clear`
   已移除 `-cmpprobedecode`（备份 `~/Desktop/40hx_driver/CMP40HX-config-before--cmpprobedecode-20261223-222129.plist`）。

### 9.2 上游修复版 OC 注入受阻（2026-12-23 22:35–23:19，已回滚）

按 §9.1 构建的上游 `87e524ab` + `0001` + `0002` 版 `NVRM.kext`（17,409,360 B，SHA
`4fa63ba5…f8fde8`）在三次重启中均**未出现在 `kmutil showloaded`**：
`com.nullmoth.NVRM`（22:35）与全新等长 ID `com.cmp40hx.nvrm7`（23:05）结果相同；
-clean 重签部署（去 AppleDouble / `xattr -cr` / root:wheel / ad-hoc 重签）仍未加载。

排除项（均经实测）：
- `__DATA,__kmod_info` 196B 段、`_kmod_info` 符号、`start=0x570`/`stop=0x580` 与已验收自研驱动同构；
- `nm -u` 全为系统 KPI，无未解析内部符号；
- `Info.plist` lint OK、`Kernel->Add[9]` 条目 `Enabled=true`、`BundlePath=NVRM.kext`；
- ESP `config.plist` 与 boot-args 正确，`-cmpprobedecode` 已清；
- `/L/E` 旧 2.6.5 四件套 `Bad code signature` 循环重试属 AuxKC 路径，与 OC 注入无关；
- `Misc->Debug->Target=3` 未在 `EFI/OC/Logs` 产出日志（日志目录已建，仍为空）。

结论：**差异集中在 17.4MB 上游二进制与 57KB 自研驱动之间**（同一 `Kernel->Add` 条目下
自研 v0.3.0 可加载，上游构建不可加载）；bundle ID、签名、AppleDouble 不是根因。
`kmutil load -v` 的 `Bad code signature` 为 ad-hoc 在 AuxKC 路径的通病，不能用于判定 OC 注入。

23:20 已按 `~/Desktop/40hx_driver/CMP40HX-NVRM-backup-20261223-222744.kext`
恢复自研 `com.cmp40hx.nvrm (0.3.0)`（SHA `647fc703…27e3`），三遍核查通过，待重启复核
`PMC_ALIVE`。审计留档：`Logs/CMP40HX-audit-20261223-231918.log`。

**后续路径（已选 ③）**：① 抓 OpenCore verbose 启动画面/Target 日志定位注入拒绝点；
② 裁剪上游 kext 内嵌 shader 数据做「仅门禁验证」最小包（验证 `rm_is_supported_device`
是否过，不跑 GSP）；③ **在自研驱动侧继续沿 RM 等价准入检查推进**。

### 9.3 自研驱动侧 RM 等价门禁（v0.4.0，23:28 已部署待重启）

按 `open-gpu-kernel-modules 620.70.06` 逐行等价实现 `rm_is_supported_device()`：

- 修正 `decodeHAL()`：从 **`PMC_BOOT_42`** 解 arch/impl（`nv_ref.h:152/163/184`：
  `ARCHITECTURE 29:24 = 0x16`、`IMPLEMENTATION 23:20 = 0x06`，与 `hal_mgr.c:141-142`
  一致）；旧版从 `BOOT_0` 解 impl 得 `0x5`，口径与 RM 不符。
- 新增 `rmGateEquivalent()`：按 `osapi.c:3221` 五步计算 `NV_STATUS` 等价码
  （`0x0 NV_OK` / `0xF NV_ERR_GPU_IS_LOST` / `0x56 NV_ERR_NOT_SUPPORTED` /
  `0x59 NV_ERR_OPERATING_SYSTEM`），发布 `NVRM,rm-gate` 与 `NVRM,rm-gate-status`；
  **不伪造 RM 日志**，七层审计 L3b 读取该口径并明确标注「等价计算」。
- 新增默认关闭的 `-cmpprobedecodegate`（`CMP40HX-disp-test.command decodegate on|off`
  管理）：关解码/恢复解码各跑一次等价门禁，期望 `0xF -> 0x0`，
  发布 `NVRM,rm-gate-h7-reproduced`，在自研侧完整复现 11-01 与 H7 修复对照。
- 编译 SHA `51d49fa9c6c5d3180c27436f32976d41089d790099077cac06153cb7b6929250`，
  `__kmod_info` 196B + start/stop 重定位断言通过；23:28 干净部署至 ESP
  （备份 `~/Desktop/40hx_driver/CMP40HX-NVRM-backup-v040-20261223-232807.kext`），
  三遍核查通过。

**23:33 实机结果（L3b 等价门禁 PASS）**：`com.cmp40hx.nvrm (0.4.0)` 加载并实例化，
`kmutil showloaded` UUID `54AA3164-0781-33C8-8D8F-391B0A0CFA9B`；IORegistry：
`NVRM,rm-gate = NV_OK`、`NVRM,arch = 22 (0x16)`、`NVRM,impl = 6`、`NVRM,verdict = PMC_ALIVE`。
修正后的 `BOOT_42` HAL 解码与 `620.70.06` 门禁五步判定在真实硬件上一致通过
（且不再出现旧版从 `BOOT_0` 解出 impl=5 的口径偏差）。

**23:39 对照实验实机闭环（`-cmpprobedecodegate`）**：审计日志
`Logs/CMP40HX-audit-20261223-233942.log`。v0.4.0 在关解码与恢复解码两种状态下
各跑一次等价门禁：

| 属性 | 实测值 | 含义 |
|---|---|---|
| `NVRM,rm-gate-decode-test` | `ran (-cmpprobedecodegate)` | 对照实验命中 |
| `NVRM,rm-gate-off-status` | `15` (`0xF`) | **解码关闭 → `NV_ERR_GPU_IS_LOST`，与 11-01 日志一致** |
| `NVRM,rm-gate-off-pmc0/42` | `0xFFFFFFFFFFFFFFFF` / `0xFFFFFFFFFFFFFFFF` | 解码关闭 → BAR0 读全 F |
| `NVRM,rm-gate-on-status` | `0` | **解码恢复 → `NV_OK`** |
| `NVRM,rm-gate-on-pmc0/42` | `375390369` (`0x165F0001`) / `376049664` (`0x166A0000`) | 解码恢复 → PMC 复活 |
| `NVRM,rm-gate-h7-reproduced` | **`Yes`** | **11-01 的 0xF 与 H7 修复对照在自研侧完整复现** |
| `NVRM,rm-gate` / `rm-gate-status` | `NV_OK` / `0` | 正常启动状态下等价门禁 PASS |

七层审计 `L3 PASS`、`L3b PASS（RM 等价门禁 NV_OK，自研驱动源码等价计算，非真实 RM 日志）`，
`L1/L2/L7 PASS`、`L4/L5/L6 NOT TESTED`。**3b 主线闭环**：根因 H7 已从 L3 升为 L4 实机证据，
并在自研驱动侧用等价门禁完整复现 `0xF → NV_OK`。`L4 GSP` 起仍需真实 RM 栈（上游 17.4MB
kext 的 OC 注入受阻见 §9.2）。

23:40 已执行 `CMP40HX-disp-test.command clear` 移除 `-cmpprobedecodegate`
（备份 `~/Desktop/CMP40HX-config-before--cmpprobedecodegate-20261223-234005.plist`），
ESP `config.plist` boot-args 已恢复干净，下次重启刷新 NVRAM。

## 10. 真实 NullMoth RM 栈进内核（L4+ 新主线，障碍分析）

3b 等价门禁闭环后，剩余阻断是把真实 RM 栈送进内核。现有两条路径的障碍取证：

### 10.1 OC `Kernel->Add` 注入 17.4MB 上游 kext 受阻（源码级定位）

对照 `acidanthera/OpenCorePkg` master 的 `Library/OcAppleKernelLib/PrelinkedContext.c`
`PrelinkedInjectKext()`：

```c
ExecutableSize = MachoExpandImage (&ExecutableContext, &Context->Prelinked[KextOffset],
                   Context->PrelinkedAllocSize - KextOffset, TRUE, &FileOffset);
if (... || (NewPrelinkedSize > Context->PrelinkedAllocSize) || (ExecutableSize == 0))
  return EFI_BUFFER_TOO_SMALL;
Result = KextFindKmodAddress (&ExecutableContext, LoadAddressOffset, ExecutableSize, &KmodAddress);
```

- 注入前会把 kext Mach-O **展开**到预链接缓冲区；17.4MB 上游 kext 展开后约 16MB
  （`__TEXT.vmsize 0xe22000` + `__DATA.vmsize 0x14c000`），而自研 kext 仅 57KB。
- 若缓冲区余量不足，`EFI_BUFFER_TOO_SMALL` 会**静默跳过**（无用户态日志）。
- 本机 `OpenCore.efi` 为定制 RELEASE 构建（15:54 更新后 626,688 B；旧版记录为
  `61ed3a88…` 1401 定制），`Misc->Debug->Target=3` 且已创建 `EFI/OC/Logs` 但**无日志落盘**，
  无法直接看到 `OCAK:` 诊断。需要临时换用官方同版本 DEBUG `OpenCore.efi` 抓日志。

已排除：bundle ID 冲突、AppleDouble/xattr、ad-hoc 签名、`__kmod_info` 段与
`_kmod_info` 符号、`start/stop` 指针、`nm -u` 未解析符号、`Kernel->Add[9]` 条目。

### 10.2 `/L/E` 2.6.5 四件套被签名政策拦截

`/Library/Extensions/NVRM.kext`（ad-hoc，SHA 与官方 2.6.5 tarball 一致）11-01 曾成功加载；
11-28 起 `kernelmanagerd` 报 `invalid codeful kernel extension` /
`Authenticating extension failed: Bad code signature` 并循环重试。本机 SIP 全开
（`csr-active-config = 0`），属系统策略变化，与 OC 注入路径独立。

### 10.3 根因确认（2026-12-24 07:00，OCAK 日志）与修复

OpenCore 1.0.8 DEBUG `OpenCore.efi` + `Target=0x43 (ENABLE|CONSOLE|FILE)` 在 ESP 根目录
生成 `opencore-*.txt`，直接给出确切失败原因（**不是缓冲区大小限制**）：

```
OCAK: Symbol ___x86_return_thunk has 0-value
OCAK: RIP-relative overflow in com.cmp40hx.nvrm7: source=0xFFFFFF80048E5D55 target=0x0 diff=0x7FFB71A2A7
OC: Prelinked injection NVRM.kext (CMP40HX NVRM stage1 driver) - Invalid Parameter
```

- 来源：`src/nvidia-modeset` 的 DisplayPort C++ 对象（`dp_*.o`）由 Apple clang 21
  编译，默认生成对 `___x86_return_thunk` 的 RIP-relative 引用；XNU 未导出该符号，
  OpenCore 解析为 0 → 相对跳转差约 2^63 溢出 → `EFI_INVALID_PARAMETER`。
- 去掉 `-fcf-protection=branch` / 加 `-fcf-protection=none` 均无效（clang 21 默认 retpoline 行为）。
- **修复**：`Tools/nvrm-patch/0003-define-x86-return-thunk.patch` 在 `NVRM.cpp` 内提供
  `extern "C" void __x86_return_thunk(void) { __asm__ volatile("ret"); }` 本地定义，
  消除 0-value 未定义符号（`nm -u | grep ___x86_return_thunk` = 0，符号定义于 `__TEXT,__text`）。
- 重建产物 SHA `8039c39c7621a9dcb6b0d0fd78e251e657d868b5557741e4d08a73bbcfdda884`，
  07:08 已部署至 ESP 并经三遍核查。

### 10.4 2026-12-24 07:10 实机：OC 注入突破 + 第二个卡点（IOProbeScore）

**注入成功**：`kmutil showloaded` 出现
`90 0 0xffffff800453f000 0x1182000 0x1182000 com.cmp40hx.nvrm7 (0.1)`，
OCAK 日志 `OC: Prelinked injection NVRM.kext (CMP40HX NVRM stage1 driver) - Success`、
`Prelinked status - Success`。`0003-define-x86-return-thunk.patch` 彻底消除了
`___x86_return_thunk 0-value` / RIP-relative overflow；此前 §9.2 的「大小限制」与
「bundle ID 冲突」假设均被推翻。

**第二个卡点**：本次启动内核日志中**完全没有 `NVRM-xnu:` / `rm_is_supported_device`**，
IORegistry 中 `NVRM=0`、`CMP40HXAccelerator=1`（探针实例化）。原因是上游
`Info.plist` 的 `IOProbeScore = 1000` 远低于自研探针的 `40000`：kmod 虽加载，
但 PCI 设备被探针抢先接管，NVRM 的 `probe()`/`start()` 从未执行，RM 门禁没跑。

**修复**：`Tools/nvrm-patch/0004-raise-io-probe-score.patch` 将
`IOKitPersonalities:NVRM:IOProbeScore` 从 `1000` 提到 `60000`（> 探针 40000），
重签后 SHA `ef152300a0bc8002220e74dc95947d3d26a801e42be22312835cf8293192f06f`。

**07:24 实机验证（`Logs/CMP40HX-audit-20261224-072547.log`）**：`NVRM=1`、
`CMP40HXAccelerator=0`、`IOClass=NVRM`、`CFBundleIdentifier=com.cmp40hx.nvrm7`、
`nvrm-bars` 三条 BAR 映射齐全、`MSI: Yes`——`0004` 生效，真 RM 已接管 PCI 设备。
但 `nvrm-boot-hold = "go(2) failed"`、`nvrm-autogo = "go(2) failed"`；且
`-v` 下 `kprintf`/`IOLog` 不进入 macOS 26 unified log（`log show --last boot` 中
`NVRM-xnu` 命中 0 条），无法直接看到失败步。

**诊断补丁 `0005-go2-ioreg-diag.patch`**：在 `go()` 与 `autoGo()` 关键点发布
`nvrm-diag-*` IORegistry 属性（`cmd` / 是否修正解码 / `PMC_BOOT_0/42` /
`rm_is_supported_device` 状态码 / `stage` / `go2-result` / `passdone`），
不再依赖日志通道。重建链接 SHA
`ad614790146cf866193382828902b8e20339279039bec2e95c4e6373216896cb`，
  三处一致、三遍核查通过，待重启读取精确失败点。

### 10.5 2026-12-24 07:42 实机：真实 RM 门禁 PASS（L3b 闭环），L4 卡在固件版本目录

`Logs/CMP40HX-audit-20261224-072547.log` 与 `ioreg -r -c NVRM -l -w0` 给出决定性证据：

| 属性 | 实测值 | 含义 |
|---|---|---|
| `nvrm-diag-cmd` | `0` | 门禁前 PCI command 内存解码关闭（H7 条件首次在真实 RM 栈上观测到） |
| `nvrm-diag-decode-fixed` | `Yes` | `0001` 的 `setMemoryEnable(true)` 生效 |
| `nvrm-diag-pmc0 / pmc42` | `0x165F0001` / `0x166A0000` | 解码恢复后 PMC 活体 |
| **`nvrm-diag-gate-status`** | **`0` (`NV_OK`)** | **真实 `rm_is_supported_device()` 通过，不再 0xF** |
| `nvrm-diag-passdone` | `1` | `rm_init_rm` + 私有状态 + GSP 固件请求完成 |
| `nvrm-diag-stage` | `rm_init_adapter` | Pass 2 失败点 |
| `nvrm-diag-go2-result` | `0xe00002bc` (`kIOReturnError`) | `rm_init_adapter()` 返回 NV_FALSE |

**L4 根因**：`kexts/NVRM/os-xnu2.cpp:31,36` 硬编码
`/Library/NullMoth/nvfw/nvidia/620.70.06/`（回退 `/usr/share/nvfw/nvidia/620.70.06/`），
而本机 `/Library/NullMoth/nvfw/nvidia/` 只有 `615.78.08/`（NullMoth 2.6.5 随包固件），
`nv_get_firmware()` 的 `vnode_open` 返回 ENOENT → `RmFetchGspRmImages: No firmware image found`
→ `rm_init_adapter` 失败。上游注释要求「GSP firmware must be the exact release the RM was built
from」，需补齐 620.70.06 的 `gsp_tu10x.bin` / `ucodes_tu10x.bin`（来源：NVIDIA Linux 驱动
620.70.06 `.run` 的 `firmware/` 目录）。

**07:53 固件已补齐**：从官方 `NVIDIA-Linux-x86_64-620.70.06.run`
（`us.download.nvidia.com`，524 MB，`skip=1019` + zstd 解压）提取 `firmware/`，安装 4 个镜像到
`/Library/NullMoth/nvfw/nvidia/620.70.06/`（root:wheel 644，原 `615.78.08/` 完整保留以便回滚）：

| 固件 | SHA-256 |
|---|---|
| `gsp_tu10x.bin` (16,692,112 B) | `92af243e48c22325568ce24ef2edf5fa257b9bacc10a18fd38342cddeaf83fd8` |
| `ucodes_tu10x.bin` (12,532,480 B) | `db482009e834e26e901bfdf1f3428d1ab54b59b645ea9b987d0f6f14f4567a4f` |

同份固件已备份至 U 盘 `/Volumes/系统/CMP40HX-NVRM-H7/nvfw/nvidia/620.70.06/`；
三遍核查通过（三处 SHA、权限与 615.78.08 保留 / ESP kext UUID 与源码路径 / 审计脚本同步）。
待重启验证 `nvrm-diag-stage = pass2-ok` 与 `NVRMDisplay` nub 发布。

### 10.6 2026-12-25 16:06 实机崩溃（Kernel NX fault）与 EFI 回退

补齐 620.70.06 GSP 固件后重启，启动约 103 秒（100 s auto-go settle 之后）内核 panic：

```
panic(cpu 2): Kernel trap at 0xffffff8c838b4dd0, type = 14=page fault
Fault CR2: 0xffffff8c838b4dd0, Kernel NX fault, PL: 0
0xffffff8c838b4cc0 : com.cmp40hx.nvrm7 : _nv_vasprintf + 0x21
0xffffff8c838b4dd0 : com.cmp40hx.nvrm7 : __ZN4NVRM2goEj + 0xb90
0xffffff8c838b4e70 : com.cmp40hx.nvrm7 : __ZN4NVRM6autoGoEPvi + 0x678
Boot args: -v debug=0x100 keepsyms=1 igfxonln=1 revpatch=sbvmm
```

RIP = CR2 = 栈地址（RBP `0xffffff8c838b4cc0` 附近），`_nv_vasprintf` 返回时跳到 NX 栈页：
固件就绪后 RM 在 `go()` 中走格式化/日志路径时返回地址被破坏（`0003` 的 clang 21 retpoline /
`__x86_return_thunk` stub 与 RM 620.70.06 组合的风险暴露）。**结论：H7 上游 NVRM + 620.70.06
固件组合不可用于日常开机**，已停在该层，回到已验收的自研 v0.4.0 稳定基线。

**EFI-stable 修复**：将 U 盘 `/Volumes/系统/EFI-stable`（从崩溃 ESP 拷出的 EFI）恢复为
2026-12-23 23:39 已验收配置：
- `OC/config.plist` ← 干净 boot-args（无实验开关）、`Target=3`、`Kernel->Add` 10 项
- `OC/OpenCore.efi` ← 定制稳定版 `9ef21f9d…14d4`（换掉 DEBUG 1.0.8 `11ba0b76…9875`）
- `OC/Kexts/NVRM.kext` ← 自研 `com.cmp40hx.nvrm (0.4.0)` `51d49fa9…b9250`（换掉 H7 `com.cmp40hx.nvrm7`）
- 清理 U 盘 FAT32 的 `._*` AppleDouble；崩溃版备份在 `/Volumes/系统/EFI-broken-20261225-161135`
- 三遍核查通过；一键写回 ESP：`Tools/CMP40HX-restore-efi-from-usb.command`

**已闭环成果不受影响**：L3b 真实 RM 门禁 `NV_OK`（`nvrm-diag-gate-status = 0`）、H7 解码关闭读全 F
已在真实 RM 与自研等价门禁双向证实；L4/L5/L6 仍待解决 retpoline/固件 ABI 后重开。

### 10.7 2026-12-25 16:28 固件对照结论与 retpoline 根治

**对照实验（路径 3）**：保持 H7 `com.cmp40hx.nvrm7` (`ad614790…`) 与稳定 config 不变，仅把
`620.70.06` 固件槽换成 615.78.08（`gsp_tu10x.bin` `0c6124c1…`），重启结果
（`Logs/CMP40HX-audit-20261225-162815.log`）：

```
nvrm-diag-gate-status = 0, decode-fixed = Yes, pmc0/42 = 0x165F0001/0x166A0000
nvrm-diag-passdone = 1, stage = rm_init_adapter, go2-result = 0xe00002bc
```

**无 panic**：与 620.70.06 固件时完全相同的功能结果，但不再触发 `NVRM::go() → _nv_vasprintf`
NX fault。说明 620.70.06 固件让 RM 走到了格式化/日志路径，而 clang 21 默认 retpoline
（`___x86_return_thunk` / `0003` 本地 stub）在该路径破坏返回地址；615.78.08 固件在更早处
被 RM 拒绝，绕过了该路径，但也无法启动 GSP。

**根治（路径 4，16:36 已完成构建与部署）**：`___x86_return_thunk` 的真正来源是
NVIDIA Linux Makefile 自带 `-fcf-protection=full -mfunction-return=thunk-extern`
（CET external thunk），`-mno-retpoline` 单独无效；XNU 不支持 CET，导致 `0003` 本地 stub
在 `NVRM::go() → _nv_vasprintf` 返回路径上触发 NX fault。新
`0003-drop-cet-thunk.patch` 在 `build_rm620.sh` / `build_kms620.sh` 的 compile_cmds
末尾（KMS 在 `-c` 前）覆盖 `-fcf-protection=none -mfunction-return=keep -mno-retpoline`，
彻底移除本地 stub：RM 1121/1121、KMS 225/225、链接 0 warnings，
`nm -u` / `nm -m` 中 `___x86_return_thunk` 均为 0，SHA
`e2c7a02f224a3949a2a920b922499e19a5250484a8ede9d66f290df341519b32`。
已切回 620.70.06 同版本固件并部署 ESP，三遍核查通过。

### 10.8 2026-12-25 16:42 实机：L4 GSP-RM 启动 PASS，L5 GPU 初始化 PASS

`Logs/CMP40HX-audit-20261225-164256.log` 与 `ioreg -r -c NVRM -l -w0`：

| 证据 | 实测值 | 含义 |
|---|---|---|
| `nvrm-diag-gate-status` / `decode-fixed` | `0` / `Yes` | H7 修复在真实 RM 生效 |
| `nvrm-diag-pmc0 / pmc42` | `0x165F0001` / `0x166A0000` | 活体 |
| **`nvrm-diag-stage`** | **`pass2-ok`** | **`rm_init_adapter()` 返回 OK，GSP-RM 已在 macOS 下启动** |
| `nvrm-autogo` / `nvrm-boot-hold` | `up` / `display PARTIAL` | 自动启动完成，显示 arm 部分完成（headless 无物理屏，属预期） |
| `NVRMDisplay` nub | `1` 实例（registered, matched, active） | display nub 已向 IOKit 发布 |
| `system_profiler SPDisplaysDataType` | **`VRAM (Total): 8 GB`** | RM 已向系统报告真实显存 |
| 内核 panic | 无 | CET thunk 根治生效 |

**结论**：L1/L2/L3/L3b/L4/L5 全部通过，真 RM 栈进入内核并驱动 GSP；L6（Metal/Vulkan 枚举）
仍缺同版本 `NVAccel` / `NVRMFB` / `NVRMAGDC` 与用户态 `NVMTLDriver.bundle`
（NullMoth v3.1 tarball 已备齐 3.1 四件套 + GPUBundles，待 OC 注入路径与用户态切换）。

### 10.9 后续路径（待决策）

| 路径 | 做法 | 代价 / 风险 |
|---|---|---|
| A. 冲 L6 | 3.1 四件套换新 ID + `__kmod_info` 经 OC 注入，替换 `/Library/GPUBundles` 为 3.1 用户态 | 改动大；需保留备份与一键回滚 |
| B. 停留在 L5 | 维持当前已验收 H7 NVRM（`e2c7a02f…`），CMP 40HX 算力暂不启用 | 零风险，系统稳定 |
