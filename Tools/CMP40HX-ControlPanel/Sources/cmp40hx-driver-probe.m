// cmp40hx-driver-probe — 用于在 40HX (NVMTL) 上实测帧率限速与提交深度等驱动旋钮的小型探针。
// 用法：cmp40hx-driver-probe [fpsTargetSeconds]  —— 在 40HX Metal device 上循环 present 若干次，输出实测平均 FPS。
#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        setvbuf(stdout, NULL, _IONBF, 0);
        NSArray<id<MTLDevice>> *devs = MTLCopyAllDevices();
        id<MTLDevice> dev = nil;
        for (id<MTLDevice> d in devs) if ([d.name containsString:@"40HX"]) dev = d;
        if (!dev) dev = MTLCreateSystemDefaultDevice();
        NSApplication *app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];

        NSRect rect = NSMakeRect(20, 20, 64, 64);
        NSWindow *win = [[NSWindow alloc] initWithContentRect:rect styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        CAMetalLayer *layer = [CAMetalLayer layer];
        layer.device = dev;
        layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
        layer.drawableSize = CGSizeMake(64, 64);
        NSView *view = [[NSView alloc] initWithFrame:rect];
        view.wantsLayer = YES; view.layer = layer;
        win.contentView = view;
        [win orderFrontRegardless];

        id<MTLCommandQueue> q = [dev newCommandQueue];
        MTLClearColor clear = MTLClearColorMake(0.1, 0.8, 0.2, 1.0);
        // warmup
        for (int i = 0; i < 3; i++) {
            id<CAMetalDrawable> dr = [layer nextDrawable];
            if (!dr) { usleep(10000); continue; }
            MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
            rp.colorAttachments[0].texture = dr.texture;
            rp.colorAttachments[0].loadAction = MTLLoadActionClear;
            rp.colorAttachments[0].clearColor = clear;
            rp.colorAttachments[0].storeAction = MTLStoreActionStore;
            id<MTLCommandBuffer> cb = [q commandBuffer];
            id<MTLRenderCommandEncoder> enc = [cb renderCommandEncoderWithDescriptor:rp];
            [enc endEncoding];
            [cb presentDrawable:dr];
            [cb commit];
        }

        const char *logp = getenv("NVMTL_LOG_PATH");
        int total = 40;
        CFTimeInterval t0 = CACurrentMediaTime();
        for (int i = 0; i < total; i++) {
            @autoreleasepool {
                id<CAMetalDrawable> dr = [layer nextDrawable];
                if (!dr) { usleep(5000); continue; }
                MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
                rp.colorAttachments[0].texture = dr.texture;
                rp.colorAttachments[0].loadAction = MTLLoadActionClear;
                rp.colorAttachments[0].clearColor = clear;
                rp.colorAttachments[0].storeAction = MTLStoreActionStore;
                id<MTLCommandBuffer> cb = [q commandBuffer];
                id<MTLRenderCommandEncoder> enc = [cb renderCommandEncoderWithDescriptor:rp];
                [enc endEncoding];
                [cb presentDrawable:dr];
                [cb commit];
                [cb waitUntilCompleted];
            }
        }
        double dt = CACurrentMediaTime() - t0;
        double fps = dt > 0 ? total / dt : 0;
        const char *envlim = getenv("NVMTL_FPS_LIMIT");
        printf("{\"gpu\":\"%s\",\"frames\":%d,\"elapsed_s\":%.4f,\"measured_fps\":%.2f,\"env_fps_limit\":\"%s\"}\n",
               dev.name.UTF8String, total, dt, fps, envlim ? envlim : "(unset)");
        if (logp) printf("log_path=%s\n", logp);
        [win close];
        return 0;
    }
}
