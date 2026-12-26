#include "vulkan/vulkan_core.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>

static uint32_t find_mem_type(VkPhysicalDevice pd, uint32_t bits, VkMemoryPropertyFlags flags) {
    VkPhysicalDeviceMemoryProperties mp;
    vkGetPhysicalDeviceMemoryProperties(pd, &mp);
    for (uint32_t i = 0; i < mp.memoryTypeCount; i++) {
        if ((bits & (1u << i)) && (mp.memoryTypes[i].propertyFlags & flags) == flags) return i;
    }
    return UINT32_MAX;
}

int main(void) {
    setenv("VK_ICD_FILENAMES", "/Library/GPUBundles/nvmtl/nvk_icd.json", 1);
    setenv("VK_DRIVER_FILES", "/Library/GPUBundles/nvmtl/nvk_icd.json", 1);
    setenv("VK_LOADER_LAYERS_DISABLE", "all", 1);

    VkApplicationInfo app = { .sType = VK_STRUCTURE_TYPE_APPLICATION_INFO, .pApplicationName = "CMP40HX-Vulkan-Compute-Verify", .applicationVersion = 1, .apiVersion = VK_API_VERSION_1_2 };
    VkInstanceCreateInfo ici = { .sType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO, .pApplicationInfo = &app };
    VkInstance inst = VK_NULL_HANDLE;
    VkResult r = vkCreateInstance(&ici, NULL, &inst);
    printf("vkCreateInstance: res=%d (0=VK_SUCCESS)\n", r);
    if (r != VK_SUCCESS) return 1;

    uint32_t n = 0;
    r = vkEnumeratePhysicalDevices(inst, &n, NULL);
    printf("vkEnumeratePhysicalDevices: res=%d count=%u\n", r, n);
    if (n == 0) { printf("NO VULKAN PHYSICAL DEVICES FOUND\n"); return 2; }
    VkPhysicalDevice *pds = calloc(n, sizeof(VkPhysicalDevice));
    vkEnumeratePhysicalDevices(inst, &n, pds);

    VkPhysicalDevice target = VK_NULL_HANDLE;
    for (uint32_t i = 0; i < n; i++) {
        VkPhysicalDeviceProperties props;
        vkGetPhysicalDeviceProperties(pds[i], &props);
        printf("Device[%u]: name='%s' vendorID=0x%04x deviceID=0x%04x type=%d api=%u.%u.%u driver=0x%x\n",
               i, props.deviceName, props.vendorID, props.deviceID, props.deviceType,
               VK_API_VERSION_MAJOR(props.apiVersion), VK_API_VERSION_MINOR(props.apiVersion), VK_API_VERSION_PATCH(props.apiVersion), props.driverVersion);
        if (props.vendorID == 0x10de) target = pds[i];
    }
    if (target == VK_NULL_HANDLE) {
        printf("NVIDIA 10DE physical device NOT present in Vulkan -> Vulkan compute on 40HX NOT IMPLEMENTED in this state\n");
        return 3;
    }

    uint32_t qcount = 0;
    vkGetPhysicalDeviceQueueFamilyProperties(target, &qcount, NULL);
    VkPhysicalDeviceMemoryProperties mp0; vkGetPhysicalDeviceMemoryProperties(target, &mp0);
    for (uint32_t mi=0; mi<mp0.memoryTypeCount; mi++) {
        printf("memType[%u]: heap=%u flags=0x%x\n", mi, mp0.memoryTypes[mi].heapIndex, mp0.memoryTypes[mi].propertyFlags);
    }
    VkQueueFamilyProperties *qprops = calloc(qcount, sizeof(VkQueueFamilyProperties));
    vkGetPhysicalDeviceQueueFamilyProperties(target, &qcount, qprops);
    int qfi = -1;
    for (uint32_t i = 0; i < qcount; i++) {
        printf("  queueFamily[%u] flags=0x%x count=%u\n", i, qprops[i].queueFlags, qprops[i].queueCount);
        if (qfi < 0 && (qprops[i].queueFlags & VK_QUEUE_COMPUTE_BIT)) qfi = (int)i;
    }
    if (qfi < 0) { printf("No compute queue family\n"); return 4; }

    float prio = 1.0f;
    VkDeviceQueueCreateInfo dqci = { .sType = VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO, .queueFamilyIndex = (uint32_t)qfi, .queueCount = 1, .pQueuePriorities = &prio };
    VkDeviceCreateInfo dci = { .sType = VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO, .queueCreateInfoCount = 1, .pQueueCreateInfos = &dqci };
    VkDevice dev = VK_NULL_HANDLE;
    r = vkCreateDevice(target, &dci, NULL, &dev);
    printf("vkCreateDevice (compute family %d): res=%d\n", qfi, r);
    if (r != VK_SUCCESS) return 5;

    FILE *f = fopen(getenv("SPV_PATH") ? getenv("SPV_PATH") : "kernel.spv", "rb");
    if (!f) { printf("FAIL: cannot open kernel.spv\n"); return 99; }
    fseek(f, 0, SEEK_END); long fsize = ftell(f); fseek(f, 0, SEEK_SET);
    if (fsize <= 0) { printf("SPV file empty\n"); return 99; }
    unsigned char *spv = malloc(fsize); fread(spv, 1, fsize, f); fclose(f);
    VkShaderModuleCreateInfo smci = { .sType = VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO, .codeSize = (size_t)fsize, .pCode = (const uint32_t*)spv };
    VkShaderModule sm = VK_NULL_HANDLE;
    r = vkCreateShaderModule(dev, &smci, NULL, &sm);
    printf("vkCreateShaderModule: res=%d\n", r);
    if (r != VK_SUCCESS) return 6;

    VkDescriptorSetLayoutBinding binding = { .binding = 0, .descriptorType = VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, .descriptorCount = 1, .stageFlags = VK_SHADER_STAGE_COMPUTE_BIT };
    VkDescriptorSetLayoutCreateInfo dslci = { .sType = VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO, .bindingCount = 1, .pBindings = &binding };
    VkDescriptorSetLayout dsl = VK_NULL_HANDLE;
    vkCreateDescriptorSetLayout(dev, &dslci, NULL, &dsl);

    VkPipelineLayoutCreateInfo plci = { .sType = VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO, .setLayoutCount = 1, .pSetLayouts = &dsl };
    VkPipelineLayout pl = VK_NULL_HANDLE;
    vkCreatePipelineLayout(dev, &plci, NULL, &pl);

    VkComputePipelineCreateInfo cpci = { .sType = VK_STRUCTURE_TYPE_COMPUTE_PIPELINE_CREATE_INFO, .stage = { .sType = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, .stage = VK_SHADER_STAGE_COMPUTE_BIT, .module = sm, .pName = "main" }, .layout = pl };
    VkPipeline pipe = VK_NULL_HANDLE;
    r = vkCreateComputePipelines(dev, VK_NULL_HANDLE, 1, &cpci, NULL, &pipe);
    printf("vkCreateComputePipelines: res=%d\n", r);
    if (r != VK_SUCCESS) return 7;

    VkBufferCreateInfo bci = { .sType = VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO, .size = 1024 * sizeof(uint32_t), .usage = VK_BUFFER_USAGE_STORAGE_BUFFER_BIT };
    VkBuffer buf = VK_NULL_HANDLE;
    r = vkCreateBuffer(dev, &bci, NULL, &buf);
    if (r != VK_SUCCESS) { printf("vkCreateBuffer failed %d\n", r); return 8; }
    VkMemoryRequirements mr;
    vkGetBufferMemoryRequirements(dev, buf, &mr);
    uint32_t mt = find_mem_type(target, mr.memoryTypeBits, VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT);
    printf("buffer memoryTypeIndex=%u (req size=%llu)\n", mt, (unsigned long long)mr.size);
    if (mt == UINT32_MAX) { printf("No host-visible coherent memory type\n"); return 9; }
    VkMemoryAllocateInfo mai = { .sType = VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, .allocationSize = mr.size, .memoryTypeIndex = mt };
    VkDeviceMemory mem = VK_NULL_HANDLE;
    r = vkAllocateMemory(dev, &mai, NULL, &mem);
    if (r != VK_SUCCESS) { printf("vkAllocateMemory failed %d\n", r); return 10; }
    vkBindBufferMemory(dev, buf, mem, 0);

    uint32_t *mapped = NULL;
    r = vkMapMemory(dev, mem, 0, mr.size, 0, (void**)&mapped); printf("vkMapMemory res=%d\n", r);
    if (r != VK_SUCCESS || !mapped) { printf("vkMapMemory failed %d\n", r); return 11; }
    for (int i = 0; i < 1024; i++) mapped[i] = 0xdeadbeef;

    VkDescriptorPoolSize dps = { .type = VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, .descriptorCount = 1 };
    VkDescriptorPoolCreateInfo dpci = { .sType = VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO, .maxSets = 1, .poolSizeCount = 1, .pPoolSizes = &dps };
    VkDescriptorPool dp = VK_NULL_HANDLE;
    vkCreateDescriptorPool(dev, &dpci, NULL, &dp);
    VkDescriptorSetAllocateInfo dsai = { .sType = VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO, .descriptorPool = dp, .descriptorSetCount = 1, .pSetLayouts = &dsl };
    VkDescriptorSet ds = VK_NULL_HANDLE;
    vkAllocateDescriptorSets(dev, &dsai, &ds);
    VkDescriptorBufferInfo dbi = { .buffer = buf, .offset = 0, .range = 1024 * sizeof(uint32_t) };
    VkWriteDescriptorSet wds = { .sType = VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = ds, .dstBinding = 0, .descriptorCount = 1, .descriptorType = VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, .pBufferInfo = &dbi };
    vkUpdateDescriptorSets(dev, 1, &wds, 0, NULL);

    VkCommandPoolCreateInfo cpci2 = { .sType = VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO, .queueFamilyIndex = (uint32_t)qfi };
    VkCommandPool pool = VK_NULL_HANDLE;
    vkCreateCommandPool(dev, &cpci2, NULL, &pool);
    VkCommandBufferAllocateInfo cbai = { .sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO, .commandPool = pool, .level = VK_COMMAND_BUFFER_LEVEL_PRIMARY, .commandBufferCount = 1 };
    VkCommandBuffer cb = VK_NULL_HANDLE;
    vkAllocateCommandBuffers(dev, &cbai, &cb);
    VkCommandBufferBeginInfo begin = { .sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO };
    printf("vkBeginCommandBuffer res=%d\n", vkBeginCommandBuffer(cb, &begin));
    vkCmdBindPipeline(cb, VK_PIPELINE_BIND_POINT_COMPUTE, pipe);
    vkCmdBindDescriptorSets(cb, VK_PIPELINE_BIND_POINT_COMPUTE, pl, 0, 1, &ds, 0, NULL);
    vkCmdDispatch(cb, 16, 1, 1);
    printf("vkEndCommandBuffer res=%d\n", vkEndCommandBuffer(cb));

    printf("Submitting compute dispatch (16 workgroups x 64 threads = 1024 invocations)...\n");
    VkQueue q = VK_NULL_HANDLE;
    vkGetDeviceQueue(dev, (uint32_t)qfi, 0, &q);
    VkSubmitInfo si = { .sType = VK_STRUCTURE_TYPE_SUBMIT_INFO, .commandBufferCount = 1, .pCommandBuffers = &cb };
    r = vkQueueSubmit(q, 1, &si, VK_NULL_HANDLE);
    printf("vkQueueSubmit res=%d\n", r);
    r = vkQueueWaitIdle(q);
    printf("vkQueueWaitIdle res=%d\n", r);

    VkMappedMemoryRange mmr = { .sType = VK_STRUCTURE_TYPE_MAPPED_MEMORY_RANGE, .memory = mem, .offset = 0, .size = VK_WHOLE_SIZE };
    vkInvalidateMappedMemoryRanges(dev, 1, &mmr);
    int changed = 0;
    for (int i = 0; i < 1024; i++) if (mapped[i] != 0xdeadbeefu) {
        if (changed < 16) printf("changed idx %d -> %u (0x%x)\n", i, mapped[i], mapped[i]);
        changed++;
    }
    printf("Total changed from init (0xdeadbeef): %d / 1024\n", changed);
    int ok = 1, pass_cnt = 0;
    for (int i = 0; i < 1024; i++) {
        if (mapped[i] == (uint32_t)(i * 3 + 7)) pass_cnt++;
        else if (ok) { printf("MISMATCH at i=%d: got %u expected %u\n", i, mapped[i], i*3+7); ok = 0; }
    }
    printf("VULKAN COMPUTE READBACK: %s (%d/1024 correct), sample[0]=%u [10]=%u [1023]=%u\n",
           ok ? "PASS" : "FAIL", pass_cnt, mapped[0], mapped[10], mapped[1023]);
    return ok ? 0 : 12;
}
