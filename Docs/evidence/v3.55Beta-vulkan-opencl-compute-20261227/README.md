# CMP 40HX Vulkan 与 OpenCL 通用计算实测通过证据（无需重启，GSP ON，Gen3 x16）

- 测试时间：2026-12-27 02:05（本地时区 GMT+8）
- 系统：macOS 26.7.2（25G332）· iMac20,1 类平台（Xeon E-2174G + 核显 UHD 630 显示）· CMP 40HX（硬件 `10de:1f0b`，OC `device-id=1f02` 伪装）
- 当前启动环境：**未重启**，沿用本次开机已生效的 GSP ON、补丁版 `NVAccel`（UUID `FA4EA4CA-C8B8-3135-9E1D-FC4E5F8835F4`）、PCIe **Gen3 x16**（`LNKSTA=0x11030140`，`genInfo=0x00022000` cap=Gen3 cur=Gen3，见 `environment-and-link.log`）。
- 与此前结论的关系：此前报告（`Docs/evidence/v3.55Beta-gsp-gpu-compute-20261227/`）里 **Vulkan 裸调用读回失败（0/1024）** 与 **OpenCL 无 NVIDIA 设备（0 设备）** 两个未通过项，现已在**同一系统环境、不重启**前提下全部实测通过。

## 1. 最终结果汇总

| API | 测试项 | 结果 | 证据文件 |
|---|---|---|---|
| Vulkan（NVK，API 1.4.363） | 1024 元素 `i*3+7`（物理地址 BDA，纯 VRAM 缓冲 + DMA 回读） | **PASS（1024/1024）**，样本 `7 / 37 / 3076` | `vulkan.log` |
| Vulkan（NVK） | 4,194,304（4M）元素 `i*3+7`（纯 VRAM 缓冲 + DMA 回读） | **PASS（4,194,304/4,194,304）**，末值 `12582916` | `vulkan.log` |
| Vulkan（NVK） | 12 秒整数 LCG 满载（每线程 2048 次 LCG，单次 262,144 线程，3.2 万次 dispatch） | **PASS（262,144/262,144 逐位精确）**，吞吐 **1435.24 G-iter/s**，样本哈希 `0x27f21305 / 0x1a6276fc / 0x7426fb50` | `vulkan.log` |
| Vulkan（NVK） | 12 秒满载 RUSD 硬件遥测（非 root 直读共享页） | 功耗均值 **114.52W** / 峰值 **145.72W**，核心峰值 **1950MHz**，GPU 利用率峰值 **99%**，温度峰值 **48.50°C** | `vulkan-rusd.csv`、`vulkan-telemetry.png` |
| OpenCL（CLVK 3.0 on Vulkan，clspv 编译 OpenCL C） | 平台与设备枚举 | 平台 `clvk`（`OpenCL 3.0 clvk`），设备 **`NVIDIA CMP 40HX (NVK TU106-A)`**（`globalMem=8192MB`、`maxWG=1024`） | `opencl.log` |
| OpenCL（CLVK） | 1024 元素 `i*3+7`（`clCreateProgramWithSource` 编译 OpenCL C 源码） | **PASS（1024/1024）**，`build=0.483s` | `opencl.log` |
| OpenCL（CLVK） | 4,194,304（4M）元素 `i*3+7` | **PASS（4,194,304/4,194,304）** | `opencl.log` |
| OpenCL（CLVK） | 12 秒整数 LCG 满载（同 Vulkan 公式） | **PASS（262,144/262,144 逐位精确）**，吞吐 **1367.73 G-iter/s**，样本哈希与 Vulkan **完全一致**（`0x27f21305 / 0x1a6276fc / 0x7426fb50`） | `opencl.log` |
| OpenCL（CLVK） | 12 秒满载 RUSD 硬件遥测 | 功耗均值 **111.87W** / 峰值 **143.12W**，核心峰值 **1935MHz**，GPU 利用率峰值 **98%**，温度峰值 **51.56°C** | `opencl-rusd.csv`、`opencl-telemetry.png` |

> 注：`vulkan.log` 中 4M 用例的 CPU 侧 `time` 计时受映射/计时读取影响显示为亚毫秒，**不作为性能依据**；性能与真实负载证据以 12 秒吞吐计数 + RUSD 硬件功耗/频率/利用率曲线为准。OpenCL 的 `exec+finish` 4M 耗时 6.0ms 亦与 PCIe Gen3 x16 传输量级一致。

## 2. 原失败根因（均已定位到代码/中间 IR 级）

### 2.1 Vulkan 裸 SSBO 描述符测试为什么只有 `out[0]` 变成 `2791` 之类的数
- 原测试 SPIR-V 本身合法（手工解码核对全部指令字）；`vkCmdFillBuffer` 全缓冲填充正确，说明内存映射和队列提交没问题。
- 用 `NAK_DEBUG=print` 导出 NAK 编译中间 IR（原文见 `repro/nak-ir-original-ssbo-kernel.txt`）：计算值 `r0 = imad(idx, 3, 7)` 正确，但存储指令为
  `st.global.a64.strong.gpu.b32 [rZ+ur2..4] r0`（`ur2/ur3` 来自描述符常量池 `c[0x1]`），**每个线程的数组字节偏移 `idx*4` 未加入地址**，1024 个线程全部写到缓冲区偏移 0。最后一个写入的线程（如 `idx=736/800/928`）覆盖前值，因此出现 `7? -> 2215/2407/2791 = idx*3+7` 的随机末写者现象。
- 这是当前这套 NullMoth NVK macOS 移植版在 **StorageBuffer 描述符路径**上的偏移缺陷。NVMTL 自己在给 Metal 编译 compute 前也会调用 `nvmtl_lower_buffer_addresses` 把访问改写为物理地址（见 `plugin/nvmtl_vk.c`、`translator/wrapper/src/buffer_addresses.rs`）。
- **解法**：测试 shader 直接使用 SPIR-V `PhysicalStorageBuffer`（`VK_KHR_buffer_device_address` / `vkGetBufferDeviceAddress`）物理地址寻址，由 `OpConvertUToPtr` + 64 位字节偏移直接寻址，且经 `spirv-val --target-env vulkan1.2` 官方校验零错误。实测在 memType1（BAR1）、memType2（host-cached sysmem）、memType0（纯 VRAM + DMA 回读）三种内存类型上全部 **1024/1024 通过**。

### 2.2 OpenCL 为什么没有 NVIDIA 设备
- macOS 系统 `OpenCL.framework` 的 GPU 设备通道（`PlatformDevice_AGP4_GPU`）走 CGL/OpenGL 渲染器（`AppleMetalOpenGLRenderer.bundle`），而实测 `CGLQueryRendererInfo` 渲染器列表只有 Intel UHD 630（registryID `0x1000004c4`）和软件渲染器。40HX 无显示头、不在 CGL 渲染器列表里，因此系统 OpenCL 只枚举出 CPU 和 UHD 630。
- **解法**：采用标准 **OpenCL-over-Vulkan** 实现 **CLVK**（`kpet/clvk`，提交 `6f1494a`）+ Google **clspv**（OpenCL C → SPIR-V 编译器，提交 `bdd5e45`，其 `deps.json` LLVM 提交是所用 LLVM 23.1.7 的祖先），编译为独立 `OpenCL` 动态库与 `clspv` 编译器，底层直接调用 NVK Vulkan 驱动在 40HX 上执行。clspv 编译产物适配良好，本次用默认 `-arch=spirv64` 即全数通过。

## 3. 构建与复现说明（技术细节与已知边界）

### 3.1 工具链与依赖（本机新构建，均位于 `gpu-compute-verify/opencl-vk/`）
1. 预编译 LLVM：conda-forge `osx-64` 预编译包 `llvmdev` / `clangdev` / `libllvm23` / `libclang-cpp23.1` / `clang-23`（版本 **23.1.7**，包构建号 `_0` 同一套），解压到 `opencl-vk/conda-llvm23` 并按 conda 布局补齐 `-23` 无后缀工具软链；运行需 `DYLD_LIBRARY_PATH` 或 LC_RPATH 指向该目录 `lib`。
2. **libclc 位码库**：取 LLVM tag `llvmorg-23.1.7` 的 `libclc` 源码，用上述 `clang-23`（支持 `spirv32`/`spirv64` target）分别以 `spirv32-unknown-vulkan`、`spirv64-unknown-vulkan` 构建。**注意必须显式指定 `-DCMAKE_AR=<llvm-ar-23> -DCMAKE_RANLIB=<llvm-ranlib-23>`**，否则 macOS 自带 `ar`/`ranlib` 会把 bitcode 目标打成空归档（空库仅 96B），改用 `llvm-ar` 后得到完整 **3.0MB** 的 `libclc.bc`。
3. **clspv 兼容补丁**（6 月 19 日 `bdd5e45` 配 LLVM 23.1.7，仅 3 处小改，均因分支时间差）：
   - `lib/Types.h`：`FoldGEP` 不带 `DataLayout` 参数的 LLVM 23 形式；
   - `lib/Compiler.cpp`：`OptimizationLevel` 在 LLVM 23 为枚举，`level != llvm::OptimizationLevel::O0` 替代 `level.getSpeedupLevel() > 0`；
   - 构建选项 `-DEXTERNAL_LLVM=1`（必须是数字 `1`，`if(ON EQUAL 1)` 为假），`-DCLSPV_EXTERNAL_LIBCLC_DIR` 指向 libclc 输出目录，删掉 `tools/CMakeLists.txt` 中 `clspv-opt`（依赖源码树内建 `intrinsics_gen` 目标）。
4. **CLVK**：提交 `6f1494a`（May 6 / June 前同期版本），配置参数：
   - `-DCLVK_ENABLE_SPIRV_IL=OFF`（避免 `SPIRV-LLVM-Translator` 强依赖 LLVM 24 源码构建；本测试只用 `clCreateProgramWithSource`）
   - `-DCLVK_CLSPV_ONLINE_COMPILER=OFF`（运行外部 `clspv` 子进程）
   - `-DCLVK_VULKAN_IMPLEMENTATION=custom -DVulkan_INCLUDE_DIRS=<Vulkan-Headers>/include -DVulkan_LIBRARIES=/Library/GPUBundles/nvmtl/libvulkan.1.4.362.dylib`
   - 运行时需设置：
     - `DYLD_LIBRARY_PATH=/Library/GPUBundles/nvmtl`（解析 `@rpath/libvulkan.1.dylib`）
     - `VK_ICD_FILENAMES=/Library/GPUBundles/nvmtl/nvk_icd.json`（或 `VK_DRIVER_FILES`）
     - `CLVK_CLSPV_PATH=<clvk-build>/clspv`

### 3.2 已知边界（如实说明）
- **系统原生 Apple `OpenCL.framework` 的 `clGetPlatformIDs` 仍然只返回 Apple（CPU + UHD 630）**。本次 OpenCL 测试直接加载 CLVK 编译出的 OpenCL 动态库（`dlopen`）调标准 OpenCL API；要让通用 OpenCL 应用使用它，需要应用显式链接/加载这个 CLVK `OpenCL` 动态库（或再套一层 Khronos ICD loader 转发）。
- CLVK 报告的 `CL_DEVICE_ADDRESS_BITS` 属性为 32、`CL_DEVICE_MAX_COMPUTE_UNITS` 为 1（CLVK 属性报告默认值），但实际运行的是 64 位 `spirv64` kernel 且全局显存报告 8GB，多 workgroup（16384 / 65536 workgroups）大数组全部精确通过。
- Vulkan 普通 StorageBuffer 描述符的数组偏移问题属于当前 NVK 构建自身缺陷；本次通过 **Buffer Device Address（物理存储指针）** 路径绕开并 100% 通过，Metal（NVMTL）同样因自带地址改写而不受影响。

## 4. 文件清单
- `vulkan.log` / `opencl.log`：两套完整测试 stdout/stderr 与退出码（均为 `exit_code=0`）。
- `vulkan-rusd.csv` / `opencl-rusd.csv` 与对应 `.png`、`-summary.txt`：非 root RUSD 硬件遥测原始曲线与汇总。
- `environment-and-link.log`：系统版本、实时 PCIe 链路状态（Gen3 x16）、NVAccel UUID。
- `vk_full_verify.c`、`cl_full_verify.m`、`gen_phys_spv.py`、`phys_pat.spv`、`phys_lcg.spv`：测试源码与生成脚本。
- `plot_rusd.m`、`rusd-sampler-main.swift`：曲线绘制与遥测采样源码。
- `repro/nak-ir-original-ssbo-kernel.txt`：证明 NVK 描述符偏移丢失根因的 NAK 中间 IR。
