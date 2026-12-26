# EFI v3.55Beta — 实验性视频输出解锁（未完成）+ 原 Gen3 解锁

> **【重要声明】**
> 本版本（`v3.55Beta`）包含的 EFI 与配套软件 `40hxGen3 v0.15Beta` **均供技术人员二次完善或修改使用，不建议普通用户使用**。

## 1. 新增功能与当前完成度
- **新增功能：解锁视频输出**（40HX J1 DP / J5 DVI-D 显示输出解锁的实验性入口 `40HXDISP.EFI`）。
- **当前状态：暂时未完成（Beta / 实验性）**。它只完成了 PDISP 前端熔丝/时钟部分初始化，**尚未打通完整显示输出链路**（TMDS 输出级 / Head 输出使能 / VBIOS DCB 表与 GSP 显示栈未闭环），插 DP 或 DVI **不保证有点亮画面**。

## 2. Metal 与 GSP 的关键约束（必读）
- **关闭 GSP 后无法启用 Metal**：40HX 在 macOS 上的 Metal 3D 加速依赖 GSP（RM 在 macOS 下强制 `request_firmware=TRUE` 且不允许回退 monolithic RM）。
- 参考 Windows/Linux 的“关闭 GSP + 软件 VBIOS 覆盖”路线在 macOS 下会导致 **40HX 的 Metal 不可用**；在 GSP 开启状态下强行干预显示初始化，实测也可能引起 40HX Metal 加速异常或稳定性下降。
- 因此**不要期望视频输出解锁与正常的 40HX Metal 3D 加速同时工作**。

## 3. 两种使用场景怎么选（OpenCore 菜单）
| 场景 | 开机时在 OpenCore 菜单选择 | 对应文件与参数 | 说明 |
|---|---|---|---|
| **不想跑视频输出**（日常、玩游戏/3D/烤机） | **`CMP40HX Gen3 Unlock (EFI)`** | `40HXUNLK.EFI`（Gen3 解锁版） | 保持原有 Gen3 链路解锁，正常启用 **Metal 加速**；**不要**在同一上电周期里紧接着再点显示解锁 EFI |
| **测试视频输出解锁**（技术人员） | 显示解锁测试入口（本仓库示例名为 `CMP40HX Display Unlock Test (EFI)`） | `40HXDISP.EFI`，Arguments：`--return-to-bootloader --experimental-display` | 跑完自动退回 OpenCore 菜单，随后**直接进 macOS**，中途不要再点任何其他 40HX 解锁 EFI |

## 4. OpenCore 挂载与配置方法
1. 将本目录 `OC/Tools/` 下的两个 `.EFI` 文件复制到你 EFI 分区的 `EFI/OC/Tools/` 目录（若已存在原版 `40HXUNLK.EFI`，确认无误后可不覆盖原文件）。
2. 原 `CMP40HX Gen3 Unlock (EFI)` 条目保持指向 `40HXUNLK.EFI` 不变。
3. 在 `config.plist` 的 `Misc → Tools` 数组中新增一项（参考随附的 `oc-tool-entry-40HXDISP.plist`）：
   - `Name`: `CMP40HX Display Unlock Test (EFI)`
   - `Path`: `40HXDISP.EFI`
   - `Arguments`: `--return-to-bootloader --experimental-display`
   - `RealPath`: `true`，`Auxiliary`: `false`，`Enabled`: `true`
4. 用 `ocvalidate` 校验 `config.plist` 无错误。

## 5. 测试与二次开发前必须知道的条件和已知 Bug
- **硬门禁**：目标卡须为 PCI ID `10DE:1F0B`、Subsystem ID `1043:8804`（ASUS CG161P），且系统中该 ID 显卡数量 `targets == 1`，否则会被**静默降级为 `Standard` 模式跳过显示初始化**（最后仍可能打印 `RESULT Ok(())`！判断是否真的跑了显示解锁必须看日志开头的 `CMPUNLOCKER-DISPLAY: ... profile=AsusDisplay` 行）。
- BIOS 若未给显卡预分配 BAR0（`BarError::Zero`）或 BAR0 位于 4GB 以上（`Above4G`），工具会拒绝运行；开启 Intel VT-d / IOMMU / Pre-Boot DMA Protection 可能报 `IOMMU_ERROR` 中止。
- 每次测试必须**完全关机冷启动**，且**同一上电周期不要连续运行多个解锁 EFI**（易触发 `NOT_READY`）。
- **不要盲信日志成功标志**：`J5 ready=true`（只读配置字未读引脚电平）、`AUX probed=true`（发事务前就置位）和 `FUSE_DISPLAY_V2 READY` 都可能是假阳性。判断 AUX 是否真通的硬指标是 `stat_post` 同时满足 bit28 Sink=1、bit8 超时=0 且 `dpcd` 非全 0。
- 完整源码级与二进制级 Bug 清单、跨环境失败点以及二次修改建议，见仓库文档：[`Docs/40HX-DISPLAY-EFI-AUDIT.md`](../Docs/40HX-DISPLAY-EFI-AUDIT.md)。

## 6. 文件校验（SHA-256）
- `40HXUNLK.EFI`（原 Gen3 解锁 EFI）：`43fd27228f94fc9df801730d9c917971c0555f442c88df6aa86025c09695c89f`
- `40HXDISP.EFI`（实验显示解锁 EFI，来自 Cyridd/cmpunlocker v3.2.0 `40HXUNLK.EFI` 原文件）：`f2fb02a6e8f8683e5709b4c92725b58cfda77d0dbf41825b89f59fe0c2e31c2f`

## 7. 署名与许可
- 显示解锁 EFI 二进制来自第三方项目 [Cyridd/cmpunlocker](https://github.com/Cyridd/cmpunlocker)（Release v3.2.0，MIT License），其研究参考了 [cat3399/cmp40hx-display-unlock](https://github.com/cat3399/cmp40hx-display-unlock)。感谢原作者的工作。
- 本目录内由本项目编写的说明文档与配置片段遵循仓库根目录 `LICENSE`（CMP40HX-NCAL-1.0）。
