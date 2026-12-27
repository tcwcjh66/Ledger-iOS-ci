import SwiftUI

// MARK: - 应用锁遮罩（面容 ID / 触控 ID / 设备密码）

struct AppLockView: View {
    @Environment(AppLockManager.self) private var lock

    var body: some View {
        ZStack {
            AuroraBackground()
            VStack(spacing: 16) {
                LogoBadge(size: 76)
                Text("Ledger 已锁定")
                    .font(XMFont.rounded(24, weight: .heavy))
                    .foregroundStyle(XMColor.textPrimary)
                Text("验证身份后继续查看你的账本")
                    .font(.system(size: 14))
                    .foregroundStyle(XMColor.textSecondary)

                GlassPrimaryButton(lock.isAuthenticating ? "验证中…" : "使用 \(lock.biometryName) 解锁", systemImage: "faceid", isEnabled: !lock.isAuthenticating) {
                    Task { await lock.unlock() }
                }
                .padding(.horizontal, 36)
                .padding(.top, 6)

                if let error = lock.lastErrorText {
                    Text(error)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(XMColor.red)
                }
                Text("账本数据始终只保存在这台设备上")
                    .font(.system(size: 12))
                    .foregroundStyle(XMColor.textTertiary)
                    .padding(.top, 4)
            }
            .padding(28)
        }
    }
}
