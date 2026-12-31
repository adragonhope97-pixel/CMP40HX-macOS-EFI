// ShimProbe.m — 验证 libcmp40hx3d.dylib 的全局覆盖效果：
//  1) 40HX 采样器：同一渲染（1px 条纹纹理大角度缩小）在注入+aniso=16 时输出方差明显下降（真各向异性生效）
//  2) CAMetalLayer: displaySyncEnabled / maximumDrawableCount 是否被强制成配置值
// 用法：ShimProbe <mode: render|layer>  （通过 DYLD_INSERT_LIBRARIES 注入 shim 并配合 CMP40HX_3D_OVERRIDE_CONF）
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#import <AppKit/AppKit.h>
#import <stdlib.h>
#import <math.h>

static id<MTLDevice> pick40HX(void) {
    for (id<MTLDevice> d in MTLCopyAllDevices()) {
        if ([d.name containsString:@"40HX"] || [d.name containsString:@"NVMTL"]) return d;
    }
    return nil;
}

static double gLastMean = -9;
static double renderVariance(void) {
    NSError *err = nil;
    id<MTLDevice> dev = pick40HX();
    if (!dev) { printf("RENDER no40hx\n"); return -1; }
    // 256x2 的 1px 竖条纹纹理（只有 base mip）
    const int TW = 256, TH = 2;
    uint8_t *px = malloc(TW * TH);
    for (int y = 0; y < TH; y++) for (int x = 0; x < TW; x++) px[y * TW + x] = (uint8_t)(x & 1 ? 255 : 0);
    MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR8Unorm width:TW height:TH mipmapped:NO];
    td.usage = MTLTextureUsageShaderRead;
    id<MTLTexture> tex = [dev newTextureWithDescriptor:td];
    [tex replaceRegion:MTLRegionMake2D(0, 0, TW, TH) mipmapLevel:0 withBytes:px bytesPerRow:TW];
    free(px);

    NSString *src = @"#include <metal_stdlib>\nusing namespace metal;\n"
        "struct VO { float4 pos [[position]]; };\n"
        "vertex VO vmain(uint vid [[vertex_id]]) { float2 p = float2((vid << 1) & 2, vid & 2); VO o; o.pos = float4(p * 2.0 - 1.0, 0, 1); return o; }\n"
        "fragment float4 fmain(VO in [[stage_in]], texture2d<float> tex [[texture(0)]], sampler s [[sampler(0)]]) {\n"
        "  float2 uv = in.pos.xy / float2(64.0, 64.0);\n"
        "  float v = tex.sample(s, float2(uv.x * 8.0 + 0.7 / 256.0, uv.y * 0.05)).r;\n"
        "  return float4(v, v, v, 1.0);\n"
        "}\n";
    id<MTLLibrary> lib = [dev newLibraryWithSource:src options:nil error:&err];
    if (!lib) { printf("RENDER lib_err=%s\n", err.localizedDescription.UTF8String); return -2; }
    id<MTLFunction> vf = [lib newFunctionWithName:@"vmain"];
    id<MTLFunction> ff = [lib newFunctionWithName:@"fmain"];
    MTLRenderPipelineDescriptor *pd = [[MTLRenderPipelineDescriptor alloc] init];
    pd.vertexFunction = vf; pd.fragmentFunction = ff;
    pd.colorAttachments[0].pixelFormat = MTLPixelFormatBGRA8Unorm;
    id<MTLRenderPipelineState> pso = [dev newRenderPipelineStateWithDescriptor:pd error:&err];
    if (!pso) { printf("RENDER pso_err=%s\n", err.localizedDescription.UTF8String); return -3; }
    MTLTextureDescriptor *rd = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:64 height:64 mipmapped:NO];
    rd.usage = MTLTextureUsageRenderTarget; rd.storageMode = MTLStorageModeShared;
    id<MTLTexture> rt = [dev newTextureWithDescriptor:rd];

    MTLSamplerDescriptor *sd = [[MTLSamplerDescriptor alloc] init];
    sd.minFilter = MTLSamplerMinMagFilterLinear; sd.magFilter = MTLSamplerMinMagFilterLinear;
    sd.mipFilter = MTLSamplerMipFilterNotMipmapped; sd.maxAnisotropy = 1;
    sd.sAddressMode = MTLSamplerAddressModeRepeat; sd.tAddressMode = MTLSamplerAddressModeClampToEdge;
    id<MTLSamplerState> ss = [dev newSamplerStateWithDescriptor:sd];

    MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
    rp.colorAttachments[0].texture = rt; rp.colorAttachments[0].loadAction = MTLLoadActionClear;
    rp.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1); rp.colorAttachments[0].storeAction = MTLStoreActionStore;
    id<MTLCommandQueue> q = [dev newCommandQueue];
    id<MTLCommandBuffer> cb = [q commandBuffer];
    id<MTLRenderCommandEncoder> enc = [cb renderCommandEncoderWithDescriptor:rp];
    [enc setRenderPipelineState:pso]; [enc setFragmentTexture:tex atIndex:0]; [enc setFragmentSamplerState:ss atIndex:0];
    [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [enc endEncoding];
    [cb commit]; [cb waitUntilCompleted];

    uint8_t *out = malloc(64 * 64 * 4);
    [rt getBytes:out bytesPerRow:64 * 4 fromRegion:MTLRegionMake2D(0, 0, 64, 64) mipmapLevel:0];
    double mean = 0; for (int i = 0; i < 64 * 64; i++) mean += out[i * 4] / 255.0; mean /= 64 * 64;
    double var = 0; for (int i = 0; i < 64 * 64; i++) { double d = out[i * 4] / 255.0 - mean; var += d * d; } var /= 64 * 64;
    free(out);
    gLastMean = mean;
    printf("RENDER mean=%.4f var=%.5f\n", mean, sqrt(var));
    return sqrt(var);
}


// ---- 强制 MSAA 测试：1x 管线 + 1x 离屏目标，注入后应被改写为 MSAA 并 resolve ----
static void msaaTest(BOOL withDepth) {
    NSError *err = nil;
    id<MTLDevice> dev = pick40HX();
    if (!dev) { printf("MSAA no40hx\n"); return; }
    NSString *src = withDepth
        ? @"#include <metal_stdlib>\nusing namespace metal;\nstruct VO{float4 pos [[position]];};\nvertex VO vmain(uint vid [[vertex_id]]){float2 p[3]={float2(0.1,0.1),float2(0.9,0.1),float2(0.1,0.9)};VO o;o.pos=float4(p[vid]*2.0-1.0,0.25,1);return o;}\nfragment float4 fmain(VO in [[stage_in]]){return float4(1,0,0,1);}\n"
        : @"#include <metal_stdlib>\nusing namespace metal;\nstruct VO{float4 pos [[position]];};\nvertex VO vmain(uint vid [[vertex_id]]){float2 p[3]={float2(0.1,0.1),float2(0.9,0.1),float2(0.1,0.9)};VO o;o.pos=float4(p[vid]*2.0-1.0,0,1);return o;}\nfragment float4 fmain(VO in [[stage_in]]){return float4(1,0,0,1);}\n";
    id<MTLLibrary> lib = [dev newLibraryWithSource:src options:nil error:&err];
    if (!lib) { printf("MSAA liberr\n"); return; }
    MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
    pd.vertexFunction = [lib newFunctionWithName:@"vmain"];
    pd.fragmentFunction = [lib newFunctionWithName:@"fmain"];
    pd.colorAttachments[0].pixelFormat = MTLPixelFormatBGRA8Unorm;
    pd.rasterSampleCount = 1;
    if (withDepth) pd.depthAttachmentPixelFormat = MTLPixelFormatDepth32Float;
    id<MTLRenderPipelineState> pso = [dev newRenderPipelineStateWithDescriptor:pd error:&err];
    if (!pso) { printf("MSAA psoerr %s\n", err.localizedDescription.UTF8String); return; }
    MTLTextureDescriptor *cd = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:64 height:64 mipmapped:NO];
    cd.usage = MTLTextureUsageRenderTarget; cd.storageMode = MTLStorageModeShared;
    id<MTLTexture> color = [dev newTextureWithDescriptor:cd];
    id<MTLTexture> depth = nil;
    if (withDepth) {
        MTLTextureDescriptor *dd = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatDepth32Float width:64 height:64 mipmapped:NO];
        dd.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead; dd.storageMode = MTLStorageModeShared;
        depth = [dev newTextureWithDescriptor:dd];
    }
    MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
    rp.colorAttachments[0].texture = color;
    rp.colorAttachments[0].loadAction = MTLLoadActionClear;
    rp.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1);
    rp.colorAttachments[0].storeAction = MTLStoreActionStore;
    if (withDepth) {
        rp.depthAttachment.texture = depth;
        rp.depthAttachment.loadAction = MTLLoadActionClear;
        rp.depthAttachment.clearDepth = 1.0;
        rp.depthAttachment.storeAction = MTLStoreActionStore;
    }
    MTLDepthStencilDescriptor *dsd = [MTLDepthStencilDescriptor new];
    dsd.depthCompareFunction = MTLCompareFunctionLessEqual; dsd.depthWriteEnabled = YES;
    id<MTLDepthStencilState> dss = [dev newDepthStencilStateWithDescriptor:dsd];
    id<MTLCommandQueue> q = [dev newCommandQueue]; id<MTLCommandBuffer> cb = [q commandBuffer];
    id<MTLRenderCommandEncoder> enc = [cb renderCommandEncoderWithDescriptor:rp];
    [enc setRenderPipelineState:pso];
    if (withDepth) [enc setDepthStencilState:dss];
    [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [enc endEncoding];
    [cb commit]; [cb waitUntilCompleted];
    uint8_t *out = malloc(64 * 64 * 4);
    [color getBytes:out bytesPerRow:256 fromRegion:MTLRegionMake2D(0, 0, 64, 64) mipmapLevel:0];
    int inter = 0, nz = 0;
    for (int i = 0; i < 64 * 64; i++) { int r = out[i * 4 + 2]; if (r > 10 && r < 245) inter++; if (r > 0) nz++; }
    int dw = 0;
    if (withDepth) {
        float *dp = malloc(64 * 64 * 4);
        [depth getBytes:dp bytesPerRow:256 fromRegion:MTLRegionMake2D(0, 0, 64, 64) mipmapLevel:0];
        for (int i = 0; i < 64 * 64; i++) if (dp[i] > 0.0f && dp[i] < 1.0f) dw++;
        free(dp);
    }
    printf("MSAA depth=%d status=%ld intermediate=%d nonBlack=%d depthWritten=%d\n", withDepth ? 1 : 0, (long)cb.status, inter, nz, dw);
    free(out);
}

// ---- 屏幕空间后处理测试：通过真实窗口 CAMetalLayer present 触发 present 钩子 ----
static void postTest(int frames, BOOL patterned) {
    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
    id<MTLDevice> dev = pick40HX();
    if (!dev) { printf("POST no40hx\n"); return; }
    NSError *err = nil;
    NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 128, 128) styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    NSView *v = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 128, 128)];
    v.wantsLayer = YES; w.contentView = v;
    CAMetalLayer *layer = [CAMetalLayer layer];
    layer.device = dev; layer.pixelFormat = MTLPixelFormatBGRA8Unorm; layer.drawableSize = CGSizeMake(128, 128);
    v.layer = layer;
    [w orderFrontRegardless];
    NSString *src = patterned
        ? @"#include <metal_stdlib>\nusing namespace metal;\nstruct VO{float4 pos [[position]];};\nvertex VO vmain(uint vid [[vertex_id]]){float2 p[3]={float2(0.1,0.1),float2(0.9,0.1),float2(0.1,0.9)};VO o;o.pos=float4(p[vid]*2.0-1.0,0,1);return o;}\nfragment float4 fmain(VO in [[stage_in]]){float2 q=in.pos.xy/128.0;float s=0.5+0.5*sin(q.x*180.0)*sin(q.y*150.0);float v=0.12+0.76*s;return float4(v,v,v,1);}\n"
        : @"#include <metal_stdlib>\nusing namespace metal;\nstruct VO{float4 pos [[position]];};\nvertex VO vmain(uint vid [[vertex_id]]){float2 p[3]={float2(0.1,0.1),float2(0.9,0.1),float2(0.1,0.9)};VO o;o.pos=float4(p[vid]*2.0-1.0,0,1);return o;}\nfragment float4 fmain(VO in [[stage_in]]){return float4(1.0,0.1,0.1,1);}\n";
    id<MTLLibrary> lib = [dev newLibraryWithSource:src options:nil error:&err];
    if (!lib) { printf("POST liberr %s\n", err.localizedDescription.UTF8String); return; }
    MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
    pd.vertexFunction = [lib newFunctionWithName:@"vmain"];
    pd.fragmentFunction = [lib newFunctionWithName:@"fmain"];
    pd.colorAttachments[0].pixelFormat = layer.pixelFormat;
    id<MTLRenderPipelineState> pso = [dev newRenderPipelineStateWithDescriptor:pd error:&err];
    if (!pso) { printf("POST psoerr %s\n", err.localizedDescription.UTF8String); return; }
    id<MTLCommandQueue> q = [dev newCommandQueue];
    for (int f = 0; f < frames; f++) {
        @autoreleasepool {
            id<CAMetalDrawable> dr = [layer nextDrawable];
            if (!dr) { printf("POST frame=%d nodrawable\n", f); break; }
            id<MTLTexture> tex = dr.texture;
            id<MTLCommandBuffer> cb = [q commandBuffer];
            MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
            rp.colorAttachments[0].texture = tex;
            rp.colorAttachments[0].loadAction = MTLLoadActionClear;
            rp.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1);
            rp.colorAttachments[0].storeAction = MTLStoreActionStore;
            id<MTLRenderCommandEncoder> enc = [cb renderCommandEncoderWithDescriptor:rp];
            [enc setRenderPipelineState:pso];
            [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
            [enc endEncoding];
            [cb presentDrawable:dr];
            [cb commit];
            [cb waitUntilCompleted];
            uint8_t *out = malloc(128 * 128 * 4);
            [tex getBytes:out bytesPerRow:512 fromRegion:MTLRegionMake2D(0, 0, 128, 128) mipmapLevel:0];
            int inter = 0, nz = 0; unsigned long long sum = 0; double mean = 0, var = 0;
            static double vals[16384];
            for (int i = 0; i < 128 * 128; i++) { int r = out[i * 4 + 2]; if (r > 10 && r < 245) inter++; if (r > 0) nz++; sum += (unsigned)r; mean += r; vals[i] = r; }
            mean /= 16384.0;
            for (int i = 0; i < 16384; i++) { double d = vals[i] - mean; var += d * d; } var /= 16384.0;
            printf("POST frame=%d status=%ld intermediate=%d nonBlack=%d sumR=%llu mean=%.2f var=%.1f\n", f, (long)cb.status, inter, nz, sum, mean, var);
            free(out);
        }
    }
}

// ---- VR 可变速率超级取样（固定注视点）测试：真实窗口 CAMetalLayer present → 读回中心/四角统计 ----
static void vrsTest(int w, int h) {
    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
    id<MTLDevice> dev = pick40HX();
    if (!dev) { printf("VRS no40hx\n"); return; }
    NSError *err = nil;
    NSWindow *win = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, w, h) styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
    NSView *v = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, w, h)];
    v.wantsLayer = YES; win.contentView = v;
    CAMetalLayer *layer = [CAMetalLayer layer];
    layer.device = dev; layer.pixelFormat = MTLPixelFormatBGRA8Unorm; layer.drawableSize = CGSizeMake(w, h);
    v.layer = layer;
    [win orderFrontRegardless];
    NSString *src = @"#include <metal_stdlib>\nusing namespace metal;\nstruct VO{float4 pos [[position]];};\n"
        "vertex VO vmain(uint vid [[vertex_id]]){float2 p=float2((vid<<1)&2,vid&2);VO o;o.pos=float4(p*2.0-1.0,0,1);return o;}\n"
        "fragment float4 fmain(VO in [[stage_in]]){int ix=int(in.pos.x);int iy=int(in.pos.y);float c=(((ix^iy)&1)?0.95:0.05);return float4(c,c,c,1);}\n";
    id<MTLLibrary> lib = [dev newLibraryWithSource:src options:nil error:&err];
    if (!lib) { printf("VRS liberr %s\n", err.localizedDescription.UTF8String); return; }
    MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
    pd.vertexFunction = [lib newFunctionWithName:@"vmain"];
    pd.fragmentFunction = [lib newFunctionWithName:@"fmain"];
    pd.colorAttachments[0].pixelFormat = layer.pixelFormat;
    id<MTLRenderPipelineState> pso = [dev newRenderPipelineStateWithDescriptor:pd error:&err];
    if (!pso) { printf("VRS psoerr %s\n", err.localizedDescription.UTF8String); return; }
    id<MTLCommandQueue> q = [dev newCommandQueue];
    id<CAMetalDrawable> dr = [layer nextDrawable];
    if (!dr) { printf("VRS nodrawable\n"); return; }
    id<MTLTexture> tex = dr.texture;
    id<MTLCommandBuffer> cb = [q commandBuffer];
    MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
    rp.colorAttachments[0].texture = tex;
    rp.colorAttachments[0].loadAction = MTLLoadActionClear;
    rp.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1);
    rp.colorAttachments[0].storeAction = MTLStoreActionStore;
    id<MTLRenderCommandEncoder> enc = [cb renderCommandEncoderWithDescriptor:rp];
    [enc setRenderPipelineState:pso];
    [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [enc endEncoding];
    [cb presentDrawable:dr];
    [cb commit];
    [cb waitUntilCompleted];
    NSUInteger bpr = (NSUInteger)w * 4;
    uint8_t *out = malloc(bpr * (NSUInteger)h);
    [tex getBytes:out bytesPerRow:bpr fromRegion:MTLRegionMake2D(0, 0, (NSUInteger)w, (NSUInteger)h) mipmapLevel:0];
    int B = 32;
    double cMean = 0, cVar = 0, kMean = 0, kVar = 0, cSum = 0, kSum = 0;
    int n = 0;
    double *vals = malloc(sizeof(double) * B * B * 5);
    int cv = 0, kv = 0;
    for (int y = h/2 - B/2; y < h/2 + B/2; y++) for (int x = w/2 - B/2; x < w/2 + B/2; x++) {
        double r = out[y * bpr + x * 4 + 2]; cMean += r; cSum += r; vals[cv++] = r; n++;
    }
    cMean /= n;
    for (int i = 0; i < cv; i++) { double d = vals[i] - cMean; cVar += d * d; } cVar /= cv;
    int m = 0;
    double *kvals = malloc(sizeof(double) * B * B * 4);
    int ox[4] = {0, w - B, 0, w - B}, oy[4] = {0, 0, h - B, h - B};
    for (int c = 0; c < 4; c++) for (int y = oy[c]; y < oy[c] + B; y++) for (int x = ox[c]; x < ox[c] + B; x++) {
        double r = out[y * bpr + x * 4 + 2]; kMean += r; kSum += r; kvals[kv++] = r; m++;
    }
    kMean /= m;
    for (int i = 0; i < kv; i++) { double d = kvals[i] - kMean; kVar += d * d; } kVar /= kv;
    printf("VRS w=%d h=%d centerMean=%.2f centerVar=%.1f centerSum=%.0f cornerMean=%.2f cornerVar=%.1f cornerSum=%.0f\n",
           w, h, cMean, cVar, cSum, kMean, kVar, kSum);
    free(vals); free(kvals); free(out);
}

// ---- 负 LOD 偏移（texLodBias）测试：默认采样器与显式 lodMinClamp=-2 的采样器各建一次 → 由 shim 日志验证改写 ----
static void lodTest(void) {
    id<MTLDevice> dev = pick40HX();
    if (!dev) { printf("LOD no40hx\n"); return; }
    NSError *err = nil;
    const int W = 256, H = 256;
    MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:W height:H mipmapped:YES];
    td.usage = MTLTextureUsageShaderRead; td.storageMode = MTLStorageModeShared;
    id<MTLTexture> tex = [dev newTextureWithDescriptor:td];
    for (int lvl = 0; lvl <= 8; lvl++) {
        int lw = W >> lvl, lh = H >> lvl; if (lw < 1) break;
        unsigned char val = (unsigned char)(lvl * 30);
        NSMutableData *mb = [NSMutableData dataWithLength:(NSUInteger)(lw * 4) * lh];
        unsigned char *mp = mb.mutableBytes;
        for (int i = 0; i < lw * lh; i++) { mp[i*4] = val; mp[i*4+1] = val; mp[i*4+2] = val; mp[i*4+3] = 255; }
        [tex replaceRegion:MTLRegionMake2D(0, 0, lw, lh) mipmapLevel:lvl withBytes:mp bytesPerRow:(NSUInteger)(lw * 4)];
    }
    NSString *src = @"#include <metal_stdlib>\nusing namespace metal;\nstruct VO{float4 pos [[position]];float2 uv;};\n"
        "vertex VO vmain(uint vid [[vertex_id]]){float2 p=float2((vid<<1)&2,vid&2);VO o;o.pos=float4(p*2.0-1.0,0,1);o.uv=float2(p.x,1.0-p.y);return o;}\n"
        "fragment float4 fmain(VO in [[stage_in]],texture2d<float> tex [[texture(0)]],sampler smp [[sampler(0)]]){float4 c=tex.sample(smp,in.uv);return float4(c.rgb,1);}\n";
    id<MTLLibrary> lib = [dev newLibraryWithSource:src options:nil error:&err];
    if (!lib) { printf("LOD liberr %s\n", err.localizedDescription.UTF8String); return; }
    MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
    pd.vertexFunction = [lib newFunctionWithName:@"vmain"];
    pd.fragmentFunction = [lib newFunctionWithName:@"fmain"];
    pd.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;
    id<MTLRenderPipelineState> pso = [dev newRenderPipelineStateWithDescriptor:pd error:&err];
    if (!pso) { printf("LOD psoerr %s\n", err.localizedDescription.UTF8String); return; }
    id<MTLCommandQueue> q = [dev newCommandQueue];
    double means[2] = {0, 0};
    for (int k = 0; k < 2; k++) {
        MTLSamplerDescriptor *sd = [[MTLSamplerDescriptor alloc] init];
        sd.minFilter = MTLSamplerMinMagFilterLinear; sd.magFilter = MTLSamplerMinMagFilterLinear;
        sd.mipFilter = MTLSamplerMipFilterLinear; sd.maxAnisotropy = 1;
        if (k == 1) sd.lodMinClamp = -2.0f; // 应用显式设定负 lodMinClamp
        id<MTLSamplerState> smp = [dev newSamplerStateWithDescriptor:sd];
        MTLTextureDescriptor *rd = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:64 height:64 mipmapped:NO];
        rd.usage = MTLTextureUsageRenderTarget; rd.storageMode = MTLStorageModeShared;
        id<MTLTexture> dst = [dev newTextureWithDescriptor:rd];
        id<MTLCommandBuffer> cb = [q commandBuffer];
        MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
        rp.colorAttachments[0].texture = dst; rp.colorAttachments[0].loadAction = MTLLoadActionClear;
        rp.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1); rp.colorAttachments[0].storeAction = MTLStoreActionStore;
        id<MTLRenderCommandEncoder> enc = [cb renderCommandEncoderWithDescriptor:rp];
        [enc setRenderPipelineState:pso];
        [enc setFragmentTexture:tex atIndex:0];
        [enc setFragmentSamplerState:smp atIndex:0];
        [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
        [enc endEncoding];
        [cb commit]; [cb waitUntilCompleted];
        uint8_t *out = malloc(64 * 64 * 4);
        [dst getBytes:out bytesPerRow:256 fromRegion:MTLRegionMake2D(0, 0, 64, 64) mipmapLevel:0];
        double s = 0; for (int i = 0; i < 64 * 64; i++) s += out[i * 4];
        means[k] = s / (64.0 * 64.0);
        free(out);
    }
    printf("LOD defaultMean=%.2f negMinMean=%.2f\n", means[0], means[1]);
}

int main(int argc, char **argv) {
    @autoreleasepool {
        NSString *mode = argc > 1 ? [NSString stringWithUTF8String:argv[1]] : @"render";
        if ([mode isEqualToString:@"render"]) { renderVariance(); return 0; }
        if ([mode isEqualToString:@"msaa"]) { msaaTest(NO); return 0; }
        if ([mode isEqualToString:@"msaadepth"]) { msaaTest(YES); return 0; }
        if ([mode isEqualToString:@"post"]) { postTest(argc > 2 ? atoi(argv[2]) : 1, NO); return 0; }
        if ([mode isEqualToString:@"postpat"]) { postTest(argc > 2 ? atoi(argv[2]) : 1, YES); return 0; }
        if ([mode isEqualToString:@"vrs"]) { vrsTest(argc > 2 ? atoi(argv[2]) : 256, argc > 3 ? atoi(argv[3]) : 256); return 0; }
        if ([mode isEqualToString:@"lod"]) { lodTest(); return 0; }
        if ([mode isEqualToString:@"injectcheck"]) {
            double v = renderVariance();
            CAMetalLayer *layer = [CAMetalLayer layer];
            layer.maximumDrawableCount = 3; layer.displaySyncEnabled = YES;
            const char *inj = getenv("DYLD_INSERT_LIBRARIES");
            NSString *out = [NSString stringWithFormat:@"injectcheck prog=%s injected=%d renderMean=%.4f renderVar=%.4f layerMaxDrawable=%lu layerSync=%d\n",
                             getprogname(), inj && strstr(inj, "libcmp40hx3d") ? 1 : 0, gLastMean, v,
                             (unsigned long)layer.maximumDrawableCount, (int)layer.displaySyncEnabled];
            [out writeToFile:@"/tmp/cmp40hx-injectcheck.txt" atomically:YES encoding:NSUTF8StringEncoding error:nil];
            return 0;
        }
        if ([mode isEqualToString:@"layer"]) {
            CAMetalLayer *layer = [CAMetalLayer layer];
            printf("LAYER init maximumDrawableCount=%lu displaySyncEnabled=%d\n",
                   (unsigned long)layer.maximumDrawableCount, (int)layer.displaySyncEnabled);
            layer.maximumDrawableCount = 3; layer.displaySyncEnabled = YES;
            printf("LAYER afterSet maximumDrawableCount=%lu displaySyncEnabled=%d\n",
                   (unsigned long)layer.maximumDrawableCount, (int)layer.displaySyncEnabled);
            layer.displaySyncEnabled = NO;
            printf("LAYER afterOff maximumDrawableCount=%lu displaySyncEnabled=%d\n",
                   (unsigned long)layer.maximumDrawableCount, (int)layer.displaySyncEnabled);
            return 0;
        }
        return 0;
    }
}
