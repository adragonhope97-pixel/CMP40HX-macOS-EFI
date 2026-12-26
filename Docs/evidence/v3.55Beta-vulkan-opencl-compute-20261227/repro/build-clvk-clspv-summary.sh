#!/bin/bash
# 复现构建要点（在已准备好 opencl-vk/conda-llvm23 与 libclc-bc 的前提下执行）：
# 依赖目录准备步骤见 ../README.md §3.1（conda 包清单与 libclc llvm-ar 修正）。
set -e
BASE="$(cd "$(dirname "$0")/.." && pwd)"   # 放入 opencl-vk/ 下执行时请按实际路径调整
P="$BASE/conda-llvm23"
export PATH="/Users/macos_dragon/.local/bin:$P/bin:$PATH"
export DYLD_LIBRARY_PATH="$P/lib"
cmake -G Ninja -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_COMPILER="$P/bin/clang-23" -DCMAKE_CXX_COMPILER="$P/bin/clang++-23" \
  -DCMAKE_CXX_FLAGS="-std=c++17" \
  -DCMAKE_EXE_LINKER_FLAGS="-Wl,-rpath,$P/lib -L$P/lib" \
  -DCMAKE_SHARED_LINKER_FLAGS="-Wl,-rpath,$P/lib -L$P/lib" \
  -DCMAKE_PREFIX_PATH="$P" -Dzstd_INCLUDE_DIR="$P/include" -Dzstd_LIBRARY="$P/lib/libzstd.dylib" \
  -DCLVK_COMPILER_AVAILABLE=ON -DCLVK_CLSPV_ONLINE_COMPILER=OFF -DCLVK_ENABLE_SPIRV_IL=OFF \
  -DEXTERNAL_LLVM=1 -DCLSPV_LLVM_SOURCE_DIR="$P" -DCLSPV_CLANG_SOURCE_DIR="$P" -DCLSPV_LLVM_BINARY_DIR="$P" \
  -DCLSPV_EXTERNAL_LIBCLC_DIR="$BASE/libclc-bc" \
  -DSPIRV_HEADERS_SOURCE_DIR="$BASE/clvk/external/SPIRV-Headers" -DSPIRV_TOOLS_SOURCE_DIR="$BASE/clvk/external/SPIRV-Tools" \
  -DCLSPV_BUILD_TESTS=OFF -DCLSPV_BUILD_SPIRV_DIS=OFF \
  -DCLVK_VULKAN_IMPLEMENTATION=custom -DVulkan_INCLUDE_DIRS="$BASE/vulkan-headers/include" \
  -DVulkan_LIBRARIES="/Library/GPUBundles/nvmtl/libvulkan.1.4.362.dylib" \
  -DCLVK_BUILD_TESTS=OFF \
  -S "$BASE/clvk" -B "$BASE/clvk-build"
cmake --build "$BASE/clvk-build" --target OpenCL clspv -j 8
