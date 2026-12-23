# CMP40HX-NVRM — 自研 NVIDIA 内核驱动（七层表 L3 层）

面向 **CMP 40HX（10DE:1F0B，TU106）** 的 macOS 内核驱动，目标是把七层验证表的
**L3「NVIDIA 内核驱动」** 从 `NOT TESTED` 一步步做成有实测证据的层。

## 版本路线（每版只做一件事，可独立验证/回滚）

| 版本 | 内容 | 对应层 | 验收 |
|------|------|--------|------|
| **v0.1.0（实机已验收）** | 认领设备 → 内存解码/总线主控 → 拉回 D0 → 映射 BAR0/BAR1 → 轮询 PMC（BOOT_0/1/42，~12s）→ 解码 TU106 HAL → IORegistry/日志上报 | **L3** | ✅ 2026-12-23 20:58 审计：`com.cmp40hx.nvrm (0.1.0)`、`NVRM,verdict=PMC_ALIVE`、`CMP40HX,verdict=GPU_ALIVE`、`is-tu106=true` |
| v0.2.0（已实机 21:55） | 新增 3b 受控实验开关 `-cmpprobedisp`（默认关闭）：复现 NullMoth 对 `BAR0+0x616330` 的显示寄存器读，前后对照 PMC | **L3b** | 实机 `NVRM,disp-read-kills-card = No`，`disp-reg-value = 0xbadf1301`，PMC 前后不变 → H9 单次读杀卡证伪 |
| **v0.3.0（实机已验收）** | 新增默认关闭的 `-cmpprobedecode`（H7 实验）：临时关闭内存解码读 PMC_BOOT_0/42，恢复解码后复测，验证「解码未开时 BAR 读全 F 被 RM 误判为 GPU_IS_LOST」 | **L3b / L4** | 2026-12-23 22:14 实机：`com.cmp40hx.nvrm (0.3.0)`，`NVRM,decode-test = ran (-cmpprobedecode)`，`decode-off-cmd = 4`、`decode-off-pmc0/42 = 0xFFFFFFFF`、`decode-restored-cmd = 6`、`decode-restored-pmc0/42 = 0x165F0001/0x166A0000`、`NVRM,decode-off-explains-allF = Yes` → **H7 确认** |
| **v0.4.0（本版，实机已验收）** | 按 `open-gpu-kernel-modules 620.70.06` 逐行实现 **RM 等价门禁**（`osapi.c:3221`+`hal_mgr.c:141`+`nv_ref.h`），修正 `decodeHAL()` 从 `PMC_BOOT_42`（29:24 arch / 23:20 impl）而非 `BOOT_0` 解码，新增默认关闭的 `-cmpprobedecodegate` 在自研侧复现「关解码 → 0xF GPU_IS_LOST / 开解码 → 0x0 NV_OK」，发布 `NVRM,rm-gate*` 属性；七层审计 L3b 接入 | **L3b（等价）** | 编译 SHA `51d49fa9…b9250`；23:33 实机 `com.cmp40hx.nvrm (0.4.0)`、`NVRM,rm-gate = NV_OK`、`arch = 22 (0x16)`、`impl = 6`、`PMC_ALIVE`；23:39 `-cmpprobedecodegate` 对照实测 `off-status = 15 (0xF)` → `on-status = 0 (NV_OK)`、`rm-gate-h7-reproduced = Yes`（等价计算，非真实 RM 日志），3b 闭环；审计 `Logs/CMP40HX-audit-20261223-233942.log` |
| v0.4.x（后续规划） | GSP 固件包定位/校验（tu10x），准备 DMA/PCIe 上传路径；RM 初始化序列最小子集（init_rm / hal） | L4 / L5 | `NVRM: gsp fw found/verified`；RM init 日志；仍不碰显示 |
| v0.5+ | IOAccelerator / 队列 —— 通向 L6 Metal | L6 | 视前面结果而定 |

## 文件

```
CMP40HX-NVRM/
├── build.sh            在 macOS + Xcode CLT 下编译（产物 build/NVRM.kext）
├── src/
│   ├── NVRM.hpp        类声明 + 寄存器常量
│   ├── NVRM.cpp        驱动实现（v0.3.0，含 -cmpprobedisp / -cmpprobedecode 受控实验）
│   └── Info.plist      bundle id: com.cmp40hx.nvrm；匹配 10DE vendor + class 0x03
└── README.md
```

## 命名约定（重要）

- bundle id `com.cmp40hx.nvrm`、可执行文件 `NVRM`、kmod 名 `com.cmp40hx.nvrm` ——
  审计脚本的 L3 判定是 `kmutil showloaded` 里 grep `NVRM|NVAccel|NVRMFB|NVRMAGDC`（不区分大小写），
  所以驱动会直接计入 **1/4**。
- `IOProbeScore = 60000`，高于探针 `CMP40HXAccelerator`（40000）：装上 NVRM 后由 NVRM 认领设备，
  探针不再匹配（探针可以留在 Kexts 里当对照，不影响）。
- **不伪造 RM 日志**：不会打印 `rm_is_supported_device` 等 NVIDIA RM 专属字样；
  只输出 `NVRM:` 前缀的自家日志与 `NVRM,*` 属性。

## 构建（macOS）

```bash
cp -R "/Volumes/系统/CMP40HX-NVRM" ~/Desktop/      # 或直接在 U 盘执行
cd ~/Desktop/CMP40HX-NVRM
chmod +x build.sh
./build.sh
```

成功会打印：`OK: __kmod_info 段存在`、`OK: _kmod_info 符号存在`、
`OK: start/stop 非 0，且两字段都有重定位项`，最后给出 SHA256。
（这三项就是探针 0.3→0.4.3 踩过的三个坑，现在构建期就拦住。）

## 部署（把 NVRM.kext 放进 ESP 并登记进 config.plist）

```bash
bash "/Volumes/系统/CMP40HX-deploy-nvrm.command"
```

脚本会：找到 `~/Desktop/CMP40HX-NVRM/build/NVRM.kext`（或 U 盘/脚本旁的 NVRM.kext）
→ 备份 ESP 的 config.plist 到桌面 → 复制 kext 进 `EFI/OC/Kexts/` →
若 config.plist 还没有 `NVRM.kext` 条目则用 python3 plistlib 追加一条并 `plutil -lint` 校验
（已有则跳过，可重复执行）。

## 重启后怎么验证

```bash
kmutil showloaded | grep -i nvrm                      # 应见 com.cmp40hx.nvrm (0.3.0)
ioreg -l -p IODeviceTree -r -n CMP40HXNVRM | grep NVRM # 或全量： ioreg -l | grep NVRM
log show --last boot --predicate 'eventMessage CONTAINS "NVRM:"' | tail -30
bash "/Volumes/系统/CMP40HX-7layer-audit.command"       # 七层表：L3 应变 PASS (1/4 …)
```

`NVRM,verdict` 期望为 **`PMC_ALIVE`**（并与探针的 `CMP40HX,verdict` 一致），
同时 `NVRM,arch` / `NVRM,impl` 应为 `0x16` / `0x6`、`NVRM,is-tu106 = true`。

## v0.1.0 具体做了什么（与源码一一对应）

1. `readIdentity()` 读 vendor/device/rev/subsys/class；vendor 不是 0x10DE 就退出
2. `setMemoryEnable(true)` + `setBusMasterEnable(true)`（不发 DMA，只是把命令寄存器摆正）
3. `bringToD0()` 若 PMCSR 显示 D3hot，写回 D0 并等 50ms
4. `mapBARs()` 只读映射 BAR0（寄存器）与 BAR1（大窗口），记录长度
5. `pollPMC()` 最多 24×500ms 读 BOOT_0/1/42；任一非 0xFFFFFFFF 即 ALIVE，连续 3 次可读即提前结束
6. `decodeHAL()` `arch=(boot0>>24)&0x1F`、`impl=(boot0>>20)&0xF`，与 TU106 期望（0x16 / 0x06）比对
7. `publishProps()` 写 `NVRM,version / stage / device-id / subsystem / pci-command / pmcsr /
   bar0-reg / bar1-reg / bar0-length / bar1-length / pmc-boot0 / pmc-boot1 / pmc-boot42 /
   poll-samples / alive-samples / arch / impl / is-tu106 / alive / bar0-mapped / verdict`

不会做的事：不发 GPU 命令、不写 BAR、不跑 RM、不碰 GSP。

## 3b 受控实验（v0.2.0 / v0.3.0，默认全部关闭）

### H9：`-cmpprobedisp`（2026-12-23 21:55 已实机，证伪）

静态取证（NullMoth 2.6.5 `NVRM.kext`，SHA `51621ea4…`）：`NVRM::measureBootRaster()`
3 处 + `NVRM::headWatch()` 1 处直接读 `BAR0 + 0x616330`（PDISP vline，head 0）。
实机结果：`NVRM,disp-reg-value = 0xbadf1301`、PMC 读前读后均 `0x165F0001`/`0x166A0000`、
`NVRM,disp-read-kills-card = No` → **单次显示寄存器读杀卡不成立**，转向 H7。

### H7：`-cmpprobedecode`（2026-12-23 22:14 已实机，确认）

`0001-headless-3d-skip-raster.patch` 的 `nvrmLogPmcRegisters()` 指出：
`osapi.c` 映射 BAR0 时不开内存解码，`go(2)` 要到 pass 1 之后才开；解码关闭时 BAR 读
返回全 F，被 `rm_is_supported_device()` 误判 `NV_ERR_GPU_IS_LOST (0xF)`。
本实验临时清 `PCI command` bit1 → 读 `PMC_BOOT_0/42` → 立即恢复解码 → 再读一次。

```bash
# 1) 部署 v0.3.0（幂等，会备份 config.plist）
bash "/Volumes/系统/CMP40HX-deploy-nvrm.command"

# 2) 加实验开关并重启（SIP 开启时 sudo nvram boot-args=... 会被拒，用本脚本改 ESP config.plist）
bash "/Volumes/系统/CMP40HX-disp-test.command" clear    # 先确保无残留开关
bash "/Volumes/系统/CMP40HX-disp-test.command" decode on

# 3) 重启后读取结果
bash "/Volumes/系统/CMP40HX-7layer-audit.command"
ioreg -l -w0 | grep -iE '"NVRM,(decode-|pmc-)'

# 4) 实验结束立即移除开关
bash "/Volumes/系统/CMP40HX-disp-test.command" clear
```

判据与实机结果（22:14）：`NVRM,decode-off-explains-allF = Yes` —— `decode-off-cmd = 4` 时
`decode-off-pmc0/42 = 0xFFFFFFFF/0xFFFFFFFF`，`decode-restored-cmd = 6` 时
`decode-restored-pmc0/42 = 0x165F0001/0x166A0000` → **H7 由 L3 升为 L4 实机证据**，
直接对应 `0001-headless-3d-skip-raster.patch` 中 `nvrmLogPmcRegisters()` 的修复点。

风险：两个开关默认关闭；`decode` 会短暂关闭内存解码并立即恢复，理论上可能触发总线错误。
若无法正常进系统，在恢复模式终端编辑 ESP `config.plist` 的
`NVRAM → Add → 7C436110-…:boot-args` 删除实验开关，或进系统后执行
`CMP40HX-disp-test.command clear` 回滚。

### RM 等价门禁与 `-cmpprobedecodegate`（v0.4.0 新增，默认关闭）

`rmGateEquivalent()` 按 `620.70.06` 源码逐行等价计算 `rm_is_supported_device()` 的
`NV_STATUS`（`0x0 NV_OK` / `0xF NV_ERR_GPU_IS_LOST` / `0x56 NV_ERR_NOT_SUPPORTED` /
`0x59 NV_ERR_OPERATING_SYSTEM`），并修正 `decodeHAL()` 从 `PMC_BOOT_42` 解 arch/impl
（`nv_ref.h:152-184`：`ARCHITECTURE 29:24`、`IMPLEMENTATION 23:20`，TU106 = `0x16/0x06`）。
**不伪造 RM 日志**，仅发布 `NVRM,rm-gate*` 属性，七层审计 L3b 读取该口径。

显式加 `-cmpprobedecodegate` 时，在关解码/恢复解码两种状态下各跑一次等价门禁：
期望 `NVRM,rm-gate-off-status = 0xF (GPU_IS_LOST)`、`NVRM,rm-gate-on-status = 0x0 (NV_OK)`、
`NVRM,rm-gate-h7-reproduced = Yes` —— 在自研驱动上完整复现 11-01 日志与 H7 修复的对照。
开关管理同样用 `CMP40HX-disp-test.command`，实验后 `clear` 移除。
