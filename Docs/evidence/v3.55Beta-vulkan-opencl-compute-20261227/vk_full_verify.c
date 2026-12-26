#include "vulkan/vulkan_core.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <time.h>
#include <sys/time.h>

static double now_s(void) { struct timeval tv; gettimeofday(&tv, NULL); return tv.tv_sec + tv.tv_usec/1e6; }

static uint32_t find_mt(VkPhysicalDevice pd, uint32_t bits, VkMemoryPropertyFlags flags) {
    VkPhysicalDeviceMemoryProperties mp; vkGetPhysicalDeviceMemoryProperties(pd, &mp);
    for (uint32_t i = 0; i < mp.memoryTypeCount; i++)
        if ((bits & (1u << i)) && (mp.memoryTypes[i].propertyFlags & flags) == flags) return i;
    return UINT32_MAX;
}

static uint32_t ref_lcg(uint32_t idx) {
    uint32_t a = idx * 747796405u + 2891336453u;
    for (uint32_t k = 0; k < 2048u; k++) a = a * 1664525u + 1013904223u;
    return a;
}

static VkDevice dev; static VkPhysicalDevice pd; static VkQueue q; static VkCommandBuffer cb; static VkCommandBufferBeginInfo begin;
static uint32_t dev_mt, host_mt;

static void make_buf(uint32_t count, uint32_t flags_prop, VkBuffer *b, VkDeviceMemory *m, uint64_t *va, uint32_t *mt_out) {
    VkBufferCreateInfo bci = { .sType = VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO, .size = count * 4,
        .usage = VK_BUFFER_USAGE_STORAGE_BUFFER_BIT | VK_BUFFER_USAGE_TRANSFER_DST_BIT | VK_BUFFER_USAGE_TRANSFER_SRC_BIT | VK_BUFFER_USAGE_SHADER_DEVICE_ADDRESS_BIT };
    vkCreateBuffer(dev, &bci, NULL, b);
    VkMemoryRequirements mr; vkGetBufferMemoryRequirements(dev, *b, &mr);
    uint32_t mt = find_mt(pd, mr.memoryTypeBits, flags_prop);
    VkMemoryAllocateFlagsInfo mafi = { .sType = VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_FLAGS_INFO, .flags = VK_MEMORY_ALLOCATE_DEVICE_ADDRESS_BIT };
    VkMemoryAllocateInfo mai = { .sType = VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, .pNext = &mafi, .allocationSize = mr.size, .memoryTypeIndex = mt };
    VkResult r = vkAllocateMemory(dev, &mai, NULL, m);
    if (r != 0) { fprintf(stderr, "alloc failed mt=%u r=%d\n", mt, r); exit(3); }
    vkBindBufferMemory(dev, *b, *m, 0);
    VkBufferDeviceAddressInfo bdai = { .sType = VK_STRUCTURE_TYPE_BUFFER_DEVICE_ADDRESS_INFO, .buffer = *b };
    *va = vkGetBufferDeviceAddress(dev, &bdai);
    if (mt_out) *mt_out = mt;
}

static VkPipeline build_pipe(const char *spv_path, uint64_t va) {
    FILE *f = fopen(spv_path, "rb"); fseek(f, 0, SEEK_END); long sz = ftell(f); fseek(f, 0, SEEK_SET);
    uint32_t *code = malloc(sz); if (fread(code, 1, sz, f) != (size_t)sz) exit(9); fclose(f);
    int patched = 0;
    for (long i = 0; i < sz/4 - 1; i++) if (code[i]==0x11223344u && code[i+1]==0x55667788u) {
        code[i]=(uint32_t)(va & 0xffffffffu); code[i+1]=(uint32_t)(va >> 32); patched=1;
    }
    if (!patched) { fprintf(stderr, "SPV addr marker missing\n"); exit(10); }
    VkShaderModule sm; VkShaderModuleCreateInfo smci = { .sType = VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO, .codeSize = sz, .pCode = code };
    if (vkCreateShaderModule(dev, &smci, NULL, &sm) != 0) { fprintf(stderr, "vkCreateShaderModule fail\n"); exit(11); }
    VkPipelineLayout pl; VkPipelineLayoutCreateInfo plci = { .sType = VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO };
    vkCreatePipelineLayout(dev, &plci, NULL, &pl);
    VkComputePipelineCreateInfo cpci = { .sType = VK_STRUCTURE_TYPE_COMPUTE_PIPELINE_CREATE_INFO,
        .stage = { .sType = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, .stage = VK_SHADER_STAGE_COMPUTE_BIT, .module = sm, .pName = "main" }, .layout = pl };
    VkPipeline pipe; VkResult r = vkCreateComputePipelines(dev, VK_NULL_HANDLE, 1, &cpci, NULL, &pipe);
    if (r != 0) { fprintf(stderr, "vkCreateComputePipelines fail %d\n", r); exit(12); }
    return pipe;
}

static void run_pat(const char *spv, uint32_t N, const char *tag) {
    uint64_t va; VkBuffer vb; VkDeviceMemory vm;
    make_buf(N, VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT, &vb, &vm, &va, NULL);
    uint64_t hva; VkBuffer hb; VkDeviceMemory hm;
    make_buf(N, VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT, &hb, &hm, &hva, NULL);
    uint32_t *hp; vkMapMemory(dev, hm, 0, N*4, 0, (void**)&hp); for (uint32_t z=0; z<N; z++) hp[z]=0xdeadbeefu;
    VkPipeline pipe = build_pipe(spv, va);

    double t0 = now_s();
    vkBeginCommandBuffer(cb, &begin);
    vkCmdFillBuffer(cb, vb, 0, N*4, 0xdeadbeef);
    VkBufferMemoryBarrier b1 = { .sType = VK_STRUCTURE_TYPE_BUFFER_MEMORY_BARRIER, .srcAccessMask = VK_ACCESS_TRANSFER_WRITE_BIT, .dstAccessMask = VK_ACCESS_SHADER_READ_BIT | VK_ACCESS_SHADER_WRITE_BIT, .buffer = vb, .offset = 0, .size = N*4 };
    vkCmdPipelineBarrier(cb, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT, 0, 0, NULL, 1, &b1, 0, NULL);
    vkCmdBindPipeline(cb, VK_PIPELINE_BIND_POINT_COMPUTE, pipe);
    vkCmdDispatch(cb, N / 256, 1, 1);
    VkBufferMemoryBarrier b2 = { .sType = VK_STRUCTURE_TYPE_BUFFER_MEMORY_BARRIER, .srcAccessMask = VK_ACCESS_SHADER_WRITE_BIT, .dstAccessMask = VK_ACCESS_TRANSFER_READ_BIT, .buffer = vb, .offset = 0, .size = N*4 };
    vkCmdPipelineBarrier(cb, VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT, 0, 0, NULL, 1, &b2, 0, NULL);
    VkBufferCopy bc = { 0, 0, N*4 };
    vkCmdCopyBuffer(cb, vb, hb, 1, &bc);
    VkMemoryBarrier mb = { .sType = VK_STRUCTURE_TYPE_MEMORY_BARRIER, .srcAccessMask = VK_ACCESS_TRANSFER_WRITE_BIT, .dstAccessMask = VK_ACCESS_HOST_READ_BIT };
    vkCmdPipelineBarrier(cb, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PIPELINE_STAGE_HOST_BIT, 0, 1, &mb, 0, NULL, 0, NULL);
    vkEndCommandBuffer(cb);
    VkSubmitInfo si = { .sType = VK_STRUCTURE_TYPE_SUBMIT_INFO, .commandBufferCount = 1, .pCommandBuffers = &cb };
    vkQueueSubmit(q, 1, &si, VK_NULL_HANDLE); vkQueueWaitIdle(q);
    double dt = now_s() - t0;

    uint32_t ok = 0; for (uint32_t i = 0; i < N; i++) if (hp[i] == i*3u + 7u) ok++;
    printf("[Vulkan] %-28s N=%u local=256 groups=%u time=%.6fs CORRECT=%u/%u samples=[0]=%u [10]=%u [last]=%u -> %s\n",
           tag, N, N/256, dt, ok, N, hp[0], hp[10], hp[N-1], ok==N ? "PASS" : "FAIL");
    fflush(stdout);
}

static void run_lcg_stress(const char *spv, uint32_t N, double dur_s) {
    uint64_t va; VkBuffer vb; VkDeviceMemory vm;
    make_buf(N, VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT, &vb, &vm, &va, NULL);
    uint64_t hva; VkBuffer hb; VkDeviceMemory hm;
    make_buf(N, VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT, &hb, &hm, &hva, NULL);
    uint32_t *hp; vkMapMemory(dev, hm, 0, N*4, 0, (void**)&hp); for (uint32_t z=0; z<N; z++) hp[z]=0xdeadbeefu;
    VkPipeline pipe = build_pipe(spv, va);

    // Fill once with pattern kernel first, then lcg overwrites (same formula per thread so initial content irrelevant)
    // Pre-record 32 dispatches in one command buffer
    vkBeginCommandBuffer(cb, &begin);
    vkCmdBindPipeline(cb, VK_PIPELINE_BIND_POINT_COMPUTE, pipe);
    for (int k = 0; k < 32; k++) vkCmdDispatch(cb, N / 256, 1, 1);
    VkMemoryBarrier mb = { .sType = VK_STRUCTURE_TYPE_MEMORY_BARRIER, .srcAccessMask = VK_ACCESS_SHADER_WRITE_BIT, .dstAccessMask = VK_ACCESS_HOST_READ_BIT };
    vkCmdPipelineBarrier(cb, VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT, VK_PIPELINE_STAGE_HOST_BIT, 0, 1, &mb, 0, NULL, 0, NULL);
    vkEndCommandBuffer(cb);
    VkSubmitInfo si = { .sType = VK_STRUCTURE_TYPE_SUBMIT_INFO, .commandBufferCount = 1, .pCommandBuffers = &cb };

    double t0 = now_s(); uint64_t batches = 0;
    while (now_s() - t0 < dur_s) {
        vkQueueSubmit(q, 1, &si, VK_NULL_HANDLE); vkQueueWaitIdle(q);
        batches++;
    }
    double dt = now_s() - t0;
    // final copy for readback
    vkBeginCommandBuffer(cb, &begin);
    VkBufferCopy bc = { 0, 0, N*4 }; vkCmdCopyBuffer(cb, vb, hb, 1, &bc);
    vkCmdPipelineBarrier(cb, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PIPELINE_STAGE_HOST_BIT, 0, 1, &mb, 0, NULL, 0, NULL);
    vkEndCommandBuffer(cb);
    vkQueueSubmit(q, 1, &si, VK_NULL_HANDLE); vkQueueWaitIdle(q);

    uint64_t ok = 0;
    for (uint32_t i = 0; i < N; i++) if (hp[i] == ref_lcg(i)) ok++;
    double ops = (double)N * 2048.0 * (double)(batches * 32);
    printf("[Vulkan] 12s LCG stress: batches=%llu (32 dispatches each), dispatches=%llu wall=%.3fs throughput=%.2f G-iter/s\n",
           (unsigned long long)batches, (unsigned long long)batches*32, dt, ops / dt / 1e9);
    printf("[Vulkan] LCG STRESS BITWISE VERIFY: %llu/%u CORRECT samples=[0]=0x%x [123]=0x%x [last]=0x%x -> %s\n",
           (unsigned long long)ok, N, hp[0], hp[123], hp[N-1], ok==N ? "PASS" : "FAIL");
    fflush(stdout);
}

int main(void) {
    setenv("VK_ICD_FILENAMES", "/Library/GPUBundles/nvmtl/nvk_icd.json", 1);
    setenv("VK_DRIVER_FILES", "/Library/GPUBundles/nvmtl/nvk_icd.json", 1);
    setenv("VK_LOADER_LAYERS_DISABLE", "all", 1);
    setenv("MESA_SHADER_CACHE_DISABLE", "true", 1);
    VkApplicationInfo app = { .sType = VK_STRUCTURE_TYPE_APPLICATION_INFO, .pApplicationName = "CMP40HX-Vulkan-Full-Verify", .apiVersion = VK_API_VERSION_1_3 };
    VkInstanceCreateInfo ici = { .sType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO, .pApplicationInfo = &app };
    VkInstance inst; vkCreateInstance(&ici, NULL, &inst);
    uint32_t n = 0; vkEnumeratePhysicalDevices(inst, &n, NULL);
    VkPhysicalDevice pds[8]; vkEnumeratePhysicalDevices(inst, &n, pds);
    for (uint32_t i=0;i<n;i++) { pd = pds[i]; VkPhysicalDeviceProperties p; vkGetPhysicalDeviceProperties(pd, &p); if (p.vendorID==0x10de) break; }
    VkPhysicalDeviceProperties props; vkGetPhysicalDeviceProperties(pd, &props);
    printf("Vulkan physical device: '%s' deviceID=0x%04x api=%u.%u.%u\n", props.deviceName, props.deviceID, VK_API_VERSION_MAJOR(props.apiVersion), VK_API_VERSION_MINOR(props.apiVersion), VK_API_VERSION_PATCH(props.apiVersion));

    float prio = 1.0f;
    VkPhysicalDeviceBufferDeviceAddressFeatures bdaf = { .sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_BUFFER_DEVICE_ADDRESS_FEATURES, .bufferDeviceAddress = VK_TRUE };
    VkDeviceQueueCreateInfo dqci = { .sType = VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO, .queueFamilyIndex = 0, .queueCount = 1, .pQueuePriorities = &prio };
    VkDeviceCreateInfo dci = { .sType = VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO, .pNext = &bdaf, .queueCreateInfoCount = 1, .pQueueCreateInfos = &dqci };
    vkCreateDevice(pd, &dci, NULL, &dev);
    vkGetDeviceQueue(dev, 0, 0, &q);
    VkCommandPool pool; VkCommandPoolCreateInfo cpci = { .sType = VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO, .queueFamilyIndex = 0 };
    vkCreateCommandPool(dev, &cpci, NULL, &pool);
    VkCommandBufferAllocateInfo cbai = { .sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO, .commandPool = pool, .commandBufferCount = 1 };
    vkAllocateCommandBuffers(dev, &cbai, &cb);
    begin = (VkCommandBufferBeginInfo){ .sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO };

    const char *pat_spv = "src/phys_pat.spv", *lcg_spv = "src/phys_lcg.spv";
    run_pat(pat_spv, 1024, "1024 pattern (i*3+7) VRAM");
    run_pat(pat_spv, 4194304, "4M pattern (i*3+7) VRAM");
    run_lcg_stress(lcg_spv, 262144, 12.0);
    fflush(stdout);
    return 0;
}
