import SwiftUI
import UIKit

/// v3.4 多套 App 图标：默认 / 蜜桃汽水 / 抹茶奶绿 / 星夜深蓝
@MainActor
final class AppIconManager: ObservableObject {
    @Published var current: String? = UIApplication.shared.alternateIconName
    @Published var message: String?

    func select(_ name: String?) {
        guard UIApplication.shared.supportsAlternateIcons else {
            message = "当前设备 / 模拟器不支持动态更换图标，安装到真机后即可使用。"
            return
        }
        UIApplication.shared.setAlternateIconName(name) { error in
            Task { @MainActor in
                if let error {
                    self.message = "切换失败：\(error.localizedDescription)"
                } else {
                    self.current = name
                    self.message = nil
                }
            }
        }
    }
}

struct AppIconPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var manager = AppIconManager()

    private let options: [(id: String?, name: String, emoji: String, desc: String, color: Color)] = [
        (nil, "默认 · 晴空小鲸鱼", "🐳", "白蓝渐变 + 小鲸鱼", XMColor.blue),
        ("AppIconPeach", "蜜桃汽水", "🍑", "粉橘蜜桃色，甜甜的", Color(xmHex: "#FF8FA3")),
        ("AppIconMatcha", "抹茶奶绿", "🍵", "清新抹茶绿，很治愈", Color(xmHex: "#5FB878")),
        ("AppIconMidnight", "星夜深蓝", "🌌", "暗夜蓝紫，夜间更沉稳", Color(xmHex: "#2B3A8F"))
    ]

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("App 图标") {
                        GlassIconButton(systemImage: "xmark", size: 36) { dismiss() }
                    }
                    Text("选一个喜欢的 Ledger 桌面图标，回到主屏幕立即生效；随时可以换回默认。")
                        .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(options, id: \.name) { opt in
                        Button {
                            Haptics.tap()
                            manager.select(opt.id)
                        } label: {
                            HStack(spacing: 14) {
                                Group {
                                    if let img = UIImage(named: opt.id ?? "AppIcon") {
                                        Image(uiImage: img).resizable().scaledToFill()
                                    } else {
                                        Text(opt.emoji).font(.system(size: 30))
                                    }
                                }
                                .frame(width: 62, height: 62)
                                .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(.white.opacity(0.7), lineWidth: 1.5))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(opt.name).font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                                    Text(opt.desc).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                                }
                                Spacer(minLength: 4)
                                if manager.current == opt.id {
                                    Image(systemName: "checkmark.circle.fill").font(.system(size: 22)).foregroundStyle(XMColor.blue)
                                } else {
                                    Circle().strokeBorder(XMColor.textTertiary.opacity(0.45), lineWidth: 1.5).frame(width: 21, height: 21)
                                }
                            }
                            .padding(12).glassCard(radius: 22, interactive: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("选择图标 \(opt.name)")
                    }
                    if let message = manager.message {
                        Text(message).font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.orange)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12).glassCard(radius: 18)
                    }
                    Text("小提示：系统会在切换图标时弹出「已更换 App 图标」提示，这是 iOS 的正常行为。")
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 60)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}
