// SpecTextTranslations.swift — 29 项 3D 设置「说明 / 典型使用情形」英文与繁体翻译
// 仅用于界面展示翻译，不改动 spec.desc / spec.scenarios 原中文与任何 map 逻辑。

import Foundation

enum SpecTextTranslations {
    static func desc(_ id: String, fallback: String, _ lang: AppLanguage) -> String {
        if lang == .zhHans { return fallback }
        if lang == .en { return en[id] ?? fallback }
        return tc[id] ?? fallback
    }

    static func scenarios(_ id: String, fallback: [String], _ lang: AppLanguage) -> [String] {
        if lang == .zhHans { return fallback }
        if lang == .en { return enScen[id] ?? fallback }
        return tcScen[id] ?? fallback
    }

    private static let en: [String: String] = [
        "sharpen": "Enhances edge contrast. Implemented by the Metal global override layer: before present, the drawable is copied to a temp texture, processed by an unsharp-mask shader (center minus 4-neighbor mean, x0.55, linear-light or encoded space per Gamma Correction) and written back. Global for CAMetalLayer Metal apps. Measured: patterned scene variance 4236.8 -> 5003.7.",
        "cudaGpus": "Metal, Vulkan (NVK) and OpenCL (CLVK) compute are verified on this Mac, but a CUDA runtime (libcuda) is not implemented. Kept for reference with no bogus options.",
        "cudaFallback": "Controls CUDA system-memory fallback when VRAM is full. This stack has no CUDA backend.",
        "openglGdi": "Windows-specific GDI / OpenGL ICD interoperability. macOS uses Quartz/Metal and has no GDI.",
        "openglGpu": "Chooses which GPU OpenGL apps use. CGL only enumerates GPUs bound to a WindowServer display alias (the panel is on Intel UHD 630, so only Intel and the software renderer appear by default); the headless 40HX is not in that list. Choosing Prefer CMP 40HX is implemented for real by the Metal global override layer (toggle on and press Apply): the injected library intercepts libGFXShared's display-alias-to-accelerator mapping and substitutes NVAccel (together with the NVAccel kext property IOGLBundleName=AppleMetalOpenGLRenderer), so CGL lists the 40HX GL renderer (id 0x01027f00, 8192 MB) and picks it by default. Measured: GL_VENDOR=NVIDIA, GL_RENDERER=NVIDIA CMP 40HX (NVMTL over NVIDIA CMP 40HX (NVK TU106-A)), GL_VERSION=4.1 Metal - 90.5, offscreen FBO clears and reads back correctly. Auto leaves the display GPU untouched. Applies to newly launched OpenGL apps; per-program overrides are supported.",
        "presentMethod": "Maps Windows Vulkan/OpenGL present selection to NVMTL inline present (NVMTL_PRESENT_INLINE=1) vs serial present queue (=0). Written to nvrm610.conf user block for newly launched NVMTL processes.",
        "tripleBuffer": "Controls the CAMetalLayer drawable pool depth. Implemented by the Metal global override layer: maximumDrawableCount is forced at layer init and on later writes — Off = 2 (double buffering), On = 3 (triple buffering), Auto = untouched. Verified on this Mac: injected tripleBuffer=2 yields 2 on init and stays 2 when the app sets 3. Applies to newly launched Metal apps.",
        "lowLatency": "Lowers CPU-to-GPU queueing latency via NVMTL in-flight depth and commit-ahead: Off = driver default (16 parts in flight, commit-ahead on); On = at most 2; Ultra = at most 1. Written to nvrm610.conf for new processes and verifiable in the G-SUB driver log receipt.",
        "aniso": "Improves sharpness of oblique textures. Implemented by the Metal global override layer: the injected libcmp40hx3d.dylib intercepts NVMTLDevice sampler creation on the 40HX and rewrites maxAnisotropy to the chosen factor (2x/4x/8x/16x with linear min/mag); Application-controlled passes through. Turn on the Metal global override layer switch and press Apply; applies to newly launched Metal apps (per-program values override global). Verified by a real render test (uninjected 0.200 -> injected aniso=4/16 0.498).",
        "bgMaxFps": "Limits frame rate while the app is not frontmost. Implemented by the Metal global override layer: nextDrawable on CAMetalLayer is intercepted and sleeps to the chosen interval (20/30/60 FPS) when this process does not own the frontmost window; full speed returns in foreground. Applies to newly launched apps presenting through CAMetalLayer; offscreen/compute-only rendering is unaffected.",
        "vsync": "Controls present synchronization. Implemented by the Metal global override layer: CAMetalLayer.displaySyncEnabled init/read/write are forced to the selected value — Off = NO (tearing allowed), On = YES, Adaptive = YES (macOS has no driver-style adaptive tearing control, so it equals On). Verified on this Mac: injected vsync=off yields NO on init and stays NO even when the app sets YES. Applies to newly launched CAMetalLayer Metal apps; OpenGL apps are not overridden.",
        "mfaa": "Approximation of multi-frame sampled AA. NVIDIA's MFAA alternates MSAA sample patterns per frame, which Metal does not expose; the override layer instead applies per-frame sub-pixel jitter (+/-0.25 px alternating) plus 50% history blending in the present post-pass — effectively multi-frame AA for CAMetalLayer Metal apps. Static edges get smoother; fast motion may ghost slightly. Measured: edge transition pixels 404 -> 604 across two frames (baseline 0/0).",
        "fxaa": "Screen-space edge AA. The override layer injects an FXAA pass before present (direction gradient + 3/4-neighbor blend, luma threshold 0.012) for all CAMetalLayer Metal apps without touching their render pipelines. Measured: hard-edge triangle intermediate edge pixels 0 -> 212. Blending space follows Gamma Correction.",
        "aaMode": "MSAA override mode: Application-controlled = untouched; Enhance = raise at least to the selected samples (2x when unset); Replace = force the selected samples. Implemented by intercepting 40HX pipeline creation (rewrites rasterSampleCount) and every render pass (replaces color/depth attachments with MSAA textures and resolves back: color MultisampleResolve, depth Sample0 resolve, stencil discarded). Verified 1x -> 4x on the 40HX (edge transition pixels 0 -> 152, depth resolved correctly). Only upgrades, never downgrades an app's higher MSAA. Experimental: affects every 40HX render pass in the process with real cost.",
        "aaGamma": "Chooses the color space of the screen-space post-pass blending: On = linearize samples (gamma 2.2 for non-sRGB drawables; sRGB drawables are linearized by hardware), process FXAA/AO/sharpen/temporal blend in linear light and convert back; Off = blend in encoded space. Like Windows gamma correction it is only observable while another post effect (FXAA/sharpen/AO/MFAA) is active. Verified: gamma on/off produce different pixels on a patterned scene.",
        "aaSamples": "Forced MSAA sample count. With AA Mode: Enhance uses max(2, this value); Replace forces this value (upgrade only); Application-controlled ignores it. The 40HX supports 1/2/4/8x; forced 4x produces real coverage edge pixels (0 -> 152).",
        "aaTransparency": "Transparency AA. Metal's equivalent is alphaToCoverage: the override layer forces alphaToCoverageEnabled=YES on 40HX pipelines and raises MSAA to at least the selected factor (2x/4x/8x; Off = untouched). Verified: 4x yields sampleCount=4, a2c=1 and coverage edges. Only materials whose fragment shader outputs alpha show a difference.",
        "maxFps": "Uses NVMTL's built-in frame-rate limiter NVMTL_FPS_LIMIT (equivalent to Windows Max Frame Rate). Verified: 30 → 30.00 FPS, 60 → 59.98 FPS, unlimited → 120.22 FPS. Global value writes to nvrm610.conf; program overrides merge into prog=fps entries.",
        "ambientOcc": "Screen-space approximation of ambient occlusion. Present-time has no depth buffer, so the override layer uses color-space AO: compares each pixel against the mean luminance of 8 neighbors and darkens it by the difference (Performance: strength 0.9 / radius 2 px; Quality: 1.4 / 3 px) before present, for all CAMetalLayer Metal apps. An approximation vs depth-based HBAO, but real darkening at creases (measured mean luma 40.07 -> 38.06).",
        "powerMode": "Uses RM command NV2080_CTRL_PERF_BOOST: Prefer Maximum Performance starts the cmp40hx-power-helper daemon holding BOOST_TO_MAX (powerboost=1); Adaptive/Optimal Power writes powerboost=0 to clear boost and let clocks drop at idle. Both verified status=0x0 on this 40HX GSP.",
        "shaderCache": "NVMTL caches translated SPIR-V on disk. Default limit is 2048MB. Mapping matches driver source: Disabled = NVMTL_SPVCACHE_OFF=1; N MB = NVMTL_SPVCACHE_MAX_MB=N; Unlimited = MAX_MB=0 (0 disables auto-trimming in source).",
        "texTrilinear": "Blends mip levels smoothly. Off forces 40HX samplers whose mipFilter is Nearest up to Linear (full trilinear; NotMipmapped samplers are untouched) through the Metal global override layer; On leaves the app samplers alone.",
        "texAnisoOpt": "Anisotropic sampling optimization switch. On = pass through (keeps Anisotropic Filtering / quality preset); Off = force maxAnisotropy=1 in the last sampler step (disables anisotropic filtering). Measured: aniso=16 renders 0.498; adding Off returns to the 0.200 (1x) baseline.",
        "texLodBias": "In Windows this option decides whether application negative LOD bias is allowed (Allow = apps can lower the sampling LOD for sharper textures; Clamp = negative bias is clamped to 0). Metal MTLSamplerDescriptor has no lodBias field, so the Metal global override layer implements it with lodMinClamp: Allow widens the 40HX sampler lodMinClamp from the default 0 to -4.0 (allows negative LOD sampling; a lower app value is kept); Clamp forces any negative lodMinClamp to 0 so LOD cannot go below mip0. Measured on this NVMTL: lodMinClamp clamping really works (values 2.5/3.0 sample mip2/mip3, reads 170 -> 157/145), but the current NVMTL backend normalizes negative lodMinClamp and negative sample bias to mip0 (lodMinClamp=-4 and 0 give identical render reads), so Allow vs Clamp is not visually observable on this driver stack yet — the setting is really written to the sampler state and will take effect once the backend handles negative LOD. Requires the Metal global override toggle + Apply; applies to newly launched Metal apps; per-program override supported.",
        "texQuality": "Overrides 40HX sampler filtering by quality preset through the Metal global override layer: High Quality = linear + full trilinear + 16x AF; Quality = linear + trilinear + at least 4x AF; Performance = bilinear + nearest mip (no trilinear, no AF); High Performance = nearest sampling. An explicit Anisotropic Filtering factor takes precedence. Verified by a real GPU render difference.",
        "threadOpt": "Controls background parallel shader translation/compilation concurrency: On = NVMTL_PIPELINE_THREADS=8 and PRETRANSLATE=4; Off = 1 and 1; Auto = driver default.",
        "vrVrs": "Windows VRSS renders each VR eye with full resolution in the fovea and a lower shading rate in the periphery. This machine has no VR headset and the 40HX has no display head, and NVMTL does not support native rasterization rate maps (supportsRasterizationRateMapWithLayerCount:1 = NO). The Metal global override layer therefore implements a fixed-fovea (screen-center ellipse) variable-rate sampling approximation in its pre-present post pass: Always On = for all CAMetalLayer apps the central area (normalized radius <= 0.42) keeps 1:1 full-rate pixels, blends smoothly from 0.42 to 0.92, and the outer area (>= 0.92) is a 2x2 neighborhood average at half rate (equivalent to a lower peripheral shading rate then upsampled); Auto = only when the drawable has at least 1920x1080 pixels; Off = untouched. Measured: with a high-frequency pattern the center pixels match the unrestricted output while corner pixels are 2x2-averaged with clearly lower variance (13110 -> 0.8). Requires the Metal global override toggle + Apply; applies to newly launched apps; per-program override supported.",
        "vrPreFrames": "Maps the Windows VR pre-rendered frames concept (in-flight queue depth) to the native NVMTL driver key NVMTL_GSUB_INFLIGHT (same key as Low Latency Mode): Off = not involved; 1/2/4/8 = cap in-flight GPU submissions. When both are set the smaller value wins. Written to the nvrm610.conf user block, driver-wide for all newly launched NVMTL processes (not limited to VR).",
        "metalFX": "Chooses who executes MetalFX calls in target apps. Default (application decides) writes no driver keys: apps use the system MetalFX.framework path (verified on this 40HX: Spatial 2.49x, Temporal 1.13x). Driver-native options write NVMTL_DLSS=1 (plus optional NVMTL_DLSS_FG=1 for Frame Generation and NVMTL_DLSS_RR=1 for Ray Reconstruction): the NVMTL built-in hooks hand the app MetalFX Temporal / Frame Interpolator / Denoised scalers to NVIDIA DLSS. The hooks are opt-in by runtime files under /Library/NullMoth/dlss (ngx/ and snippets/); without them the driver logs that the files are not installed and falls back to the system MetalFX path. Global values go to the nvrm610.conf user block for all newly launched NVMTL apps; per-program overrides are passed through the environment (NVMTL_PROCESS_ENV=1) when launched with the profile."
    ]

    private static let tc: [String: String] = [
        "sharpen": "增強邊緣對比。由 Metal 全域覆蓋層實現：呈現前把 drawable 拷入暫存紋理，經非銳化遮罩 shader（中心與四鄰域均值差 ×0.55，色彩空間由灰度糾正決定）後寫回。對 CAMetalLayer Metal 應用全域生效。實測：圖案場景方差 4236.8→5003.7。",
        "cudaGpus": "本機計算堆疊已驗證 Metal、Vulkan(NVK)、OpenCL(CLVK)，但 CUDA 執行階段（libcuda）未實作。本項保留作 Windows 版對照，不提供無效選項。",
        "cudaFallback": "控制 CUDA 顯存不足時是否回退到系統記憶體。本堆疊無 CUDA 後端，不可選其他值。",
        "openglGdi": "Windows 專有的 GDI 與 OpenGL ICD 互操作選項。macOS 使用 Quartz/Metal，無 Windows GDI，本項不適用。",
        "openglGpu": "決定 OpenGL 應用使用哪塊 GPU。CGL 只枚舉 WindowServer 顯示別名對應的 GPU（本機螢幕接在 Intel UHD 630，預設只有 Intel 與軟體渲染器）；無顯示輸出的 40HX 不在該清單中。選擇「偏好 CMP 40HX」由「Metal 全域覆蓋層」真實生效（需開啟頂部總開關並按套用）：注入庫攔截 libGFXShared 的顯示別名→加速器映射並替換為 NVAccel（搭配 NVAccel kext 的 IOGLBundleName=AppleMetalOpenGLRenderer），CGL 即列出 40HX 的 GL 渲染器（id 0x01027f00，8192 MB）並預設選用。實測 GL_VENDOR=NVIDIA、GL_RENDERER=NVIDIA CMP 40HX (NVMTL over NVIDIA CMP 40HX (NVK TU106-A))、GL_VERSION=4.1 Metal - 90.5，離屏 FBO 清除/回讀正確。「自動」不改寫、保持顯示 GPU。僅對之後啟動且載入 OpenGL 的應用生效；程式設定可覆寫。",
        "presentMethod": "對應 Windows Vulkan/OpenGL 呈現方式，映射到 NVMTL 呈現動作的內聯立即執行（NVMTL_PRESENT_INLINE=1）與序列呈現佇列（=0）。寫入 nvrm610.conf 後對新啟動的 NVMTL 處理程序生效。",
        "tripleBuffer": "控制 CAMetalLayer 的 drawable 池深度。由 Metal 全域覆蓋層實現：在圖層初始化與後續設定時把 maximumDrawableCount 強制為所選值——關 = 2（雙緩衝）、開 = 3（三緩衝）、自動 = 不干預。真機驗證：注入 tripleBuffer=2 後初始化即為 2，應用設為 3 仍被強制為 2。對之後啟動的 Metal 應用生效。",
        "lowLatency": "降低 CPU 到 GPU 的排隊延遲：關 = 驅動預設（在途 16、提交提前開）；開 = 在途最多 2 部分；超高 = 在途最多 1 部分。寫入 nvrm610.conf 對新啟動 NVMTL 處理程序生效，可用實測驗證讀取 G-SUB 在途上限回執。",
        "aniso": "改善傾斜表面紋理的清晰度。由 Metal 全域覆蓋層實現：注入的 libcmp40hx3d.dylib 攔截 40HX 的 NVMTLDevice 取樣器建立，將 maxAnisotropy 改寫為所選倍率（2x/4x/8x/16x 並確保線性 min/mag）；「應用程式控制」放行。需開啟「Metal 全域覆蓋層」總開關並按套用；對之後啟動的 Metal 應用生效（程式設定可覆蓋全域）。已以真機渲染驗證（未注入 0.200 -> 注入 aniso=4/16 0.498）。",
        "bgMaxFps": "限制應用不在前台時的幀率。由 Metal 全域覆蓋層實現：攔截 CAMetalLayer 的 nextDrawable，當本處理程序不是目前前台視窗所屬程序時，按所選間隔（20/30/60 FPS）睡眠節流；回到前景立即恢復全速。對之後啟動且透過 CAMetalLayer 呈現的應用生效；離屏/純計算渲染不受影響。",
        "vsync": "控制呈現同步。由 Metal 全域覆蓋層實現：把 CAMetalLayer.displaySyncEnabled 的初始化/讀寫強制為所選值——關 = NO（允許撕裂）、開 = YES、自適應 = YES（macOS 無 Windows 式自適應撕裂控制，等同開啟）。真機驗證：注入 vsync=off 後初始化即為 NO，應用設回 YES 仍被強制為 NO。對之後啟動的 CAMetalLayer Metal 應用生效；OpenGL 應用不覆蓋。",
        "mfaa": "多幀取樣抗鋸齒近似。NVIDIA MFAA 逐幀交替 MSAA 取樣模板，Metal 無此介面；覆蓋層改在呈現後處理做幀間次像素抖動（±0.25px 交替）＋前幀 50% 歷史混合，等效多幀 AA，對 CAMetalLayer Metal 應用全域生效。靜態邊緣更平滑，快速運動可能輕微拖影。實測：兩幀邊緣過渡像素 404→604（基線 0/0）。",
        "fxaa": "螢幕空間邊緣抗鋸齒。覆蓋層在呈現前注入 FXAA 通道（方向梯度＋3/4 鄰域混合，亮度閾值 0.012），對所有 CAMetalLayer Metal 應用生效且不改動其渲染管線。實測：硬邊三角形邊緣過渡像素 0→212。混合色彩空間由灰度糾正決定。",
        "aaMode": "MSAA 覆寫模式：應用程式控制＝不改寫；提高＝至少提升到所選倍率（未選時 2x）；替換＝強制使用所選倍率。實作：攔截 40HX 管線建立（改寫 rasterSampleCount）與每個 render pass（顏色/深度附件換成 MSAA 紋理並解析回來：顏色 MultisampleResolve、深度 Sample0、模板丟棄）。已於 40HX 實測 1x→4x（邊緣過渡像素 0→152，深度正常解析）。只升級不降級應用自帶的更高 MSAA。實驗性：對該處理程序所有 40HX render pass 生效，開銷明顯。",
        "aaGamma": "決定螢幕空間後處理混合的色彩空間：開＝取樣先線性化（非 sRGB 目標 γ2.2；sRGB 由硬體自動線性化），於線性光下做 FXAA/AO/銳化/時域混合再轉回；關＝直接在編碼值空間混合。與 Windows 灰度糾正相同，僅在其他後處理（FXAA/銳化/AO/MFAA）啟用時才有可觀察差異。實測：圖案場景 gamma 開/關像素不同。",
        "aaSamples": "強制 MSAA 取樣數。配合 AA 模式：提高＝max(2, 本項)；替換＝強制本項（只升不降）；應用程式控制時不生效。40HX 支援 1/2/4/8x，強制 4x 產生真實覆蓋率邊緣像素（0→152）。",
        "aaTransparency": "透明度抗鋸齒。Metal 對應機制為 alphaToCoverage：覆蓋層在 40HX 管線上強制 alphaToCoverageEnabled=YES 並把 MSAA 至少提升到所選倍率（2x/4x/8x；關＝不改寫）。實測：4x 時 sampleCount=4、a2c=1 並出現覆蓋率邊緣。僅片元輸出 alpha 的材質有差異。",
        "maxFps": "使用 NVMTL 驅動內建限速器 NVMTL_FPS_LIMIT（對應 Windows Max Frame Rate）。本機實測：30 → 30.00 FPS、60 → 59.98 FPS、不限 → 120.22 FPS。全域值寫入 nvrm610.conf；程式設定值合併為「程式名=幀率」項同時生效。",
        "ambientOcc": "螢幕空間環境光遮蔽近似。呈現時拿不到深度緩衝，覆蓋層改用色彩空間 AO：以 8 方向鄰域平均亮度高於中心時按差值壓暗（效能：0.9／半徑 2px；品質：1.4／3px），在呈現前執行，對 CAMetalLayer Metal 應用全域生效。相對基於深度的 HBAO 屬近似，但對暗部交界有真實壓暗（實測平均亮度 40.07→38.06）。",
        "powerMode": "透過 RM 命令 NV2080_CTRL_PERF_BOOST 實現硬體升頻保持：「最高效能優先」啟動 cmp40hx-power-helper 守護持續請求 BOOST_TO_MAX；「自適應」/「最佳功率」寫入 powerboost=0 清除升頻讓 GPU 自動降頻。已實測 BOOST 與 CLEAR 均回傳 0x0。",
        "shaderCache": "NVMTL 將翻譯後的 SPIR-V 快取在磁碟，預設上限 2048MB。禁用 = NVMTL_SPVCACHE_OFF=1；指定 MB = NVMTL_SPVCACHE_MAX_MB=N；無限制 = MAX_MB=0（原始碼中 0 表示停用自動裁剪）。",
        "texTrilinear": "讓紋理在不同 mip 層間平滑過渡。「關」透過 Metal 全域覆蓋層把 40HX 取樣器中 mipFilter 為 Nearest 的強制提升為 Linear（完整三線性；NotMipmapped 不動）；「開」放行應用自身設定。",
        "texAnisoOpt": "各向異性取樣最佳化開關。開＝放行（保留各向異性過濾／品質檔）；關＝在取樣器覆寫最後強制 maxAnisotropy=1（停用各向異性）。實測：aniso=16 渲染 0.498；加上本項關回到 0.200（1x）基線。",
        "texLodBias": "Windows 驅動中本項決定是否允許應用使用負 LOD 偏移（允許 = 應用可把取樣 LOD 調低使紋理更銳；鎖定 = 負偏移鉗制到 0）。macOS 的 MTLSamplerDescriptor 沒有 lodBias 欄位，本面板在「Metal 全域覆蓋層」取樣器層用 lodMinClamp 實現：允許 = 把 40HX 取樣器 lodMinClamp 從預設 0 放寬為 -4.0（放行負 LOD 取樣，應用若設了更低值則保留）；鎖定（Clamp）= 強制把負的 lodMinClamp 鉗到 0。真機實測：NVMTL 上 lodMinClamp 鉗制真實生效（設 2.5/3.0 時取樣落到 mip2/mip3，讀數 170→157/145），但目前 NVMTL 後端把負 lodMinClamp 與負 sample bias 歸一化到 mip0（lodMinClamp=-4 與 0 畫面讀數一致），因此「允許」與「鎖定」目前在畫面差异不可觀察——本項按設定真實寫入取樣器狀態，後端修正後自動生效。 需開啟「Metal 全域覆蓋層」總開關並套用，對之後啟動的 Metal 應用生效。",
        "texQuality": "透過 Metal 全域覆蓋層按品質檔覆寫 40HX 取樣器過濾：高品質 = 線性 + 完整三線性 + 16x AF；品質 = 線性 + 三線性 + 至少 4x AF；效能 = 雙線性 + mip 最近鄰（無三線性、無 AF）；高效能 = 最近鄰取樣。若另設「各向異性過濾」具體倍率則以它為準。已以真機 GPU 渲染差異驗證。",
        "threadOpt": "對應後台並行編譯/翻譯管線的執行緒並發度：開 = 管線 8 執行緒、預翻譯 4；關 = 均為 1；自動 = 交回驅動預設。",
        "vrVrs": "Windows 的 VRSS 對 VR 頭顯每眼做「注視區全解析度、周邊低著色速率」的可變速率渲染。本機無 VR 頭顯、40HX 無顯示頭，且 NVMTL 實測不支援原生光柵化速率圖（supportsRasterizationRateMapWithLayerCount:1 = NO），本面板在「Metal 全域覆蓋層」呈現前的後處理通道實作固定注視點（螢幕中心橢圓）可變速率取樣近似：「始終開啟」= 全部 CAMetalLayer 應用——中心區（半徑 ≤0.42）維持 1:1 全速率原像素，0.42→0.92 平滑過渡，邊緣區（≥0.92）為 2×2 鄰域平均的 1/2 速率降取樣；「自動」= 僅當 drawable 像素數 ≥1920×1080 才啟用；「關」= 不處理。真機驗證：高頻圖案中心像素與未啟用時一致，四角邊緣像素被 2×2 平均、方差明顯下降（13110→0.8）。 需開啟「Metal 全域覆蓋層」總開關並套用，對之後啟動的應用生效。",
        "vrPreFrames": "把 Windows 的 VR 預渲染幀數概念（在途佇列深度）映射到 NVMTL 驅動原生鍵 NVMTL_GSUB_INFLIGHT（與低延時模式同鍵）：關＝不參與；1/2/4/8＝在途提交上限；兩者同時設定取較小值。寫入 nvrm610.conf 使用者區塊，對所有之後啟動的 NVMTL 處理程序全域生效（不限 VR）。",
        "metalFX": "決定目標應用 MetalFX 呼叫由誰執行。預設「由應用程式決定」不寫驅動鍵：應用走系統 MetalFX.framework 路徑（本機 40HX 已實測 Spatial 2.49×、Temporal 1.13× 可用）。驅動原生選項會寫入 NVMTL_DLSS=1（可選 NVMTL_DLSS_FG=1 幀生成、NVMTL_DLSS_RR=1 光線重建）：NVMTL 驅動內建鉤子會把應用的 MetalFX Temporal / Frame Interpolator / Denoised 縮放器交由 NVIDIA DLSS 原生管線執行。鉤子以 /Library/NullMoth/dlss（ngx/ 與 snippets/）執行時檔案為 opt-in；未安裝時驅動會記錄未安裝並回落系統 MetalFX 路徑。全域值寫入 nvrm610.conf 使用者區塊對所有之後啟動的 NVMTL 應用生效；程式設定的覆寫則在「以此程式設定啟動」時透過環境變數（NVMTL_PROCESS_ENV=1）僅對該程式生效。"
    ]

    private static let enScen: [String: [String]] = [
        "sharpen": ["Improves text/edge crispness at low resolution or low AA.", "Excessive sharpening causes halos; keep off or mild."],
        "cudaGpus": ["Use Metal/Vulkan/OpenCL compute on this stack.", "CUDA apps cannot run here without a CUDA runtime."],
        "cudaFallback": ["Only relevant if a CUDA runtime is added later."],
        "openglGdi": ["Only needed for legacy mixed GDI/OpenGL apps on Windows."],
        "openglGpu": ["Want OpenGL apps (games/tools/previewers) to default to the 40HX: set Prefer CMP 40HX and Apply.", "If a specific app misbehaves or performs poorly on the 40HX GL-over-Metal path: switch back to Auto and Apply, or override it for that program only in Program Settings."],
        "presentMethod": ["Inline present may reduce queue scheduling overhead.", "Switch back to Auto/Queued if an app shows present ordering anomalies."],
        "tripleBuffer": ["May help VSync frame pacing below half refresh rate on supported links."],
        "lowLatency": ["Ultra reduces input latency for competitive/high-FPS interaction.", "Depth 1 may lower peak FPS when GPU-bound; revert to Off then."],
        "aniso": ["Raise AF for blurry distant ground textures.", "16x AF has minimal cost on modern GPUs."],
        "bgMaxFps": ["Use Max Frame Rate or per-program Max Frame Rate instead."],
        "vsync": ["Turning VSync off lowers latency but may cause tearing on a display driven by that GPU."],
        "mfaa": ["Use hardware MSAA 1x/2x/4x/8x on macOS."],
        "fxaa": ["Enable AA inside the app's own graphics settings on macOS."],
        "aaMode": ["Switch modes to compare MSAA levels in the preview."],
        "aaGamma": ["Helps shimmering high-contrast edges look smoother."],
        "aaSamples": ["Choose 4x/8x for quality, 1x/2x for performance tests."],
        "aaTransparency": ["Simulates foliage/fence alpha-edge antialiasing."],
        "maxFps": ["Cap 30/60 FPS for older games or previews to cut 40HX power and fan noise."],
        "ambientOcc": ["Enable AO inside the game's own graphics menu."],
        "powerMode": ["Prefer Maximum Performance avoids clock dips under load at higher idle power.", "Adaptive lets idle power return to ~16W."],
        "shaderCache": ["Lower to 512MB/1024MB to save disk.", "Disable temporarily to troubleshoot cache corruption."],
        "texTrilinear": ["Reduces mip transition shimmer on distant angled textures."],
        "texAnisoOpt": ["Compare grazing-angle ground sharpness with AF on/off."],
        "texLodBias": ["Allow when you want application negative LOD bias to be permitted (sharper distant textures); Clamp to force negative LOD back to 0 when troubleshooting mip shimmer."],
        "texQuality": ["Compare ground texture detail between High Quality and High Performance."],
        "threadOpt": ["On speeds up parallel shader compilation on multi-core CPUs.", "Off reduces CPU contention when running many processes."],
        "vrVrs": ["Auto (enables at >=1080p) or Always On to save peripheral pixel shading on high-resolution rendering; Off for pixel-exact comparisons."],
        "vrPreFrames": ["Lower values reduce latency for VR headsets."],
        "metalFX": ["Use when an app (game/renderer) calls MetalFX Temporal, Frame Interpolator or Denoised Scaler and you want NVIDIA DLSS to serve it — set it globally or per program.", "To enable for a single app only, pick the combination in Program Settings for that program and leave others at Let the application decide.", "Without the DLSS runtime under /Library/NullMoth/dlss this setting changes nothing; apps keep using the system MetalFX path safely."]
    ]

    private static let tcScen: [String: [String]] = [
        "sharpen": ["較低解析度或低抗鋸齒檔位下提升邊緣觀感。", "銳化過高可能產生白邊，建議關閉或輕度使用。"],
        "cudaGpus": ["可使用 Metal/Vulkan/OpenCL 進行計算。"],
        "cudaFallback": ["若日後實作 CUDA 再映射分配策略。"],
        "openglGdi": ["僅 Windows 舊式 GDI/OpenGL 混繪軟體需要。"],
        "openglGpu": ["想讓 OpenGL 應用（遊戲/工具/預覽類程式）預設跑在 40HX：選「偏好 CMP 40HX」並套用。", "個別程式在 40HX 的 GL-over-Metal 路徑有相容或效能問題：改回「自動」並套用，或在「程式設定」中只對該程式關閉。"],
        "presentMethod": ["希望減少呈現排隊開銷時選內聯。", "出現呈現順序異常可切回自動或序列佇列。"],
        "tripleBuffer": ["VSync 下幀率常跌破刷新率一半時有幫助（需顯示鏈路支援）。"],
        "lowLatency": ["競技類或高幀率互動可試「超高」降低輸入延遲。", "GPU 瓶頸時深度 1 可能降低峰值幀率，此時改回「關」。"],
        "aniso": ["遠處地面紋理模糊時提高各向異性倍率。", "16x 各向異性在現代 GPU 上開銷很小。"],
        "bgMaxFps": ["限制單一程式幀率請用「最大幀速率」或程式設定。"],
        "vsync": ["關閉 VSync 延遲最低，但接在該 GPU 上的螢幕可能撕裂。"],
        "mfaa": ["macOS 請使用硬體 MSAA。"],
        "fxaa": ["macOS 上建議在應用自身畫質設定開抗鋸齒。"],
        "aaMode": ["切換預覽模式比較不同 MSAA 倍率畫質。"],
        "aaGamma": ["高對比明暗交界閃爍時開啟灰度校正改善過渡。"],
        "aaSamples": ["畫質優先選 4x/8x；效能測試選 1x/2x。"],
        "aaTransparency": ["模擬樹葉、圍欄等透明邊緣抗鋸齒。"],
        "maxFps": ["鎖定 30/60 FPS 跑舊遊戲或長時間預覽可降低功耗與風扇噪音。"],
        "ambientOcc": ["增強環境細節請在應用自身圖形設定開環境光遮蔽。"],
        "powerMode": ["跑分或高幀率負載選「最高效能優先」避免輕載降頻，但閒置功耗升高。", "日常待機切回「自適應」，釋放升頻後功耗回落約 16W。"],
        "shaderCache": ["磁碟空間緊張時降到 512MB/1024MB。", "排查著色器快取問題時可暫時「停用」測試。"],
        "texTrilinear": ["遠處斜向紋理地面開三線性可減少層級跳變閃爍。"],
        "texAnisoOpt": ["比較開關各向異性對掠射角地面清晰度的影響。"],
        "texLodBias": ["想放行應用負 LOD 偏移（遠景紋理更銳）時選「允許」；排查 mip 閃爍或想強制鉗制負 LOD 時選「鎖定（Clamp）」。"],
        "texQuality": ["對比效能優先與品質優先下地面紋理細節差異。"],
        "threadOpt": ["多核 CPU 開啟可加快並行著色器編譯。", "多開應用搶占 CPU 時可關到單執行緒。"],
        "vrVrs": ["高解析度全螢幕渲染想省邊緣像素著色開銷時選「自動」（≥1080p 才啟用）或「始終開啟」；畫質優先或做像素級對比時選「關」。"],
        "vrPreFrames": ["較低預渲染幀數對 VR 頭顯延遲更好。"],
        "metalFX": ["應用（遊戲/渲染器）使用 MetalFX Temporal、Frame Interpolator 或 Denoised Scaler，並希望由 NVIDIA DLSS 原生管線服務時：全域或按程式設定組合。", "只想對個別程式啟用：在「程式設定」中為該程式單獨選擇組合，其餘保持「由應用程式決定」。", "未安裝 DLSS 執行階段（/Library/NullMoth/dlss）時本項不改變行為，應用仍走系統 MetalFX 路徑，可安全保留預設。"]
    ]
}
