// GLProbe.c — 冒烟测试用 OpenGL 渲染器与上下文探针：
//   GLProbe          打印 CGLQueryRendererInfo 里所有 renderer id（LIST ...）
//   GLProbe ctx      用默认像素格式创建 GL 4.1 core 上下文并做离屏 FBO 清屏/回读（CTX ...）
// 用于验证「OpenGL 渲染 GPU = 偏好 CMP 40HX」经全局覆盖层（SLSAcceleratorForDisplayAlias 拦截）真实生效。
#define GL_SILENCE_DEPRECATION
#include <OpenGL/OpenGL.h>
#include <OpenGL/CGLRenderers.h>
#include <OpenGL/gl3.h>
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <unistd.h>
int main(int argc, char **argv) {
#ifdef GL_OUT_PATH
    { FILE *f = fopen(GL_OUT_PATH, "w"); if (f) dup2(fileno(f), 1); }
#endif
    CGLRendererInfoObj info; GLint n = 0;
    CGLError e = CGLQueryRendererInfo(0xFFFFFFFF, &info, &n);
    printf("LIST err=%d n=%d", e, n);
    if (e == 0) {
        for (int i = 0; i < n; i++) {
            GLint id = 0, acc = 0, online = 0, vram = 0;
            CGLDescribeRenderer(info, i, kCGLRPRendererID, &id);
            CGLDescribeRenderer(info, i, kCGLRPAccelerated, &acc);
            CGLDescribeRenderer(info, i, kCGLRPOnline, &online);
            CGLDescribeRenderer(info, i, kCGLRPVideoMemoryMegabytes, &vram);
            printf(" [%d]id=0x%08x accel=%d online=%d vram=%d", i, id, acc, online, vram);
        }
        CGLDestroyRendererInfo(info);
    }
    printf("\n");
    if (argc > 1 && !strcmp(argv[1], "ctx")) {
        CGLPixelFormatAttribute attrs[] = {
            kCGLPFAOpenGLProfile, (CGLPixelFormatAttribute)kCGLOGLPVersion_GL4_Core,
            kCGLPFAAllowOfflineRenderers, (CGLPixelFormatAttribute)0
        };
        CGLPixelFormatObj pf = NULL; GLint npf = 0;
        e = CGLChoosePixelFormat(attrs, &pf, &npf);
        if (e || !pf || npf == 0) { printf("CTX choose_err=%d npf=%d\n", e, npf); return 2; }
        CGLContextObj ctx = NULL;
        e = CGLCreateContext(pf, NULL, &ctx);
        if (e || !ctx) { printf("CTX create_err=%d\n", e); return 3; }
        CGLSetCurrentContext(ctx);
        printf("CTX vendor=%s renderer=%s version=%s\n",
               glGetString(GL_VENDOR), glGetString(GL_RENDERER), glGetString(GL_VERSION));
        GLuint fbo, rb; glGenFramebuffers(1, &fbo); glGenRenderbuffers(1, &rb);
        glBindFramebuffer(GL_FRAMEBUFFER, fbo); glBindRenderbuffer(GL_RENDERBUFFER, rb);
        glRenderbufferStorage(GL_RENDERBUFFER, GL_RGBA8, 64, 64);
        glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_RENDERBUFFER, rb);
        glViewport(0, 0, 64, 64); glClearColor(0.25f, 0.5f, 0.75f, 1.0f); glClear(GL_COLOR_BUFFER_BIT); glFinish();
        unsigned char px[4] = {0, 0, 0, 0};
        glReadPixels(32, 32, 1, 1, GL_RGBA, GL_UNSIGNED_BYTE, px);
        printf("CTX fbo=%d center=%d,%d,%d,%d err=0x%x\n",
               glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE, px[0], px[1], px[2], px[3], glGetError());
    }
    return 0;
}
