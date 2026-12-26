# Tools — 脚本与自研驱动骨架

本目录收录本次研究中实际执行过的全部脚本，以及从零写的探针 kext 骨架。
每个脚本都标注了**作用**、**运行环境**、**执行步骤**和**回滚方式**。

> 所有脚本均为只读或"先备份再修改"设计；不含任何联网、遥测或上传行为。

---

## 目录一览

| 文件 | 作用 | 运行环境 |
|---|---|---|
| `CMP40HX-Metal-Skeleton/` | 自研 IOKit 探针 kext 完整工程（源码已修至 v0.4.3：去掉非法 `(kmod_start_func_t)` 强转） | macOS（编译）/ OpenCore（加载） |
| `CMP40HX-NVRM/` | **新增**：自研 stage1 NVRM kext（v0.1.0 实机验收 `PMC_ALIVE` + `GPU_ALIVE`；v0.2.0 新增默认关闭的 `-cmpprobedisp` 3b 受控实验）源码与构建脚本 | macOS（编译）/ OpenCore（加载） |
| `CMP40HX-deploy-fix.command` | **新增**：探针 0.4.3 部署（SHA + 关键字节校验，bash 3.2 兼容） | macOS |
| `CMP40HX-deploy-nvrm.command` | **新增**：NVRM 幂等部署（自动备份 config、ad-hoc 重签、备份权限修复） | macOS |
| `CMP40HX-disp-test.command` | **新增**：3b 受控实验开关（`disp on/off`、`decode on/off`、`clear`、`status`），直接改 ESP config.plist 的 boot-args 绕过 SIP 限制 | macOS |
| `CMP40HX-7layer-audit.command` | **新增**：七层状态自动审查（`--last boot`、双 verdict、probe_state 细分） | macOS |
| `mac-03-export-local-config.command` | **新增**：从本机 ESP 导出脱敏 `config.plist` 到 `EFI-v1.2-LOCAL-VERIFIED/OC/` | macOS |
| `mac-01-build.command` | 检查工具链 → 编译 kext → 产物校验 → 列出 EFI 分区 | macOS |
| `mac-02-install-kext.command` | 把编译产物复制到 ESP（自动探测卷，校验 SHA256） | macOS |
| `mac-99-do-everything.command` | **一键全流程**：编译 → 复制 → 备份 config → 加 Kernel>Add → 校验 → 双 ESP 同步 | macOS |
| `mac-99-revert.command` | 一键回滚：用最新备份恢复 config + 删除 kext + 校验 SHA | macOS |
| `efi-switch.sh` | OpenCore 配置方案切换器（status / switch / rollback / backup-efi / validate） | Windows Git Bash |
| `CMP40HX-gen3-pcie-tool.c` / `CMP40HX-gen3-pcie-tool.command` | **v3.5 新增**：PCIe 链路实时读回 + 调速 CLI（`status` / `gen3` / `gen2` / `gen1` / `speed N…`）；读 `BUS_GET_INFO_V2`，写 `SET_PCIE_SPEED` | macOS（`xcrun clang`）；调速需 root |
| `CMP40HX-install-gen3-efi.command` | **v3.5 新增**：安装 Cyridd/cmpunlocker `40HXUNLK.EFI` 为 OC `Misc->Tools` 条目（`RealPath=true`）、追加 `nvregdwords` boot-arg、开 OC 文件日志；`install` / `rollback` / `status` | macOS（sudo） |
| `nvrm-patch/0006-os-strtoul-registry-dword.patch` | **v3.5 新增**：NVRM `os_strtoul` 真实实现（`nvregdwords` 的 `RMPcieLinkSpeed=0x5` 才能生效） | 补丁（相对 `87e524ab`） |

---

## 1. CMP40HX-Metal-Skeleton（自研探针 kext）

**作用**：不经过 NVIDIA 闭源 RM，直接以独立 IOKit 驱动认领 `10DE:1F0B`，
读取 `PMC_BOOT_0/1/42` 判断 GPU 是否响应寄存器读，结果写入 IORegistry 供取证。

**它不做什么**（重要）：不建立 IOAccelerator、不提供 Metal、不提交任何 GPU 命令。
详见 `CMP40HX-Metal-Skeleton/docs/HONEST-LIMITS.md`。

**执行步骤**：

```bash
cd CMP40HX-Metal-Skeleton
./build.sh                                  # 编译，内置 __kmod_info 断言
cp -R build/CMP40HXAccelerator.kext /Volumes/<USB_VOLUME>/EFI/OC/Kexts/
# 在 config.plist 的 Kernel > Add 增加一条（见 docs/MAC-OPERATIONS.md §4）
# 重启后：
bash tests/verify-skeleton.sh
```

**取证看三行**：

- `kmutil showloaded` 里是否有 `com.cmp40hx.skeleton.accelerator`
- 内核日志是否有 `CMP40HX-Probe: sample 0: boot0=0x...`
- `CMP40HX,verdict` = `GPU_ALIVE` / `GPU_NOT_RESPONDING`

---

## 2. mac-01-build.command

**作用**：一键编译 + 自检，避免手打命令出错。

```bash
bash mac-01-build.command
# 可选：编译后直接复制到指定 ESP
bash mac-01-build.command copy disk0s1
```

**产出**：桌面 `CMP40HX-BUILD-<时间戳>.txt`（工具链版本、编译警告、`__kmod_info` 断言、SHA256）。

---

## 3. mac-02-install-kext.command

**作用**：只复制 kext，不改 config。自动扫描 `/Volumes` 找含 `EFI/OC/Kexts` 的卷，
并在目标端重新计算 SHA256 与源比对（检测 U 盘写入异常）。

```bash
bash mac-02-install-kext.command
```

---

## 4. mac-99-do-everything.command（推荐）

**作用**：把上面几步合成一次执行，共 7 步：

| 步 | 动作 | 保护措施 |
|---|---|---|
| 1 | 定位 U 盘 | 扫描 `/Volumes`，不写死卷标 |
| 2 | 工具链检查 | 缺 Xcode CLT 直接中止 |
| 3 | 编译 | 强制重编译；`otool` 断言 `__kmod_info`，缺失即 `exit 4` |
| 4 | 复制 kext | 双向 SHA256 比对 |
| 5 | 备份 config | `config.plist.bak-<时间戳>`，备份失败则中止 |
| 6 | 写入 `Kernel>Add` | `plutil -lint` 校验；失败自动恢复备份 |
| 6.5 | 同步内置 ESP | 解析 APFS 物理存储定位 ESP，sudo 挂载后同步，双份 SHA 核对 |
| 7 | 差异核对 | boot-args / DeviceProperties / ACPI / PlatformInfo / Misc 逐项比对 |

```bash
bash mac-99-do-everything.command
```

**幂等**：条目已存在时输出 `ALREADY`，不会重复添加。

---

## 5. mac-99-revert.command

**作用**：回滚到最近一次备份。

```bash
bash mac-99-revert.command
```

它会打印恢复后的 config SHA256，便于与原始基线比对。

---

## 6. efi-switch.sh（Windows 侧）

**作用**：在多个 OpenCore 配置方案之间切换，并保证"校验 → 快照 → 部署 → 复核"四步安全链。

```bash
./efi-switch.sh status          # 按 SHA256 识别当前部署的是哪个方案
./efi-switch.sh switch plan-a   # 切换（自动备份当前 config）
./efi-switch.sh rollback        # 回滚到已验证基线
./efi-switch.sh backup-efi      # 整包备份 EFI
./efi-switch.sh validate        # 用 ocvalidate 校验目标方案
```

> 注意：脚本内部路径使用 POSIX 风格（`/f/...`），Windows 下需用 Git Bash 运行。

---

## 7. PCIe Gen2/Gen3 切换工具（v3.5，2026-12-26 新增）

对应实测：[`Docs/PCIe-Gen3/`](../Docs/PCIe-Gen3/README.md)（报告 + 脱敏证据 + SHA-256）。核心事实：普通用户读状态随时可跑；**调速（`gen3/gen2/gen1`）必须 root**；**每次冷启动**都要先在 OC 选择器运行 `CMP40HX Gen3 Unlock (EFI)`，否则 RM 不承认 Gen3（`SET_PCIE_SPEED(3)` → `0x56`）。

### 7.1 `CMP40HX-gen3-pcie-tool`（读回 + 调速 CLI）

- 源码 `CMP40HX-gen3-pcie-tool.c`；包装脚本 `CMP40HX-gen3-pcie-tool.command`（首次运行 `xcrun clang -arch x86_64 -O2` 编到 `/tmp/CMP40HX-gen3-pcie-tool`，可用 `CMP_GEN3_BIN` 覆盖）。
- 实现：IOKit `IOConnectCallMethod` → `NVAccel`/`NVRM` user client 的 `SEL_ESC`（selector 1）+ `SEL_BINDFD`（selector 3）→ `NV_ESC_RM_ALLOC (NV01_ROOT_CLIENT → NV01_DEVICE_0 → NV20_SUBDEVICE_0)`、`GPU_ATTACH_IDS / GET_ATTACHED_IDS / GET_ID_INFO / GET_PCI_INFO`；`BUS_GET_INFO_V2 (0x20801823)` 读索引 `0x03 LCAP`、`0x07 LNKSTA`、`0x2D GEN_INFO`；`BUS_SET_PCIE_SPEED (0x20801805)` 写 `1/2/3`（对 `0x56/0x53/0x0c/0x5e` 自动重试 ≤15 次、间隔 1 s）。
- 用法：

```bash
bash CMP40HX-gen3-pcie-tool.command status          # 只读：gpu/before/after 三行，无需 root
bash CMP40HX-gen3-pcie-tool.command gen3            # root：SET_PCIE_SPEED(2) → (3)，各打印 status
bash CMP40HX-gen3-pcie-tool.command gen2            # root：只请求 Gen2（5.0 GT/s）
bash CMP40HX-gen3-pcie-tool.command gen1            # root：回落 Gen1（验证 LNKSTA 是实时值）
bash CMP40HX-gen3-pcie-tool.command speed 2 3       # root：自定义序列
```

- 无 root 调 `gen3/gen2/gen1`：`SET_PCIE_SPEED(...) -> status=0x1b`（`NV_ERR_INSUFFICIENT_PERMISSIONS`）；用 `osascript -e 'do shell script "bash …/CMP40HX-gen3-pcie-tool.command gen3 2>&1" with administrator privileges'` 弹密码框即可。
- 成功判据：`SET_PCIE_SPEED(2) -> 0x0`、`(3) -> 0x0`；`after: LCAP=0x00454d03`、`LNKSTA=0x11030140`（`(sta>>16)&0xF==3` Gen3、`(sta>>20)&0x3F==16`）、`genInfo=0x00022000 (cap=Gen3 cur=Gen3)`。`gen2`：`LNKSTA=0x11020140`。
- 误读提醒：`system_profiler`/`ioreg` 的 `Link Speed: 2.5 GT/s`、`IOPCIExpressLinkStatus=0x1101` 是开机枚举缓存；`genInfo` 的 `gpu=Gen1` 是静态字段。实时值以 `LNKSTA` 为准。
- 边界：需要在已加载 `com.cmp40hx.nvrm7` 的 macOS 内运行（`--bdf` 多卡选择见 `PCIeLinkMonitor` 派生版；本仓库版取第一张已附加 NVIDIA GPU）；不写配置空间、不联网。

### 7.2 `CMP40HX-install-gen3-efi.command`（安装 / 回滚 / 状态）

- 把 `40HXUNLK.EFI`（Cyridd/cmpunlocker v3.1.5 FULL，SHA-256 钉住 `43fd2722…`；默认从上游 Release 下载，或 `CMP_GEN3_EFI_SRC=/path` 指定）装到 `EFI/OC/Tools/`、建 `EFI/40HX/LOGS/`，在 `Misc->Tools` 增加 `CMP40HX Gen3 Unlock (EFI)` 条目（`Arguments=--return-to-bootloader`、`Enabled=true`、**`RealPath=true`**）、在 `boot-args` 追加 `nvregdwords=EnablePCIeGen3=1;RMPcieLinkSpeed=0x5`、并把 OC 文件日志打开（`Debug.Target |= 0x42`、`DisplayLevel |= 0x40`）。改前自动备份 `config.plist`；有 `CMP_OCVALIDATE` 时跑 `ocvalidate`。
- 用法：

```bash
sudo bash CMP40HX-install-gen3-efi.command install    # 部署（幂等；自动备份）
sudo bash CMP40HX-install-gen3-efi.command status     # 查看条目 / boot-arg 状态（可非 root 只读）
sudo bash CMP40HX-install-gen3-efi.command rollback   # 恢复最新 config-before-gen3-*.plist
```

- 关键点：`RealPath=true` 必填（`RealPath=false` → OC 1.0.8 给 dummy storage handle → `LOG_FAILED` 秒退，见 [报告 §3](../Docs/PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md)）。`EFI/40HX/LOGS/L*.LOG` 里出现 `CMPUNLOCKER-GEN3: RESULT Ok(()) … gpu_tls=true port_tls=true` 才是解锁成功；屏幕无滚动输出属正常。

### 7.3 `nvrm-patch/0006-os-strtoul-registry-dword.patch`

- 给 `kexts/NVRM/nv_xnu_stubs.cpp` 的 `os_strtoul` 弱桩（return 0）换成真实解析器（base 0/8/10/16、`0x` 前缀、越界停）；否则 `nvregdwords=EnablePCIeGen3=1;RMPcieLinkSpeed=0x5` 被写成 0 → RM 钳 Gen2 → `SET_PCIE_SPEED(3)=0x56`。
- 应用到 NullMoth 上游 `87e524ab` 后按 `nvrm-patch/README.md` 构建；实测新产物 SHA-256 `2dca2511…`（17,357,984 B，`com.cmp40hx.nvrm7`，UUID `8980B7D8-…`）。该 NVRM 已随 [EFI v3.5](../EFI-v3.5-GEN2-GEN3-VERIFIED/OC/Kexts/NVRM.kext) 发布；详情见 [nvrm-patch/README.md](nvrm-patch/README.md) §6。

---

## 安全与边界

- 所有脚本**不修改** SMBIOS / ACPI / USB / 音频等无关配置
- 修改 config 前必先备份，且备份失败即中止
- 探针 kext 在 `probe` 阶段只读寄存器，显式关闭 Bus Master（不发起 DMA）
- `IOProbeScore = 40000` 会压过 NullMoth 的 NVRM(1000)，**测 NullMoth 前必须先移除探针**

---

### mac-98-verify-all.command(2026-11-28 新增,取代 verify-skeleton.sh)

一键取证:kmutil 加载状态 / 探针 IORegistry verdict / NullMoth 下落(按真实文件名) /
bootguard.log / 内核日志链接失败搜索 / kernelmanagerd 历史签名拒绝记录 /
dmesg 环形缓冲(需密码) / 最新 OC 日志注入证据。报告自动双写(桌面 + EFI 卷)。

**verify-skeleton.sh 已弃用**(日志窗过窄、过滤词错误、缺 NullMoth 检查),仅作历史对照。
