// HUDWindow.swift — 置顶监控悬浮层（桌面置顶实时显示）
// 采用 NSPanel (.nonactivatingPanel)，不抢前台游戏/应用焦点；支持透明度、紧凑模式、锁定鼠标穿透、全空间显示。

import AppKit
import SwiftUI

final class HUDController {
    private var panel: NSPanel?

    func show<Content: View>(rootView: Content) {
        if let p = panel { p.orderFrontRegardless(); return }
        let p = NSPanel(contentRect: NSRect(x: 120, y: 900, width: 340, height: 280),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        p.isReleasedWhenClosed = false
        p.contentView = NSHostingView(rootView: rootView)

        // 恢复上次位置
        let ud = UserDefaults.standard
        if ud.object(forKey: "AB_HUD_X") != nil {
            let x = ud.double(forKey: "AB_HUD_X"), y = ud.double(forKey: "AB_HUD_Y")
            p.setFrameOrigin(NSPoint(x: x, y: y))
        } else if let scr = NSScreen.main {
            p.setFrameOrigin(NSPoint(x: scr.visibleFrame.minX + 24, y: scr.visibleFrame.maxY - 300))
        }
        p.orderFrontRegardless()
        panel = p
    }

    func updateLevel(useStatusBar: Bool) {
        panel?.level = useStatusBar ? .statusBar : .floating
    }

    func updateOpacity(_ v: Double) {
        panel?.alphaValue = CGFloat(max(0.2, min(1.0, v)))
    }

    func updateMousePassThrough(_ ignore: Bool) {
        panel?.ignoresMouseEvents = ignore
    }

    func savePosition() {
        if let p = panel {
            UserDefaults.standard.set(Double(p.frame.origin.x), forKey: "AB_HUD_X")
            UserDefaults.standard.set(Double(p.frame.origin.y), forKey: "AB_HUD_Y")
        }
    }

    func hide() {
        savePosition()
        panel?.orderOut(nil)
        panel = nil
    }

    func positionSizeText() -> String {
        guard let p = panel else { return "未显示" }
        return "(\(Int(p.frame.origin.x)), \(Int(p.frame.origin.y)))"
    }
}
