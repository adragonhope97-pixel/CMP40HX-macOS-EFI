// WelcomePromoView.swift — 每次启动初始显示在侧栏右侧功能区的宣传首图页
// 规则：每次启动出现且仅出现一次；点击左侧任意功能后 selected 变为非空，本页立即消失且本次运行内不再出现。

import SwiftUI
import AppKit

struct WelcomePromoView: View {
    static let githubURL = URL(string: "https://github.com/adragonhope97-pixel/CMP40HX-macOS-EFI")!

    @ObservedObject var app: AppSettings
    var imageOverride: NSImage? = nil

    // 使用纯 PNG 资源 + NSBitmapImageRep 预解码成原始 RGBA 位图（CGBitmapProvider），
    // 完全绕过 ImageIO 惰性 IOSurface/AppleVPA 硬件 JPEG 解码路径（本机 AppleVPA 曾卡死内核 ioctl 导致窗口起不来）。
    private var bannerCGImage: CGImage? {
        if let im = imageOverride {
            if let cg = im.cgImage(forProposedRect: nil, context: nil, hints: nil) { return cg }
        }
        var data: Data?
        if let path = Bundle.main.path(forResource: "WelcomeBanner", ofType: "png") {
            data = try? Data(contentsOf: URL(fileURLWithPath: path))
        }
        guard let d = data, let rep = NSBitmapImageRep(data: d) else { return nil }
        return rep.cgImage
    }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 18) {
                    // 首图卡片
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color(red: 0.03, green: 0.05, blue: 0.09))
                        if let cg = bannerCGImage {
                            Image(decorative: cg, scale: 1.0)
                                .resizable()
                                .interpolation(.high)
                                .aspectRatio(contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                        } else {
                            Text("CMP40HX Gen3")
                                .font(.system(size: 36, weight: .bold)).foregroundStyle(.white)
                                .frame(maxWidth: .infinity, minHeight: 240)
                        }
                    }
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(
                                LinearGradient(colors: [Color.cyan.opacity(0.55), Color.blue.opacity(0.2), Color.cyan.opacity(0.45)],
                                               startPoint: .topLeading, endPoint: .bottomTrailing),
                                lineWidth: 1.5
                            )
                    )
                    .shadow(color: Color.blue.opacity(0.18), radius: 18, y: 8)
                    .frame(maxWidth: min(geo.size.width - 60, 820))

                    // 宣传文字与 GitHub 按钮区
                    VStack(spacing: 10) {
                        Text(app.t("welcomeTitle"))
                            .font(.system(size: 23, weight: .heavy))
                            .foregroundStyle(
                                LinearGradient(colors: [Color(red: 0.45, green: 0.85, blue: 1.0), Color.white],
                                               startPoint: .leading, endPoint: .trailing)
                            )

                        Text(app.t("welcomeTagline"))
                            .font(.system(size: 13.5, weight: .medium)).foregroundStyle(.white.opacity(0.88))
                            .multilineTextAlignment(.center)

                        Text(app.t("welcomeHighlights"))
                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(Color.green.opacity(0.92))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 2)

                        Button {
                            NSWorkspace.shared.open(WelcomePromoView.githubURL)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "star.fill").font(.system(size: 13)).foregroundStyle(Color.yellow)
                                Text(app.t("welcomeOpenGitHub")).font(.system(size: 14, weight: .bold)).foregroundStyle(Color.white)
                                Image(systemName: "arrow.up.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.white)
                            }
                            .padding(.horizontal, 26).padding(.vertical, 11)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(LinearGradient(colors: [Color(red: 0.12, green: 0.52, blue: 0.96), Color(red: 0.08, green: 0.36, blue: 0.84)], startPoint: .leading, endPoint: .trailing))
                            )
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.cyan.opacity(0.45), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 6)

                        Text(app.t("welcomeHint"))
                            .font(.system(size: 11)).foregroundStyle(.secondary)
                            .padding(.top, 4)
                    }
                    .padding(.horizontal, 24).padding(.vertical, 14)
                    .frame(maxWidth: min(geo.size.width - 60, 820))
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color(red: 0.08, green: 0.11, blue: 0.17))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.cyan.opacity(0.22), lineWidth: 1)
                    )
                }
                .padding(22)
                .frame(maxWidth: .infinity)
            }
        }
        .background(Color(red: 0.03, green: 0.045, blue: 0.08))
    }
}
