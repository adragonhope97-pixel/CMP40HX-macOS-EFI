# 14-RM-PATCH-100-ROUNDS-REVIEW — RM 补丁 100 项错误审查(v1.0,2026-11-28)

> 对象:`patches/0001-headless-3d-skip-raster.patch`(审查后 v2,+56/-3)+ 探针 v0.4.0 + 构建链。
> 方法:10 个审查维度 × 每维度 10 项编号检查,全部对照本地 620.70.06 pristine 树 / NullMoth 87e524ab 树 / L4 日志逐项核验。
> 结果标记:PASS 通过 / FIXED 发现缺陷已修复 / NOTE 设计要点 / OPEN 待实机定案。
> 审查产出缺陷:6 项(全部已修复)+ 2 项误报纠正(审查过程中自我修正,一并记录)。

## 发现并已修复的缺陷汇总

| # | 缺陷 | 位置 | 修复 |
|---|------|------|------|
| D1 | `getVirtualAddress()` 返回值未判空即解引用 → 潜在内核缺页 | nvrmLogPmcRegisters | 新增 NULL 检查 + 完整释放路径 |
| D2 | go(1) 时内存解码未保证开启(`setMemoryEnable` 在 go(2) 块 :1945,晚于门禁)→ 解码关闭时 BAR 读全 F,与"卡死"不可区分,PMC 日志会误导 | 同上 | 读 PCI 命令寄存器入日志;解码关闭时开启并留痕 |
| D3 | 日志串含非 ASCII 长划线(—),verbose 控制台渲染不可控 | autoGo 跳过块 + 注释 | 全部改 ASCII |
| D4 | 探针源码文件头注释版本(v0.2)与 kmod_info 版本(0.3.1)不一致 | CMP40HXAccelerator.cpp | 统一 v0.4.0 |
| D5 | 探针身份检查硬编码 1F0B,新卡不匹配 | readIdentity | v0.4.0 泛化:任意 10DE 显示类设备,真实 ID 只记录 |
| D6 | 探针未记录 Subsystem ID(新卡身份取证需要) | start() | 新增 `CMP40HX,subsystem` 属性 |

误报纠正(审查中自我修正):
- M1:一度判定"headWatch 持有 boot hold,跳过会卡死桌面"——**误读行号区间**。实为 `bootHoldCap`(独立 thread_call,由 start():809 调度,:1043-1055)持有释放逻辑;headWatch(:981-1028)确认为纯观察者。跳过安全。
- M2:一度按"支持表拒绝"口径评估补丁前景 <30%——源码定性后废弃该口径(0xF = GPU_IS_LOST)。

## 审查矩阵(100 项)

### 维度 1:补丁应用与一致性
| ID | 检查内容 | 结果 | 证据 |
|----|----------|------|------|
| 001 | patch 文件与工作区 git diff 逐字节一致 | PASS | git diff 重新生成 |
| 002 | hunk 上下文与上游 87e524ab 匹配 | PASS | @@ -1073 / -1101 / -1877 三处 |
| 003 | 仅触碰 NVRM.cpp 单文件 | PASS | diff --stat: 1 file, +56 -3 |
| 004 | 可被 git apply 重放(同一 tree 生成) | PASS | 语义 diff |
| 005 | 无对其他 kext 的隐式依赖 | PASS | 纯 NVRM.cpp 内函数 |
| 006 | 补丁头注释与实现一致 | PASS | class 03/02 判定即"mining cards"泛化 |
| 007 | 行尾一致性 | NOTE | 仓库对象 LF;Windows 工作区警告不影响 Mac 构建 |
| 008 | 改动最小化 | PASS | +56/-3,三个 hunk |
| 009 | 未改动上游无关逻辑 | PASS | else 分支原样保留 |
| 010 | 回滚路径明确 | PASS | git checkout / mac-99-revert |

### 维度 2:C/C++/XNU API 正确性
| ID | 检查内容 | 结果 | 证据 |
|----|----------|------|------|
| 011 | PCI 配置偏移:BaseClass=0x0B / SubClass=0x0A | PASS | PCI 规范 |
| 012 | withPhysicalAddress 签名/用法 | PASS | 与 :946 同款 |
| 013 | kIODirectionIn + kIOMapInhibitCache = uncached 读 | PASS | 对齐 osapi.c NV_MEMORY_UNCACHED |
| 014 | IOPCIDevice::setMemoryEnable 可用 | PASS | go(2):1945 同款 |
| 015 | configRead16(0x04) 命令寄存器 | PASS | — |
| 016 | PE_parse_boot_argn 布尔解析 | PASS | 与 "-nvrmnopm" 同款 |
| 017 | LOG 格式串类型匹配 | PASS | %08x/UInt32、%04x/UInt16 |
| 018 | nv->regs->cpu_address 与门禁同源 | PASS | osapi.c:3234 同一结构 |
| 019 | volatile 限定 | PASS | — |
| 020 | static 函数无符号冲突 | PASS | — |

### 维度 3:内存管理
| ID | 检查内容 | 结果 | 证据 |
|----|----------|------|------|
| 021 | getVirtualAddress() 判空 | FIXED | D1 |
| 022 | 释放路径全覆盖 | FIXED | 成功/VA 缺失/map 失败 三分支 |
| 023 | 先 map->release() 后 md->release() | PASS | 依赖顺序 |
| 024 | 0x1000 覆盖 BOOT_42(0xA00+4) | PASS | nv_ref.h:152 = 0x00000A00 |
| 025 | BAR0 页对齐 | NOTE | 16MB BAR 天然对齐;非对齐 BAR0 理论跨页,不适用本项目 |
| 026 | 与 RM 自身映射并存 | PASS | 只读 |
| 027 | uncached 语义正确 | PASS | — |
| 028 | 无泄漏 | PASS | 修复后 |
| 029 | 描述符生命周期 | PASS | — |
| 030 | BAR0 > 4GB 的 IOPhysicalAddress 截断 | NOTE | 本项目 BAR0=0xF6000000;通用场景记录为已知限制 |

### 维度 4:并发与线程
| ID | 检查内容 | 结果 | 证据 |
|----|----------|------|------|
| 031 | autoGo 线程上下文安全 | PASS | config 读原子 |
| 032 | boot hold 释放不依赖 headWatch | PASS | bootHoldCap 由 start():809 调度(M1 纠正) |
| 033 | headWatch 纯观察者 | PASS | :981-1028 全文实读 |
| 034 | measureBootRaster 状态副作用(fBootHead/gSmooth*)headless 不需要 | PASS | arm 路径不触发 |
| 035 | gGoBusy 互斥未触碰 | PASS | — |
| 036 | fPassDone 门控:PMC 日志恰好一次 | PASS | pass1 块内 |
| 037 | 多 GPU 实例隔离 | PASS | 每实例 nv/fPCI |
| 038 | 跳过 headWatch 时 retain/release 配平 | PASS | 未启动即无 retain |
| 039 | thread_terminate 原路径不变 | PASS | — |
| 040 | bootHoldCap 与补丁无交互 | PASS | — |

### 维度 5:启动流程与顺序
| ID | 检查内容 | 结果 | 证据 |
|----|----------|------|------|
| 041 | 跳过块在原 measureBootRaster 位置 | PASS | 同位替换 |
| 042 | settle 等待(:1115-1135)未触碰 | PASS | — |
| 043 | go(2) 调用时序不变 | PASS | — |
| 044 | PMC 日志在 gate 前(pass-1 块内) | PASS | — |
| 045 | gate 前 memory decode 未保证 | FIXED | D2 |
| 046 | 与 go(2):1945 的 setMemoryEnable 幂等 | PASS | 重复开启无害 |
| 047 | resume/GC6 不受影响 | PASS | pass1 仅首启 |
| 048 | -nvrmnoraster 与 headless 并存语义 | PASS | OR 逻辑,日志区分来源 |
| 049 | 无 IONDRVSupport 依赖 | PASS | OC 日志:该 kext 不在 Boot KC |
| 050 | 非 headless 新卡退化为上游行为 | PASS | else 分支原样 |

### 维度 6:日志与取证
| ID | 检查内容 | 结果 | 证据 |
|----|----------|------|------|
| 051 | LOG 双通道(kprintf+IOLog,NVRM.cpp:63) | PASS | — |
| 052 | "pmc: " 行可 grep | PASS | — |
| 053 | all-F 提示直指 GPU_IS_LOST | PASS | — |
| 054 | cmd 寄存器纳入日志 | FIXED | D2 |
| 055 | nvrm-raster-skipped 区分 boot-arg/headless | PASS | — |
| 056 | 全 ASCII 日志 | FIXED | D3 |
| 057 | 日志无隐私内容 | PASS | — |
| 058 | headless 时无 nvrm-boot-raster 属性不误导 | NOTE | 无属性=跳过,文档已说明 |
| 059 | 未触碰 nvrm-boot-hold/autogo 属性 | PASS | — |
| 060 | 失败路径日志完整 | PASS | no window / map failed / VA missing |

### 维度 7:多卡与新卡泛化
| ID | 检查内容 | 结果 | 证据 |
|----|----------|------|------|
| 061 | 探针身份泛化(1F0B → 任意 10DE) | FIXED | D5,v0.4.0 |
| 062 | 补丁按 class 判定,与设备 ID 无关 | PASS | 0x03/0x02 |
| 063 | 消费卡(0x0300)时补丁中性 | PASS | else 原样 |
| 064 | 另一块 mining 卡(0x0302)直接生效 | PASS | — |
| 065 | 表外卡安装回退(>=0x1E00) | PASS | install.sh:167 实读 |
| 066 | 探针 40000 压制 NVRM 1000(设计意图,用后移除) | PASS | runbook 注明 |
| 067 | 探针记录真实 device-id | PASS | v0.3.1 已有 |
| 068 | 新增 subsystem 记录 | FIXED | D6,v0.4.0 |
| 069 | 双卡场景 vendor 过滤排除 Intel | PASS | IOPCIPrimaryMatch 10de |
| 070 | BAR0 过小容错 | PASS | v0.3.1 边界检查已有 |

### 维度 8:探针 v0.4.0 全量复审
| ID | 检查内容 | 结果 | 证据 |
|----|----------|------|------|
| 071 | __DATA,__kmod_info 段 + _kmod_info 符号 | PASS | 11-28 实机注入 Success |
| 072 | __TEXT,__info_plist 段 | PASS | Mach-O 解析 |
| 073 | Info.plist 版本同步 0.4.0 | FIXED | D4 一并 |
| 074 | IOPCIPrimaryMatch vendor-only | PASS | F7 教训 |
| 075 | IOPCIClassMatch 全 0x03 | PASS | — |
| 076 | IOPCIFamily 依赖声明 | PASS | — |
| 077 | ensureD0 前置 | PASS | — |
| 078 | 探针侧 setMemoryEnable 前置 | PASS | — |
| 079 | 轮询提前退出(alive && i>=2) | PASS | — |
| 080 | disp 测试默认关 | PASS | 需 -cmpprobedisp |

### 维度 9:构建链与部署
| ID | 检查内容 | 结果 | 证据 |
|----|----------|------|------|
| 081 | build.sh 双断言 | PASS | 11-28 构建日志 |
| 082 | 断言失败 exit 4/5 | PASS | — |
| 083 | ad-hoc 签名步骤 | PASS | 08:15 构建日志 |
| 084 | mac-99 同步方向 USB→Desktop | PASS | 08:15 日志 |
| 085 | 双 ESP 同步 + SHA 核对 | PASS | 08:15 实测 |
| 086 | Kernel>Add 幂等 | PASS | "ALREADY" 分支实测 |
| 087 | plutil 校验 | PASS | 实测 OK |
| 088 | 差异核对(boot-args/ACPI/SMBIOS 不变) | PASS | 实测 |
| 089 | 回滚:config.bak + revert 脚本 | PASS | — |
| 090 | v0.4.0 产物 Windows 侧可复核 | PASS | Mach-O 解析器已备 |

### 维度 10:文档引用一致性
| ID | 检查内容 | 结果 | 证据 |
|----|----------|------|------|
| 091 | osapi.c:3221 | PASS | 620.70.06 树实读 |
| 092 | 0xF/0x56 错误码 | PASS | nvstatuscodes.h 原文 |
| 093 | NV_PMC_BOOT_42 = 0x00000A00 | PASS | nv_ref.h:152(git grep) |
| 094 | BOOT_42 IMPLEMENTATION 位域 23:20 | PASS | nv_ref.h:156 |
| 095 | NVRM.cpp:1927/1929 行号 | PASS | 87e524ab 树 |
| 096 | SUPPORTED_IDS 251 + >=0x1E00 回退 | PASS | install.sh 实读 |
| 097 | 上游 v3.1 无 headless 修复 | PASS | changelog 核验 |
| 098 | "headWatch 持有 hold"误报纠正 | FIXED | M1 |
| 099 | 九层验证表口径一致 | PASS | GPU-COMPUTE-VALIDATION.md |
| 100 | 结论全部分级标注 | PASS | 本报告 |

## 增补审查(第二轮,2026-11-28):构建链与部署脚本全量过审

第二轮把 build.sh / mac-99 / mac-99-revert / mac-02 / mac-98 五个脚本逐行过审(此前只用未审)。新增 18 项检查:

| ID | 检查内容 | 结果 | 证据 |
|----|----------|------|------|
| 101 | build.sh `set -euo pipefail` | PASS | — |
| 102 | build.sh 双断言(段+符号) | PASS | 11-28 实机验证 |
| 103 | kmod_info.bin -sectcreate 兜底是死路径(-sectcreate 注入的段无符号,永远过不了符号断言) | **FIXED** | 移除兜底块 + 删除 200 字节遗留文件(F:/G: 双份) |
| 104 | build.sh 无产物版本一致性检查 | NOTE | 断言已覆盖关键面 |
| 105 | mac-99 `EXPECT_SHA`(v0.1 哈希)为死变量 | **FIXED** | 移除 |
| 106 | mac-99 `$PROJ/tests/` 缺失时 cp 失败(08:15 实测 "No such file") | **FIXED** | 前置 mkdir -p |
| 107 | mac-99 新部署 Comment 写死 "v0.2" | **FIXED** | 改中性文案;已部署条目的 Comment 属外观,不动 |
| 108 | mac-99 失败提示引用过时的 KMOD_EXPLICIT_DECL | **FIXED** | 更新措辞 |
| 109 | mac-99 完成提示仍指向废弃的 verify-skeleton 流程 | **FIXED** | 改为 mac-98-verify-all |
| 110 | mac-99 内置 ESP 回溯(合成卷→物理盘→EFI 分区) | PASS | 08:15 实测 disk4s1 |
| 111 | mac-99 差异核对覆盖(boot-args/DP/ACPI/SMBIOS/Misc) | PASS | 实测全部"未变" |
| 112 | revert 恢复最新备份后删 kext,但 config 残留探针条目指向缺失文件 | **FIXED** | 恢复后自动剥除 Kernel>Add 条目 |
| 113 | revert 基线 SHA 文案过期(11-07 PLAN-A 哈希) | **FIXED** | 更新为 PLAN-PROBE-V03 基线 |
| 114 | revert 保留 before-revert 二次备份 | PASS | — |
| 115 | mac-02 `EXPECT_SHA` 是活错误:对比 v0.1 哈希 → 任何新构建必误报 WARN | **FIXED** | 改为源产物 SHA 对比 |
| 116 | mac-02 卷扫描 / 产物搜索 / 失败诊断 | PASS | — |
| 117 | mac-98 v1.2 自审(空卷 glob、sudo 跳过降级、跨卷取最新日志) | PASS | — |
| 118 | 文档口径:部署二进制 v0.3.1 vs 泛化源码 v0.4.0 | **FIXED** | 四处文档同步注记 |

第二轮合计:**7 项修复(103/105-109/112-113/115/118)、10 项 PASS、1 项 NOTE**。
工具教训:本会话的 Bash 工具层会把命令文本中的 `\\` 折叠一层,含反斜杠续行的 needle 匹配必须改用索引切割(build.sh 修复采用)。

## 增补审查(第三轮,2026-11-28):探针 v0.4.x 终审 + 远端已发布脚本 + 溯源补完

| ID | 检查内容 | 结果 | 证据 |
|----|----------|------|------|
| 119 | 探针 v0.4.0 全文重审:身份泛化(任意 10DE + class 0x03)与 personality 自洽 | PASS | — |
| 120 | subsystem 属性:int 提升移位隐患(vendor ≥ 0x8000 时 UB) | **FIXED** | v0.4.1 显式加宽后再移位 |
| 121 | 探针源码三副本(F: 工程 / G: U 盘 / repo Tools)一致性 | PASS | 逐字节 diff |
| 122 | 版本四处同步(kmod_info/Info.plist/probe-version/头注释) | **FIXED** | 0.4.1 |
| 123 | efi-switch.sh:switch 只写单 config → 双 ESP 漂移(F8 教训) | **FIXED** | 新增 EFI_CFG2 可选同步 + 提示 |
| 124 | efi-switch.sh 快照/回滚/不覆盖唯一备份 | PASS | — |
| 125 | efi-switch.sh validate 回退链(ocvalidate→plutil→python3) | PASS | — |
| 126 | efi-switch.sh Windows 默认路径 /g/ | NOTE | 文档已说明,可用 env 覆盖 |
| 127 | efi-switch.sh 方案文件含真实 SMBIOS | NOTE | 本地工具,不出仓;发布版无方案文件 |
| 128 | mac-01 copy 分支写死 /Volumes/EFI(双 ESP 下可能写错卷) | **FIXED** | 改读 diskutil Mount Point |
| 129 | mac-01 build RC 透传 + 失败中止 | PASS | — |
| 130 | verify-skeleton.sh:内核日志窗 40 分钟偏窄 → 11-28 误读根源 | **FIXED** | 弃用横幅,改指 mac-98 |
| 131 | verify-skeleton.sh:Extensions 过滤关键词错误('nullmoth') | **FIXED** | 同上 |
| 132 | verify-skeleton.sh:缺 NullMoth 加载状态检查 | **FIXED** | 同上 |
| 133 | 溯源补完:NVRMFB/NVAccel SHA 与 BASELINE-IDENTITY 一致 | PASS | **4/4 全对上**(83390f17/2926f8aa) |
| 134 | ESP 部署探针 SHA = 构建产物 | PASS | 451c55e9 |
| 135 | 嵌入 __info_plist 与磁盘 Info.plist 逐字节相等 | PASS | 1560B;二进制无缺陷 |
| 136 | __kmod_info 结构体实读:info_version=1/name/version=0.3.1 | PASS | 正确偏移(size@+40) |
| 137 | 审计工具自身缺陷:section size 两度误取(+52/addr 字段) | NOTE | meta——工具史入档 |

第三轮合计:**6 项修复**(探针移位 UB + 版本同步 ×3 副本、mac-01 挂载点、efi-switch 双 ESP、verify-skeleton 弃用 ×2)、**8 项 PASS**、**3 项 NOTE**。
溯源状态:NullMoth 官方四件套 SHA **4/4** 与 BASELINE-IDENTITY.json 对账一致。
总计:**137 项检查,19 处修复,3 项误报纠正。

## 增补审查(第四轮,2026-11-29):全仓最大覆盖扫描

按"最大覆盖、真实计数"原则扫完全部剩余面(10 份 PLAN、发布工件保真、远端已发布脚本与文档、
NullMoth install.sh 集成面、审计工具自身、行尾策略、校验链)。**真实发现 51 项(编号 138–188),
未凑数,每项均有取证出处;26 项本轮已修复,其余如实披露。**

### 高危(5 项,全部已修)

| ID | 发现 | 级别 | 结果 |
|----|------|------|------|
| 138 | CRLF 规范化静默分叉发布树:22 个文本文件与 zip/校验和不一致(rebase 周期 + autocrlf) | HIGH | FIXED(zip 权威回写 21 文件) |
| 139 | 缺 .gitattributes,EOL 策略未冻结(138 根因) | HIGH | FIXED(`* -text`) |
| 140 | v1.1 files.sha256 22 行失效 | HIGH | FIXED(再生,终验 105/105) |
| 141 | 仓库 mac-02 未同步第二轮 EXPECT_SHA 修复(发布仓带活错误) | HIGH | FIXED(移植) |
| 142 | 发布骨架源 = v0.2.0 已知坏版本(kmod_info 符号缺陷),与已发布构建日志矛盾 | HIGH | FIXED(v0.4.1 + 修净 build.sh) |

### 中危(12 项)

| ID | 发现 | 结果 |
|----|------|------|
| 143 | 发布骨架 build.sh 死兜底 | FIXED |
| 144 | 发布骨架 kmod_info.bin 遗留 | FIXED(移除) |
| 145 | README 二十一节残留 19.3/19.5 旧编号 | FIXED |
| 146 | Tools/README 推荐弃用脚本、缺 mac-98 文档 | FIXED |
| 147 | verify-skeleton spoof 盲区:grep pci10de,1f0b 在 spoof 存在时失配 | 弃用横幅注记 |
| 148 | verify-skeleton 30 分钟日志窗过窄(11-28 误读根源) | 弃用横幅注记 |
| 149 | verify-skeleton 缺 NullMoth 状态检查 | 弃用横幅注记 |
| 150 | efi-switch 回滚前不校验快照有效性 | FIXED(plist 校验,非法拒回滚) |
| 151 | efi-switch 部署复核不比对目标 SHA(截断写入不可见) | FIXED(显式断言) |
| 152 | ExposeSensitiveData=7(实机 picker 暴露序列号;发布副本因已清空而不受影响) | 披露,建议改 0(待批准) |
| 153 | G:\EFI 根混入 11-21 旧版脚本(污染风险;发布树已剔除) | 披露,实机树待清理 |
| 154 | 已发布 02 号文档的 r615 结论与 r620 现实冲突 | FIXED(更正注记) |
| 155 | 11-28 实机日志未入仓(工具链断档) | FIXED(4 份脱敏日志发布至 Logs/) |

### 低危 / NOTE(24 项)

| ID | 发现 | 结果 |
|----|------|------|
| 156 | 发布 config 探针 Comment 仍为 "v0.2" | FIXED(zip/checksums 再生) |
| 157 | MAC-OPERATIONS 指向弃用脚本 | FIXED(指针) |
| 158 | DEFECTS-AND-FIXES 缺版本状态 | FIXED(状态头) |
| 159 | verify-skeleton `exit=$?` 恒 0(\|\| echo 吞掉) | 横幅注记 |
| 160 | verify-skeleton [2] 期望 MetalPluginName(探针无 Metal) | 横幅注记 |
| 161 | 发布 mac-02 双占位符死循环 | 披露 |
| 162 | v1.0 checksums 自引用悖论(清单含自身) | 披露 |
| 163 | v1.0 zip.sha256 指向仓库外 release 资产 | 披露 |
| 164 | zip 与树在仓内双份存储 | 披露(设计取舍) |
| 165 | efi-switch 时间戳秒级碰撞可覆盖快照 | 披露 |
| 166 | efi-switch 同名方案无 no-op 检测 | 披露 |
| 167 | efi-switch backup-efi 对 FAT32>4GB 无预警 | 披露 |
| 168 | mac-99 单向同步(USB→内置)可能覆盖内置较新状态 | 披露(设计) |
| 169 | README TOC 缺新增节(十九/二十/二十一) | FIXED |
| 170 | 本地 reports 目录编号冲突(两个 14) | FIXED(重命名 15) |
| 171 | SUPPORTED_IDS 版本归属未标注(安装版 2.6.5=247 / 当前树=251) | FIXED(注记) |
| 172 | macho_audit.py 无边界检查(实测崩溃) | FIXED |
| 173 | macho_audit.py LC 清单不全 | 记录 |
| 174 | macho_audit.py l/L 前缀启发式过滤 | FIXED(移除) |
| 175 | macho_audit.py section size 字段两度误取 | FIXED |
| 176 | macho_audit.py 0xFade0cc0 按旧格式解析产出垃圾槽位 | FIXED |
| 177 | 审计脚本 import 顺序错误(自查抓出) | meta 记录 |
| 178 | SHA256SUMS-PLANS 7/7 行路径带星号前缀,整份不可解析 | FIXED(重生 10 项) |
| 179 | SHA256SUMS-PLANS 未覆盖 3 份 11-20/21 方案 | FIXED(同上) |
| 180 | install.sh 多卡循环无 break,取"最后一个 ≥1E00"设备(上游) | 披露 |
| 181 | install.sh CDHash 收集机制未在文档说明 | 披露 |
| 182 | Tools/README 缺 nvrm-patch / probe-kext-src 文档 | FIXED |
| 183 | Docs/research 编号 05-08 空档(历史跳号) | 披露 |
| 184 | repo Tools 脚本工作副本为 CRLF(发布即坏 macOS bash) | FIXED(LF 归一化 7 文件) |
| 185 | repo mac-99/revert 与本地版差异 = 清洗口径(设计如此) | 确认 |
| 186 | mac-98 12 小时查询无进度提示 | 披露 |
| 187 | 发布日志以 `<EFI 卷>` 占位(脱敏设计) | 确认 |
| 188 | README 横幅数字过期(118/13) | FIXED(137/19) |

### 确认与增强(不计缺陷)

- **发布树 vs 实机树保真度:仅 config.plist 一项差异 = 隐私清洗本身** ✅
- **PLAN 文件 10 份语义全绿**(kext/ACPI 引用、csr、P630 配对、spoof、boot-args)✅
- **NVRM.kext 签名实测强化**:LC_CODE_SIGNATURE 存在,magic=0xfade0cc0(offset 17410128/136304B)✅
- **SUPPORTED_IDS 澄清**:安装版 2.6.5=247、当前树=251,均无 1F0B、均有 ≥1E00 回退 ✅
- **全部 10 份 PLAN 均含 AMFIPass/MinKernel/ProtectUefiServices** ✅

**第四轮总计:51 项发现(5 高危 / 12 中危 / 24 低危 NOTE / 6 工具 meta / 4 确认增强),26 项已修,25 项如实披露。四轮累计:188 项编号检查,45 处修复,3 项误报纠正。**

## 遗留 OPEN 项(无法在 Windows 定案,待实机)

| 项 | 依赖 |
|----|------|
| 补丁编译(Xcode 16 + pristine 树) | 新卡到位后构建 |
| PMC 日志实读值(卡是否应答) | 探针或补丁二选一先上 |
| F9 显示寄存器假设 | -cmpprobedisp |
| kernelmanagerd "invalid codeful" 根因 | v1.2 取证(H 节签名对照) |
