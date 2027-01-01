// AppSettings.swift — CMP40HX 控制面板全局设置（右上角「设置」弹窗）与多语言支持
// 支持：简体中文 / English / 繁體中文（即时切换，所有页面读取同一 AppSettings 实例）
// 其他设置：外观模式、启动默认页、侧栏状态栏与刷新间隔、开机自动启动(SMAppService)、侧栏分组显隐、恢复面板默认设置。

import Foundation
import AppKit
import ServiceManagement

enum AppLanguage: String, CaseIterable, Identifiable {
    case zhHans = "zh-Hans"
    case en = "en"
    case zhHant = "zh-Hant"

    var id: String { rawValue }
    var nativeName: String {
        switch self {
        case .zhHans: return "简体中文"
        case .en: return "English"
        case .zhHant: return "繁體中文"
        }
    }
}

final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private let ud = UserDefaults.standard

    @Published var language: AppLanguage { didSet { ud.set(language.rawValue, forKey: "cp.language") } }
    @Published var appearance: String { didSet { ud.set(appearance, forKey: "cp.appearance") } } // system / light / dark
    @Published var experimentalSignal: Bool { didSet { ud.set(experimentalSignal, forKey: "cp.experimentalSignal") } }
    @Published var startupCategory: String { didSet { ud.set(startupCategory, forKey: "cp.startupCategory") } }
    @Published var refreshSeconds: Double { didSet { ud.set(refreshSeconds, forKey: "cp.refreshSeconds") } }
    @Published var showSidebarFooterStatus: Bool { didSet { ud.set(showSidebarFooterStatus, forKey: "cp.showSidebarFooterStatus") } }
    @Published var showPerformanceGroup: Bool { didSet { ud.set(showPerformanceGroup, forKey: "cp.showPerformanceGroup") } }
    @Published var showPCIeGroup: Bool { didSet { ud.set(showPCIeGroup, forKey: "cp.showPCIeGroup") } }
    @Published var showDiagGroup: Bool { didSet { ud.set(showDiagGroup, forKey: "cp.showDiagGroup") } }
    @Published var launchAtLogin: Bool { didSet { applyLaunchAtLogin(launchAtLogin) } }
    @Published var settingsStatusNote = ""

    private var suppressLoginApply = false

    init() {
        let langRaw = ud.string(forKey: "cp.language") ?? AppLanguage.zhHans.rawValue
        language = AppLanguage(rawValue: langRaw) ?? .zhHans
        appearance = ud.string(forKey: "cp.appearance") ?? "system"
        experimentalSignal = ud.bool(forKey: "cp.experimentalSignal") // 默认 false：实验性信号切换不进侧栏
        startupCategory = ud.string(forKey: "cp.startupCategory") ?? "manage3D"
        let r = ud.double(forKey: "cp.refreshSeconds")
        refreshSeconds = r > 0 ? r : 1.0
        showSidebarFooterStatus = ud.object(forKey: "cp.showSidebarFooterStatus") as? Bool ?? true
        showPerformanceGroup = true
        showPCIeGroup = true
        showDiagGroup = true
        suppressLoginApply = true
        launchAtLogin = (SMAppService.mainApp.status == .enabled)
        suppressLoginApply = false
    }

    var colorScheme: ColorSchemeKind {
        switch appearance {
        case "light": return .light
        case "dark": return .dark
        default: return .system
        }
    }

    enum ColorSchemeKind { case system, light, dark }

    private func applyLaunchAtLogin(_ enable: Bool) {
        if suppressLoginApply { return }
        do {
            if enable {
                if SMAppService.mainApp.status != .enabled { try SMAppService.mainApp.register() }
            } else {
                if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            }
            settingsStatusNote = enable ? t("loginEnabledNote") : t("loginDisabledNote")
        } catch {
            suppressLoginApply = true
            launchAtLogin = !enable
            suppressLoginApply = false
            settingsStatusNote = String(format: t("loginFailFmt"), error.localizedDescription)
        }
    }

    func resetPanelDefaults() {
        experimentalSignal = false
        appearance = "system"
        startupCategory = "manage3D"
        refreshSeconds = 1.0
        showSidebarFooterStatus = true
        showPerformanceGroup = true
        showPCIeGroup = true
        showDiagGroup = true
        settingsStatusNote = t("resetDoneNote")
    }

    func t(_ key: String) -> String { L10n.ui(key, language) }
}

// MARK: - 多语言字符串表

enum L10n {
    static func ui(_ key: String, _ lang: AppLanguage) -> String {
        guard let e = strings[key] else { return key }
        switch lang {
        case .zhHans: return e.0
        case .en: return e.1
        case .zhHant: return e.2
        }
    }

    // value 三元组：(简体, English, 繁體)
    private static let strings: [String: (String, String, String)] = [
        "appTitle": ("CMP40HX 控制面板", "CMP40HX Control Panel", "CMP40HX 控制台"),
        "appSub": ("macOS 原生 · 对应 Windows 8.1.969.0", "Native macOS · parallels Windows 8.1.969.0", "macOS 原生 · 對應 Windows 8.1.969.0"),
        "settings": ("设置", "Settings", "設定"),
        "done": ("完成", "Done", "完成"),
        "close": ("关闭", "Close", "關閉"),
        "openAboutWindow": ("在弹窗中打开关于与功能对照", "Open About & Mapping Popup", "在彈窗中開啟關於與功能對照"),
        "aboutWindowTitle": ("关于 CMP40HX 控制面板", "About CMP40HX Control Panel", "關於 CMP40HX 控制台"),

        // Settings dialog tabs
        "stGeneral": ("通用", "General", "一般"),
        "stLanguage": ("语言", "Language", "語言"),
        "stExperimental": ("实验性功能", "Experimental", "實驗性功能"),
        "stAbout": ("关于", "About", "關於"),

        // General settings
        "appearance": ("外观模式", "Appearance", "外觀模式"),
        "appSystem": ("跟随系统", "System", "跟隨系統"),
        "appLight": ("浅色", "Light", "淺色"),
        "appDark": ("深色", "Dark", "深色"),
        "startupPage": ("启动默认页", "Default startup page", "啟動預設頁"),
        "footerStatus": ("侧栏底部显示实时链路/温度状态", "Show live PCIe & temperature in sidebar footer", "側邊欄底部顯示即時鏈路/溫度狀態"),
        "refreshInterval": ("硬件状态刷新间隔", "Hardware status refresh interval", "硬體狀態刷新間隔"),
        "refresh1s": ("1 秒（实时）", "1 second (real-time)", "1 秒（即時）"),
        "refresh2s": ("2 秒", "2 seconds", "2 秒"),
        "refresh5s": ("5 秒（省电）", "5 seconds (low power)", "5 秒（省電）"),
        "launchAtLogin": ("登录 macOS 后自动启动控制面板", "Launch control panel automatically at login", "登入 macOS 後自動啟動控制台"),
        "loginEnabledNote": ("已注册到 macOS 登录项（SMAppService）。", "Registered with macOS login items (SMAppService).", "已註冊到 macOS 登入項目（SMAppService）。"),
        "loginDisabledNote": ("已取消登录自动启动。", "Login auto-start disabled.", "已取消登入自動啟動。"),
        "loginFailFmt": ("登录项设置失败：%@", "Failed to update login item: %@", "登入項目設定失敗：%@"),
        "sidebarGroups": ("侧栏分组显隐（精简工作台）", "Sidebar section visibility (declutter sidebar)", "側邊欄分組顯隱（精簡工作台）"),
        "showPerfGroup": ("显示「性能」分组", "Show Performance section", "顯示「效能」分組"),
        "showPCIeGroup": ("显示「PCIe 链路」分组", "Show PCIe Link section", "顯示「PCIe 鏈路」分組"),
        "showDiagGroup": ("显示「诊断与压力测试」分组", "Show Diagnostics & Stress section", "顯示「診斷與壓力測試」分組"),
        "openSupportDir": ("打开面板配置与驱动日志目录", "Open profile & driver log folder", "開啟面板設定與驅動日誌目錄"),
        "resetPanel": ("恢复面板显示与设置默认值（不动驱动）", "Reset panel UI preferences (driver files untouched)", "還原面板顯示與設定預設值（不更動驅動）"),
        "resetDoneNote": ("已恢复面板界面偏好默认值（3D 驱动档案未改动）。", "Panel UI preferences reset (3D driver profiles untouched).", "已還原面板介面偏好預設值（3D 驅動檔案未更動）。"),

        // Language tab
        "langTitle": ("界面语言", "Interface Language", "介面語言"),
        "langDesc": ("切换后侧边栏、3D 设置、程序设置、预览页与设置弹窗立即改用所选语言。程序标识与已保存的 3D 参数值保持不变，不影响驱动映射。", "Sidebar, 3D settings, Program Settings, Preview and this dialog switch immediately. Stored 3D profile values and driver mappings are unchanged.", "切換後側邊欄、3D 設定、程式設定、預覽頁與設定彈窗立即改用所選語言。已儲存的 3D 參數值與驅動映射不受影響。"),

        // Experimental tab
        "expSignalTitle": ("显示与信号输出（DDC/CI 输入源切换）", "Display & Signal Output (DDC/CI input switching)", "顯示與信號輸出（DDC/CI 輸入源切換）"),
        "expBadge": ("实验性", "Experimental", "實驗性"),
        "expWarnShort": ("实验性功能 · 非技术人员不要使用", "EXPERIMENTAL · Not for non-technical users", "實驗性功能 · 非技術人員請勿使用"),
        "expWarnDetail": ("此功能通过 DDC/CI 直接向显示器发送输入源切换指令（核显 / J5 DVI / J1 DP）。当 40HX 没有正常视频信号输出时切到其通道，可能导致显示器黑屏、无信号或误切换其他输入源；虽然有默认 30 秒自动切回核显保护，仍仅供具备排障能力的技术人员测试。默认关闭且不在侧栏显示；开启后才会浮现在左侧边栏。", "Sends DDC/CI input-source commands directly to the monitor (iGPU / J5 DVI / J1 DP). Switching to an output with no valid video signal may blank the screen or select the wrong input. A 30s auto-revert guard exists, but this is for technicians only. Off by default and hidden from the sidebar; enabling adds it to the sidebar.", "此功能透過 DDC/CI 直接向顯示器發送輸入源切換指令（核顯 / J5 DVI / J1 DP）。切到無正常訊號的通道可能導致黑屏或誤切其他輸入源；雖有預設 30 秒自動切回核顯保護，仍僅供具備排障能力的技術人員測試。預設關閉且不進側邊欄；開啟後才會浮現在左側側邊欄。"),
        "expEnableSwitch": ("在侧栏显示「显示与信号输出」入口", "Show Display & Signal Output entry in sidebar", "在側邊欄顯示「顯示與信號輸出」入口"),
        "expOtherNote": ("其他实验性模块（如 40HX 跨 GPU 渲染管线）已收纳到「管理 3D 设置 › 程序设置」中，标注「程序设置即开启 40HX 独立渲染」。", "Other experimental modules (40HX dedicated render pipeline) now live under Manage 3D Settings › Program Settings.", "其他實驗性模組（40HX 跨 GPU 渲染管線）已收納至「管理 3D 設定 › 程式設定」中。"),

        // About tab / dialog
        "aboutVersion": ("版本", "Version", "版本"),
        "aboutHardware": ("当前 40HX 状态", "CMP 40HX Status", "目前 40HX 狀態"),
        "aboutBtnInTab": ("点击「关于」选项后弹出独立窗口展示应用信息、与 Windows 8.1.969.0 的功能拆解对照与开源/免责声明。若窗口被关闭，可点击下方按钮重新弹出。", "Click About in the left list to pop up a standalone window showing app info, Windows 8.1.969.0 feature mapping and disclaimers. Use the button below to bring it back.", "點擊左側「關於」選項會彈出獨立視窗顯示應用資訊、與 Windows 8.1.969.0 的功能拆解對照與免責聲明。若視窗被關閉，可點下方按鈕重新彈出。"),
        "whyNotRecompile": ("为什么不能把 Windows 控制面板直接重编译到 macOS", "Why the Windows NVIDIA Control Panel Cannot Be Recompiled for macOS", "為什麼不能把 Windows 控制台直接重編譯到 macOS"),
        "whyBody": ("参考包为 Microsoft Store x64 MSIX（NVIDIACorp.NVIDIAControlPanel 8.1.969.0）。其中只有 PE 二进制（nvcplui.exe 14.1MB、nvcpluir.dll 11.0MB、nvImage.dll、NvGpuUtilization.exe）与 AppxManifest/resources.pri，没有 C++/C#/XAML 源码。它依赖 WinRT/MFC、DXGI SetDisplayConfigOutputPath、NVAPI 与 Windows 内核显卡驱动，macOS 无对应接口，因此不可重编译或直接运行。本面板以原生 SwiftUI + IOKit/RUSD/RM 重新实现同类能力。", "The reference package is a Microsoft Store x64 MSIX (NVIDIACorp.NVIDIAControlPanel 8.1.969.0). It contains only compiled PE binaries (nvcplui.exe, nvcpluir.dll, nvImage.dll, NvGpuUtilization.exe) and resources — no source code. It depends on WinRT/MFC, DXGI SetDisplayConfigOutputPath, NVAPI and Windows kernel drivers, none of which exist on macOS. This app re-implements equivalent capabilities natively with SwiftUI + IOKit/RUSD/RM.", "參考包為 Microsoft Store x64 MSIX（NVIDIACorp.NVIDIAControlPanel 8.1.969.0）。其中只有 PE 二進位與資源檔，沒有原始碼，且依賴 WinRT/MFC、DXGI、NVAPI 與 Windows 核心驅動，macOS 無對應介面，無法重編譯或直接執行。本控制台以原生 SwiftUI + IOKit/RUSD/RM 重新實作同類能力。"),
        "mappingTitle": ("Windows 版功能 → macOS 原生实现对照", "Windows Control Panel → macOS Native Mapping", "Windows 版功能 → macOS 原生實作對照"),
        "disclaimer": ("本应用为技术研究用途的原生 macOS 实现，与 NVIDIA Corporation 无隶属或背书关系，不包含、不分发任何 Windows 二进制或 NVIDIA 商标图标；命名与 Bundle ID 沿用 40hxGen3 体系以规避冲突。硬件数据均由本机 IOKit / RUSD / RM 实时读取。", "Independent macOS research project; not affiliated with or endorsed by NVIDIA Corporation. Contains and distributes no Windows binaries or NVIDIA trademark icons. Hardware metrics are read live via IOKit / RUSD / RM.", "本應用為技術研究用途的原生 macOS 實作，與 NVIDIA Corporation 無隸屬或背書關係，不包含或分發任何 Windows 二進位或 NVIDIA 商標圖示。硬體數據均由本機 IOKit / RUSD / RM 即時讀取。"),

        // 3D pages chrome
        "manage3DTitle": ("管理 3D 设置", "Manage 3D Settings", "管理 3D 設定"),
        "previewPageTitle": ("通过预览调整图像设置", "Adjust Image Settings with Preview", "透過預覽調整影像設定"),
        "restoreDefaults": ("恢复默认设置", "Restore Defaults", "恢復預設設定"),
        "manageIntro": ("您可以更改全局 3D 设置，并建立特定程序的覆盖值。macOS 上各参数的实际生效通道见每项说明。", "Change global 3D settings and create per-program overrides. Actual macOS driver channels are noted per item.", "您可以更改全域 3D 設定，並建立特定程式的覆寫值。macOS 上各參數的實際生效通道見每項說明。"),
        "subGlobal": ("全局设置", "Global Settings", "全域設定"),
        "subProgram": ("程序设置", "Program Settings", "程式設定"),
        "dirtyHint": ("有未写入驱动的更改", "Unapplied changes to driver", "有未寫入驅動的更改"),
        "useFollowing": ("我要使用以下 3D 设置：", "I would like to use the following 3D settings:", "我要使用以下 3D 設定："),
        "apply": ("应用", "Apply", "套用"),
        "applyOnlyProfile": ("仅保存档案", "Save Profile Only", "僅儲存設定檔"),
        "discardChanges": ("放弃未写入更改", "Discard Unapplied", "放棄未寫入更改"),
        "applyFootnote": ("「应用」弹一次管理员密码框，写 nvrm610.conf 与电源模式；不影响正在运行的进程。", "Apply prompts once for admin password to write nvrm610.conf & power mode. Running processes unaffected.", "「套用」會彈一次管理員密碼框寫入 nvrm610.conf 與電源模式；不影響正在執行的處理程序。"),
        "tableLabel": ("设置(S):", "Settings(S):", "設定(S):"),
        "colFeature": ("功能", "Feature", "功能"),
        "colSetting": ("设置", "Setting", "設定"),
        "legendGreen": ("驱动 / 全局生效", "Driver / global", "驅動 / 全域生效"),
        "legendOrange": ("预览实时/档案", "Preview/profile", "預覽即時/檔案"),
        "legendGold": ("仅档案保留", "Profile only", "僅檔案保留"),
        "legendGray": ("本机不支持", "Unsupported", "本機不支援"),
        "followGlobal": ("跟随全局", "Use global setting", "跟隨全域"),
        "globalPrefix": ("全局: ", "Global: ", "全域: "),
        "descLabel": ("说明：", "Description:", "說明："),
        "scenLabel": ("典型的使用情形：", "Typical use cases:", "典型的使用情形："),

        // Program independent render banner
        "progIndepTitle": ("程序设置即开启 40HX 独立渲染", "Program Settings = Enable 40HX Dedicated Rendering", "程式設定即開啟 40HX 獨立渲染"),
        "progIndepBody": ("为指定程序配置独立的 40HX 渲染/计算档案并直接下发到 40HX 运行：上方按程序覆盖驱动参数（帧率上限可写入 nvrm610.conf 按程序名匹配），下方集成原「40 系跨 GPU 渲染」的 40HX 专属渲染管线、跨 GPU 像素自检与目标程序 40HX 负载实测。", "Configure a dedicated 40HX render/compute profile for a specific app and run it on the 40HX: per-program driver overrides above (FPS limit can be written per-process-name into nvrm610.conf), and the full 40HX render pipeline, cross-GPU pixel self-test and per-app 40HX load verification integrated below.", "為指定程式配置獨立的 40HX 渲染/計算檔案並直接下發到 40HX 運行：上方按程式覆寫驅動參數（幀率上限可寫入 nvrm610.conf 按程式名匹配），下方整合原「40 系跨 GPU 渲染」的 40HX 專屬渲染管線、跨 GPU 像素自檢與目標程式 40HX 負載實測。"),
        "selectProg": ("选择程序：", "Select a program:", "選擇程式："),
        "noProg": ("（尚未添加程序）", "(No programs added)", "（尚未新增程式）"),
        "addProg": ("添加程序…", "Add Program…", "新增程式…"),
        "removeProg": ("移除", "Remove", "移除"),
        "execNameLabel": ("执行名（驱动 getprogname 匹配名）：", "Executable name (matched by driver getprogname): ", "執行名（驅動 getprogname 匹配名）："),
        "pathLabel": ("路径：", " Path: ", "路徑："),
        "progHowTitle": ("程序档案生效方式说明", "How per-program profiles take effect", "程式檔案生效方式說明"),
        "applyProgConf": ("应用程序配置到驱动（写入程序帧率项）", "Apply Program Profile to Driver (FPS entry)", "套用程式設定到驅動（寫入程式幀率項）"),
        "launchWithProfile": ("以此程序配置启动（开启 40HX 独立渲染）", "Launch with This Profile (40HX Dedicated)", "以此程式設定啟動（開啟 40HX 獨立渲染）"),
        "readReceipt": ("读取该程序的驱动日志回执", "Read Program Driver Log Receipt", "讀取該程式的驅動日誌回執"),
        "syncTo40List": ("同步该程序到下方 40HX 负载实测", "Add Program to 40HX Load Test Below", "同步該程式到下方 40HX 負載實測"),
        "emptyProgHint": ("尚未添加程序。点击「添加程序…」选择 .app 应用或命令行可执行文件；添加后即可在此开启 40HX 独立渲染档案与负载实测。", "No program added yet. Click Add Program to pick a .app or executable, then enable its 40HX dedicated render profile and load test here.", "尚未新增程式。點擊「新增程式…」選擇 .app 或可執行檔；新增後即可在此開啟 40HX 獨立渲染檔案與負載實測。"),
        "verifyTitle": ("实测验证与驱动回执", "Live Verification & Driver Receipts", "實測驗證與驅動回執"),
        "clear": ("清空", "Clear", "清空"),
        "verifyIdleHint": ("点击「实测」按钮：内置探针会在 40HX Metal 设备上连续呈现 40 帧测真实帧率，并抓取驱动写出的日志（frame-rate limit / G-SUB 在途深度 / nvrm610.conf 读取记录）作为回执。", "Click a Verify button: the built-in probe presents 40 frames on the 40HX Metal device, measures real FPS and captures driver log receipts.", "點擊「實測」按鈕：內建探針會在 40HX Metal 裝置上連續呈現 40 幀測真實幀率，並抓取驅動寫出的日誌作為回執。"),
        "verifyBtn1": ("实测当前面板设置（探针，无需先写入）", "Test Current Panel Settings (Probe)", "實測目前面板設定（探針，無需先寫入）"),
        "verifyBtn2": ("实测已写入驱动的配置（读 nvrm610.conf）", "Test Written Driver Config (nvrm610.conf)", "實測已寫入驅動的設定（讀 nvrm610.conf）"),
        "verifyBtn3": ("验证电源模式对频率/功耗的影响", "Verify Power Mode Clock/Power Impact", "驗證電源模式對頻率/功耗的影響"),

        // Preview page
        "previewIntro": ("预览图像与渲染设置的变化，作为 Metal / Vulkan / OpenCL 硬件加速应用的参考。（40HX 显示头为 0，桌面应用自身画质仍以应用内设置为准。）", "Preview changes to image and rendering settings as a reference for Metal / Vulkan / OpenCL apps. (40HX has 0 display heads; other apps follow their own settings.)", "預覽影像與渲染設定的變化，作為 Metal / Vulkan / OpenCL 硬體加速應用的參考。（40HX 顯示頭為 0，其他應用自身畫質仍以應用內設定為準。）"),
        "perfThumb": ("性能:", "Performance:", "效能:"),
        "qualThumb": ("质量:", "Quality:", "品質:"),
        "refreshThumbs": ("刷新缩略图", "Refresh Thumbnails", "刷新縮圖"),
        "previewLabel": ("预览：", "Preview:", "預覽："),
        "renderingOn40": ("✓ 在 40HX GPU 上渲染", "✓ Rendering on 40HX GPU", "✓ 在 40HX GPU 上渲染"),
        "pause": ("暂停 (P)", "Pause (P)", "暫停 (P)"),
        "resume": ("继续 (P)", "Resume (P)", "繼續 (P)"),
        "whatDoINeed": ("我需要的是什么？", "What do I need?", "我需要的是什麼？"),
        "sliderHelp": ("向“性能”一端移动滑块以增加帧速率，但画面质量会出现下降。\n向“质量”一端移动滑块以改善图像质量，但可能会降低性能。", "Move the slider toward Performance to increase frame rate at the cost of image quality.\nMove toward Quality to improve image quality at the cost of performance.", "向「效能」一端移動滑桿以增加幀速率，但畫面品質會下降。\n向「品質」一端移動滑桿以改善影像品質，但可能降低效能。"),
        "radioApp": ("由 3D 应用程序决定", "Let the 3D application decide", "由 3D 應用程式決定"),
        "radioAdv": ("使用“高级 3D 图像”设置", "Use the advanced 3D image settings", "使用「進階 3D 影像」設定"),
        "viaAdvanced": ("通过高级设置", "Advanced settings", "透過進階設定"),
        "radioPref": ("使用我的优先选择，侧重于(M)：", "Use my preference emphasizing:", "使用我的偏好選擇，側重於(M)："),
        "perf": ("性能", "Performance", "效能"),
        "quality": ("质量", "Quality", "品質"),
        "prefPerf": ("偏性能", "Perf-leaning", "偏效能"),
        "balanced": ("平衡", "Balanced", "平衡"),
        "prefQual": ("偏质量", "Quality-leaning", "偏品質"),
        "writeDriverAdmin": ("写入驱动配置（管理员）", "Write to Driver (Admin)", "寫入驅動設定（管理員）"),

        // FanRenderTabs 40HX render panel
        "r40PipelineTitle": ("40HX 专属渲染管线（已在本机验证像素通路）", "40HX Dedicated Render Pipeline (pixel path verified)", "40HX 專屬渲染管線（已在本機驗證像素通路）"),
        "r40Stop": ("停止渲染预览", "Stop Render Preview", "停止渲染預覽"),
        "r40Start": ("启动 40HX 渲染预览", "Start 40HX Render Preview", "啟動 40HX 渲染預覽"),
        "r40BigWin": ("打开独立大窗口", "Open Standalone Window", "開啟獨立大視窗"),
        "r40SelfTest": ("跨 GPU 像素自检", "Cross-GPU Pixel Self-Test", "跨 GPU 像素自檢"),
        "r40Placeholder": ("点击「启动 40HX 渲染预览」观看实时霓虹隧道（100% 由 40HX 着色器渲染）", "Click Start 40HX Render Preview to view the neon tunnel (100% shaded on 40HX)", "點擊「啟動 40HX 渲染預覽」觀看即時霓虹隧道（100% 由 40HX 著色器渲染）"),
        "r40Stress": ("负载强度档位：", "Load stress level: ", "負載強度檔位："),
        "r40AppsTitle": ("添加指定程序（启动并实测其 40HX 负载）", "Specific Programs (launch and measure 40HX load)", "新增指定程式（啟動並實測其 40HX 負載）"),
        "r40NoApp": ("尚未添加程序。点击「添加程序…」选择一个 .app 或可执行文件。", "No programs yet. Click Add Program to pick a .app or executable.", "尚未新增程式。點擊「新增程式…」選擇一個 .app 或可執行檔。"),
        "launchNormal": ("常规启动", "Normal Launch", "常規啟動"),
        "launchEnv": ("带环境变量启动", "Launch with Env", "帶環境變數啟動"),
        "terminate": ("终止", "Terminate", "終止"),
        "envLabel": ("环境变量", "Env vars", "環境變數"),

        // misc sidebar/status
        "linkNotReady": ("链路未就绪", "Link not ready", "鏈路未就緒"),
        "driverReady": ("NVAccel 已就绪", "NVAccel ready", "NVAccel 已就緒"),
        "driverChecking": ("驱动检测中…", "Checking driver…", "驅動檢測中…"),
        "expPageWarnBody": ("当前页面为实验性 DDC/CI 信号源切换。非技术人员请立即在右上角「设置 → 实验性功能」中关闭此入口；试切请保持默认自动切回秒数，出现黑屏勿强制断电，等待自动切回核显。", "This page performs experimental DDC/CI input switching. Non-technical users should turn this entry off under Settings → Experimental (top-right). Keep auto-revert timer enabled and wait for revert if the screen goes black.", "目前頁面為實驗性 DDC/CI 信號源切換。非技術人員請立即在右上角「設定 → 實驗性功能」中關閉此入口；試切請保持自動切回秒數，出現黑屏勿強制斷電，等待自動切回核顯。"),

        // 启动宣传首图页
        "welcomeCrumbTitle": ("CMP40HX Gen3 · 宣传展示", "CMP40HX Gen3 · Showcase", "CMP40HX Gen3 · 宣傳展示"),
        "welcomeCrumbSub": ("本页仅在每次启动软件时初始显示，点击左侧任意功能即进入功能页", "Shown only on launch. Click any sidebar feature to begin.", "本頁僅在每次啟動時初始顯示，點擊左側任意功能即進入"),
        "welcomeTitle": ("CMP40HX Gen3 — Unlock the Potential", "CMP40HX Gen3 — Unlock the Potential", "CMP40HX Gen3 — Unlock the Potential"),
        "welcomeTagline": ("CMP 40HX 专业计算卡 PCIe Gen2→Gen3 全速解锁与 macOS 全能算力平台", "Unlock PCIe Gen2 → Gen3 bandwidth and full macOS compute potential on CMP 40HX.", "CMP 40HX 專業計算卡 PCIe Gen2→Gen3 全速解鎖與 macOS 全能算力平台"),
        "welcomeHighlights": ("GSP 固件加载与 GPU 初始化  ✅   ·   Metal / Vulkan / OpenCL 计算实测通过  ✅   ·   MetalFX Spatial / Temporal 超分  ✅   ·   PCIe Gen3 x16 解锁  ✅", "GSP & GPU init ✅  ·  Metal / Vulkan / OpenCL compute ✅  ·  MetalFX Spatial / Temporal ✅  ·  PCIe Gen3 x16 ✅", "GSP 載入與 GPU 初始化  ✅   ·   Metal / Vulkan / OpenCL 運算實測通過  ✅   ·   MetalFX Spatial / Temporal 超分  ✅   ·   PCIe Gen3 x16 解鎖  ✅"),
        "welcomeOpenGitHub": ("前往项目 GitHub（欢迎 Star / 贡献代码）", "Open Project on GitHub (Star / Contribute)", "前往專案 GitHub（歡迎 Star / 貢獻程式碼）"),
        "welcomeHint": ("提示：本宣传页每次启动仅显示一次，点击左侧任意功能后不再出现。", "This splash page appears once per launch and closes when you pick a feature.", "提示：本宣傳頁每次啟動僅顯示一次，點擊左側任意功能後不再出現。"),

        // 版本与检查更新
        "currentVersion": ("当前版本", "Current Version", "目前版本"),
        "checkUpdate": ("检查更新", "Check for Updates", "檢查更新"),
        "updateChecking": ("正在连接 GitHub 查询项目最新 Release…", "Querying GitHub for latest release…", "正在連線 GitHub 查詢最新 Release…"),
        "updateRepoNote": ("注：GitHub Releases 对应 EFI/工具箱发布版本；控制面板当前版本为 v1.05。", "Note: repo releases track EFI/toolbox releases; this control panel is v1.05.", "註：GitHub Releases 對應 EFI/工具箱版本；控制面板目前版本為 v1.05。"),
        "openReleasesPage": ("在浏览器中打开发布页", "Open Releases in Browser", "在瀏覽器開啟發布頁"),

        // MetalFX 超分页
        "mfxTitle": ("MetalFX 超分（CMP 40HX · NVMTL / NVK）", "MetalFX Upscaling (CMP 40HX · NVMTL / NVK)", "MetalFX 超分（CMP 40HX · NVMTL / NVK）"),
        "mfxSubtitle": ("Apple MetalFX.framework 的 Spatial / Temporal 缩放器在 40HX 上真实执行：960×540 渲染 → 2× 放大到 1920×1080。能力与数字均为本机实时探测/实测，不支持的项如实置灰。", "Apple MetalFX.framework Spatial / Temporal scalers run for real on the 40HX: render at 960×540 and upscale 2× to 1920×1080. Capabilities and numbers are probed/measured live; unsupported items are shown greyed out.", "Apple MetalFX.framework 的 Spatial / Temporal 縮放器在 40HX 上真實執行：960×540 渲染 → 2× 放大到 1920×1080。能力與數字均為本機即時探測/實測，不支援的項目如實置灰。"),
        "mfxBadgeLive": ("本机 40HX：Spatial / Temporal 均可用", "On this 40HX: Spatial & Temporal available", "本機 40HX：Spatial / Temporal 均可用"),
        "mfxCapsTitle": ("设备能力（MTLFX*Descriptor.supportsDevice 实时查询）", "Device capabilities (live MTLFX*Descriptor.supportsDevice)", "裝置能力（MTLFX*Descriptor.supportsDevice 即時查詢）"),
        "mfxSpatial": ("空间放大 Spatial", "Spatial Scaler", "空間放大 Spatial"),
        "mfxTemporal": ("时域放大 Temporal", "Temporal Scaler", "時域放大 Temporal"),
        "mfxFrameInterp": ("帧插值 Frame Interpolator", "Frame Interpolator", "幀插值 Frame Interpolator"),
        "mfxDenoised": ("时域降噪 Denoised Scaler", "Denoised Scaler", "時域降噪 Denoised Scaler"),
        "mfxSupported": ("本机支持", "Supported", "本機支援"),
        "mfxUnsupported": ("本机不支持", "Not supported", "本機不支援"),
        "mfxDevice": ("Metal 设备", "Metal device", "Metal 裝置"),
        "mfxRegID": ("NVAccel registryID", "NVAccel registryID", "NVAccel registryID"),
        "mfxTemporalScale": ("Temporal 输入缩放范围", "Temporal input scale range", "Temporal 輸入縮放範圍"),
        "mfxLiveUnavailable": ("不可用：", "Unavailable: ", "不可用："),
        "mfxUnsupportedNote": ("Frame Interpolator 与 Denoised Scaler 在当前 40HX 驱动栈（NVMTL 底层 NVK）上 supportsDevice 返回不支持（MetalFX.framework 拒绝为 NVMTL 创建实例，伪装 apple8 family 后 Denoised 仍会触发 MPS 预编译 kernel 翻译失败），界面如实标注；两者提供「转译近似」预览模式（实验，非原生实现）。", "Frame Interpolator and Denoised Scaler report unsupported on the current 40HX driver stack (NVMTL over NVK; MetalFX.framework refuses instance creation for NVMTL, and even with the apple8 family faked the Denoised scaler still hits an MPS pre-compiled kernel translation failure), so they are labeled truthfully; both offer a translated-approximation preview mode (experimental, not native).", "Frame Interpolator 與 Denoised Scaler 在目前 40HX 驅動堆疊（NVMTL 底層 NVK）上回報不支援（MetalFX.framework 拒絕為 NVMTL 建立實例，偽裝 apple8 family 後 Denoised 仍會觸發 MPS 預編譯 kernel 翻譯失敗），介面如實標註；兩者提供「轉譯近似」預覽模式（實驗，非原生實現）。"),
        "mfxTranslated": ("本机不支持 · 转译近似可用（实验）", "Unsupported natively · translated approximation available (experimental)", "本機不支援 · 轉譯近似可用（實驗）"),
        "mfxModeFrameInterp": ("帧插值（转译）", "Frame Interp (translated)", "幀插值（轉譯）"),
        "mfxModeDescFrameInterp": ("Apple Frame Interpolator 本机不支持（MetalFX.framework 对 NVMTL 拒绝创建）。转译近似：Temporal Scaler 输出与上一帧做 50% 混合生成插值帧，隔帧交替呈现（近似 2× 帧率；无真运动补偿，快速移动会有拖影）。实验特性，非原生实现。", "Apple Frame Interpolator is unsupported here (MetalFX.framework refuses creation for NVMTL). Translated approximation: mix the Temporal Scaler output with the previous frame at 50% to form an interpolated frame, alternating frames for a ~2× cadence (no true motion compensation; fast motion smears). Experimental, not native.", "Apple Frame Interpolator 本機不支援（MetalFX.framework 對 NVMTL 拒絕建立）。轉譯近似：Temporal Scaler 輸出與上一幀做 50% 混合產生插值幀，隔幀交替呈現（近似 2× 幀率；無真運動補償，快速移動會有拖影）。實驗特性，非原生實現。"),
        "mfxModeDenoised": ("时域降噪（转译）", "Denoised (translated)", "時域降噪（轉譯）"),
        "mfxModeDescDenoised": ("Apple Temporal Denoised Scaler 本机不支持（framework 拒绝创建，内部 MPS 预编译 kernel 亦无法翻译）。转译近似：Temporal Scaler 时域累积输出 + 3×3 亮度双边降噪。实验特性，非原生实现。", "Apple Temporal Denoised Scaler is unsupported here (framework refuses creation and its internal MPS pre-compiled kernels cannot translate). Translated approximation: Temporal Scaler temporal accumulation + a 3×3 luminance bilateral filter. Experimental, not native.", "Apple Temporal Denoised Scaler 本機不支援（framework 拒絕建立，內部 MPS 預編譯 kernel 亦無法翻譯）。轉譯近似：Temporal Scaler 時域累積輸出 + 3×3 亮度雙邊降噪。實驗特性，非原生實現。"),
        "mfxPreviewTitle": ("实时预览（40HX 渲染 → MetalFX → 屏幕）", "Live Preview (40HX render → MetalFX → screen)", "即時預覽（40HX 渲染 → MetalFX → 螢幕）"),
        "mfxLiveFPS": ("实时 FPS", "Live FPS", "即時 FPS"),
        "mfxModeNative": ("原生 1920×1080", "Native 1920×1080", "原生 1920×1080"),
        "mfxModeLow": ("低分辨率 960×540 直出", "Low-res 960×540 direct", "低解析度 960×540 直出"),
        "mfxModeSpatial": ("MetalFX Spatial 2×", "MetalFX Spatial 2×", "MetalFX Spatial 2×"),
        "mfxModeTemporal": ("MetalFX Temporal 2×", "MetalFX Temporal 2×", "MetalFX Temporal 2×"),
        "mfxModeDescNative": ("在 40HX 上以 1920×1080 全分辨率渲染并显示（对照组）。", "Render at full 1920×1080 on the 40HX and display (control).", "在 40HX 上以 1920×1080 全解析度渲染並顯示（對照組）。"),
        "mfxModeDescLow": ("以 960×540 渲染后直接双线性拉伸显示（无 MetalFX 的对照组）。", "Render at 960×540 and display with plain bilinear stretch (no MetalFX, control).", "以 960×540 渲染後直接雙線性拉伸顯示（無 MetalFX 的對照組）。"),
        "mfxModeDescSpatial": ("960×540 渲染 → MTLFXSpatialScaler 2× 放大到 1920×1080 → 显示（perceptual 色彩处理）。", "Render 960×540 → MTLFXSpatialScaler 2× to 1920×1080 → display (perceptual color processing).", "960×540 渲染 → MTLFXSpatialScaler 2× 放大到 1920×1080 → 顯示（perceptual 色彩處理）。"),
        "mfxModeDescTemporal": ("960×540 渲染（MRT 输出运动矢量 + 深度 + Halton 亚像素 jitter）→ MTLFXTemporalScaler 2× → 显示；首帧 reset。", "Render 960×540 (MRT motion vectors + depth + Halton sub-pixel jitter) → MTLFXTemporalScaler 2× → display; first frame resets history.", "960×540 渲染（MRT 輸出運動向量 + 深度 + Halton 次像素 jitter）→ MTLFXTemporalScaler 2× → 顯示；首幀 reset。"),
        "mfxPreviewOff": ("实时预览未启动", "Live preview not running", "即時預覽未啟動"),
        "mfxBenchTitle": ("MetalFX 基准（实测，可导出证据）", "MetalFX Benchmark (measured, exports evidence)", "MetalFX 基準（實測，可匯出證據）"),
        "mfxWorkLabel": ("像素着色负载（每像素循环迭代数）", "Pixel shading load (iterations per pixel)", "像素著色負載（每像素迴圈迭代數）"),
        "mfxWorkHint": ("0 表示极轻着色：此时瓶颈在命令提交与固定开销，MetalFX 固定成本占比高；调大后用逐像素依赖 ALU 链模拟重着色应用，便于观察“低分辨率渲染 + 超分”相对原生 1080p 的真实收益。", "0 = very light shading (submission/fixed overhead dominates, MetalFX fixed cost is large). Larger values add a per-pixel dependent ALU chain to emulate shading-heavy apps, showing the real gain of low-res render + upscaling vs native 1080p.", "0 表示極輕著色：此時瓶頸在指令提交與固定開銷，MetalFX 固定成本佔比高；調大後以逐像素相依 ALU 鏈模擬重著色應用，便於觀察「低解析度渲染 + 超分」相對原生 1080p 的真實收益。"),
        "mfxRunBench": ("运行 MetalFX 基准（约 20–30 秒）", "Run MetalFX Benchmark (~20–30 s)", "執行 MetalFX 基準（約 20–30 秒）"),
        "mfxBenchRunning": ("基准运行中…", "Benchmark running…", "基準執行中…"),
        "mfxBenchIdle": ("尚未运行。基准依次跑 原生 1920×1080 / 低分辨率 960×540 直出 / Spatial 2× / Temporal 2× 四组，每组至少 3 秒，并同步用 RUSD 采功耗/频率/利用率。", "Not run yet. Runs four modes — Native 1920×1080, Low 960×540 direct, Spatial 2× and Temporal 2× — at least 3 s each, while sampling power/clocks/utilization via RUSD.", "尚未執行。基準依次跑 原生 1920×1080 / 低解析度 960×540 直出 / Spatial 2× / Temporal 2× 四組，每組至少 3 秒，並同步以 RUSD 取樣功耗/頻率/利用率。"),
        "mfxColMode": ("模式", "Mode", "模式"),
        "mfxColFPS": ("FPS", "FPS", "FPS"),
        "mfxColGPU": ("GPU ms/帧", "GPU ms/frame", "GPU ms/幀"),
        "mfxColRatio": ("相对原生", "vs native", "相對原生"),
        "mfxColPSNR": ("PSNR", "PSNR", "PSNR"),
        "mfxRowNative": ("原生 1920×1080", "Native 1920×1080", "原生 1920×1080"),
        "mfxRowLow": ("低分辨率 960×540 直出", "Low 960×540 direct", "低解析度 960×540 直出"),
        "mfxRowSpatial": ("Spatial 2×（540p→1080p）", "Spatial 2× (540p→1080p)", "Spatial 2×（540p→1080p）"),
        "mfxRowTemporal": ("Temporal 2×（540p→1080p）", "Temporal 2× (540p→1080p)", "Temporal 2×（540p→1080p）"),
        "mfxOpenEvidence": ("打开证据目录（PNG / report.txt）", "Open Evidence Folder (PNG / report.txt)", "開啟證據目錄（PNG / report.txt）"),
        "mfxEvidenceHint": ("证据位于 ~/Library/Application Support/CMP40HX-ControlPanel/metalfx-evidence/，每次运行覆盖同名 PNG 与 report.txt。", "Evidence lives in ~/Library/Application Support/CMP40HX-ControlPanel/metalfx-evidence/; each run overwrites the same PNGs and report.txt.", "證據位於 ~/Library/Application Support/CMP40HX-ControlPanel/metalfx-evidence/；每次執行覆蓋同名 PNG 與 report.txt。"),
        "mfxTelemetryLine": ("遥测（RUSD，基准全程采样）", "Telemetry (RUSD, sampled during benchmark)", "遙測（RUSD，基準全程取樣）"),
        "mfxPsnrLabel": ("PSNR 为 work=0 干净画面与原生 1080p 对比（越高越接近原生画质）；FPS/GPU ms 为各组工作负载下的真实测量值。", "PSNR compares the clean work=0 frame against native 1080p (higher = closer to native). FPS / GPU ms are real measurements under the selected shading load.", "PSNR 為 work=0 乾淨畫面與原生 1080p 對比（越高越接近原生畫質）；FPS / GPU ms 為各組工作負載下的真實測量值。"),
        "mfxNotesTitle": ("实现说明与限制", "Implementation notes & limits", "實作說明與限制"),
        "mfxNotesBody": ("· 管线：40HX 原生 Metal 设备（NVMTL，底层 NVK）离屏渲染；MetalFX 由系统 MetalFX.framework 提供，Scaler 在我们的 MTLCommandBuffer 上编码执行，结果经全屏呈现到 MTKView。\n· Temporal 需要颜色 + 深度 + 运动矢量（每帧按 prevMVP/curMVP 计算屏幕像素位移，jitter 用 Halton 2/3 序列 ±0.5px，motionVectorScale=1.0）。\n· 实时预览以固定 1920×1080 离屏输出，等比缩放到窗口；与基准使用同一渲染器与同一组 Scaler 的独立实例。\n· 基准数字受当前机器负载影响；每次运行都会重写证据目录中的 PNG 与 report.txt。", "· Pipeline: offscreen rendering on the 40HX native Metal device (NVMTL over NVK); MetalFX comes from the system MetalFX.framework and its scalers are encoded on our MTLCommandBuffer, then presented to the MTKView.\n· Temporal uses color + depth + motion vectors (screen-space pixel motion from prevMVP/curMVP, Halton 2/3 jitter ±0.5px, motionVectorScale=1.0).\n· The live preview renders to a fixed 1920×1080 offscreen target and aspect-fits it to the view; the benchmark uses the same renderer with its own scaler instances.\n· Benchmark numbers depend on current system load; each run rewrites PNGs and report.txt in the evidence folder.", "· 管線：40HX 原生 Metal 裝置（NVMTL，底層 NVK）離屏渲染；MetalFX 由系統 MetalFX.framework 提供，Scaler 在我們的 MTLCommandBuffer 上編碼執行，結果經全螢幕呈現到 MTKView。\n· Temporal 需要顏色 + 深度 + 運動向量（每幀按 prevMVP/curMVP 計算螢幕像素位移，jitter 用 Halton 2/3 序列 ±0.5px，motionVectorScale=1.0）。\n· 即時預覽以固定 1920×1080 離屏輸出，等比縮放到視窗；與基準使用同一渲染器與同一組 Scaler 的獨立實例。\n· 基準數字受目前機器負載影響；每次執行都會重寫證據目錄中的 PNG 與 report.txt。"),
        // v1.01 更新说明（MetalFX）
        "verHistoryTitle": ("v1.05 更新说明", "What's new in v1.05", "v1.05 更新說明"),
        "verHistoryBody": ("【v1.05】「纹理过滤 - 负 LOD 偏移」与「虚拟现实 - 可变速率超级取样」两项从「仅存档」升级为 Metal 全局覆盖层真实生效：负 LOD 偏移由采样器层 lodMinClamp 实现——允许 = 把 40HX 采样器 lodMinClamp 从默认 0 放宽到 -4.0（放行负 LOD），锁定（Clamp）= 强制钳到 0；真机实测 lodMinClamp 钳制生效（2.5/3.0 → mip2/mip3，读数 170→157/145），但当前 NVMTL 后端把负 lodMinClamp 归一化到 mip0（-4 与 0 画面一致），允许/锁定画面差异暂不可观察，已如实说明。VR 可变速率超级取样由呈现前固定注视点后处理实现——始终打开 = 中心区（半径 ≤0.42）保持 1:1 全速率原像素、0.42→0.92 平滑过渡、边缘（≥0.92）为 2×2 邻域平均的半速率降采样；自动 = 仅 ≥1920×1080 像素启用；关 = 不处理；真机验证中心像素与未启用一致、四角方差显著下降（NVMTL 原生栅格化速率图实测不支持，故为屏幕空间近似）。转绿项 26/29（剩 3 灰）；所有绿项说明区新增统一实现标注（如何实现 + 非 Windows 原生接口：采样器描述改写 / CAMetalLayer 属性强制 / 屏幕空间后处理 / MSAA 拦截 / SkyLight 拦截 / NVMTL 环境键 / RM 控制命令）。\\n\\n「显卡主控 / 计算日志」页新增 ROCm 兼容性探测卡（如实标注）：探测 ROCm 安装目录 / CLI 工具 / AMD GPU（PCI vendor 0x1002）/ Metal AMD 设备，说明 ROCm 仅支持 AMD gfx 架构且 macOS 无 ROCm 运行时、本机 NVIDIA TU106 不适用，并给出等价已适配后端 Metal / Vulkan / OpenCL。【v1.04】修复「管理 3D 设置 › OpenGL 渲染 GPU」：配合 NVAccel kext 新增 IOGLBundleName=AppleMetalOpenGLRenderer，并由「Metal 全局覆盖层」拦截 SkyLight 显示别名→加速器映射（openglGpu=nv），OpenGL 应用现在真正可选/默认使用 40HX——打开总开关、把该项设为「偏好 CMP 40HX」并应用后，新启动的 OpenGL 进程 CGL 渲染器为 40HX（id 0x01027f00，8192 MB），实测 GL_VENDOR=NVIDIA / GL_RENDERER=NVIDIA CMP 40HX (NVMTL over NVIDIA CMP 40HX (NVK TU106-A)) / GL_VERSION=4.1 Metal - 90.5，离屏 FBO 清屏/回读正确；「自动」保持显示 GPU（Intel）。转绿项 24/29（剩 2 橙金：纹理过滤-负 LOD 偏移、VR 可变速率超级取样；3 灰未动）。\\n\\n【v1.03】「Metal 全局覆盖层」扩展：新增屏幕空间后处理（FXAA、图像锐化、环境光遮蔽近似、平滑处理-灰度纠正、多帧采样近似 MFAA）与强制 MSAA（平滑处理-模式/设置/透明度：拦截管线与 render pass，真实 MSAA resolve）、各向异性采样优化、VR 预渲染帧数（NVMTL_GSUB_INFLIGHT 与低延时模式取小合并）；转绿项由 6 增至 15（29 项中 23 绿 / 3 橙金 / 3 灰）。真机验证：FXAA 硬边过渡像素 0→212、强制 4x MSAA 0→152 且深度正常 resolve、锐化方差 4236.8→5003.7、AO 均值 40.07→38.06、MFAA 两帧 404→604。\n\n【v1.02】新增「Metal 全局覆盖层」（管理 3D 设置顶部开关）：各向异性过滤、后台应用程序最大帧速率、垂直同步、三重缓冲、三线性优化、纹理过滤-质量 6 项由 /Library/NullMoth/libcmp40hx3d.dylib 注入层全局生效（对之后启动的 Metal 应用生效；真机实测注入后 40HX 采样渲染 0.200→0.498，CAMetalLayer 属性被强制；其余确实无 macOS 对应机制的项保持橙色/金色如实标注）。\n\n【v1.01】新增「MetalFX 超分」页（侧栏 3D / 计算设置）：Apple MetalFX.framework 的 Spatial（空间放大）与 Temporal（时域放大）缩放器在本机 40HX 上实测可用——960×540 渲染经 MetalFX 2× 超分到 1920×1080。页面含：能力实时探测（Frame Interpolator / Denoised Scaler 本机不支持，如实置灰）、四档实时预览与实时 FPS、实测基准（FPS / GPU ms / 相对原生 / PSNR / RUSD 功耗频率利用率遥测）和 PNG+报告证据导出。本机参考（Gen3 x16，像素着色负载 1024）：Spatial 2× 481 FPS（2.49× 原生，PSNR 29.30 dB）；Temporal 2× 217 FPS（1.13×，PSNR 30.41 dB）。同时在「管理 3D 设置」新增「MetalFX 超分（驱动钩子）」项：可按全局或按程序把应用的 MetalFX 调用交给 NVMTL 驱动的 DLSS 原生管线（NVMTL_DLSS / _FG / _RR，需 /Library/NullMoth/dlss 运行时；未安装时驱动回落系统 MetalFX 路径并如实标注）。", "New in v1.05: Texture Filtering - Negative LOD Bias and VR - Variable Rate Supersampling are upgraded from profile-only to real Metal global-override items. Negative LOD Bias is implemented in the sampler layer via lodMinClamp: Allow widens the 40HX sampler lodMinClamp from the default 0 to -4.0 (permits negative LOD); Clamp forces negative values to 0. Measured: lodMinClamp clamping works (2.5/3.0 -> mip2/mip3, reads 170->157/145), but the current NVMTL backend normalizes negative lodMinClamp to mip0 (-4 and 0 render identically), so Allow vs Clamp is not visually observable yet and is labeled as such. VR Variable Rate Supersampling is implemented as a fixed-fovea pre-present post pass: Always On keeps center pixels (radius <= 0.42) at 1:1 full rate, blends 0.42->0.92 and 2x2-averages the outer area (>= 0.92) at half rate; Auto enables only at >= 1920x1080 pixels; Off does nothing. Verified: center pixels match the unrestricted output and corner variance drops clearly (NVMTL reports no native rasterization rate map support, hence the screen-space approximation). Green items now 26/29 (3 grey left). Every green item's description now shows a unified implementation badge (how it is implemented + not a native Windows API: sampler descriptor rewrite / CAMetalLayer property forcing / screen-space post pass / MSAA interception / SkyLight interception / NVMTL env keys / RM control command).\\n\\nThe GPU control / compute logs page adds a ROCm compatibility probe card (truthful): it probes ROCm install roots / CLI tools / AMD GPUs (PCI vendor 0x1002) / Metal AMD devices, notes that ROCm only supports AMD gfx architectures and macOS has no ROCm runtime so the NVIDIA TU106 is not applicable, and lists the equivalent adapted backends Metal / Vulkan / OpenCL.v1.04: fixed Manage 3D Settings › OpenGL Rendering GPU: with a new NVAccel kext property (IOGLBundleName=AppleMetalOpenGLRenderer) plus a Metal global override layer intercept of SkyLight's display-alias-to-accelerator mapping (openglGpu=nv), OpenGL apps can really pick/default to the 40HX. With the layer enabled and the item set to Prefer CMP 40HX, newly launched OpenGL processes get the 40HX CGL renderer (id 0x01027f00, 8192 MB) by default: GL_VENDOR=NVIDIA, GL_RENDERER=NVIDIA CMP 40HX (NVMTL over NVIDIA CMP 40HX (NVK TU106-A)), GL_VERSION=4.1 Metal - 90.5, offscreen FBO clears/reads back correctly; Auto keeps the display GPU (Intel). Green items now 24/29 (2 orange-gold left: Texture LOD Bias, VR Variable Rate Supersampling; 3 grey untouched).\\n\\nv1.03: the Metal global override layer is extended with screen-space post-processing (FXAA, sharpening, color-space ambient occlusion approximation, gamma-correct blending and MFAA-like temporal multi-frame sampling) and forced MSAA (AA mode/settings/transparency via pipeline and render-pass interception with real MSAA resolve), plus anisotropic sampling optimization and VR pre-rendered frames (NVMTL_GSUB_INFLIGHT merged by minimum with Low Latency Mode). Green items rise from 6 to 15 (23 green / 3 orange-gold / 3 grey of 29). Verified: FXAA edge pixels 0->212, forced 4x MSAA 0->152 with depth resolved, sharpen variance 4236.8->5003.7, AO mean 40.07->38.06, MFAA frames 404->604.\n\nv1.02: the Metal global override layer (toggle at the top of Manage 3D Settings) makes six items truly global through the injected /Library/NullMoth/libcmp40hx3d.dylib: Anisotropic Filtering, Background Max Frame Rate, Vertical Sync, Triple Buffering, Trilinear Optimization and Texture Filtering Quality (applies to newly launched Metal apps; measured: the 40HX sampled render changes 0.200 -> 0.498 and CAMetalLayer properties are forced; items with no real macOS mechanism stay orange/gold truthfully).\n\nv1.01: New MetalFX Upscaling page (sidebar 3D / Compute): Apple MetalFX.framework Spatial and Temporal scalers are verified on this 40HX — render at 960×540 and upscale 2× to 1920×1080. The page provides: live capability probing (Frame Interpolator / Denoised Scaler unsupported here and greyed out truthfully), a 4-mode live preview with live FPS, a measured benchmark (FPS / GPU ms / ratio vs native / PSNR / RUSD power-clock-utilization telemetry) and PNG+report evidence export. Reference on this machine (Gen3 x16, pixel shading load 1024): Spatial 2× 481 FPS (2.49× native, PSNR 29.30 dB); Temporal 2× 217 FPS (1.13×, PSNR 30.41 dB). Also added Manage 3D Settings › MetalFX Upscaling (driver hooks): globally or per program, hand an app MetalFX calls to the NVMTL driver DLSS pipeline (NVMTL_DLSS / _FG / _RR; needs the /Library/NullMoth/dlss runtime, otherwise the driver falls back to the system MetalFX path as labeled).", "【v1.05】「紋理過濾 - 負 LOD 偏移」與「虛擬實境 - 可變速率超級取樣」兩項從「僅存檔」升級為 Metal 全域覆蓋層真實生效：負 LOD 偏移由取樣器層 lodMinClamp 實現——允許 = 把 40HX 取樣器 lodMinClamp 從預設 0 放寬到 -4.0（放行負 LOD），鎖定（Clamp）= 強制鉗到 0；真機實測 lodMinClamp 鉗制生效（2.5/3.0 → mip2/mip3，讀數 170→157/145），但目前 NVMTL 後端把負 lodMinClamp 歸一化到 mip0（-4 與 0 畫面一致），允許/鎖定差异暫不可觀察，已如實說明。VR 可變速率超級取樣由呈現前固定注視點後處理實現——始終開啟 = 中心區（半徑 ≤0.42）維持 1:1 全速率原像素、0.42→0.92 平滑過渡、邊緣（≥0.92）為 2×2 鄰域平均的半速率降取樣；自動 = 僅 ≥1920×1080 像素啟用；關 = 不處理；真機驗證中心像素與未啟用一致、四角方差明顯下降（NVMTL 原生光柵化速率圖實測不支援，故為螢幕空間近似）。轉綠項 26/29（剩 3 灰）；所有綠項說明區新增統一實現標註（如何實現 + 非 Windows 原生介面：取樣器描述改寫 / CAMetalLayer 屬性強制 / 螢幕空間後處理 / MSAA 攔截 / SkyLight 攔截 / NVMTL 環境鍵 / RM 控制命令）。\\n\\n「顯示卡主控 / 計算日誌」頁新增 ROCm 相容性探測卡（如實標註）：探測 ROCm 安裝目錄 / CLI 工具 / AMD GPU（PCI vendor 0x1002）/ Metal AMD 裝置，說明 ROCm 僅支援 AMD gfx 架構且 macOS 無 ROCm 執行時期、本機 NVIDIA TU106 不適用，並列出等價已適配後端 Metal / Vulkan / OpenCL。【v1.04】修復「管理 3D 設定 › OpenGL 渲染 GPU」：搭配 NVAccel kext 新增 IOGLBundleName=AppleMetalOpenGLRenderer，並由「Metal 全域覆蓋層」攔截 SkyLight 顯示別名→加速器映射（openglGpu=nv），OpenGL 應用現在真正可選/預設使用 40HX——開啟總開關、把該項設為「偏好 CMP 40HX」並套用後，新啟動的 OpenGL 處理程序 CGL 渲染器為 40HX（id 0x01027f00，8192 MB），實測 GL_VENDOR=NVIDIA / GL_RENDERER=NVIDIA CMP 40HX (NVMTL over NVIDIA CMP 40HX (NVK TU106-A)) / GL_VERSION=4.1 Metal - 90.5，離屏 FBO 清除/回讀正確；「自動」保持顯示 GPU（Intel）。轉綠項 24/29（剩 2 橙金：紋理過濾-負 LOD 偏移、VR 可變速率超級取樣；3 灰未動）。\\n\\n【v1.03】「Metal 全域覆蓋層」擴充：新增螢幕空間後處理（FXAA、影像銳化、環境光遮蔽近似、灰度糾正、多幀取樣近似 MFAA）與強制 MSAA（平滑處理-模式/設定/透明度：攔截管線與 render pass，真實 MSAA resolve）、各向異性取樣最佳化、VR 預渲染幀數（NVMTL_GSUB_INFLIGHT 與低延時模式取小合併）；轉綠項由 6 增至 15（29 項中 23 綠 / 3 橙金 / 3 灰）。真機驗證：FXAA 邊緣過渡像素 0→212、強制 4x MSAA 0→152 且深度正常 resolve、銳化方差 4236.8→5003.7、AO 均值 40.07→38.06、MFAA 兩幀 404→604。\n\n【v1.02】新增「Metal 全域覆蓋層」（管理 3D 設定頂部開關）：各向異性過濾、背景最大幀速率、垂直同步、三重緩衝、三線性最佳化、紋理過濾-品質 6 項由 /Library/NullMoth/libcmp40hx3d.dylib 注入層全域生效（對之後啟動的 Metal 應用生效；真機實測注入後 40HX 取樣渲染 0.200→0.498，CAMetalLayer 屬性被強制；其餘確實無 macOS 對應機制的項保持橘色/金色如實標註）。\n\n【v1.01】新增「MetalFX 超分」頁（側邊欄 3D / 計算設定）：Apple MetalFX.framework 的 Spatial（空間放大）與 Temporal（時域放大）縮放器在本機 40HX 上實測可用——960×540 渲染經 MetalFX 2× 超分到 1920×1080。頁面含：能力即時探測（Frame Interpolator / Denoised Scaler 本機不支援，如實置灰）、四檔即時預覽與即時 FPS、實測基準（FPS / GPU ms / 相對原生 / PSNR / RUSD 功耗頻率利用率遙測）與 PNG+報告證據匯出。本機參考（Gen3 x16，像素著色負載 1024）：Spatial 2× 481 FPS（2.49× 原生，PSNR 29.30 dB）；Temporal 2× 217 FPS（1.13×，PSNR 30.41 dB）。同時在「管理 3D 設定」新增「MetalFX 超分（驅動鉤子）」項：可按全域或按程式把應用的 MetalFX 呼叫交給 NVMTL 驅動的 DLSS 原生管線（NVMTL_DLSS / _FG / _RR，需 /Library/NullMoth/dlss 執行階段；未安裝時驅動回落系統 MetalFX 路徑並如實標註）。"),
        "metalGlobalTitle": ("Metal 全局覆盖层（实验）：让绿色项对之后启动的 Metal 应用生效", "Metal global override layer (experimental): make the green items apply to newly launched Metal apps", "Metal 全域覆蓋層（實驗）：讓綠色項對之後啟動的 Metal 應用生效"),
        "metalGlobalHint": ("打开后点「应用」：安装 /Library/NullMoth/libcmp40hx3d.dylib，写入 cmp40hx-3d-override.plist，并通过 LaunchAgent 设置 DYLD_INSERT_LIBRARIES（只注入当前登录用户的非 root 进程；跳过 WindowServer / Finder / Dock / 本面板）。覆盖 18 项：采样器层（各向异性过滤、纹理过滤-质量、三线性优化、各向异性采样优化、负 LOD 偏移 lodMinClamp 放行/钳制）、呈现层（垂直同步、三重缓冲、后台最大帧速率）、屏幕空间后处理（FXAA、图像锐化、环境光遮蔽近似、灰度纠正、多帧采样近似 MFAA、VR 可变速率超级取样-固定注视点半速率近似）、强制 MSAA（平滑处理-模式/设置/透明度）、OpenGL 渲染 GPU（显示别名→NVAccel，走 AppleMetalOpenGLRenderer）；VR 预渲染帧数走驱动键 NVMTL_GSUB_INFLIGHT。程序设置中的单独值按可执行名覆盖全局。已真机验证采样、图层、后处理与强制 MSAA 均产生真实 GPU 输出差异；关闭总开关后再次「应用」会移除注入环境。仅对应用之后新启动的进程生效；后处理与强制 MSAA 为实验特性，默认全部为安全放行值。", "Turn on and press Apply: installs /Library/NullMoth/libcmp40hx3d.dylib, writes cmp40hx-3d-override.plist and sets DYLD_INSERT_LIBRARIES through a LaunchAgent (only non-root processes of the logged-in user; WindowServer / Finder / Dock / this panel are skipped). 18 items are covered: sampler layer (Anisotropic Filtering, Texture Filtering Quality, Trilinear Optimization, Anisotropic Sampling Optimization, Negative LOD Bias via lodMinClamp allow/clamp), present layer (Vertical Sync, Triple Buffering, Background Max Frame Rate), screen-space post-processing (FXAA, Sharpen, Ambient Occlusion approximation, Gamma Correction, MFAA-like multi-frame sampling, VR Variable Rate Supersampling via fixed-fovea half-rate sampling), forced MSAA (AA Mode / Settings / Transparency) and OpenGL Rendering GPU (display alias -> NVAccel via AppleMetalOpenGLRenderer); VR Pre-Rendered Frames uses the driver key NVMTL_GSUB_INFLIGHT. Per-program values override global ones by executable name. Verified on this machine: sampling, layer, post-processing and forced MSAA all change real GPU output; turning the switch off and pressing Apply removes the injection environment. Applies only to processes launched after applying; post-processing and forced MSAA are experimental and default to safe pass-through values.", "開啟後按「套用」：安裝 /Library/NullMoth/libcmp40hx3d.dylib，寫入 cmp40hx-3d-override.plist，並透過 LaunchAgent 設定 DYLD_INSERT_LIBRARIES（只注入目前登入使用者的非 root 處理程序；略過 WindowServer / Finder / Dock / 本面板）。覆蓋 18 項：取樣器層（各向異性過濾、紋理過濾品質、三線性最佳化、各向異性取樣最佳化、負 LOD 偏移 lodMinClamp 放行/鉗制）、呈現層（垂直同步、三重緩衝、背景最大幀速率）、螢幕空間後處理（FXAA、影像銳化、環境光遮蔽近似、灰度糾正、多幀取樣近似 MFAA、VR 可變速率超級取樣-固定注視點半速率近似）、強制 MSAA（平滑處理-模式/設定/透明度）與 OpenGL 渲染 GPU（顯示別名→NVAccel，走 AppleMetalOpenGLRenderer）；VR 預渲染幀數走驅動鍵 NVMTL_GSUB_INFLIGHT。程式設定中的個別值依執行檔名覆蓋全域。已真機驗證取樣、圖層、後處理與強制 MSAA 均產生真實 GPU 輸出差異；關閉總開關後再按「套用」會移除注入環境。僅對套用之後新啟動的處理程序生效；後處理與強制 MSAA 為實驗特性，預設全部為安全放行值。"),
        "mfx3dRuntimeOK": ("✓ 已检测到 DLSS 运行时（/Library/NullMoth/dlss）：写入后驱动会把目标应用的 MetalFX Temporal / Frame Interpolator / Denoised Scaler 调用交给 NVIDIA DLSS 原生管线执行。", "✓ DLSS runtime detected (/Library/NullMoth/dlss): once written, the driver hands the target app MetalFX Temporal / Frame Interpolator / Denoised Scalers to NVIDIA DLSS.", "✓ 已偵測到 DLSS 執行階段（/Library/NullMoth/dlss）：寫入後驅動會把目標應用的 MetalFX Temporal / Frame Interpolator / Denoised Scaler 呼叫交給 NVIDIA DLSS 原生管線執行。"),
        "mfx3dRuntimeMissing": ("⚠ 本机未安装 DLSS 运行时（/Library/NullMoth/dlss 不存在）：本项会真实写入 NVMTL_DLSS 等驱动键并被驱动读取，但驱动会回落系统 MetalFX 路径（应用的 MetalFX 仍正常可用，已实测 Spatial / Temporal 通过）。安装 DLSS 运行时后无需改设置即自动生效。", "⚠ DLSS runtime not installed here (/Library/NullMoth/dlss missing): this item really writes NVMTL_DLSS and friends to the driver, and the driver reads them, but falls back to the system MetalFX path (app MetalFX keeps working — Spatial / Temporal verified). Once the DLSS runtime is installed it takes effect with no setting change.", "⚠ 本機未安裝 DLSS 執行階段（/Library/NullMoth/dlss 不存在）：本項會真實寫入 NVMTL_DLSS 等驅動鍵並被驅動讀取，但驅動會回落系統 MetalFX 路徑（應用的 MetalFX 仍正常可用，已實測 Spatial / Temporal 通過）。安裝 DLSS 執行階段後無需改設定即自動生效。"),
        "mfxSummary": ("实测摘要（CMP 40HX · Gen3 x16 · 着色负载 1024）：Spatial 2× 481 FPS（2.49× 原生，PSNR 29.30 dB）；Temporal 2× 217 FPS（1.13×，PSNR 30.41 dB）；Frame Interpolator 与 Denoised Scaler 本机不支持。", "Measured summary (CMP 40HX · Gen3 x16 · shading load 1024): Spatial 2× 481 FPS (2.49× native, PSNR 29.30 dB); Temporal 2× 217 FPS (1.13×, PSNR 30.41 dB). Frame Interpolator and Denoised Scaler are unsupported here.", "實測摘要（CMP 40HX · Gen3 x16 · 著色負載 1024）：Spatial 2× 481 FPS（2.49× 原生，PSNR 29.30 dB）；Temporal 2× 217 FPS（1.13×，PSNR 30.41 dB）；Frame Interpolator 與 Denoised Scaler 本機不支援。"),
    ]

    // 分类 title 本地化
    static func catTitle(_ raw: String, _ lang: AppLanguage) -> String {
        switch raw {
        case "imagePreview": return ui("previewPageTitle", lang)
        case "manage3D": return ui("manage3DTitle", lang)
        case "system": return ["系统信息", "System Information", "系統資訊"][langIdx(lang)]
        case "display": return ["显示与信号输出", "Display & Signal", "顯示與信號輸出"][langIdx(lang)]
        case "performance": return ["性能监控（RUSD）", "Performance Monitor (RUSD)", "效能監控（RUSD）"][langIdx(lang)]
        case "thermal": return ["温度与风扇", "Temperature & Fans", "溫度與風扇"][langIdx(lang)]
        case "pcie": return ["Gen2 → Gen3 切换", "Gen2 → Gen3 Switch", "Gen2 → Gen3 切換"][langIdx(lang)]
        case "autoGen3": return ["开机自动 Gen3", "Auto Gen3 at Boot", "開機自動 Gen3"][langIdx(lang)]
        case "compute": return ["显卡主控 / 计算日志", "GPU Control / Compute Logs", "顯卡主控 / 計算日誌"][langIdx(lang)]
        case "benchmark": return ["带宽基准", "PCIe Bandwidth Benchmark", "頻寬基準"][langIdx(lang)]
        case "burn": return ["烤机与稳定性", "GPU Stress & Stability", "烤機與穩定性"][langIdx(lang)]
        case "metalfx": return ["MetalFX 超分", "MetalFX Upscaling", "MetalFX 超分"][langIdx(lang)]
        case "fsr": return ["FSR 超分", "FSR Upscaling", "FSR 超分"][langIdx(lang)]
        default: return raw
        }
    }

    static func catSub(_ raw: String, _ lang: AppLanguage) -> String {
        if lang == .zhHans {
            switch raw {
            case "imagePreview": return "性能 / 质量缩略预览 + 在 40HX 上实时渲染的 3D 预览 + 优先选择滑块"
            case "manage3D": return "全局设置 / 程序设置：双列 3D 参数表，程序设置即开启 40HX 独立渲染"
            case "system": return "驱动/GSP 状态、ESP 环境体检与一键修复"
            case "display": return "实验性 · 非技术人员不要使用：核显 / J5 DVI / J1 DP 输入源切换"
            case "performance": return "非 root 直读 40HX RUSD：功耗、核心频率、利用率、显存、PCIe"
            case "thermal": return "温度、风扇 RPM、自定义温控/风扇曲线与守护状态"
            case "pcie": return "实时 LCAP / LNKSTA / GEN_INFO 与 SET_PCIE_SPEED(2→3)"
            case "autoGen3": return "安装/卸载开机自动下发 Gen3 的 LaunchDaemon"
            case "compute": return "NVRM/RM 控制、计算后端状态与实时日志"
            case "benchmark": return "Gen1 / Gen2 / Gen3 实时链路带宽对比"
            case "burn": return "GPU 满载烤机与遥测曲线"
            case "metalfx": return "MetalFX Spatial / Temporal 超分：实时预览、FPS 对比、PSNR 与 PNG 证据"
            case "fsr": return "FSR 空间超分（EASU+RCAS Metal 移植）：实时预览、锐度调节与离屏自测"
            default: return ""
            }
        }
        let en: [String: String] = [
            "imagePreview": "Performance/quality thumbnails + live 3D preview on 40HX + preference slider",
            "manage3D": "Global / Program settings; Program Settings enables 40HX dedicated rendering",
            "system": "Driver/GSP status, ESP environment checkup and repair",
            "display": "Experimental — technicians only: iGPU / J5 DVI / J1 DP input switching",
            "performance": "Rootless RUSD metrics: power, core clock, utilization, VRAM, PCIe",
            "thermal": "Temperature, fan RPM, custom fan curves and daemon status",
            "pcie": "Live LCAP / LNKSTA / GEN_INFO and SET_PCIE_SPEED(2→3)",
            "autoGen3": "Install/uninstall LaunchDaemon for automatic Gen3 after boot",
            "compute": "NVRM/RM control, compute backend status and live logs",
            "benchmark": "Gen1 / Gen2 / Gen3 live link bandwidth comparison",
            "burn": "GPU full-load stress test and telemetry curves",
            "metalfx": "MetalFX Spatial / Temporal upscaling: live preview, FPS comparison, PSNR and PNG evidence",
            "fsr": "FSR spatial upscaling (EASU+RCAS Metal port): live preview, sharpness control and offscreen self-test",
        ]
        let tc: [String: String] = [
            "imagePreview": "效能/品質縮圖 + 40HX 即時 3D 預覽 + 偏好滑桿",
            "manage3D": "全域 / 程式設定；程式設定即開啟 40HX 獨立渲染",
            "system": "驅動/GSP 狀態、ESP 環境體檢與一鍵修復",
            "display": "實驗性 · 非技術人員不要使用：核顯 / J5 DVI / J1 DP 輸入源切換",
            "performance": "免 root 直讀 40HX RUSD：功耗、核心頻率、利用率、顯存、PCIe",
            "thermal": "溫度、風扇 RPM、自訂風扇曲線與守護狀態",
            "pcie": "即時 LCAP / LNKSTA / GEN_INFO 與 SET_PCIE_SPEED(2→3)",
            "autoGen3": "安裝/解除安裝開機自動下發 Gen3 的 LaunchDaemon",
            "compute": "NVRM/RM 控制、計算後端狀態與即時日誌",
            "benchmark": "Gen1 / Gen2 / Gen3 即時鏈路頻寬比較",
            "burn": "GPU 滿載烤機與遙測曲線",
            "metalfx": "MetalFX Spatial / Temporal 超分：即時預覽、FPS 對比、PSNR 與 PNG 證據",
            "fsr": "FSR 空間超分（EASU+RCAS Metal 移植）：即時預覽、銳度調節與離屏自測",
        ]
        return (lang == .en ? en : tc)[raw] ?? ""
    }

    static func sectionTitle(_ rawKey: String, _ lang: AppLanguage) -> String {
        if lang == .zhHans { return rawKey }
        let en: [String: String] = ["3D 设置": "3D Settings", "系统": "System", "显示": "Display", "性能": "Performance", "PCIe 链路": "PCIe Link", "3D / 计算设置": "GPU / Compute", "诊断与压力测试": "Diagnostics & Stress"]
        let tc: [String: String] = ["3D 设置": "3D 設定", "系统": "系統", "显示": "顯示", "性能": "效能", "PCIe 链路": "PCIe 鏈路", "3D / 计算设置": "GPU / 計算", "诊断与压力测试": "診斷與壓力測試"]
        return (lang == .en ? en : tc)[rawKey] ?? rawKey
    }

    static func langIdx(_ l: AppLanguage) -> Int { l == .zhHans ? 0 : (l == .en ? 1 : 2) }

    // 28 项设置名称（仅显示翻译，不改选项存储值）
    static func specTitle(_ id: String, fallback: String, _ lang: AppLanguage) -> String {
        if lang == .zhHans { return fallback }
        let en: [String: String] = [
            "sharpen": "Image Sharpening", "cudaGpus": "CUDA - GPUs", "cudaFallback": "CUDA - Sysmem Fallback Policy",
            "openglGdi": "OpenGL GDI Compatibility", "openglGpu": "OpenGL Rendering GPU", "presentMethod": "Vulkan/OpenGL Present Method",
            "tripleBuffer": "Triple Buffering", "lowLatency": "Low Latency Mode", "aniso": "Anisotropic Filtering",
            "bgMaxFps": "Background Application Max Frame Rate", "vsync": "Vertical Sync", "mfaa": "Multi-Frame Sampled AA (MFAA)",
            "fxaa": "Antialiasing - FXAA", "aaMode": "Antialiasing - Mode", "aaGamma": "Antialiasing - Gamma Correction",
            "aaSamples": "Antialiasing - Setting", "aaTransparency": "Antialiasing - Transparency", "maxFps": "Max Frame Rate",
            "ambientOcc": "Ambient Occlusion", "powerMode": "Power Management Mode", "shaderCache": "Shader Cache Size",
            "texTrilinear": "Texture Filtering - Trilinear Optimization", "texAnisoOpt": "Texture Filtering - Anisotropic Sample Optimization",
            "texLodBias": "Texture Filtering - Negative LOD Bias", "texQuality": "Texture Filtering - Quality",
            "threadOpt": "Threaded Optimization", "vrVrs": "VR - Variable Rate Supersampling", "vrPreFrames": "Virtual Reality Pre-Rendered Frames",
            "metalFX": "MetalFX Upscaling (driver hooks)"
        ]
        let tc: [String: String] = [
            "sharpen": "影像銳化", "cudaGpus": "CUDA - GPUs", "cudaFallback": "CUDA - 系統記憶體回退策略",
            "openglGdi": "OpenGL GDI 相容性", "openglGpu": "OpenGL 渲染 GPU", "presentMethod": "Vulkan/OpenGL 現行方法",
            "tripleBuffer": "三重緩衝", "lowLatency": "低延時模式", "aniso": "各向異性過濾",
            "bgMaxFps": "背景應用程式最大幀速率", "vsync": "垂直同步", "mfaa": "多幀取樣 AA (MFAA)",
            "fxaa": "平滑處理 - FXAA", "aaMode": "平滑處理 - 模式", "aaGamma": "平滑處理 - 灰度校正",
            "aaSamples": "平滑處理 - 設定", "aaTransparency": "平滑處理 - 透明度", "maxFps": "最大幀速率",
            "ambientOcc": "環境光遮蔽", "powerMode": "電源管理模式", "shaderCache": "著色器快取大小",
            "texTrilinear": "紋理過濾 - 三線性最佳化", "texAnisoOpt": "紋理過濾 - 各向異性取樣最佳化",
            "texLodBias": "紋理過濾 - 負 LOD 偏移", "texQuality": "紋理過濾 - 品質",
            "threadOpt": "執行緒最佳化", "vrVrs": "虛擬實境 - 可變速率超級取樣", "vrPreFrames": "虛擬實境預渲染幀數",
            "metalFX": "MetalFX 超分（驅動鉤子）"
        ]
        return (lang == .en ? en : tc)[id] ?? fallback
    }

    static func optionDisplay(_ opt: String, _ lang: AppLanguage) -> String {
        if lang == .zhHans { return opt }
        let en: [String: String] = [
            "关": "Off", "开": "On", "自动": "Auto", "锐化": "Sharpen", "全部": "All",
            "偏好无系统内存回退": "Prefer No Sysmem Fallback", "自动（由显示 GPU 决定）": "Auto (Display GPU)", "偏好 CMP 40HX": "Prefer CMP 40HX",
            "内联立即呈现": "Inline Present", "串行队列呈现": "Queued Present", "超高": "Ultra",
            "应用程序控制": "Application-controlled", "自适应": "Adaptive", "提高应用程序设置": "Enhance app setting", "替换所有应用程序设置": "Override app setting",
            "驱动程序默认值": "Driver Default", "禁用": "Disabled", "无限制": "Unlimited",
            "允许": "Allow", "锁定（Clamp）": "Clamp", "高质量": "High Quality", "质量": "Quality", "性能": "Performance", "高性能": "High Performance",
            "始终打开": "Always On", "最高性能优先": "Prefer Maximum Performance", "最佳功率": "Optimal Power",
            "应用程序配置到驱动": "Apply", "偏好 CMP 40HX  ": "Prefer CMP 40HX",
            "由应用程序决定": "Let the application decide", "驱动原生超分（DLSS）": "Driver-native upscaling (DLSS)",
            "驱动原生超分 + 帧生成": "Driver-native + Frame Generation", "驱动原生超分 + 光线重建": "Driver-native + Ray Reconstruction",
            "驱动原生超分 + 帧生成 + 光线重建": "Driver-native + Frame Gen + Ray Reconstruction"
        ]
        let tc: [String: String] = [
            "关": "關", "开": "開", "自动": "自動", "锐化": "銳化", "全部": "全部",
            "偏好无系统内存回退": "偏好無系統記憶體回退", "自动（由显示 GPU 决定）": "自動（由顯示 GPU 決定）", "偏好 CMP 40HX": "偏好 CMP 40HX",
            "内联立即呈现": "內聯立即呈現", "串行队列呈现": "序列佇列呈現", "超高": "超高",
            "应用程序控制": "應用程式控制", "自适应": "自適應", "提高应用程序设置": "提高應用程式設定", "替换所有应用程序设置": "取代所有應用程式設定",
            "驱动程序默认值": "驅動程式預設值", "禁用": "停用", "无限制": "無限制",
            "允许": "允許", "锁定（Clamp）": "鎖定（Clamp）", "高质量": "高品質", "质量": "品質", "性能": "效能", "高性能": "高效能",
            "始终打开": "始終開啟", "最高性能优先": "最高效能優先", "最佳功率": "最佳功率",
            "由应用程序决定": "由應用程式決定", "驱动原生超分（DLSS）": "驅動原生超分（DLSS）",
            "驱动原生超分 + 帧生成": "驅動原生超分 + 幀生成", "驱动原生超分 + 光线重建": "驅動原生超分 + 光線重建",
            "驱动原生超分 + 帧生成 + 光线重建": "驅動原生超分 + 幀生成 + 光線重建"
        ]
        return (lang == .en ? en : tc)[opt] ?? opt
    }

    // Windows 对照表三语
    static var aboutMappingRows: [(String, String, String)] {
        _ = langIdx
        return AboutMappingHolder.rows(for: AboutMappingHolder.lang)
    }
}

enum AboutMappingHolder {
    static var lang: AppLanguage = .zhHans
    static func rows(for l: AppLanguage) -> [(String, String, String)] {
        switch l {
        case .zhHans: return [
            ("系统信息 (System Information)", "驱动版本、GPU/显存/总线、系统诊断", "「系统信息」→ 环境体检（ESP/NVRM/EFI 7 项）与实时 RM/GSP 状态"),
            ("显示 (Resolution / Multiple Displays)", "分辨率、多屏、彩色、输入源切换", "「显示与信号输出」（实验性，默认收纳在设置中）→ DDC/CI 输入源切换 + 30s 安全试切"),
            ("调整视频 / Surround / PhysX", "视频叠加、颜色、Surround 多屏拼接", "40HX 无显示头，Surround/视频叠加无对应硬件路径；3D 预览直接绑定 40HX"),
            ("管理 3D 设置 (Manage 3D Settings)", "全局/程序 3D 设置、PowerMizer", "「管理 3D 设置」29 项参数（含 MetalFX 超分）+ 程序设置（即开启 40HX 独立渲染）+ RM 电源升频"),
            ("性能 / GPU 利用率 / 温度风扇", "时钟、温度、风扇、功耗、利用率", "「性能监控（RUSD）」+「温度与风扇」+「烤机」：功耗/频率/利用率/风扇曲线"),
            ("带宽与 PCIe 链路（本卡特有）", "Windows 版无对应项", "「Gen2 → Gen3 切换」「开机自动 Gen3」「带宽基准」"),
            ("MetalFX 超分（本机 40HX 实测）", "Windows 版无对应项（NVIDIA 自带 DLSS/FSR 类超分）", "「MetalFX 超分」：Spatial / Temporal 2× 实时预览 + 实测基准（PSNR / RUSD 遥测）+ PNG 证据")
        ]
        case .en: return [
            ("System Information", "Driver version, GPU/VRAM/bus, diagnostics", "System Information → ESP/NVRM/EFI checkup & live RM/GSP status"),
            ("Display (Resolution / Multiple Displays)", "Resolution, multi-monitor, input source", "Display & Signal (Experimental, hidden in Settings by default) → DDC/CI switching + 30s safe revert"),
            ("Video / Surround / PhysX", "Video overlay, color, Surround", "40HX has no display heads; Surround/video overlay N/A on macOS. 3D preview renders directly on 40HX"),
            ("Manage 3D Settings", "Global/Program 3D settings, PowerMizer", "Manage 3D Settings (29 knobs incl. MetalFX) + Program Settings (= 40HX dedicated rendering) + RM PERF_BOOST"),
            ("Performance / Utilization / Fans", "Clocks, temperature, fan, power, utilization", "Performance Monitor (RUSD) + Temperature & Fans + Stress Test with custom fan curves"),
            ("PCIe Link & Bandwidth (40HX specific)", "Not present in Windows NVCP", "Gen2 → Gen3 Switch, Auto Gen3 at Boot, and Bandwidth Benchmark"),
            ("MetalFX Upscaling (measured on 40HX)", "Not present in Windows NVCP (NVIDIA ships DLSS-class upscaling)", "MetalFX Upscaling: live Spatial / Temporal 2× preview + measured benchmark (PSNR / RUSD telemetry) + PNG evidence")
        ]
        case .zhHant: return [
            ("系統資訊 (System Information)", "驅動版本、GPU/顯存/匯流排、系統診斷", "「系統資訊」→ 環境體檢（ESP/NVRM/EFI 7 項）與即時 RM/GSP 狀態"),
            ("顯示 (Resolution / Multiple Displays)", "解析度、多螢幕、輸入源切換", "「顯示與信號輸出」（實驗性，預設收納在設定中）→ DDC/CI 切換 + 30 秒安全試切"),
            ("影片 / Surround / PhysX", "影片疊加、色彩、Surround 拼接", "40HX 無顯示頭，Surround/影片疊加無對應硬體路徑；3D 預覽直接綁定 40HX"),
            ("管理 3D 設定 (Manage 3D Settings)", "全域/程式 3D 設定、PowerMizer", "「管理 3D 設定」29 項參數（含 MetalFX 超分）+ 程式設定（即開啟 40HX 獨立渲染）+ RM 電源升頻"),
            ("效能 / GPU 利用率 / 風扇", "時脈、溫度、風扇、功耗、利用率", "「效能監控（RUSD）」+「溫度與風扇」+「烤機」：功耗/頻率/利用率/風扇曲線"),
            ("頻寬與 PCIe 鏈路（本卡特有）", "Windows 版無對應項", "「Gen2 → Gen3 切換」「開機自動 Gen3」「頻寬基準」"),
            ("MetalFX 超分（本機 40HX 實測）", "Windows 版無對應項（NVIDIA 自帶 DLSS 類超分）", "「MetalFX 超分」：Spatial / Temporal 2× 即時預覽 + 實測基準（PSNR / RUSD 遙測）+ PNG 證據")
        ]
        }
    }
}
