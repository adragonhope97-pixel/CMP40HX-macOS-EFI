// cmp40hx-3dshim.m — CMP40HX 控制面板「Metal 全局覆盖层」v2
// 安装为 /Library/NullMoth/libcmp40hx3d.dylib，通过 LaunchAgent 设置 DYLD_INSERT_LIBRARIES 注入之后启动的进程；
// 仅当 /Library/NullMoth/cmp40hx-3d-override.plist (root:wheel 644) active=true 时工作。
//
// 采样器层（40HX = NVMTLDevice）：
//   aniso / texQuality / texTrilinear / texAnisoOpt / texLodBias  → 拦截 newSamplerStateWithDescriptor: 改写描述
// 呈现层（CAMetalLayer）：
//   vsync / tripleBuffer / bgMaxFps
// 屏幕空间后处理层（拦截 NVMTLCommandBuffer presentDrawable:，提交前把 drawable 拷贝→后处理→写回）：
//   fxaa / sharpen / ambientOcc / aaGamma / mfaa / vrVrs（固定注视点可变速率采样近似）
// 强制 MSAA 层（拦截 NVMTLDevice 管线创建 + NVMTLCommandBuffer renderCommandEncoderWithDescriptor:）：
//   aaMode / aaSamples / aaTransparency
//
// 跳过：root/setuid 进程、WindowServer/loginwindow/Dock/Finder/SystemUIServer/ControlCenter/coreaudiod、
//       本控制面板自身。

#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#import <IOKit/IOKitLib.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>
#import <unistd.h>
#import <stdlib.h>
#import <string.h>
#import <time.h>
#import <sys/stat.h>
#include <os/lock.h>
#include <mach-o/dyld.h>

// MARK: - 配置状态

static BOOL gActive = NO;
static BOOL gLogOn = NO;

static int gAniso = 0;        // 0放行, 2/4/8/16
static int gQuality = 0;      // 0放行,1高质量,2质量,3性能,4高性能
static BOOL gTrilinear = NO;  // YES=强制完整三线性
static BOOL gAnisoOptOff = NO;// 各向异性采样优化=关 → maxAnisotropy 强制 1
static int gVsync = -1;       // -1放行,0关,1开,2自适应(≈开)
static int gTriple = 0;       // 0放行,2,3
static int gBgFps = 0;        // 0不限
static BOOL gFXAA = NO;
static BOOL gSharpen = NO;
static int gAO = 0;           // 0关,1性能,2质量
static BOOL gGamma = NO;
static BOOL gMFAA = NO;
static int gAAMode = 0;       // 0应用控制,1提高,2替换
static int gAASamples = 0;    // 0未设,1/2/4/8
static int gAATrans = 0;      // 0关,2/4/8
static BOOL gPostEnabled = NO;
static BOOL gMsaaEnabled = NO;
static BOOL gOpenGLUseNV = NO;   // OpenGL 渲染 GPU = 偏好 CMP 40HX：把 SkyLight 显示别名的加速器替换为 NVAccel
static int gLodBias = 0;      // 0放行, 1允许负 LOD 偏移(lodMinClamp=-4), 2锁定 Clamp 到 0
static int gVrVrs = 0;        // 0关, 1始终打开, 2自动(≥1920×1080 像素启用)

static _Thread_local BOOL tShimInternal = NO;

static void shimlog(NSString *fmt, ...) {
    if (!gLogOn || tShimInternal) return;
    va_list ap;
    va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    const char *lp = getenv("CMP40HX_3D_SHIM_LOG");
    NSString *path = (lp && strcmp(lp, "1") != 0) ? [NSString stringWithUTF8String:lp] : @"/tmp/cmp40hx3dshim.log";
    NSString *line = [NSString stringWithFormat:@"[%d %s] %@\n", getpid(), getprogname(), msg];
    NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:path];
    if (!fh) {
        [[NSFileManager defaultManager] createFileAtPath:path contents:nil attributes:nil];
        fh = [NSFileHandle fileHandleForWritingAtPath:path];
    }
    if (fh) { @try { [fh seekToEndOfFile]; [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]]; [fh closeFile]; } @catch (__unused NSException *e) {} }
}

// MARK: - 配置读取

static void loadShimConfig(void) {
    gActive = NO;
    if (geteuid() == 0 || issetugid()) return;

    const char *prog = getprogname();
    static const char *const skip[] = {
        "CMP40HX-ControlPanel", "WindowServer", "loginwindow", "Dock", "Finder",
        "SystemUIServer", "ControlCenter", "coreaudiod", "launchd", "universalaccessd", NULL
    };
    for (int i = 0; skip[i]; i++) if (prog && !strcmp(prog, skip[i])) return;

    const char *lp = getenv("CMP40HX_3D_SHIM_LOG");
    gLogOn = lp && *lp;

    const char *envp = getenv("CMP40HX_3D_OVERRIDE_CONF");
    NSString *path = envp && *envp ? [NSString stringWithUTF8String:envp] : @"/Library/NullMoth/cmp40hx-3d-override.plist";
    if (!envp || !*envp) {
        struct stat st;
        if (lstat(path.UTF8String, &st) != 0 || !S_ISREG(st.st_mode) || st.st_uid != 0 || (st.st_mode & (S_IWGRP | S_IWOTH))) return;
    }
    NSDictionary *root = [NSDictionary dictionaryWithContentsOfFile:path];
    if (![root isKindOfClass:[NSDictionary class]] || ![root[@"active"] boolValue]) return;

    NSMutableDictionary *eff = [NSMutableDictionary dictionary];
    NSDictionary *g = root[@"global"];
    if ([g isKindOfClass:[NSDictionary class]]) [eff addEntriesFromDictionary:g];
    NSDictionary *progs = root[@"programs"];
    if ([progs isKindOfClass:[NSDictionary class]] && prog) {
        NSDictionary *p = progs[[NSString stringWithUTF8String:prog]];
        if ([p isKindOfClass:[NSDictionary class]]) [eff addEntriesFromDictionary:p];
    }

    NSString *s;
    if ((s = eff[@"aniso"]) && [s isKindOfClass:[NSString class]]) {
        int v = [s intValue];
        gAniso = (v == 2 || v == 4 || v == 8 || v == 16) ? v : 0;
    }
    if ((s = eff[@"texQuality"]) && [s isKindOfClass:[NSString class]]) {
        if ([s isEqualToString:@"high"]) gQuality = 1;
        else if ([s isEqualToString:@"quality"]) gQuality = 2;
        else if ([s isEqualToString:@"perf"]) gQuality = 3;
        else if ([s isEqualToString:@"highperf"]) gQuality = 4;
    }
    if ((s = eff[@"texTrilinear"]) && [s isKindOfClass:[NSString class]]) gTrilinear = [s isEqualToString:@"1"];
    if ((s = eff[@"texAnisoOpt"]) && [s isKindOfClass:[NSString class]]) gAnisoOptOff = [s isEqualToString:@"off"];
    if ((s = eff[@"vsync"]) && [s isKindOfClass:[NSString class]]) {
        if ([s isEqualToString:@"off"]) gVsync = 0;
        else if ([s isEqualToString:@"on"]) gVsync = 1;
        else if ([s isEqualToString:@"adaptive"]) gVsync = 2;
    }
    if ((s = eff[@"tripleBuffer"]) && [s isKindOfClass:[NSString class]]) {
        int v = [s intValue];
        gTriple = (v == 2 || v == 3) ? v : 0;
    }
    if ((s = eff[@"bgMaxFps"]) && [s isKindOfClass:[NSString class]]) {
        int v = [s intValue];
        gBgFps = (v >= 10 && v <= 240) ? v : 0;
    }
    if ((s = eff[@"fxaa"]) && [s isKindOfClass:[NSString class]]) gFXAA = [s isEqualToString:@"1"];
    if ((s = eff[@"sharpen"]) && [s isKindOfClass:[NSString class]]) gSharpen = [s isEqualToString:@"1"];
    if ((s = eff[@"ambientOcc"]) && [s isKindOfClass:[NSString class]]) {
        if ([s isEqualToString:@"perf"]) gAO = 1;
        else if ([s isEqualToString:@"quality"]) gAO = 2;
    }
    if ((s = eff[@"aaGamma"]) && [s isKindOfClass:[NSString class]]) gGamma = [s isEqualToString:@"1"];
    if ((s = eff[@"mfaa"]) && [s isKindOfClass:[NSString class]]) gMFAA = [s isEqualToString:@"1"];
    if ((s = eff[@"aaMode"]) && [s isKindOfClass:[NSString class]]) {
        if ([s isEqualToString:@"enhance"]) gAAMode = 1;
        else if ([s isEqualToString:@"replace"]) gAAMode = 2;
    }
    if ((s = eff[@"aaSamples"]) && [s isKindOfClass:[NSString class]]) {
        int v = [s intValue];
        gAASamples = (v == 1 || v == 2 || v == 4 || v == 8) ? v : 0;
    }
    if ((s = eff[@"aaTransparency"]) && [s isKindOfClass:[NSString class]]) {
        int v = [s intValue];
        gAATrans = (v == 2 || v == 4 || v == 8) ? v : 0;
    }
    if ((s = eff[@"openglGpu"]) && [s isKindOfClass:[NSString class]]) gOpenGLUseNV = [s isEqualToString:@"nv"];
    if ((s = eff[@"texLodBias"]) && [s isKindOfClass:[NSString class]]) {
        if ([s isEqualToString:@"allow"]) gLodBias = 1;
        else if ([s isEqualToString:@"clamp"]) gLodBias = 2;
    }
    if ((s = eff[@"vrVrs"]) && [s isKindOfClass:[NSString class]]) {
        if ([s isEqualToString:@"on"]) gVrVrs = 1;
        else if ([s isEqualToString:@"auto"]) gVrVrs = 2;
    }

    gPostEnabled = gFXAA || gSharpen || gAO > 0 || gMFAA || gVrVrs != 0;
    gMsaaEnabled = (gAAMode != 0) || (gAATrans > 0);

    if (!(gAniso || gQuality || gTrilinear || gAnisoOptOff || gVsync >= 0 || gTriple || gBgFps
          || gPostEnabled || gMsaaEnabled || gOpenGLUseNV || gLodBias != 0)) return;
    gActive = YES;
    shimlog(@"shim active aniso=%d q=%d tril=%d anisoOptOff=%d vsync=%d triple=%d bg=%d | fxaa=%d sharpen=%d ao=%d gamma=%d mfaa=%d | aaMode=%d samples=%d trans=%d | openGL=%d | lod=%d vrs=%d",
            gAniso, gQuality, gTrilinear ? 1 : 0, gAnisoOptOff ? 1 : 0, gVsync, gTriple, gBgFps,
            gFXAA ? 1 : 0, gSharpen ? 1 : 0, gAO, gGamma ? 1 : 0, gMFAA ? 1 : 0, gAAMode, gAASamples, gAATrans,
            gOpenGLUseNV ? 1 : 0, gLodBias, gVrVrs);
}

// MARK: - OpenGL 渲染 GPU（SkyLight 显示别名 → NVAccel 加速器）

// libGFXShared 的 gfxLoadPluginData 通过 SLSAcceleratorForDisplayAlias() 把 WindowServer 的显示别名映射到
// 显示 GPU 的 IOAccelerator；OpenGL 只加载该列表里的 GPU 的 GL 驱动（IOGLBundleName）。本机 40HX 是
// headless（无 IOFramebuffer/显示别名），因此永远不在该列表里。把这里的返回加速器替换为 NVAccel（配合
// NVAccel kext 的 IOGLBundleName=AppleMetalOpenGLRenderer），CGL 就能加载 AppleMetalOpenGLRenderer 并在
// 40HX 上创建 GL 4.1 Metal 上下文（VENDOR=NVIDIA / RENDERER=NVIDIA CMP 40HX (NVMTL over NVK)）。
// 仅当配置 openglGpu=nv（管理 3D 设置「OpenGL 渲染 GPU」= 偏好 CMP 40HX 并应用）且调用方在 libGFXShared/
// OpenGL/GLEngine 内时生效，其它 SkyLight 调用者不受影响。
extern int SLSAcceleratorForDisplayAlias(int display, int alias, unsigned int *accel, unsigned int *flagOut) __attribute__((weak_import));
struct cmp_interpose_pair { const void *replacement; const void *replacee; };
static struct cmp_interpose_pair _interpose_sls_accel;
static int (*gOrigSLSAccelForDisplayAlias)(int, int, unsigned int *, unsigned int *) = NULL;
static unsigned int gSLSNVAccel = 0;

static int shimSLSAcceleratorForDisplayAlias(int display, int alias, unsigned int *accel, unsigned int *flagOut) {
    if (!gOrigSLSAccelForDisplayAlias)
        gOrigSLSAccelForDisplayAlias = (int (*)(int, int, unsigned int *, unsigned int *))_interpose_sls_accel.replacee;
    if (!gOrigSLSAccelForDisplayAlias) return -1;
    int kr = gOrigSLSAccelForDisplayAlias(display, alias, accel, flagOut);
    if (kr != 0 || !accel || !gActive || !gOpenGLUseNV || tShimInternal) return kr;
    Dl_info di;
    if (!dladdr(__builtin_return_address(0), &di) || !di.dli_fname) return kr;
    if (!strstr(di.dli_fname, "libGFXShared") && !strstr(di.dli_fname, "OpenGL") && !strstr(di.dli_fname, "GLEngine"))
        return kr;
    if (!gSLSNVAccel) {
        io_service_t svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("NVAccel"));
        if (svc) gSLSNVAccel = (unsigned int)svc;
    }
    if (!gSLSNVAccel) return kr;
    unsigned int before = *accel;
    if (before != gSLSNVAccel) {
        *accel = gSLSNVAccel;
        shimlog(@"OpenGL GPU override: display 0x%x alias %d accelerator 0x%x -> NVAccel 0x%x", display, alias, before, gSLSNVAccel);
    }
    return kr;
}
__attribute__((used)) static struct cmp_interpose_pair _interpose_sls_accel __attribute__((section("__DATA,__interpose"))) = {
    (const void *)(unsigned long)&shimSLSAcceleratorForDisplayAlias,
    (const void *)(unsigned long)&SLSAcceleratorForDisplayAlias
};

// MARK: - 方法替换辅助

static IMP gOrigNewSampler = nil;
static IMP gOrigLayerInit = nil;
static IMP gOrigSetDisplaySync = nil;
static IMP gOrigGetDisplaySync = nil;
static IMP gOrigSetMaxDrawable = nil;
static IMP gOrigNextDrawable = nil;
static IMP gOrigSetFramebufferOnly = nil;
static IMP gOrigPresent1 = nil, gOrigPresent2 = nil, gOrigPresent3 = nil;
static IMP gOrigRenderEnc = nil;
static IMP gOrigNewPipeErr = nil, gOrigNewPipeOpt = nil;

static BOOL swizzle(Class cls, SEL sel, IMP newImp, IMP *outOld) {
    if (!cls) return NO;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) { shimlog(@"swizzle miss %@ %@", NSStringFromClass(cls), NSStringFromSelector(sel)); return NO; }
    IMP old = method_setImplementation(m, newImp);
    if (outOld) *outOld = old;
    return YES;
}

// MARK: - 采样器覆盖（40HX / NVMTLDevice）

static id hookNewSamplerState(id self, SEL _cmd, id desc) {
    id useDesc = desc;
    if (gActive && !tShimInternal && desc && (gAniso > 0 || gQuality != 0 || gTrilinear || gAnisoOptOff || gLodBias != 0)) {
        MTLSamplerDescriptor *d = [desc copy];
        if ([d isKindOfClass:[MTLSamplerDescriptor class]]) {
            int beforeAniso = (int)d.maxAnisotropy;
            float beforeLodMin = d.lodMinClamp;
            if (gQuality == 1) { // 高质量：线性 + 完整三线性 + 16x
                d.minFilter = MTLSamplerMinMagFilterLinear; d.magFilter = MTLSamplerMinMagFilterLinear;
                d.mipFilter = (d.mipFilter == MTLSamplerMipFilterNotMipmapped) ? d.mipFilter : MTLSamplerMipFilterLinear;
                d.maxAnisotropy = 16;
            } else if (gQuality == 2) { // 质量
                d.minFilter = MTLSamplerMinMagFilterLinear; d.magFilter = MTLSamplerMinMagFilterLinear;
                d.mipFilter = (d.mipFilter == MTLSamplerMipFilterNotMipmapped) ? d.mipFilter : MTLSamplerMipFilterLinear;
                if (d.maxAnisotropy < 4) d.maxAnisotropy = 4;
            } else if (gQuality == 3) { // 性能
                d.minFilter = MTLSamplerMinMagFilterLinear; d.magFilter = MTLSamplerMinMagFilterLinear;
                d.mipFilter = (d.mipFilter == MTLSamplerMipFilterNotMipmapped) ? d.mipFilter : MTLSamplerMipFilterNearest;
                if (d.maxAnisotropy > 1) d.maxAnisotropy = 1;
            } else if (gQuality == 4) { // 高性能
                d.minFilter = MTLSamplerMinMagFilterNearest; d.magFilter = MTLSamplerMinMagFilterNearest;
                d.mipFilter = (d.mipFilter == MTLSamplerMipFilterNotMipmapped) ? d.mipFilter : MTLSamplerMipFilterNearest;
                d.maxAnisotropy = 1;
            }
            if (gTrilinear && d.mipFilter == MTLSamplerMipFilterNearest) d.mipFilter = MTLSamplerMipFilterLinear;
            if (gAniso > 0) {
                d.minFilter = MTLSamplerMinMagFilterLinear; d.magFilter = MTLSamplerMinMagFilterLinear;
                d.maxAnisotropy = (NSUInteger)gAniso;
            }
            if (gAnisoOptOff) d.maxAnisotropy = 1;
            if (gLodBias == 1) {
                // 允许负 LOD 偏移：把 lodMinClamp 下限从 0 放宽到 -4（放行应用的负 LOD 采样）
                if (d.lodMinClamp >= 0.0f) d.lodMinClamp = -4.0f;
            } else if (gLodBias == 2) {
                // 锁定（Clamp）：负 LOD 下限强制钳到 0
                if (d.lodMinClamp < 0.0f) d.lodMinClamp = 0.0f;
            }
            useDesc = d;
            shimlog(@"sampler override aniso %d->%d filter=%d/%d mip=%d lodMin %g->%g",
                    beforeAniso, (int)d.maxAnisotropy, (int)d.minFilter, (int)d.magFilter, (int)d.mipFilter,
                    beforeLodMin, d.lodMinClamp);
        }
    }
    return ((id (*)(id, SEL, id))gOrigNewSampler)(self, _cmd, useDesc);
}

// MARK: - 强制 MSAA：倍数计算 / 纹理缓存

static NSUInteger msaaForcedBase(void) {
    NSUInteger forced = 1;
    if (gAAMode == 2) forced = gAASamples > 0 ? (NSUInteger)gAASamples : 1;
    else if (gAAMode == 1) forced = (gAASamples >= 2) ? (NSUInteger)gAASamples : 2;
    if (gAATrans > 0) forced = MAX(forced, (NSUInteger)gAATrans);
    return forced;
}

static NSMutableDictionary *gMsaaTexCache = nil;

static id<MTLTexture> cachedMSAATexture(id<MTLDevice> dev, MTLPixelFormat fmt, NSUInteger w, NSUInteger h, NSUInteger samples, MTLTextureType type) {
    if (!dev || w == 0 || h == 0) return nil;
    if (!gMsaaTexCache) gMsaaTexCache = [NSMutableDictionary dictionary];
    NSString *key = [NSString stringWithFormat:@"%lu:%lu:%lu:%lu:%lu", (unsigned long)w, (unsigned long)h, (unsigned long)fmt, (unsigned long)samples, (unsigned long)type];
    id<MTLTexture> t = gMsaaTexCache[key];
    if (t) return t;
    MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:fmt width:w height:h mipmapped:NO];
    td.textureType = (type == MTLTextureType2D) ? MTLTextureType2DMultisample : type;
    td.sampleCount = samples;
    td.usage = MTLTextureUsageRenderTarget;
    td.storageMode = MTLStorageModePrivate;
    t = [dev newTextureWithDescriptor:td];
    if (t) {
        if (gMsaaTexCache.count > 96) [gMsaaTexCache removeAllObjects];
        gMsaaTexCache[key] = t;
    }
    return t;
}

// MARK: - 后处理管线（fxaa / sharpen / ambientOcc / aaGamma / mfaa）

static const char *kPostMSL =
"#include <metal_stdlib>\n"
"using namespace metal;\n"
"struct VO { float4 pos [[position]]; };\n"
"struct Params { float2 texel; float2 size; float fxaa; float sharpen; float aoStr; float aoRadius; float linearize; float mfaa; float frame; float vrs; };\n"
"vertex VO vpost(uint vid [[vertex_id]]) { float2 p = float2((vid << 1) & 2, vid & 2); VO o; o.pos = float4(p * 2.0 - 1.0, 0.0, 1.0); return o; }\n"
"static inline float3 lin(float3 c, float g) { return g > 0.5 ? pow(max(c, float3(0.0)), float3(2.2)) : c; }\n"
"static inline float lum(float3 c) { return dot(c, float3(0.299, 0.587, 0.114)); }\n"
"fragment float4 fpost(VO in [[stage_in]], texture2d<float> src [[texture(0)]], texture2d<float> hist [[texture(1)]], constant Params &P [[buffer(0)]]) {\n"
"  constexpr sampler smp(coord::normalized, address::clamp_to_edge, filter::linear);\n"
"  float2 uv = in.pos.xy / P.size;\n"
"  float2 jit = float2(0.0);\n"
"  if (P.mfaa > 0.5) { jit = (fmod(P.frame, 2.0) < 0.5 ? float2(-0.25, 0.25) : float2(0.25, -0.25)) * P.texel; }\n"
"  float2 base = uv + jit;\n"
"  float4 c = src.sample(smp, base);\n"
"  float g = P.linearize;\n"
"  float3 rgbM = lin(c.rgb, g);\n"
"  float alpha = c.a;\n"
"  float3 rgbN = lin(src.sample(smp, base + float2(0.0, -1.0) * P.texel).rgb, g);\n"
"  float3 rgbS = lin(src.sample(smp, base + float2(0.0, 1.0) * P.texel).rgb, g);\n"
"  float3 rgbE = lin(src.sample(smp, base + float2(1.0, 0.0) * P.texel).rgb, g);\n"
"  float3 rgbW = lin(src.sample(smp, base + float2(-1.0, 0.0) * P.texel).rgb, g);\n"
"  float lM = lum(rgbM), lN = lum(rgbN), lS = lum(rgbS), lE = lum(rgbE), lW = lum(rgbW);\n"
"  float lMin = min(lM, min(min(lN, lS), min(lE, lW)));\n"
"  float lMax = max(lM, max(max(lN, lS), max(lE, lW)));\n"
"  float3 col = rgbM;\n"
"  if (P.fxaa > 0.5 && (lMax - lMin) > 0.012) {\n"
"    float2 dir = float2(-(lN - lS), (lE - lW));\n"
"    float dirReduce = max((lN + lS + lE + lW) * 0.25 * 0.125, 1.0 / 128.0);\n"
"    float rcpMin = 1.0 / (min(abs(dir.x), abs(dir.y)) + dirReduce);\n"
"    dir = clamp(dir * rcpMin, -8.0, 8.0) * P.texel;\n"
"    float3 rgbA = 0.5 * (lin(src.sample(smp, base + dir * (1.0 / 3.0 - 0.5)).rgb, g) + lin(src.sample(smp, base + dir * (2.0 / 3.0 - 0.5)).rgb, g));\n"
"    float3 rgbB = rgbA * 0.5 + 0.25 * (lin(src.sample(smp, base + dir * -0.5).rgb, g) + lin(src.sample(smp, base + dir * 0.5).rgb, g));\n"
"    float lB = lum(rgbB);\n"
"    col = (lB < lMin || lB > lMax) ? rgbA : rgbB;\n"
"  }\n"
"  if (P.aoStr > 0.001) {\n"
"    float r = P.aoRadius;\n"
"    float3 sum = float3(0.0);\n"
"    sum += lin(src.sample(smp, base + float2( r, 0.0) * P.texel).rgb, g);\n"
"    sum += lin(src.sample(smp, base + float2(-r, 0.0) * P.texel).rgb, g);\n"
"    sum += lin(src.sample(smp, base + float2(0.0,  r) * P.texel).rgb, g);\n"
"    sum += lin(src.sample(smp, base + float2(0.0, -r) * P.texel).rgb, g);\n"
"    sum += lin(src.sample(smp, base + float2( r,  r) * 0.7071 * P.texel).rgb, g);\n"
"    sum += lin(src.sample(smp, base + float2(-r,  r) * 0.7071 * P.texel).rgb, g);\n"
"    sum += lin(src.sample(smp, base + float2( r, -r) * 0.7071 * P.texel).rgb, g);\n"
"    sum += lin(src.sample(smp, base + float2(-r, -r) * 0.7071 * P.texel).rgb, g);\n"
"    float3 avg = sum * 0.125;\n"
"    float occ = max(0.0, lum(avg) - lum(col)) * P.aoStr;\n"
"    occ = clamp(occ, 0.0, 0.45);\n"
"    col *= (1.0 - occ);\n"
"  }\n"
"  if (P.sharpen > 0.5) {\n"
"    float3 blur = (rgbN + rgbS + rgbE + rgbW) * 0.25;\n"
"    float3 detail = col - blur;\n"
"    col = max(col + detail * 0.55, float3(0.0));\n"
"  }\n"
"  if (P.vrs > 0.5) {\n"
"    float2 q = (uv - 0.5) * 2.0;\n"
"    float asp = P.size.x / max(P.size.y, 1.0);\n"
"    q.x *= asp;\n"
"    float rad = length(q) / max(asp, 1.0);\n"
"    float edge = smoothstep(0.42, 0.92, rad);\n"
"    if (edge > 0.001) {\n"
"      float2 o = P.texel * 0.5;\n"
"      float3 ds = lin(src.sample(smp, base + float2(-o.x, -o.y)).rgb, g)\n"
"                + lin(src.sample(smp, base + float2( o.x, -o.y)).rgb, g)\n"
"                + lin(src.sample(smp, base + float2(-o.x,  o.y)).rgb, g)\n"
"                + lin(src.sample(smp, base + float2( o.x,  o.y)).rgb, g);\n"
"      col = mix(col, ds * 0.25, edge);\n"
"    }\n"
"  }\n"
"  if (P.mfaa > 0.5 && P.frame >= 1.0) {\n"
"    float3 hs = hist.sample(smp, uv).rgb;\n"
"    float3 hw = lin(hs, g);\n"
"    col = mix(hw, col, 0.5);\n"
"  }\n"
"  if (g > 0.5) col = pow(max(col, float3(0.0)), float3(1.0 / 2.2));\n"
"  return float4(col, alpha);\n"
"}\n";

static NSMutableDictionary *gPostPipeCache = nil;
static NSMutableDictionary *gPostTexCache = nil;
static NSMutableDictionary *gPostHistCache = nil;
static id gPostLibDevice = nil;
static id gPostLib = nil;
static unsigned long long gPostFrame = 0;

static BOOL pixelFormatIsSRGB(MTLPixelFormat f) {
    switch (f) {
        case MTLPixelFormatBGRA8Unorm_sRGB:
        case MTLPixelFormatRGBA8Unorm_sRGB:
            return YES;
        default: return NO;
    }
}

static id<MTLTexture> postTexture(NSMutableDictionary * __strong *cache, id<MTLDevice> dev, NSString *prefix, NSUInteger w, NSUInteger h, MTLPixelFormat fmt, MTLTextureUsage usage) {
    if (!*cache) *cache = [NSMutableDictionary dictionary];
    NSString *key = [NSString stringWithFormat:@"%@:%lu:%lu:%lu", prefix, (unsigned long)w, (unsigned long)h, (unsigned long)fmt];
    id<MTLTexture> t = (*cache)[key];
    if (t) return t;
    MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:fmt width:w height:h mipmapped:NO];
    td.usage = usage;
    td.storageMode = MTLStorageModePrivate;
    t = [dev newTextureWithDescriptor:td];
    if (t) {
        if ((*cache).count > 24) [*cache removeAllObjects];
        (*cache)[key] = t;
    }
    return t;
}

static id<MTLRenderPipelineState> postPipeline(id<MTLDevice> dev, MTLPixelFormat fmt) {
    if (!gPostPipeCache) gPostPipeCache = [NSMutableDictionary dictionary];
    NSString *key = [NSString stringWithFormat:@"%lu", (unsigned long)fmt];
    id<MTLRenderPipelineState> p = gPostPipeCache[key];
    if (p) return p;
    if (gPostLibDevice != dev) {
        NSError *err = nil;
        tShimInternal = YES;
        NSString *src = [NSString stringWithUTF8String:kPostMSL];
        gPostLib = [dev newLibraryWithSource:src options:nil error:&err];
        tShimInternal = NO;
        gPostLibDevice = dev;
        if (!gPostLib) { shimlog(@"post lib compile failed: %@", err.localizedDescription); return nil; }
    }
    NSError *err = nil;
    MTLRenderPipelineDescriptor *pd = [[MTLRenderPipelineDescriptor alloc] init];
    pd.vertexFunction = [gPostLib newFunctionWithName:@"vpost"];
    pd.fragmentFunction = [gPostLib newFunctionWithName:@"fpost"];
    pd.colorAttachments[0].pixelFormat = fmt;
    tShimInternal = YES;
    p = [dev newRenderPipelineStateWithDescriptor:pd error:&err];
    tShimInternal = NO;
    if (!p) { shimlog(@"post pipeline failed fmt=%lu: %@", (unsigned long)fmt, err.localizedDescription); return nil; }
    gPostPipeCache[key] = p;
    return p;
}

typedef struct {
    float texel[2];
    float size[2];
    float fxaa, sharpen, aoStr, aoRadius;
    float linearize, mfaa, frame, vrs;
} PostParams;

static void encodePostPass(id<MTLCommandBuffer> cb, id drawable) {
    if (!gActive || !gPostEnabled || tShimInternal || !drawable) return;
    if (cb.status != MTLCommandBufferStatusNotEnqueued) return;
    id<CAMetalDrawable> dr = (id<CAMetalDrawable>)drawable;
    id<MTLTexture> dst = dr.texture;
    if (!dst) return;
    NSUInteger w = dst.width, h = dst.height;
    if (w == 0 || h == 0) return;
    MTLPixelFormat fmt = dst.pixelFormat;
    CAMetalLayer *layer = dr.layer;
    id<MTLDevice> dev = layer.device;
    if (!dev) return;

    tShimInternal = YES;
    @try {
        id<MTLRenderPipelineState> pso = postPipeline(dev, fmt);
        if (!pso) return;
        id<MTLTexture> tmp = postTexture(&gPostTexCache, dev, @"T", w, h, fmt, MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead);
        if (!tmp) return;
        id<MTLTexture> hist = nil;
        if (gMFAA) {
            hist = postTexture(&gPostHistCache, dev, @"H", w, h, fmt, MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget);
            if (!hist) return;
        }
        // 1) drawable → tmp
        id<MTLBlitCommandEncoder> blit = [cb blitCommandEncoder];
        [blit copyFromTexture:dst sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(w, h, 1)
                    toTexture:tmp destinationSlice:0 destinationLevel:0 destinationOrigin:MTLOriginMake(0, 0, 0)];
        [blit endEncoding];
        // 2) tmp (+ hist) → drawable 屏幕空间后处理
        MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
        rp.colorAttachments[0].texture = dst;
        rp.colorAttachments[0].loadAction = MTLLoadActionDontCare;
        rp.colorAttachments[0].storeAction = MTLStoreActionStore;
        id<MTLRenderCommandEncoder> enc = [cb renderCommandEncoderWithDescriptor:rp];
        [enc setRenderPipelineState:pso];
        [enc setFragmentTexture:tmp atIndex:0];
        if (hist) [enc setFragmentTexture:hist atIndex:1];
        PostParams p;
        memset(&p, 0, sizeof(p));
        p.texel[0] = 1.0f / (float)w; p.texel[1] = 1.0f / (float)h;
        p.size[0] = (float)w; p.size[1] = (float)h;
        p.fxaa = gFXAA ? 1.0f : 0.0f;
        p.sharpen = gSharpen ? 1.0f : 0.0f;
        p.aoStr = (gAO == 2) ? 1.4f : ((gAO == 1) ? 0.9f : 0.0f);
        p.aoRadius = (gAO == 2) ? 3.0f : 2.0f;
        p.linearize = (gGamma && !pixelFormatIsSRGB(fmt)) ? 1.0f : 0.0f;
        p.mfaa = gMFAA ? 1.0f : 0.0f;
        p.frame = (float)(gPostFrame & 0xFFFF);
        float vrs = 0.0f;
        if (gVrVrs == 1) vrs = 1.0f;
        else if (gVrVrs == 2 && (unsigned long long)w * (unsigned long long)h >= 1920ull * 1080ull) vrs = 1.0f;
        p.vrs = vrs;
        [enc setFragmentBytes:&p length:sizeof(p) atIndex:0];
        [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
        [enc endEncoding];
        if (hist) {
            id<MTLBlitCommandEncoder> b2 = [cb blitCommandEncoder];
            [b2 copyFromTexture:dst sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0, 0, 0) sourceSize:MTLSizeMake(w, h, 1)
                      toTexture:hist destinationSlice:0 destinationLevel:0 destinationOrigin:MTLOriginMake(0, 0, 0)];
            [b2 endEncoding];
        }
        gPostFrame++;
    } @catch (NSException *e) {
        shimlog(@"post exception: %@", e.reason);
    } @finally {
        tShimInternal = NO;
    }
}

// MARK: - CAMetalLayer 覆盖（vsync / triple / bgFps / framebufferOnly）

static BOOL forceSyncOn(void) { return gVsync != 0; }

static id hookLayerInit(id self, SEL _cmd) {
    id r = ((id (*)(id, SEL))gOrigLayerInit)(self, _cmd);
    if (r && gActive) {
        if (gTriple != 0) {
            ((void (*)(id, SEL, NSUInteger))objc_msgSend)(r, @selector(setMaximumDrawableCount:), (NSUInteger)gTriple);
        }
        if (gVsync >= 0 && gOrigSetDisplaySync) {
            ((void (*)(id, SEL, BOOL))gOrigSetDisplaySync)(r, @selector(setDisplaySyncEnabled:), forceSyncOn());
        }
        if (gPostEnabled && gOrigSetFramebufferOnly) {
            ((void (*)(id, SEL, BOOL))gOrigSetFramebufferOnly)(r, @selector(setFramebufferOnly:), NO);
        }
    }
    return r;
}

static void hookSetDisplaySync(id self, SEL _cmd, BOOL v) {
    ((void (*)(id, SEL, BOOL))gOrigSetDisplaySync)(self, _cmd, gActive ? forceSyncOn() : v);
}

static BOOL hookGetDisplaySync(id self, SEL _cmd) {
    if (!gActive) return ((BOOL (*)(id, SEL))gOrigGetDisplaySync)(self, _cmd);
    return forceSyncOn();
}

static void hookSetMaxDrawable(id self, SEL _cmd, NSUInteger n) {
    ((void (*)(id, SEL, NSUInteger))gOrigSetMaxDrawable)(self, _cmd, (gActive && gTriple != 0) ? (NSUInteger)gTriple : n);
}

static void hookSetFramebufferOnly(id self, SEL _cmd, BOOL v) {
    ((void (*)(id, SEL, BOOL))gOrigSetFramebufferOnly)(self, _cmd, (gActive && gPostEnabled) ? NO : v);
}

// 后台帧率限制
typedef CFArrayRef (*CGWindowListCopyWindowInfo_t)(uint32_t, uint32_t);

static int frontmostWindowPID(void) {
    static CGWindowListCopyWindowInfo_t fn = NULL;
    static BOOL tried = NO;
    if (!tried) {
        tried = YES;
        fn = (CGWindowListCopyWindowInfo_t)dlsym(RTLD_DEFAULT, "CGWindowListCopyWindowInfo");
    }
    if (!fn) return -1;
    CFArrayRef arr = fn(1, 0);
    if (!arr) return -1;
    int pid = -1;
    if (CFArrayGetCount(arr) > 0) {
        NSDictionary *w = (__bridge NSDictionary *)CFArrayGetValueAtIndex(arr, 0);
        if ([w isKindOfClass:[NSDictionary class]]) {
            id n = w[@"kCGWindowOwnerPID"];
            if ([n isKindOfClass:[NSNumber class]]) pid = [n intValue];
        }
    }
    CFRelease(arr);
    return pid;
}

static id hookNextDrawable(id self, SEL _cmd) {
    static CFAbsoluteTime lastCheck = 0;
    static BOOL isFront = YES;
    if (gActive && gBgFps > 0) {
        CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
        if (now - lastCheck > 0.20) {
            lastCheck = now;
            int fp = frontmostWindowPID();
            isFront = (fp < 0) ? YES : (fp == getpid());
        }
        if (!isFront) {
            static uint64_t nextAllowed = 0;
            uint64_t interval = 1000000000ull / (uint64_t)gBgFps;
            uint64_t t = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
            if (nextAllowed == 0 || t >= nextAllowed + interval) {
                nextAllowed = t + interval;
            } else {
                uint64_t waitNs = nextAllowed - t;
                nextAllowed += interval;
                usleep((useconds_t)(waitNs / 1000));
            }
        }
    }
    return ((id (*)(id, SEL))gOrigNextDrawable)(self, _cmd);
}

// MARK: - 命令行缓冲：present 后处理 + render pass MSAA

static void hookPresent1(id self, SEL _cmd, id drawable) {
    if (gActive && gPostEnabled && !tShimInternal) encodePostPass((id<MTLCommandBuffer>)self, drawable);
    ((void (*)(id, SEL, id))gOrigPresent1)(self, _cmd, drawable);
}

static void hookPresent2(id self, SEL _cmd, id drawable, double afterMinDur) {
    if (gActive && gPostEnabled && !tShimInternal) encodePostPass((id<MTLCommandBuffer>)self, drawable);
    ((void (*)(id, SEL, id, double))gOrigPresent2)(self, _cmd, drawable, afterMinDur);
}

static void hookPresent3(id self, SEL _cmd, id drawable, double atTime) {
    if (gActive && gPostEnabled && !tShimInternal) encodePostPass((id<MTLCommandBuffer>)self, drawable);
    ((void (*)(id, SEL, id, double))gOrigPresent3)(self, _cmd, drawable, atTime);
}

// 返回 YES 表示 rp 已被改成 MSAA 版本
static BOOL convertRenderPass(MTLRenderPassDescriptor *rp, id<MTLDevice> dev) {
    if (!rp || !dev || !gActive || !gMsaaEnabled) return NO;
    NSUInteger forced = msaaForcedBase();
    if (forced <= 1) return NO;
    if (![dev supportsTextureSampleCount:forced]) return NO;

    NSUInteger maxOrig = 1;
    BOOL anyTex = NO;
    for (NSUInteger i = 0; i < 8; i++) {
        MTLRenderPassColorAttachmentDescriptor *ca = rp.colorAttachments[i];
        if (ca.texture) { anyTex = YES; maxOrig = MAX(maxOrig, ca.texture.sampleCount); }
    }
    if (!anyTex) return NO;
    NSUInteger target = MAX(maxOrig, forced);
    if (target == 1) return NO;
    if (![dev supportsTextureSampleCount:target]) return NO;
    if (target == maxOrig) return NO;

    id<MTLTexture> colorMSAA[8] = {nil};
    id<MTLTexture> colorResolve[8] = {nil};
    for (NSUInteger i = 0; i < 8; i++) {
        MTLRenderPassColorAttachmentDescriptor *ca = rp.colorAttachments[i];
        if (!ca.texture) continue;
        if (ca.texture.sampleCount >= target) continue;
        colorMSAA[i] = cachedMSAATexture(dev, ca.texture.pixelFormat, ca.texture.width, ca.texture.height, target, MTLTextureType2DMultisample);
        if (!colorMSAA[i]) return NO;
        colorResolve[i] = ca.resolveTexture ?: ca.texture;
    }
    id<MTLTexture> depthMSAA = nil, depthResolve = nil;
    if (rp.depthAttachment.texture && rp.depthAttachment.texture.sampleCount < target) {
        depthMSAA = cachedMSAATexture(dev, rp.depthAttachment.texture.pixelFormat, rp.depthAttachment.texture.width, rp.depthAttachment.texture.height, target, MTLTextureType2DMultisample);
        if (!depthMSAA) return NO;
        depthResolve = rp.depthAttachment.resolveTexture ?: rp.depthAttachment.texture;
    }
    id<MTLTexture> stencilMSAA = nil;
    if (rp.stencilAttachment.texture && rp.stencilAttachment.texture.sampleCount < target) {
        stencilMSAA = cachedMSAATexture(dev, rp.stencilAttachment.texture.pixelFormat, rp.stencilAttachment.texture.width, rp.stencilAttachment.texture.height, target, MTLTextureType2DMultisample);
        if (!stencilMSAA) return NO;
    }

    for (NSUInteger i = 0; i < 8; i++) {
        if (!colorMSAA[i]) continue;
        MTLRenderPassColorAttachmentDescriptor *ca = rp.colorAttachments[i];
        ca.texture = colorMSAA[i];
        ca.resolveTexture = colorResolve[i];
        ca.storeAction = MTLStoreActionMultisampleResolve;
    }
    if (depthMSAA) {
        rp.depthAttachment.texture = depthMSAA;
        rp.depthAttachment.resolveTexture = depthResolve;
        rp.depthAttachment.storeAction = MTLStoreActionMultisampleResolve;
        rp.depthAttachment.depthResolveFilter = MTLMultisampleDepthResolveFilterSample0;
    }
    if (stencilMSAA) {
        rp.stencilAttachment.texture = stencilMSAA;
        rp.stencilAttachment.storeAction = MTLStoreActionDontCare;
    }
    shimlog(@"renderpass -> %lux MSAA converted", (unsigned long)target);
    return YES;
}

static id hookRenderEnc(id self, SEL _cmd, MTLRenderPassDescriptor *rp) {
    if (gActive && gMsaaEnabled && !tShimInternal && rp) {
        id<MTLDevice> dev = [(id)self device];
        if (!dev) dev = rp.colorAttachments[0].texture.device;
        if (dev) {
            tShimInternal = YES;
            BOOL converted = NO;
            MTLRenderPassDescriptor *rp2 = nil;
            @try {
                rp2 = [rp copy];
                if (rp2) converted = convertRenderPass(rp2, dev);
            } @catch (NSException *e) {
                shimlog(@"renderpass convert exception: %@", e.reason);
            }
            tShimInternal = NO;
            if (converted) return ((id (*)(id, SEL, id))gOrigRenderEnc)(self, _cmd, rp2);
        }
    }
    return ((id (*)(id, SEL, id))gOrigRenderEnc)(self, _cmd, rp);
}

// MARK: - 管线创建拦截（强制 MSAA / alphaToCoverage）

static id modifyPipelineDescriptor(id desc) {
    if (!gActive || tShimInternal || !gMsaaEnabled || !desc) return desc;
    if (![desc isKindOfClass:[MTLRenderPipelineDescriptor class]]) return desc;
    MTLRenderPipelineDescriptor *d = desc;
    NSUInteger appN = d.rasterSampleCount ?: 1;
    NSUInteger forced = msaaForcedBase();
    NSUInteger target = MAX(appN, forced);
    BOOL need = NO;
    if (target != appN) need = YES;
    if (gAATrans > 0 && !d.alphaToCoverageEnabled) need = YES;
    if (!need) return desc;
    MTLRenderPipelineDescriptor *copy = [desc copy];
    if (![copy isKindOfClass:[MTLRenderPipelineDescriptor class]]) return desc;
    if (target != appN) copy.rasterSampleCount = target;
    if (gAATrans > 0) copy.alphaToCoverageEnabled = YES;
    shimlog(@"pipeline sampleCount %lu->%lu a2c=%d", (unsigned long)appN, (unsigned long)copy.rasterSampleCount, copy.alphaToCoverageEnabled ? 1 : 0);
    return copy;
}

static id hookNewPipeErr(id self, SEL _cmd, id desc, NSError **err) {
    id use = modifyPipelineDescriptor(desc);
    return ((id (*)(id, SEL, id, NSError **))gOrigNewPipeErr)(self, _cmd, use, err);
}

static id hookNewPipeOpt(id self, SEL _cmd, id desc, NSUInteger options, id *reflection, NSError **err) {
    id use = modifyPipelineDescriptor(desc);
    return ((id (*)(id, SEL, id, NSUInteger, id *, NSError **))gOrigNewPipeOpt)(self, _cmd, use, options, reflection, err);
}

// MARK: - 钩子安装

static BOOL gMetalHooksGoalReached = NO;
static BOOL gLayerHooksInstalled = NO;

static void installMetalHooks(void) {
    Class dev = NSClassFromString(@"NVMTLDevice");
    if (!dev) return;
    if (!gOrigNewSampler) swizzle(dev, @selector(newSamplerStateWithDescriptor:), (IMP)hookNewSamplerState, &gOrigNewSampler);
    if (gMsaaEnabled && !gOrigNewPipeErr) {
        swizzle(dev, @selector(newRenderPipelineStateWithDescriptor:error:), (IMP)hookNewPipeErr, &gOrigNewPipeErr);
        swizzle(dev, @selector(newRenderPipelineStateWithDescriptor:options:reflection:error:), (IMP)hookNewPipeOpt, &gOrigNewPipeOpt);
    }
    Class cb = NSClassFromString(@"NVMTLCommandBuffer");
    if (cb) {
        if (gPostEnabled && !gOrigPresent1) {
            swizzle(cb, @selector(presentDrawable:), (IMP)hookPresent1, &gOrigPresent1);
            swizzle(cb, @selector(presentDrawable:afterMinimumDuration:), (IMP)hookPresent2, &gOrigPresent2);
            swizzle(cb, @selector(presentDrawable:atTime:), (IMP)hookPresent3, &gOrigPresent3);
        }
        if (gMsaaEnabled && !gOrigRenderEnc) {
            swizzle(cb, @selector(renderCommandEncoderWithDescriptor:), (IMP)hookRenderEnc, &gOrigRenderEnc);
        }
    }
    if (!gMetalHooksGoalReached) {
        BOOL ok = gOrigNewSampler != NULL;
        if (gPostEnabled) ok = ok && gOrigPresent1 != NULL;
        if (gMsaaEnabled) ok = ok && gOrigRenderEnc != NULL && gOrigNewPipeErr != NULL;
        if (ok) {
            gMetalHooksGoalReached = YES;
            shimlog(@"metal hooks installed sampler=%d post=%d msaa=%d", gOrigNewSampler != NULL, gOrigPresent1 != NULL, gOrigRenderEnc != NULL);
        }
    }
}

static void installLayerHooks(void) {
    if (gVsync < 0 && gTriple == 0 && gBgFps == 0 && !gPostEnabled) return;
    if (gLayerHooksInstalled) return;
    Class cam = NSClassFromString(@"CAMetalLayer");
    if (!cam) {
        dlopen("/System/Library/Frameworks/QuartzCore.framework/QuartzCore", RTLD_LAZY);
        cam = NSClassFromString(@"CAMetalLayer");
    }
    if (!cam) { shimlog(@"CAMetalLayer not found; layer hooks skipped"); return; }
    gLayerHooksInstalled = YES;

    if (gVsync >= 0 || gTriple != 0 || gPostEnabled) {
        if (!gOrigLayerInit) swizzle(cam, @selector(init), (IMP)hookLayerInit, &gOrigLayerInit);
    }
    if (gVsync >= 0) {
        if (!gOrigSetDisplaySync) swizzle(cam, @selector(setDisplaySyncEnabled:), (IMP)hookSetDisplaySync, &gOrigSetDisplaySync);
        if (!gOrigGetDisplaySync) swizzle(cam, @selector(displaySyncEnabled), (IMP)hookGetDisplaySync, &gOrigGetDisplaySync);
    }
    if (gTriple != 0) {
        if (!gOrigSetMaxDrawable) swizzle(cam, @selector(setMaximumDrawableCount:), (IMP)hookSetMaxDrawable, &gOrigSetMaxDrawable);
    }
    if (gPostEnabled) {
        if (!gOrigSetFramebufferOnly) swizzle(cam, @selector(setFramebufferOnly:), (IMP)hookSetFramebufferOnly, &gOrigSetFramebufferOnly);
    }
    if (gBgFps > 0) {
        if (!gOrigNextDrawable) swizzle(cam, @selector(nextDrawable), (IMP)hookNextDrawable, &gOrigNextDrawable);
    }
    shimlog(@"layer hooks installed vsync=%d triple=%d bgFps=%d post=%d", gVsync, gTriple, gBgFps, gPostEnabled ? 1 : 0);
}

// MARK: - 镜像加载回调 + 构造函数

static void cmp_image_added(const struct mach_header *mh, intptr_t slide) {
    (void)slide;
    if (!gActive || !mh) return;
    Dl_info info;
    if (!dladdr((const void *)mh, &info) || !info.dli_fname) return;
    if (strstr(info.dli_fname, "NVMTLDriver")) installMetalHooks();
}

__attribute__((constructor)) static void cmp40hx_3dshim_init(void) {
    @autoreleasepool {
        loadShimConfig();
        if (!gActive) return;
        installLayerHooks();
        installMetalHooks();
        _dyld_register_func_for_add_image(cmp_image_added);
    }
}
