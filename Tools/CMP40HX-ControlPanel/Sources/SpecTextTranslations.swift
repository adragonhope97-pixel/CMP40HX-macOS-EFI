// SpecTextTranslations.swift — 28 项 3D 设置「说明 / 典型使用情形」英文与繁体翻译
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
        "sharpen": "Boosts edge contrast for crisper detail. macOS Metal/NVMTL has no Windows DRS image-sharpening injection, so this profile setting adjusts contrast/sharpening in the built-in 40HX 3D Preview.",
        "cudaGpus": "Metal, Vulkan (NVK) and OpenCL (CLVK) compute are verified on this Mac, but a CUDA runtime (libcuda) is not implemented. Kept for reference with no bogus options.",
        "cudaFallback": "Controls CUDA system-memory fallback when VRAM is full. This stack has no CUDA backend.",
        "openglGdi": "Windows-specific GDI / OpenGL ICD interoperability. macOS uses Quartz/Metal and has no GDI.",
        "openglGpu": "macOS OpenGL contexts bind to the display's IOFramebuffer (Intel UHD 630 here) and cannot be forced to a second GPU like Windows Optimus. The panel's Metal 3D Preview explicitly renders on the 40HX device; for other apps this records a preference.",
        "presentMethod": "Maps Windows Vulkan/OpenGL present selection to NVMTL inline present (NVMTL_PRESENT_INLINE=1) vs serial present queue (=0). Written to nvrm610.conf user block for newly launched NVMTL processes.",
        "tripleBuffer": "Smooths frame-buffer swaps under VSync. CAMetalLayer drawable pool size is managed by the app and macOS compositor; NVMTL has no standalone triple-buffer switch.",
        "lowLatency": "Lowers CPU-to-GPU queueing latency via NVMTL in-flight depth and commit-ahead: Off = driver default (16 parts in flight, commit-ahead on); On = at most 2; Ultra = at most 1. Written to nvrm610.conf for new processes and verifiable in the G-SUB driver log receipt.",
        "aniso": "Improves sharpness of oblique textures. Metal/Vulkan apps control AF per-sampler and NVMTL has no global AF override. Directly controls anisotropy (2x–16x) on the preview ground texture.",
        "bgMaxFps": "Windows drivers can limit FPS only while a window is in background. NVMTL_FPS_LIMIT matches by executable name (getprogname), not foreground/background state, so this is stored as reference; use Max Frame Rate for real limiting.",
        "vsync": "Controls render-to-refresh synchronization. Only applies when a display is connected to the NVIDIA GPU. Here the monitor is on Intel UHD 630 and 40HX has 0 display heads, so this affects the preview CAMetalLayer.displaySyncEnabled only.",
        "mfaa": "MFAA is an NVIDIA Windows-driver cross-frame jitter algorithm not implemented in NVMTL/NVK. Use hardware MSAA (Antialiasing - Setting) for real anti-aliasing preview.",
        "fxaa": "Screen-space edge AA post-process. macOS drivers cannot inject a global FXAA pass into arbitrary Metal/Vulkan apps. Real AA in the preview comes from hardware MSAA.",
        "aaMode": "Decides whether preview MSAA follows app choice (1x), enhanced (2x/4x blend) or overrides to the Antialiasing - Setting sample count. Other apps on macOS keep their internal settings.",
        "aaGamma": "Uses perceptual gamma correction when blending antialiased edges. Directly toggles gamma/sRGB conversion in the preview fragment shader.",
        "aaSamples": "Hardware MSAA sample count. Verified on this 40HX NVMTL device for 1x/2x/4x/8x. Directly changes preview render-target sampleCount and visible edge smoothness.",
        "aaTransparency": "Improves antialiasing of alpha-tested edges. Directly toggles isAlphaToCoverageEnabled on the preview pipeline.",
        "maxFps": "Uses NVMTL's built-in frame-rate limiter NVMTL_FPS_LIMIT (equivalent to Windows Max Frame Rate). Verified: 30 → 30.00 FPS, 60 → 59.98 FPS, unlimited → 120.22 FPS. Global value writes to nvrm610.conf; program overrides merge into prog=fps entries.",
        "ambientOcc": "Windows drivers can force HBAO+ onto supported apps. macOS Metal pipelines cannot have an external screen-space AO pass injected; stored in profile only.",
        "powerMode": "Uses RM command NV2080_CTRL_PERF_BOOST: Prefer Maximum Performance starts the cmp40hx-power-helper daemon holding BOOST_TO_MAX (powerboost=1); Adaptive/Optimal Power writes powerboost=0 to clear boost and let clocks drop at idle. Both verified status=0x0 on this 40HX GSP.",
        "shaderCache": "NVMTL caches translated SPIR-V on disk. Default limit is 2048MB. Mapping matches driver source: Disabled = NVMTL_SPVCACHE_OFF=1; N MB = NVMTL_SPVCACHE_MAX_MB=N; Unlimited = MAX_MB=0 (0 disables auto-trimming in source).",
        "texTrilinear": "Smoothly blends mip levels. Directly switches the preview sampler mipFilter (On = linear trilinear, Off = nearest) for immediate visual comparison on ground textures.",
        "texAnisoOpt": "When off, overrides anisotropy to 1x on the preview ground sampler even if Anisotropic Filtering is higher; when on uses the selected AF level.",
        "texLodBias": "Windows drivers allow negative LOD bias for sharper textures. Metal MTLSamplerDescriptor only has lodMinClamp/lodMaxClamp, so no global negative LOD bias; profile only.",
        "texQuality": "Switches the preview ground filter preset: High Quality = 16x AF + trilinear; Quality = 4x AF + trilinear; Performance = bilinear (no mip blend); High Performance = nearest (most visible pixelation).",
        "threadOpt": "Controls background parallel shader translation/compilation concurrency: On = NVMTL_PIPELINE_THREADS=8 and PRETRANSLATE=4; Off = 1 and 1; Auto = driver default.",
        "vrVrs": "VR per-lens variable-rate supersampling/shading. No VR headset attached and 40HX has no display heads; stored in profile only.",
        "vrPreFrames": "CPU pre-rendered queue depth for VR titles. Stored for reference only on this non-VR machine; use Low Latency Mode (NVMTL_GSUB_INFLIGHT) for regular 3D apps."
    ]

    private static let tc: [String: String] = [
        "sharpen": "增強影像邊緣對比使細節更清晰。macOS Metal/NVMTL 不提供 Windows DRS 的銳化注入介面，本項儲存於檔案並即時作用於「透過預覽調整影像設定」頁的 40HX 3D 預覽畫面。",
        "cudaGpus": "本機計算堆疊已驗證 Metal、Vulkan(NVK)、OpenCL(CLVK)，但 CUDA 執行階段（libcuda）未實作。本項保留作 Windows 版對照，不提供無效選項。",
        "cudaFallback": "控制 CUDA 顯存不足時是否回退到系統記憶體。本堆疊無 CUDA 後端，不可選其他值。",
        "openglGdi": "Windows 專有的 GDI 與 OpenGL ICD 互操作選項。macOS 使用 Quartz/Metal，無 Windows GDI，本項不適用。",
        "openglGpu": "macOS 的 OpenGL 視窗上下文綁定到螢幕所在的 IOFramebuffer（本機螢幕接在 Intel UHD 630），無法像 Windows Optimus 強制指定副顯卡。本面板 Metal 3D 預覽器會明確綁定 40HX 裝置渲染，其他應用僅記錄偏好。",
        "presentMethod": "對應 Windows Vulkan/OpenGL 呈現方式，映射到 NVMTL 呈現動作的內聯立即執行（NVMTL_PRESENT_INLINE=1）與序列呈現佇列（=0）。寫入 nvrm610.conf 後對新啟動的 NVMTL 處理程序生效。",
        "tripleBuffer": "三重緩衝用於平滑 VSync 下的幀緩衝切換。macOS CAMetalLayer drawable 池由應用與系統合成器管理，NVMTL 無獨立三重緩衝開關，本項僅保留於檔案。",
        "lowLatency": "降低 CPU 到 GPU 的排隊延遲：關 = 驅動預設（在途 16、提交提前開）；開 = 在途最多 2 部分；超高 = 在途最多 1 部分。寫入 nvrm610.conf 對新啟動 NVMTL 處理程序生效，可用實測驗證讀取 G-SUB 在途上限回執。",
        "aniso": "改善傾斜表面紋理的清晰度。macOS Metal/Vulkan 由應用內取樣器控制各向異性倍率，驅動不提供全域強制 AF 覆寫。本項即時控制預覽頁地面紋理的各向異性取樣（2x–16x）。",
        "bgMaxFps": "Windows 驅動可按視窗前後台狀態限制背景幀率；NVMTL 的 NVMTL_FPS_LIMIT 按執行檔名（getprogname）匹配，無法只對背景狀態限速。本項僅存檔供參考，實際限速請用「最大幀速率」。",
        "vsync": "控制 GPU 渲染速率與螢幕更新率的同步，僅適用於顯示器接在 NVIDIA GPU 時。本機螢幕接在 Intel UHD 630 且 40HX 顯示頭為 0，因此本項即時作用於預覽器的 displaySyncEnabled。",
        "mfaa": "MFAA 是 NVIDIA Windows 驅動專有的跨幀抖動取樣演算法，NVMTL/NVK 沒有實作。本項僅存檔對照，抗鋸齒預覽請用硬體 MSAA（平滑處理 - 設定）。",
        "fxaa": "螢幕空間邊緣平滑後處理。macOS 驅動無法向任意 Metal/Vulkan 應用注入全域 FXAA pass，預覽畫面的真實抗鋸齒由硬體 MSAA 提供。",
        "aaMode": "決定預覽頁是否使用應用自身抗鋸齒設定（1x）、提高設定（2x/4x 混合）或取代為「平滑處理 - 設定」指定的倍率。macOS 其他應用由自身設定決定。",
        "aaGamma": "在抗鋸齒混合時使用感知亮度（gamma）校正，使邊緣過渡自然。本項直接切換預覽器 fragment shader 的 gamma/sRGB 轉換開關。",
        "aaSamples": "硬體多重取樣抗鋸齒倍率。已實測 40HX NVMTL 支援 1x/2x/4x/8x MSAA，本項直接改變預覽渲染目標的 sampleCount，3D 標誌邊緣平滑度會真實改變。",
        "aaTransparency": "改善半透明 alpha 邊緣的平滑度，直接控制預覽管線的 isAlphaToCoverageEnabled。",
        "maxFps": "使用 NVMTL 驅動內建限速器 NVMTL_FPS_LIMIT（對應 Windows Max Frame Rate）。本機實測：30 → 30.00 FPS、60 → 59.98 FPS、不限 → 120.22 FPS。全域值寫入 nvrm610.conf；程式設定值合併為「程式名=幀率」項同時生效。",
        "ambientOcc": "Windows 驅動可為應用強制疊加 HBAO+，macOS Metal 渲染管線無法從外部注入螢幕空間 AO pass，本項僅記錄檔案。",
        "powerMode": "透過 RM 命令 NV2080_CTRL_PERF_BOOST 實現硬體升頻保持：「最高效能優先」啟動 cmp40hx-power-helper 守護持續請求 BOOST_TO_MAX；「自適應」/「最佳功率」寫入 powerboost=0 清除升頻讓 GPU 自動降頻。已實測 BOOST 與 CLEAR 均回傳 0x0。",
        "shaderCache": "NVMTL 將翻譯後的 SPIR-V 快取在磁碟，預設上限 2048MB。禁用 = NVMTL_SPVCACHE_OFF=1；指定 MB = NVMTL_SPVCACHE_MAX_MB=N；無限制 = MAX_MB=0（原始碼中 0 表示停用自動裁剪）。",
        "texTrilinear": "三線性過濾讓紋理在不同 mip 層間平滑過渡。本項即時切換預覽器取樣器的 mipFilter（開 = linear，關 = nearest），可在地面紋理上立即觀察差異。",
        "texAnisoOpt": "開啟時使用「各向異性過濾」指定的倍率；關閉時預覽地面取樣器降為 1x。macOS 無驅動全域強制覆寫。",
        "texLodBias": "Windows 驅動允許負 LOD 偏移使紋理更銳利。Metal 的 MTLSamplerDescriptor 只有 lodMinClamp/lodMaxClamp，本項僅存檔。",
        "texQuality": "即時切換預覽地面過濾組合：高品質 = 16x AF + 三線性；品質 = 4x AF + 三線性；效能 = 雙線性；高效能 = 最近鄰（像素顆粒最明顯）。",
        "threadOpt": "對應後台並行編譯/翻譯管線的執行緒並發度：開 = 管線 8 執行緒、預翻譯 4；關 = 均為 1；自動 = 交回驅動預設。",
        "vrVrs": "針對 VR 頭顯鏡片的可變速率著色/超級取樣。本機未連接 VR 頭顯且 40HX 無顯示頭，本項僅存檔對照。",
        "vrPreFrames": "VR 應用中 CPU 可提前準備排隊等待 GPU 的幀數。本機無 VR 顯示鏈路僅存檔；一般 3D 應用請用「低延時模式」調在途深度。"
    ]

    private static let enScen: [String: [String]] = [
        "sharpen": ["Improves text/edge crispness at low resolution or low AA.", "Excessive sharpening causes halos; keep off or mild."],
        "cudaGpus": ["Use Metal/Vulkan/OpenCL compute on this stack.", "CUDA apps cannot run here without a CUDA runtime."],
        "cudaFallback": ["Only relevant if a CUDA runtime is added later."],
        "openglGdi": ["Only needed for legacy mixed GDI/OpenGL apps on Windows."],
        "openglGpu": ["Check the preview's GPU badge to confirm it renders on 40HX."],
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
        "texLodBias": ["Profile record of a Windows sharpness preference."],
        "texQuality": ["Compare ground texture detail between High Quality and High Performance."],
        "threadOpt": ["On speeds up parallel shader compilation on multi-core CPUs.", "Off reduces CPU contention when running many processes."],
        "vrVrs": ["Meaningful only for VR headset rendering."],
        "vrPreFrames": ["Lower values reduce latency for VR headsets."]
    ]

    private static let tcScen: [String: [String]] = [
        "sharpen": ["較低解析度或低抗鋸齒檔位下提升邊緣觀感。", "銳化過高可能產生白邊，建議關閉或輕度使用。"],
        "cudaGpus": ["可使用 Metal/Vulkan/OpenCL 進行計算。"],
        "cudaFallback": ["若日後實作 CUDA 再映射分配策略。"],
        "openglGdi": ["僅 Windows 舊式 GDI/OpenGL 混繪軟體需要。"],
        "openglGpu": ["查看預覽器渲染裝置名可確認是否跑在 40HX 上。"],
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
        "texLodBias": ["偏好銳利遠景的 Windows 設定習慣記錄。"],
        "texQuality": ["對比效能優先與品質優先下地面紋理細節差異。"],
        "threadOpt": ["多核 CPU 開啟可加快並行著色器編譯。", "多開應用搶占 CPU 時可關到單執行緒。"],
        "vrVrs": ["僅在 VR 頭盔渲染場景有意義。"],
        "vrPreFrames": ["較低預渲染幀數對 VR 頭顯延遲更好。"]
    ]
}
