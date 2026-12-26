#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <sys/time.h>
#include "CL/cl.h"

static double now_s(void) { struct timeval tv; gettimeofday(&tv, NULL); return tv.tv_sec + tv.tv_usec/1e6; }

static const char *pat_src =
"__kernel void vec_add3(__global uint *out, uint n) {\n"
"    uint i = get_global_id(0);\n"
"    if (i < n) out[i] = i * 3u + 7u;\n"
"}\n";

static const char *lcg_src =
"__kernel void lcg_k(__global uint *out) {\n"
"    uint i = get_global_id(0);\n"
"    uint a = i * 747796405u + 2891336453u;\n"
"    for (uint k = 0u; k < 2048u; k++) { a = a * 1664525u + 1013904223u; }\n"
"    out[i] = a;\n"
"}\n";

static uint32_t ref_lcg(uint32_t idx) {
    uint32_t a = idx * 747796405u + 2891336453u;
    for (uint32_t k = 0; k < 2048u; k++) a = a * 1664525u + 1013904223u;
    return a;
}

static cl_context (*pCreateContext)(const cl_context_properties*, cl_uint, const cl_device_id*, void*, void*, cl_int*);
static cl_command_queue (*pCreateQueue)(cl_context, cl_device_id, cl_command_queue_properties, cl_int*);
static cl_program (*pCreateProgSrc)(cl_context, cl_uint, const char**, const size_t*, cl_int*);
static cl_int (*pBuild)(cl_program, cl_uint, const cl_device_id*, const char*, void*, void*);
static cl_int (*pBuildInfo)(cl_program, cl_device_id, cl_program_build_info, size_t, void*, size_t*);
static cl_mem (*pCreateBuf)(cl_context, cl_mem_flags, size_t, void*, cl_int*);
static cl_kernel (*pCreateKern)(cl_program, const char*, cl_int*);
static cl_int (*pSetArg)(cl_kernel, cl_uint, size_t, const void*);
static cl_int (*pEnqND)(cl_command_queue, cl_kernel, cl_uint, const size_t*, const size_t*, const size_t*, cl_uint, const cl_event*, cl_event*);
static cl_int (*pReadBuf)(cl_command_queue, cl_mem, cl_bool, size_t, size_t, void*, cl_uint, const cl_event*, cl_event*);
static cl_int (*pFinish)(cl_command_queue);

static void build_or_die(cl_program prog, cl_device_id dev, const char *opts) {
    cl_int err = pBuild(prog, 1, &dev, opts, NULL, NULL);
    if (err != CL_SUCCESS) {
        size_t sz=0; pBuildInfo(prog, dev, CL_PROGRAM_BUILD_LOG, 0, NULL, &sz);
        char *log=calloc(sz+1,1); pBuildInfo(prog, dev, CL_PROGRAM_BUILD_LOG, sz, log, NULL);
        printf("clBuildProgram FAILED err=%d LOG:\n%s\n", err, log); fflush(stdout); exit(6);
    }
}

int main(void) {
    setenv("VK_ICD_FILENAMES", "/Library/GPUBundles/nvmtl/nvk_icd.json", 1);
    setenv("VK_DRIVER_FILES", "/Library/GPUBundles/nvmtl/nvk_icd.json", 1);
    setenv("VK_LOADER_LAYERS_DISABLE", "all", 1);
    setenv("CLVK_CLSPV_PATH", "/Users/macos_dragon/WorkBuddy/2026-12-26-01-52-12/gpu-compute-verify/opencl-vk/clvk-build/clspv", 1);

    void *h = dlopen("/Users/macos_dragon/WorkBuddy/2026-12-26-01-52-12/gpu-compute-verify/opencl-vk/clvk-build/OpenCL.framework/Versions/A/OpenCL", RTLD_NOW | RTLD_LOCAL);
    if (!h) { printf("dlopen failed: %s\n", dlerror()); return 1; }
    cl_int (*pPlatIDs)(cl_uint, cl_platform_id*, cl_uint*) = dlsym(h, "clGetPlatformIDs");
    cl_int (*pPlatInfo)(cl_platform_id, cl_platform_info, size_t, void*, size_t*) = dlsym(h, "clGetPlatformInfo");
    cl_int (*pDevIDs)(cl_platform_id, cl_device_type, cl_uint, cl_device_id*, cl_uint*) = dlsym(h, "clGetDeviceIDs");
    cl_int (*pDevInfo)(cl_device_id, cl_device_info, size_t, void*, size_t*) = dlsym(h, "clGetDeviceInfo");
    pCreateContext=dlsym(h,"clCreateContext"); pCreateQueue=dlsym(h,"clCreateCommandQueue");
    pCreateProgSrc=dlsym(h,"clCreateProgramWithSource"); pBuild=dlsym(h,"clBuildProgram"); pBuildInfo=dlsym(h,"clGetProgramBuildInfo");
    pCreateBuf=dlsym(h,"clCreateBuffer"); pCreateKern=dlsym(h,"clCreateKernel"); pSetArg=dlsym(h,"clSetKernelArg");
    pEnqND=dlsym(h,"clEnqueueNDRangeKernel"); pReadBuf=dlsym(h,"clEnqueueReadBuffer"); pFinish=dlsym(h,"clFinish");

    cl_uint np=0; pPlatIDs(0,NULL,&np);
    cl_platform_id pls[4]; pPlatIDs(np>4?4:np, pls, NULL);
    char pnm[256]={0}, pver[256]={0};
    pPlatInfo(pls[0], CL_PLATFORM_NAME, sizeof pnm, pnm, NULL);
    pPlatInfo(pls[0], CL_PLATFORM_VERSION, sizeof pver, pver, NULL);
    cl_device_id dev=NULL; cl_uint nd=0; pDevIDs(pls[0], CL_DEVICE_TYPE_ALL, 0, NULL, &nd);
    cl_device_id ds[4]; pDevIDs(pls[0], CL_DEVICE_TYPE_ALL, nd>4?4:nd, ds, NULL);
    for (cl_uint i=0;i<nd;i++) { char dn[256]={0}; pDevInfo(ds[i],CL_DEVICE_NAME,sizeof dn,dn,NULL); if (strstr(dn,"40HX")||strstr(dn,"NVK")) dev=ds[i]; }
    if (!dev) { printf("No 40HX OpenCL device\n"); return 2; }
    char dn[256]={0}, dv[256]={0}, dver[256]={0}; cl_ulong gm=0; cl_uint cu=0, addr=0; size_t mw=0;
    pDevInfo(dev,CL_DEVICE_NAME,sizeof dn,dn,NULL); pDevInfo(dev,CL_DEVICE_VENDOR,sizeof dv,dv,NULL);
    pDevInfo(dev,CL_DEVICE_VERSION,sizeof dver,dver,NULL);
    pDevInfo(dev,CL_DEVICE_GLOBAL_MEM_SIZE,sizeof gm,&gm,NULL); pDevInfo(dev,CL_DEVICE_MAX_COMPUTE_UNITS,sizeof cu,&cu,NULL);
    pDevInfo(dev,CL_DEVICE_ADDRESS_BITS,sizeof addr,&addr,NULL); pDevInfo(dev,CL_DEVICE_MAX_WORK_GROUP_SIZE,sizeof mw,&mw,NULL);
    printf("OpenCL Platform: '%s' version='%s'\n", pnm, pver);
    printf("OpenCL Device: '%s' vendor='%s' version='%s' globalMem=%lluMB addressBits=%u maxWG=%zu\n", dn, dv, dver, (unsigned long long)(gm>>20), addr, mw);
    fflush(stdout);

    cl_int err=0;
    cl_context ctx = pCreateContext(NULL, 1, &dev, NULL, NULL, &err);
    cl_command_queue q = pCreateQueue(ctx, dev, 0, &err);
    if (err) { printf("ctx/queue err=%d\n", err); return 3; }

    // Test 1 & 2: pattern verification
    for (int t = 0; t < 2; t++) {
        size_t N = (t==0) ? 1024 : 4194304;
        cl_program prog = pCreateProgSrc(ctx, 1, &pat_src, NULL, &err);
        double tb=now_s();
        build_or_die(prog, dev, "-arch=spirv64");
        double bdt=now_s()-tb;
        cl_mem buf = pCreateBuf(ctx, CL_MEM_READ_WRITE, N*4, NULL, &err);
        cl_kernel k = pCreateKern(prog, "vec_add3", &err);
        pSetArg(k, 0, sizeof(cl_mem), &buf);
        cl_uint nn=(cl_uint)N; pSetArg(k, 1, sizeof(cl_uint), &nn);
        uint32_t *host = malloc(N*4);
        size_t gws=N, lws=64;
        double t0=now_s();
        pEnqND(q, k, 1, NULL, &gws, &lws, 0, NULL, NULL);
        pFinish(q);
        double run_dt=now_s()-t0;
        pReadBuf(q, buf, CL_TRUE, 0, N*4, host, 0, NULL, NULL);
        uint32_t ok=0; for (size_t i=0;i<N;i++) if (host[i]==(uint32_t)(i*3+7)) ok++;
        printf("[OpenCL] %-28s N=%zu local=64 groups=%zu build=%.3fs exec+finish=%.4fs CORRECT=%u/%zu samples=[0]=%u [10]=%u [last]=%u -> %s\n",
               t==0?"1024 pattern (i*3+7)":"4M pattern (i*3+7)", N, N/64, bdt, run_dt, ok, N, host[0], host[10], host[N-1], ok==N?"PASS":"FAIL");
        fflush(stdout);
    }

    // Test 3: LCG stress 12s
    cl_program prog = pCreateProgSrc(ctx, 1, &lcg_src, NULL, &err);
    build_or_die(prog, dev, "-arch=spirv64");
    size_t N = 262144;
    cl_mem buf = pCreateBuf(ctx, CL_MEM_READ_WRITE, N*4, NULL, &err);
    cl_kernel k = pCreateKern(prog, "lcg_k", &err);
    pSetArg(k, 0, sizeof(cl_mem), &buf);
    size_t gws=N, lws=64;
    double t0=now_s(); uint64_t batches=0;
    while (now_s()-t0 < 12.0) {
        for (int b=0;b<32;b++) pEnqND(q, k, 1, NULL, &gws, &lws, 0, NULL, NULL);
        pFinish(q);
        batches++;
    }
    double dt=now_s()-t0;
    uint32_t *host = malloc(N*4);
    pReadBuf(q, buf, CL_TRUE, 0, N*4, host, 0, NULL, NULL);
    uint64_t ok=0;
    for (size_t i=0;i<N;i++) if (host[i]==ref_lcg((uint32_t)i)) ok++;
    double ops=(double)N*2048.0*(double)(batches*32);
    printf("[OpenCL] 12s LCG stress: batches=%llu (32 dispatches each), dispatches=%llu wall=%.3fs throughput=%.2f G-iter/s\n",
           (unsigned long long)batches, (unsigned long long)batches*32, dt, ops/dt/1e9);
    printf("[OpenCL] LCG STRESS BITWISE VERIFY: %llu/%zu CORRECT samples=[0]=0x%x [123]=0x%x [last]=0x%x -> %s\n",
           (unsigned long long)ok, N, host[0], host[123], host[N-1], ok==N?"PASS":"FAIL");
    fflush(stdout);
    return ok==N ? 0 : 7;
}
