# L6 — Metal 计算组件（AuxKC + 3.1 用户态）

本目录是 CMP 40HX 在 macOS 26.7.2 上启用 Metal 的**辅助栈**。它不放进 ESP：`NVAccel` / `NVRMFB` / `NVRMAGDC` 继承 Apple 图形类，OpenCore prelink 注入无法补 vtable（`OCAK: Vtable patching failed`），因此按 NullMoth 官方机制编进 **AuxKC**。

## 目录

| 路径 | 内容 | 来源 / SHA-256 |
|---|---|---|
| `Kexts/NVAccel.kext` | `com.cmp40hx.NVAccel 0.1`（Metal 加速器 / `MetalPluginName` / `IOAccelRevision=2`） | 上游 `87e524ab` + NullMoth 3.1 的 `nvidia-modeset` 源码，用 clang 21 重编（`__DATA,__kmod_info` 显式段、无 CET thunk）；二进制 `36e4457c…` |
| `Kexts/NVRMFB.kext` | `com.cmp40hx.NVRMFB 0.1`（framebuffer personalities） | 同上；二进制 `848de9d2…` |
| `Kexts/NVRMAGDC.kext` | `com.cmp40hx.NVRMAGDC 0.1`（AGDC loader） | 同上；二进制 `60504ca4…` |
| `install-l6-auxkc.command` | 一键 `install` / `rollback` / `status` | 本仓库 `Tools/` 同一脚本 |

`GPUBundles/`（`NVMTLDriver.bundle` + `nvmtl` + `nvmtl-allow.txt`，约 177 MB）是 NullMoth 3.1 官方包的 Metal 用户态，**不随 EFI zip 分发**（体积与第三方归属）：
- 从 Release 资产 `CMP40HX-L6-GPUBundles-3.1.tar.gz` 解压到本目录，得到 `L6/GPUBundles/…`；或
- 从官方 NullMoth 3.1 包复制 `pkgroot/Library/GPUBundles/{NVMTLDriver.bundle,nvmtl,nvmtl-allow.txt}` 到本目录。

## 前置条件（v3.0 EFI 已内置）

1. ESP `OC/config.plist` 的 `boot-args` 含 `nvaccel=1 nvfb=1`。
2. `NVRM.kext`（`com.cmp40hx.nvrm7`，SHA `e2c7a02f…`）由 OpenCore 注入，`Kernel>Add` 10 项。
3. 首次启动时 `NVRAM->Add` 写入 `csr-active-config = 0x0A43` 并在 `NVRAM->Delete` 中先删旧值（否则 OC 会 `ignored, exists`）。
4. 系统卷 EFI 分区已挂载到 ESP 并已用该 config 启动过一次（`csrutil status` 显示 `Custom Configuration`）。

## 安装

```bash
# 把 CMP40HX-L6-GPUBundles-3.1.tar.gz 解压到本目录（生成 GPUBundles/）
cd /path/to/EFI-v3.0-METAL-VERIFIED/L6
sudo bash install-l6-auxkc.command install
```

脚本动作：
1. 备份当前 AuxKC、`/Library/GPUBundles` 旧用户态、`/Library/Extensions` 的 `NVAccel/NVRMFB/NVRMAGDC/NVRM.kext` 到 `/Library/NullMoth/l6-backup-<时间戳>/`。
2. 把三件套复制到 `/Library/NullMoth/l6-aux-repo/` 与 `/Library/Extensions/`；若 `/Library/Extensions/NVRM.kext` 仍是旧 `com.nullmoth.NVRM`（2.6.5），移到备份目录（否则它会进 AuxKC 并与 `com.cmp40hx.nvrm7` 抢 PCI 设备）。
3. 把 3.1 用户态装到 `/Library/GPUBundles/`（`aircache`/`spvcache` 归 `_windowserver`）。
4. `kmutil create -n aux --volume-root / --allow-missing-kdk --kernel /System/Library/Kernels/kernel -B BootKernelExtensions.kc -S SystemKernelExtensions.kc --repository /Library/Extensions -A /tmp/l6-aux-<ts>.kc -z`。
5. 校验新 AuxKC：含 `com.cmp40hx.{NVAccel,NVRMFB,NVRMAGDC}`、无 `com.nullmoth.*`，再覆盖 `/Library/KernelCollections/AuxiliaryKernelExtensions.kc`。

## 验证

```bash
kmutil showloaded | grep -iE 'cmp40hx|NVAccel'
ioreg -r -c NVAccel -l -w0 | grep -E 'MetalPluginName|IOAccelRevision|NVAccelEnabledFrom'
```

- `NVAccel` 变为 `registered, matched, active`、`MetalPluginName = ../../../Library/GPUBundles/NVMTLDriver`、`IOAccelRevision = 2`。
- CMP 40HX 为 headless 卡（无物理显示），NVAccel 初始会暂扣 `MetalPluginName`；源码逻辑在确认「本卡连接器无显示 + 其他 GPU 已显示桌面」后（约数秒起）或最晚 `60 + settle(100)s` 回填，之后 Metal 才枚举出设备。耐心等约 1–3 分钟。
- 七层审计：`L6 Metal/Vulkan/OpenCL : PASS（Metal 枚举到 CMP 40HX）`。
- 真实计算验证：`swift Tools/CMP40HX-metal-compute-test.swift`（运行时编译 kernel、dispatch 1024 线程、回读 1024/1024 匹配）。

## 回滚

```bash
cd /path/to/EFI-v3.0-METAL-VERIFIED/L6
sudo bash install-l6-auxkc.command rollback
```

回滚恢复最近一次备份的 AuxKC、`/Library/GPUBundles` 与 `/Library/Extensions` 内容并删除 staging repo；重启后回到安装前状态（v3.0 EFI 仍是 L4/L5 PASS、无 L6）。
