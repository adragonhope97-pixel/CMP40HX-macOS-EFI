# 15-BINARY-LEVEL-BUG-AUDIT — 二进制层审查 + 全项目 Bug 史汇总(v1.0,2026-11-28)

> 方法:自研 Mach-O 解析器(Windows 侧),对象四块二进制:探针 v0.3.1(57,328B)、探针 .o(33,024B)、
> NullMoth 官方 NVRM.kext 二进制(17,546,432B)、NVRMAGDC.kext 二进制(51,392B)——后两者从
> SHA-256 已验证的官方 tarball(`cca98ce4…`)选择性解包,并经 BASELINE-IDENTITY.json 双重对账。

## A. 二进制层新发现(本轮)

### A1. 溯源双重验证 ✅
| 二进制 | 实测 SHA-256 | BASELINE-IDENTITY.json 官方值 | 判定 |
|--------|--------------|-------------------------------|------|
| NVRM(2.6.5 tarball) | `51621ea4ae7ff09d…` | `51621ea4ae7ff09d829da64f…` | **逐字节吻合** |
| NVRMAGDC(2.6.5 tarball) | `c90a08aff5837082…` | `c90a08aff583708210df392b…` | **逐字节吻合** |
| 探针 v0.3.1 | `451c55e96b6a3289…` | —(自产,构建日志一致) | ✅ |

### A2. NullMoth 签名模型全貌(对 "invalid codeful" 之谜的定性)
1. **包内状态**(tarball 实测):NVRM.kext 带 LC_CODE_SIGNATURE(实测 magic=0xfade0cc0,现代 CODESIGNING_SET 格式,偏移 17410128/136304B);**NVRMAGDC.kext 完全无签名**(无 LC_CODE_SIGNATURE)。install.sh:416 注释原文:"only NVRM is signed in the package; macOS records the unsigned ones' hashes itself"——NullMoth 机制**依赖 macOS 宽松政策记录未签名 kext 的哈希**。
2. **安装时状态**:install.sh:256 对每个 bundle 执行 `codesign --force --sign -`(ad-hoc)→ 磁盘上的四件套全部为 ad-hoc 签名。
3. **L4 事实**(11-28):kernelmanagerd 把全部四件以 "invalid codeful kernel extension" 拒入 restricted lookup table → 与"ad-hoc 签名 + 政策收紧"完全自洽。
4. **结论(L3,源码+二进制)**:NullMoth 2.6.5 的签名模型在 macOS 政策收紧后结构性失效。**这不是我们的配置问题,也不是 40HX 的问题**——任何 ad-hoc 签名的 codeful kext 都会被同一政策拦截。触发点(11-21→11-28 之间系统侧的变化)仍需 mac-98 v1.2 的 H 节(对已安装副本 `codesign -dv`)最终定案。

### A3. 探针 v0.3.1 二进制画像 ✅
- CodeDirectory:version=0x20100,**flags=0x2 = ADHOC**,ident=`com.cmp40hx.skeleton.accelerator`,team 为空(符合构建脚本的 `codesign -f -s -`)
- `_kmod_info` 符号存在(OC 注入 Success 的前提,11-28 实机已证)
- 未定义符号 298 个,全部为 IOKit/KPI 标准导出(`_IOLog`、`_IOSleep`、`_PE_parse_boot_argn`、IOService/OSMetaClass/IORegistryEntry 系列、`__ZTV9IOService`)——与 Info.plist 声明的 5 个 KPI 依赖自洽,无未知缺失
- 无 LC_BUILD_VERSION(以 `-Wl,-kext` 链接的常态;OC 的 KC 处理不依赖它,实机已过)
- __info_plist 段与磁盘 Info.plist 同源(build.sh -sectcreate)

### A4. NullMoth kext 二进制画像
- `_kmod_info` **符号**存在于 NVRM/NVRMAGDC(所以 kmutil/AuxKC 路径能加载)——但无 `__kmod_info` **段**:该段只有 OC 注入路径才需要,两者路径不同,不矛盾(修正了此前"段必须存在"的过度推广)
- NVRM 未定义符号 478 个(IOKit/KPI 全标准);NVRMAGDC 340 个
- NVRM 依赖 7 个 KPI(含 `com.apple.kpi.unsupported`);Info.plist 无 OSMinimumRequiredOSVersion——运行时 minOS 预检(15.5)来自 BASELINE-IDENTITY.json,而非二进制记录

> **版本归属注记(2026-11-29)**:`SUPPORTED_IDS` 按版本而异 —— **已安装的 2.6.5 = 247 项**(615 代表),**当前树 87e524ab(3.0-dev)/v3.1 = 251 项**(r620 表,+2BBD/2E13/A40/26B5 等)。两者均不含 1F0B,且均有 `>=0x1E00` 回退。

## B. 探针 kext 八缺陷史(v0.1→v0.3.1,2026-11-20/21/28)

| # | 版本 | 缺陷 | 二进制后果 |
|---|------|------|-----------|
| 1 | v0.1 `a3f61d6b…` | 缺 `__DATA,__kmod_info` 段 | OC 注入静默跳过 |
| 2 | v0.2 尝试 `995bc23a…` | KMOD_EXPLICIT_DECL 未产出段 | 同上 |
| 3 | v0.2 修正 `e4cfbf39…` | 符号名是 gCMP40HXKmodInfo 而非 kmod_info | OC 拒注入 |
| 4 | v0.2+plist `5e69aeb5…` | 缺 __TEXT,__info_plist 段(且符号仍错) | OC "Invalid Parameter" |
| 5 | 审查轮 | IONameMatch 'pci10de,1f0b' 永不匹配(类 0x03 设备被 IOPCIFamily 命名"display") | 换 IOPCIPrimaryMatch |
| 6 | 审查轮 | 缺 IOPCIFamily 依赖声明(294 未定义符号) | 链接必败 |
| 7 | 审查轮 | device-id spoof(021F0000)污染 ID 匹配 | 改 vendor+class 匹配 |
| 8 | 审查轮 | Info.plist 含 XML 注释 + class 匹配过窄 | 修正 |
| → | v0.3.1 `451c55e9…` | 段+符号+plist 三重修复 | **OC 注入 Success(11-28 实机)** |

注:v0.1/v0.2 的二进制实物已不在现有备份中(ESP 备份早于部署),以会话记录的 SHA 留档;不可做字节级对照。

## C. 源码与脚本层审查史(2026-11-28,详见 14 号报告)

| 类别 | 编号 | 缺陷 → 修复 |
|------|------|------------|
| RM 补丁(100 项审查) | D1 | getVirtualAddress 未判空 → 已修 |
| | D2 | go(1) 时内存解码未保证 → 命令寄存器入日志+按需开启 |
| | D3 | 日志含非 ASCII 长划线 → ASCII 化 |
| | D4 | 探针头注释版本不一致(v0.2 vs 0.3.1) → 统一 |
| | D5 | 探针身份硬编码 1F0B → v0.4.0 泛化(任意 NVIDIA) |
| | D6 | 缺 Subsystem 记录 → 新增属性 |
| 误报纠正 | M1 | "headWatch 持有 boot hold"为行号误读;bootHoldCap 由 start():809 独立调度 |
| | M2 | "支持表拒绝"口径废弃(0xF = GPU_IS_LOST) |
| 脚本链(第二轮) | S1-S7 | build.sh 死兜底移除 / mac-99 死变量+tests 目录+Comment+提示 / revert 残留条目剥除+基线更新 / mac-02 SHA 对比修正 |
| 工具层 | T1 | 命令通道折叠 `\\`,反斜杠续行匹配改索引切割 |

## D. 早期项目级 Bug(前序阶段,留档索引)

| Bug | 结论 |
|-----|------|
| ocvalidate 44 项 schema 错误(v0.2 配置) | 重建于官方 1.0.8 Sample 基线,归零 |
| DeviceProperties device-id spoof 对 RM 无效 | IORegistry 层生效、PCI 配置空间/RM 不受影响(11-01 L4) |
| "0xF = 不在支持表"误判 | 源码定性为 NV_ERR_GPU_IS_LOST(报告 18/19) |
| OpenCore.efi 为 1401 定制构建、版本不可证(BUG-EFI-008) | SHA 留档 `61ed3a88…`,风险披露于 README |
| 音频未适配 / USB 通用映射(BUG-EFI-009/010) | 未修,披露于 README 已知问题 |
| P630 VESA(14MB VRAM/20FPS) | 根因 -igfxvesa;移除待实机(黑屏回滚路径已备) |

## E. 本轮二进制层遗留 OPEN 项

| 项 | 定案手段 |
|----|----------|
| 已安装 NVRM.kext 的磁盘签名状态(install.sh 应已 ad-hoc) | mac-98 v1.2 H 节 `codesign -dv` |
| "invalid codeful" 的政策触发点(RSR?DB 更新?) | mac-98 v1.2 E/F 节 + H 节签名对照 |
| 探针注入 Success 后内核未加载的根因 | mac-98 v1.2 A2/E2(注入管线对照 + dmesg) |
| 补丁版 NVRM 编译 | 新卡 + Xcode 16(build/build_nvrm.sh) |

## F. 工具留档

- 解析器:`bin-audit/macho_audit.py`(会话工作区)+ 本报告内联的定向解析脚本
- 解包物:`bin-audit/Library/Extensions/{NVRM,NVRMAGDC}.kext`(溯源已对账,可复用)
- 探针签名结论可被 Mac 侧 `codesign -dv --verbose=2` 独立复核
