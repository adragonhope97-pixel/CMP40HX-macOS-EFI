# NullMoth NVRM H7 修复补丁与构建说明

> 状态：2026-12-24 07:10 上游 H7 修复版已由 OC `Kernel->Add` **成功注入并加载**
> （`com.cmp40hx.nvrm7 (0.1)`，0x1182000 B）；之前注入失败根因是
> `___x86_return_thunk 0-value`（`0003` 修复），随后又发现 `IOProbeScore=1000`
> 低于探针 40000 导致 NVRM 不实例化（`0004` 提到 60000），待重启验证 RM 门禁日志。
> 本目录保留可复现的上游补丁链与构建、部署、回滚步骤。
> 证据：[Logs/CMP40HX-audit-20261223-221457.log](../../Docs/archive/logs/CMP40HX-audit-20261223-221457.log)
> 与 [Docs/research/16-RM-GATE-3B-PLAN.md](../../Docs/research/16-RM-GATE-3B-PLAN.md) §9。
>
> **2026-12-26 追加（EFI v3.5 / PCIe Gen3）**：补丁链第 6 枚 `0006-os-strtoul-registry-dword.patch` —— 实现真实 `os_strtoul`，使 `nvregdwords=EnablePCIeGen3=1;RMPcieLinkSpeed=0x5` 生效；重建产物 SHA-256 `2dca2511…` 随 EFI v3.5 发布。详见 §6。

## 1. 根因回顾（H7）

2026-11-01 NullMoth 2.6.5 日志 `rm_is_supported_device -> 0xf`（`NV_ERR_GPU_IS_LOST`）
与 `fallen off the bus`，此前被误读为「不支持 CMP」。实际 `osapi.c:3221` 不查 PCI ID 表，
只读 `PMC_BOOT_0/42`；全 F 即判卡掉线。

2026-12-23 22:14 自研 `NVRM.kext v0.3.0` `-cmpprobedecode` 受控实验给出 L4 实机证据：

| 步骤 | PCI command | PMC_BOOT_0 | PMC_BOOT_42 |
|---|---|---|---|
| 关闭内存解码 | `0x4` | `0xFFFFFFFF` | `0xFFFFFFFF` |
| 恢复内存解码 | `0x6` | `0x165F0001` | `0x166A0000` |

即：**解码未开时 BAR0 读返回全 F，与卡掉线不可区分**。CMP 40HX 卡本身存活。

## 2. 补丁链

| 补丁 | 作用 |
|---|---|
| `0001-headless-3d-skip-raster.patch` | ① 在 `go(2)` 的 `rm_is_supported_device()` 之前调用 `nvrmLogPmcRegisters()`，检查 `PCI command` bit1，关闭则 `setMemoryEnable(true)`（**H7 根因修复**）；② 对 PCI class `0302` headless 3D 控制器跳过 `measureBootRaster()` / `headWatch()`（无显示引擎，避免无意义显示寄存器访问） |
| `0002-oc-kmod-info.patch` | 注入 `__DATA,__kmod_info` 段与 `_kmod_info` 符号（`start`/`stop` 指向真实 `_start`/`_stop`，产生 local relocation）。OpenCore 注入路径要求该段；缺段会被静默跳过 |

两个补丁均以 `--fuzz=0` 干净应用于上游 commit `87e524ab36f12d17c04626d6cf7fc3bde1cc63e4`，
按序应用后与实测构建树逐字节一致。

## 3. 构建前提与步骤

- 上游源码：`https://github.com/nullmoth/nvidia-macos-driver` @ `87e524ab`
- RM 源码：`https://github.com/NVIDIA/open-gpu-kernel-modules` @ `620.70.06`（pristine 解压树）
- 工具：macOS + Xcode Command Line Tools（`xcrun clang / clang++ / libtool / nm`），无需完整 Xcode.app
- 许可：PolyForm Noncommercial 1.0.0（个人、研究、教育、非盈利用途允许）

```bash
UP=~/work/upstream
# 1) 准备源码并应用补丁链
cp -R "$UP/nvidia-macos-driver-87e524ab..." "$UP/build-nvrm-h7"
cd "$UP/build-nvrm-h7"
patch -p1 --fuzz=0 < .../0001-headless-3d-skip-raster.patch
patch -p1 --fuzz=0 < .../0002-oc-kmod-info.patch

# 2) 编译 RM 核心与 modeset 核心（约 1121 + N 个编译单元）
mkdir -p "$UP/rm620"
JOBS=8 bash build/build_rm620.sh "$UP/rm620" "$UP/open-gpu-kernel-modules-620.70.06"
JOBS=8 bash build/build_kms620.sh "$UP/rm620"

# 3) 链接 NVRM.kext
bash build/build_nvrm.sh "$PWD/kexts/NVRM" "$UP/rm620/ogkm-620.70.06" "$UP/out-h7"

# 4) ad-hoc 签名（与本机已验收的自研 kext 一致；不签名会被 OC 跳过）
codesign -s - --force --deep "$UP/out-h7/NVRM.kext"

# 5) 断言 __kmod_info 段与 _kmod_info 符号存在
otool -l "$UP/out-h7/NVRM.kext/Contents/MacOS/NVRM" | grep -A2 __kmod_info
nm -m "$UP/out-h7/NVRM.kext/Contents/MacOS/NVRM" | grep '_kmod_info$'
```

**2026-12-23 22:43 实机构建结果**（本机 CLT clang 21，无完整 Xcode.app）：

- `build_rm620.sh`：`1121/1121` 编译成功，`libnvkernel.a` 20,045,160 B，0 个人信息字符串
- `build_kms620.sh`：`225/225` 编译成功，`libnvkms.a` 2,009,192 B
- `build_nvrm.sh`：0 warnings，产物 17,256,272 B
- `__DATA,__kmod_info` 段 `0xc4`（196 B）存在、`_kmod_info` external 符号存在、`start=0x570/stop=0x580`
- **bundle ID 改用全新 `com.cmp40hx.nvrm7`**（Info.plist 两处 + `__kmod_info.name`，与旧 ID 同为 17 字符以保持 196B 布局）；注意 23:05 实机已证伪「旧 ID bundle ID 冲突」这一早期归因，真正注入失败根因见下方 `0003`
- 补丁链（`0001`–`0005` 零 fuzz 复现构建树 EXACT）：
  `0001-headless-3d-skip-raster.patch`（H7 修复）+ `0002-oc-kmod-info.patch`（显式 `__DATA,__kmod_info`）+ `0003-drop-cet-thunk.patch`（覆盖 NVIDIA Linux Makefile 的 `-fcf-protection=full -mfunction-return=thunk-extern`，从源头消除 `___x86_return_thunk`；旧 `0003-define-x86-return-thunk.patch` 本地 stub 已弃用，因会在 `NVRM::go() → _nv_vasprintf` 触发 Kernel NX fault）+ `0004-raise-io-probe-score.patch`（`IOProbeScore 1000 → 60000`，压过自研探针 40000）+ `0005-go2-ioreg-diag.patch`（`-v` 下 unified log 不捕获 kprintf，改由 `nvrm-diag-*` IORegistry 属性暴露 `go(2)` 失败点）
- 最终 ad-hoc 签名后 SHA-256：`e2c7a02f224a3949a2a920b922499e19a5250484a8ede9d66f290df341519b32`（`nm -u` 与 `nm -m` 中 `___x86_return_thunk` 均为 0；RM 1121/1121 + KMS 225/225 + 链接 0 warnings）
- 产物放在 U 盘 `/Volumes/系统/CMP40HX-NVRM-H7/NVRM.kext`，由
  [CMP40HX-deploy-h7-nvrm.command](../CMP40HX-deploy-h7-nvrm.command) 部署与回滚；
  07:34 已部署至 ESP（备份 `~/Desktop/40hx_driver/CMP40HX-NVRM-backup-h7-probe60k-20261224-073414.kext`），
  经三遍核查（三处二进制一致性 / ESP 配置与 boot-args / 补丁链与修复点）全部通过，
  重启后以 `ioreg -r -c NVRM -l -w0 | grep nvrm-diag-` 读取精确失败点。

## 4. 最小验证部署（仅验 L3b RM 门禁）

为避免与自研 `com.cmp40hx.nvrm` 争抢 PCI 设备，先停用自研 NVRM，再注入 H7 版 `com.nullmoth.NVRM`：

1. 备份 ESP `EFI/OC/config.plist` 与 `EFI/OC/Kexts/NVRM.kext`。
2. 用 H7 版 `NVRM.kext` 替换 `EFI/OC/Kexts/NVRM.kext`。
3. 在 `Kernel -> Add` 中把 `NVRM.kext` 的 `BundlePath` 指向该 kext（`CFBundleIdentifier=com.nullmoth.NVRM`），
   `ExecutablePath=Contents/MacOS/NVRM`，`PlistPath=Contents/Info.plist`，`Enabled=true`。
   原 `CMP40HXAccelerator.kext` 可保持不动（probe score 40000 < 60000，不会实例化）。
4. 重启后验证：

```bash
kmutil showloaded | grep -i nvrm7
log show --last boot --predicate 'eventMessage CONTAINS[c] "NVRM-xnu"' | grep -iE 'rm_is_supported_device|pmc:|go\(2\)|auto-go'
bash "/Volumes/系统/CMP40HX-7layer-audit.command"
```

**L3b PASS 判据**：出现 `pmc: BOOT_0=0x165f0001 ... cmd=0x0006`，且不再出现
`rm_is_supported_device -> 0xf` / `fallen off the bus`。

**边界**：本步只证明 RM 门禁通过；完整 L4/L5/L6（GSP 固件、Metal）还需要同版本
`NVAccel` / `NVRMFB` / `NVRMAGDC` 与用户态 `NVMTLDriver.bundle` 配套，
且须解决本机 11-28 起的 `invalid codeful kernel extension` 政策对 `/L/E` kext 的拦截。

## 5. 回滚

恢复第 1 步备份的 `NVRM.kext` 与 `config.plist` 即可回到已验收的
`com.cmp40hx.nvrm (0.3.0)` + `PMC_ALIVE` / `GPU_ALIVE` 状态。


---

## 6. 0006 — `os_strtoul` 真实实现（v3.5 / PCIe Gen2·Gen3，2026-12-26）

**问题**：NullMoth `87e524ab` 的 `kexts/NVRM/nv_xnu_stubs.cpp` 里 `os_strtoul` 是弱桩，固定 `return 0`（运行时会打 `NVRM-xnu: STUB os_strtoul`）。NVRM 在 `go()` 里对 `boot-args` 的 `nvregdwords` 调 `rm_parse_option_string`：每个 `Key=Value` 的值都经 `os_strtoul(value, NULL, 0)`（`osapi.c`）解析。于是 `nvregdwords=EnablePCIeGen3=1;RMPcieLinkSpeed=0x5` 的两个值都被写成 **0** → RM 注册表 `RMPcieLinkSpeed=0`（未许可 Gen3）→ RM 把能力/`LCAP` 钳回 Gen2（`0x00453d02`、`genInfo cap=Gen2`），root `SET_PCIE_SPEED(3)` 返回 `0x56 NV_ERR_NOT_SUPPORTED`。

**修复**（`0006-os-strtoul-registry-dword.patch`，`kexts/NVRM/nv_xnu_stubs.cpp`）：

- 按 `NvU32 os_strtoul(const char *str, char **endp, NvU32 base)` 语义实现：跳过前导空白；`base == 0` 时按 `0x/0X` → 16、`0` → 8、否则 10；`base == 16` 时跳过 `0x/0X`；`0-9a-fA-F`（须 `< base`）累加，遇到越界字符停止；写 `*endp`（若非 NULL）；`str == NULL` 返回 0。无新依赖。
- 本机同逻辑单测：`"0x5"→5`、`"1"→1`、`"5"→5`、`"10"→10`、`"0X0A"→10`、`"  0x2d"→45`、`"0"→0`、`"8"→8`、`"abc"→0`。

**重建与校验**（2026-12-26 02:15–02:27，本机 CLT clang 21）：

| 项 | 值 |
|---|---|
| 构建命令 | `build-nvrm-h7/build/build_nvrm.sh <kexts/NVRM> rm620-nocet2/ogkm-620.70.06 <out>` |
| 可复现性（未改源码重建 + `codesign -s - --force --deep`） | SHA-256 `e2c7a02f224a3949a2a920b922499e19a5250484a8ede9d66f290df341519b32`，与旧部署逐字节一致 |
| 改后（0006）签名产物 | **SHA-256 `2dca251197e27e1538edbdbb094abd92c20c0cabb45035bbc2f1ca4db1d8aff1`**，17,357,984 B，BundleID `com.cmp40hx.nvrm7`，UUID `8980B7D8-DA73-3B2B-8BBA-897318F98A41` |
| 断言 | `__kmod_info` 段 1；`nm -u` 导入符号与旧版完全一致；`___x86_return_thunk` 0；`STUB os_strtoul` 字符串 0 |
| 实机结果（第三次冷启动） | `LCAP=0x00454d03`，`genInfo cap=Gen3`；root `SET_PCIE_SPEED(2)/(3)` 均 `0x0`；`LNKSTA=0x11030140`（Gen3 x16）；Gen3 下 Metal compute PASS 1024/1024 |

**部署**：替换 ESP `EFI/OC/Kexts/NVRM.kext`（旧版备份 `e2c7a02f…` 本地留存）；该产物已随 [EFI v3.5](../../EFI-v3.5-GEN2-GEN3-VERIFIED/OC/Kexts/NVRM.kext) 发布（SHA 见 [Checksums/CMP40HX-v3.5-20261226-files.sha256](../../Docs/archive/checksums/CMP40HX-v3.5-20261226-files.sha256)）。**完整实验记录**：[Docs/PCIe-Gen3 报告](../../Docs/PCIe-Gen3/PCIe-Gen3-Verification-Report-20261226.md) 与 `Docs/PCIe-Gen3/evidence/build/build-and-verify.txt`。

**回滚**：恢复旧 `NVRM.kext`（`e2c7a02f…`）并删除 `boot-args` 的 `nvregdwords=…`、`40HXUNLK.EFI` 条目，即回到 v3.0 状态（Gen1/Gen2 受 RM 钳制）。

**许可提醒**：NVRM 衍生自 NullMoth（PolyForm Noncommercial 等，仅非商业研究）；本补丁与构建产物只随本项目非商业发布，遵循上游许可与 [NOTICE](../../NOTICE)。
