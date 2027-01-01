# 17 — L6 Metal 打通全程复盘：曲折、误判与思路（2026-10-31 → 2026-12-25）

> 本文如实记录 CMP 40HX 在 macOS 26.7.2 / iMac20,1（Xeon E-2174G + ASUS PRIME Z370M-PLUS II）上从「能看到卡」到「Metal 真实算完 1024 个结果」的全部过程。包含**走过的弯路、错误归因、验证方式与最终架构**，供后来者少踩同样的坑。所有结论均以实机日志/源码为准，详见文末索引。

## 0. 一句话结论

真实 RM 门禁（`NV_OK`）→ GSP-RM（`pass2-ok`）→ `NVRMDisplay` / 8 GB VRAM → **Metal 枚举 `NVIDIA CMP 40HX` 且 compute 1024/1024 回读一致**，七层全 PASS。最终架构是**三段式**：

| 组件 | 机制 | 关键原因 |
|---|---|---|
| `NVRM.kext`（`com.cmp40hx.nvrm7`，真实 RM + GSP） | OpenCore `Kernel>Add` 注入 | 只匹配 `IOPCIDevice`，不继承 Apple 图形类，不存在 vtable 补丁问题 |
| `NVAccel` / `NVRMFB` / `NVRMAGDC`（`com.cmp40hx.*` 3.1） | **AuxKC**（`kmutil create -n aux --repository /Library/Extensions`） | 继承 `IOAcceleratorFamily2` / `IOGraphicsFamily` / `AppleGraphicsDeviceControl`；OC prelink 在 Boot KC 找不到这些类（只有 symbol-only stub），`OCAK: Vtable patching failed`；Apple 的 `kxld` 能正确链接 |
| `NVMTLDriver.bundle` + `nvmtl`（NullMoth 3.1 用户态） | `/Library/GPUBundles`（官方路径） | `NVAccel` 的 `MetalPluginName = ../../../Library/GPUBundles/NVMTLDriver` 是相对 `/Library/Extensions/NVAccel.kext/Contents/MacOS/` 解析的 |

## 1. 时间线（真实日期，均为本机时间）

| 日期 | 事件 | 结果 / 产出 |
|---|---|---|
| 10-31 ~ 11-01 | Windows 硬件取证 → macOS PCI 枚举、名称识别；安装官方 NullMoth 2.6.5 | L1/L2 PASS；四组件一度全加载（后续 11-28 起被 `invalid codeful` 拦截） |
| 11-21 | 自研 Metal-Skeleton 探针初版（`CMP40HXAccelerator`）、一键编译/部署脚本 | stage1 探针能读 PMC |
| 11-28 | `invalid codeful` 签名政策拦截 NullMoth kext；自研探针加载实验 | 确认新 kext 被系统签名策略拒绝；探针改写 v0.4.x |
| 12-23 | 探针 0.4.3 稳定；自研 NVRM 0.1.0 / 0.4.0（`PMC_ALIVE` / `GPU_ALIVE`）；3b 等价门禁 `0xF → 0x0` 双向复现；EFI v1.2 发布 | L1/L2/L3/L3b 等价闭环；确认 `0xF = NV_ERR_GPU_IS_LOST` 而非「不支持」 |
| 12-24 上午 | 真实 RM 栈 3b 主线：H7 解码修复（`PMC_BOOT_42` 解 arch/impl）；`IOProbeScore` 1000→60000；OC debug 日志定位注入失败；改全新 ID `com.cmp40hx.nvrm7`；`0001`–`0002` 补丁 | 真实 `rm_is_supported_device() = NV_OK`；`nvrm-diag-gate-status = 0` |
| 12-25 早上 | 补齐 620.70.06 GSP 固件 → 触发 `NVRM::go() → _nv_vasprintf` Kernel NX fault（panic） | 受控对照实验（615.78.08 固件）不 panic 但停在 `rm_init_adapter` → 锁定为 **Intel CET external thunk** |
| 12-25 16:36 | `0003-drop-cet-thunk.patch`：覆盖 NVIDIA Linux Makefile 的 `-fcf-protection=full -mfunction-return=thunk-extern` 为 `-fcf-protection=none -mfunction-return=keep -mno-retpoline`；重编 RM 1121 单元 + KMS 225 单元 | `___x86_return_thunk` 从 `nm -u`/`nm -m` 彻底消失；16:42 实机 **L4/L5 PASS**（`pass2-ok`、`NVRMDisplay`、8 GB VRAM、无 panic）→ **EFI v2.0** 发布 |
| 12-25 17:00–19:30 | L6 第一轮：v3.1 预编译三件套走 OC 注入；手工注入 `__DATA,__kmod_info`；`Invalid Parameter` 反复出现；换 DEBUG OpenCore 抓 OCAK；确认 `Vtable patching failed`；改为从源码用 clang 21 重编三件套（仍同错） | 确认问题不在固件/二进制/补丁，而在「OC prelink 无法为 Boot KC 之外的 Apple 类补 vtable」 |
| 12-25 19:30–20:08 | 改用官方 **AuxKC** 路线：试构建 928K 成功 → 发现 `/Library/KernelCollections` 带 `restricted`、SIP=0；`Misc->Security->CsrActiveConfig` 不在 OC schema；`NVRAM->Add` 的 `csr-active-config` 被 OC `ignored, exists` → 加入 `NVRAM->Delete`；重启后 `0x0A43` 生效；安装时发现旧 `com.nullmoth.NVRM` 被编进 AuxKC → 移出；`rm -rf` 被 safedelete 拦 → 改 move-aside | AuxKC 1.72 MB（三件套 + HighPoint），0 个 `com.nullmoth.*` |
| 12-25 20:14 | 重启：4 个 NVRM 栈 kext 全加载、L4/L5 PASS，但 Metal 仍只看到 Intel UHD 630 | `NVAccel`/`NVRMFB` 未实例化；查源码得两处 boot-loop guard |
| 12-25 20:17–20:24 | `boot-args` 追加 `nvaccel=1 nvfb=1`；重启（20:21 启动）；等 headless 回填 | **20:24 审计：L1–L7 全 PASS**，Metal 2 设备（Intel UHD 630 + NVIDIA CMP 40HX）；**20:26 compute 1024/1024 PASS** → **EFI v3.0** |

## 2. 曲折逐条拆解（错在哪、怎么证伪、最后怎么解）

### 2.1 `invalid codeful` 与「必须换新 Bundle ID」

- **现象**：11-28 起 NullMoth 2.6.5 的 kext 无法用 `kmutil load` 加载，日志报 `invalid codeful`。
- **误判**：一度以为是签名/权限/路径问题。
- **取证**：对 `kmutil` 做二进制与日志取证，确认是系统「受限查找表」按已安装 bundle ID 校验；同名 `com.nullmoth.NVRM` 会撞上 `/Library/Extensions` 的旧记录。
- **解法**：自研 NVRM 改等长全新 ID `com.cmp40hx.nvrm7`（Info.plist + `__kmod_info.name`），由 OpenCore 注入而不是走 `kmutil load`。

### 2.2 `IOProbeScore` 的「抢设备」教训

- 自研探针 `CMP40HXAccelerator` 需要先于 NVRM 拿到设备做静态体检；真实 RM 栈上线后又需要 `nvrm7` 压过探针接管设备。
- **解法**：`nvrm7` 的 `IOProbeScore` 提到 60000（压过探针 40000 与 NVRM 自身的 1000/25000/30000 分档）。
- **副作用教训**：`NVAccel`（`IOAccelerator` match 类别）、`NVRMFBClaim`（`IOFramebuffer` 类别）与 `NVRM`（默认类别）并不互斥；真正让三件套「不实例化」的不是 60000 分，而是后面 §2.5 的两处 boot-arg 门禁。

### 2.3 `___x86_return_thunk` NX fault：固件 ABI 还是编译器？

- **现象**：补齐 620.70.06 GSP 固件后，`NVRM::go()` → `_nv_vasprintf` 触发 Kernel NX fault。
- **第一次归因**：怀疑 620.70.06 固件与 RM ABI 不匹配。
- **对照实验**：把固件槽临时换回 615.78.08（原包备份），只动固件这一个变量 → **不 panic**，但仍停在 `stage = rm_init_adapter`。证明 NX fault 是「620.70.06 固件路径 + 老 thunk 构建」组合触发。
- **第二次根因**：检查 `nm -u`/`otool` 发现 `___x86_return_thunk` 未定义；一路追到 NVIDIA Linux Makefile 自带 `-fcf-protection=full -mfunction-return=thunk-extern`（Intel CET），clang 把函数返回改成 `jmp ___x86_return_thunk`；XNU 不支持 CET，旧 `0003` 本地 stub 在 `_nv_vasprintf` 返回路径上破坏返回地址 → NX fault。
- **关键细节**：单加 `-mno-retpoline` 无效；必须同时覆盖 `-fcf-protection=none -mfunction-return=keep`。
- **结果**：`0003-drop-cet-thunk.patch` 重编后 `__x86_return_thunk` 引用归零，16:42 L4/L5 PASS。

### 2.4 `__kmod_info` 手工补段与 OC prelink 失败

- **现象**：给 v3.1 预编译三件套补 `__DATA,__kmod_info` section 后，OC 注入报 `Prelinked injection com.cmp40hx.NVAccel - Invalid Parameter`。
- **弯路 1**：把 Mach-O 头扩容 160 B 后，`__TEXT,__text` 的 `addr`/`offset` 错位，504 条 local + 5230 条 external relocation 的 `r_address` 没有一起平移 → 注入器校验失败。修复方式是改为「原版布局不动，只原地改 `_kmod_info.name`」；但**依然** Invalid Parameter——因为真正原因不在这。
- **弯路 2**：试图靠 `DisplayLevel`/`Target` 让文件日志输出更多 OCAK 细节，连改数次都没多一行；最后发现 ESP 上当时的 `OpenCore.efi` 是 **RELEASE** 构建（`9ef21f9d…`），里面根本没有 `OCAK: Local relocs` 等调试字符串；换回官方 1.0.8 DEBUG（`11ba0b76…`）才看到：
  ```
  OCAK: Vtable patching failed for kext com.cmp40hx.NVAccel / NVRMFB / NVRMAGDC
  OCAK: com.apple.iokit.IOAcceleratorFamily2 / IOGraphicsFamily / AppleGraphicsDeviceControl not in Boot KC, using kernel stub for symbol-only deps
  ```
- **结论**：OC 的 `InternalPatchByVtables` 需要完整的 Apple 类 vtable；Boot KC 没有这些类，只有 symbol-only stub。**这与二进制用哪个工具链编译无关**——用 clang 21 从源码重编（显式 `__DATA,__kmod_info`）照样同错。

### 2.5 最终解法：官方 AuxKC + 两个 boot-arg 门禁

1. **AuxKC**：按 NullMoth `install.sh` 的机制，把三件套装进 `/Library/Extensions`，再 `kmutil create -n aux --volume-root / --allow-missing-kdk --kernel /System/Library/Kernels/kernel -B BootKernelExtensions.kc -S SystemKernelExtensions.kc --repository /Library/Extensions -A <out> -z`。`kmutil inspect` 确认含三 ID、无 `com.nullmoth.*`。
2. **SIP 0x0A43 生效链**（三处坑）：
   - `/Library/KernelCollections` 带 SIP `restricted` 标志，root 也写不进；`csr-active-config` 初始为 0。
   - `Misc->Security->CsrActiveConfig` 不是 OC 配置 schema 的字段，改了不生效。
   - 写到 `NVRAM->Add` 后 OC 日志仍 `OCVAR: Setting NVRAM ...:csr-active-config - ignored, exists` —— OC 对已存在的变量不覆盖；必须把它加入 `NVRAM->Delete`，OC 才会先删后写。最终 `csr-active-config = 43 0a 00 00`。
3. **避免旧 NVRM 混入**：用 `--repository /Library/Extensions` 时，旧 `com.nullmoth.NVRM 2.6.5` 会被一起编进 AuxKC 与 `nvrm7` 抢设备。将其移入备份目录后重建，AuxKC 仅 3 个 `com.cmp40hx.*` + HighPoint 两个原有第三方 kext。
4. **两处 boot-arg 门禁**（20:14 启动后 L6 仍只有 Intel 的原因）：
   - `NVAccel::start()`：`if (!PE_parse_boot_argn("nvaccel", &gate, ...) || !gate) return false;`（boot-loop guard）
   - `NVRMNVDAFramebuffer::start()`：`if (!PE_parse_boot_argn("nvfb", &gate, ...) || !gate) return false;`
   - 另有 `NVDAGDCLoader` 需 `sysctl debug.nvrmfb_agdc=1` 才创建 AGDC 对象（当前 Metal 枚举/计算未依赖它）。
5. **headless 的 `MetalPluginName` 回填**：NVAccel 启动后先扣住 `MetalPluginName`，等 display head 发布；CMP 40HX 无显示头，源码在确认「本卡连接器无显示 + 其他 GPU 有 framebuffer」时（约 7 s 起）或最晚 `60 + settle(100) = 160 s` 自动回填。本机实测重启后约 1 分钟内 Metal 即枚举到 CMP 40HX。

### 2.6 小坑清单

| 坑 | 表现 | 处理 |
|---|---|---|
| `safedelete` 批量删除保护 | `rm -rf /Library/GPUBundles/nvmtl`（50 文件）被拦 `SAFE_DELETE_BULK_CONFIRM_REQUIRED` | 改为 `mv` 到备份目录再复制新文件 |
| `kmutil` 拒绝用户所有文件 | 从 U 盘暂存目录直接 `--repository` 构建失败：`only 1 codeless kexts provided` | 先 `ditto` 到 `/Library/NullMoth/l6-aux-repo` 并 `chown root:wheel` |
| kext 权限 | `ditto` 保留 700 权限导致 `ls` 被拒 | `chmod -R go-w,a+rX` |
| 截图/日志里的身份串 | 旧 config 快照、`P630-DIAG`、2 份 OC debug 日志、`CMP40HX-Audit.zip` 内含序列号/MLB/UUID/ROM | 结构化清空 + 文本替换 + zip 解包重打；原始字节与压缩包双重扫描 0 命中（见 `Archive/README.md`） |
| OpenCore `CsrActiveConfig` | 字段不在 schema，无任何作用 | 从 config 移除，靠 NVRAM Add+Delete |

## 3. 最终可复现步骤（最短路径）

1. EFI 用 v3.0 树（`NVRM.kext` `e2c7a02f…`、`boot-args` 含 `nvaccel=1 nvfb=1`、`csr-active-config=0x0A43` by Add+Delete）。
2. 首次启动等 `csrutil status` = Custom Configuration；`/Library/NullMoth/nvfw/nvidia/620.70.06/` 同版本固件在位。
3. 将 `CMP40HX-L6-GPUBundles-3.1.tar.gz` 解压到 `L6/`，`sudo bash L6/install-l6-auxkc.command install`。
4. 重启，等待 1–3 分钟；验证 `kmutil showloaded | grep -i cmp40hx`（4 个）、`ioreg -r -c NVAccel`、七层审计、`swift Tools/CMP40HX-metal-compute-test.swift`。

## 4. 经验教训（给下一阶段）

1. **先证伪再重编**：NX fault 先做「只变固件」对照；vtable 失败先读 OCAK 原文再重编。
2. **日志工具本身要可信**：确认 `OpenCore.efi` 是否为 DEBUG 构建（strings 查 `OCAK:`），否则调 `DisplayLevel` 只是空转。
3. **读源码的 start()/probe()**：所有「load 成功但不工作」的 kext，先查 `start()` 开头有没有 boot-arg 门禁及 `IOProbeScore`/`IOMatchCategory`。
4. **NVRAM 变量覆盖规则**：OC `NVRAM->Add` 对已存在变量 `ignored, exists`，必须进 `Delete`。
5. **AuxKC 的 repository 就是 `/Library/Extensions`**：编译前清理/移走旧的同名/旧 ID 第三方 kext，避免意外混入。
6. **所有改动都要有备份与回滚**：ESP 备份、AuxKC 备份、`EFI-stable` U 盘基线、脚本 `rollback`。
7. **隐私脱敏要覆盖历史日志与 zip**：序列号/MLB/UUID/ROM 不只出现在 config，还会出现在 OC 日志、IORegistry 转储与旧压缩包里。

## 5. 证据索引

- 七层审计（20:24）：[`Logs/CMP40HX-audit-20261225-202443.log`](../archive/logs/CMP40HX-audit-20261225-202443.log)
- Metal 计算实测（20:26）：[`Logs/CMP40HX-metal-compute-20261225-202653.log`](../archive/logs/CMP40HX-metal-compute-20261225-202653.log)；测试脚本 [`Tools/CMP40HX-metal-compute-test.swift`](../../Tools/CMP40HX-metal-compute-test.swift)
- 真实 RM/GSP 里程碑（16:42）：[`Logs/CMP40HX-audit-20261225-164256.log`](../archive/logs/CMP40HX-audit-20261225-164256.log)
- 固件对照实验（16:28，615.78.08）：[`Logs/CMP40HX-audit-20261225-162815.log`](../archive/logs/CMP40HX-audit-20261225-162815.log)
- 门禁/补丁计划：[`Docs/research/16-RM-GATE-3B-PLAN.md`](16-RM-GATE-3B-PLAN.md)、[`Tools/nvrm-patch/README.md`](../../Tools/nvrm-patch/README.md)
- L6 部署/回滚：[`L6/README.md`](../archive/EFI-v3.0-METAL-VERIFIED/L6/README.md)、[`EFI-v3.0-METAL-VERIFIED-README.md`](../archive/EFI-v3.0-METAL-VERIFIED-README.md)
- 桌面全部工作底稿（脱敏）：Release 资产 `CMP40HX-project-archive-20261225.zip`；说明见 [`Archive/README.md`](../archive/workdrafts/README.md)
