// GlobalHotKeys.swift — Carbon 全局热键（免辅助功能权限）
// 预置热键（⌃⌥⌘ 组合，不与系统常用快捷键冲突）：
//   ⌃⌥⌘H  开关悬浮监控 OSD
//   ⌃⌥⌘1..5  切换并应用 Profile 1–5
//   ⌃⌥⌘B  开始/停止 GPU 烤机
//   ⌃⌥⌘L  开始/停止 CSV 硬件记录
//   ⌃⌥⌘S  保存当前遥测报告 PNG 快照

import Foundation
import Carbon
import Cocoa

final class GlobalHotKeys {
    private var refs: [EventHotKeyRef?] = []
    private var handlerRef: EventHandlerRef?
    var onAction: ((Int) -> Void)?

    // id 编码：1=OSD, 2..6=Profile 1..5, 7=GPU 烤机, 8=CSV 记录, 9=PNG 快照
    func registerAll() {
        unregisterAll()
        let bindings: [(Int, UInt32, UInt32)] = [
            (1, UInt32(kVK_ANSI_H), UInt32(controlKey | optionKey | cmdKey)),
            (2, UInt32(kVK_ANSI_1), UInt32(controlKey | optionKey | cmdKey)),
            (3, UInt32(kVK_ANSI_2), UInt32(controlKey | optionKey | cmdKey)),
            (4, UInt32(kVK_ANSI_3), UInt32(controlKey | optionKey | cmdKey)),
            (5, UInt32(kVK_ANSI_4), UInt32(controlKey | optionKey | cmdKey)),
            (6, UInt32(kVK_ANSI_5), UInt32(controlKey | optionKey | cmdKey)),
            (7, UInt32(kVK_ANSI_B), UInt32(controlKey | optionKey | cmdKey)),
            (8, UInt32(kVK_ANSI_L), UInt32(controlKey | optionKey | cmdKey)),
            (9, UInt32(kVK_ANSI_S), UInt32(controlKey | optionKey | cmdKey)),
        ]

        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        let installStatus = InstallEventHandler(GetApplicationEventTarget(), { _, event, userData -> OSStatus in
            guard let event = event, let userData = userData else { return OSStatus(eventNotHandledErr) }
            var hkID = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &hkID)
            let me = Unmanaged<GlobalHotKeys>.fromOpaque(userData).takeUnretainedValue()
            let id = Int(hkID.id)
            DispatchQueue.main.async { me.onAction?(id) }
            return noErr
        }, 1, &spec, selfPtr, &handlerRef)
        guard installStatus == noErr else { return }

        for (id, code, mods) in bindings {
            var ref: EventHotKeyRef? = nil
            let hkid = EventHotKeyID(signature: OSType(0x41423139), id: UInt32(id)) // 'AB19'
            if RegisterEventHotKey(code, mods, hkid, GetApplicationEventTarget(), 0, &ref) == noErr {
                refs.append(ref)
            }
        }
    }

    func unregisterAll() {
        for r in refs { if let r { UnregisterEventHotKey(r) } }
        refs.removeAll()
        if let h = handlerRef { RemoveEventHandler(h); handlerRef = nil }
    }

    deinit { unregisterAll() }
}
