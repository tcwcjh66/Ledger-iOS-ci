import SwiftUI

// MARK: - 加密导出备份（AES-256-GCM + 口令派生密钥）

struct EncryptedExportSheet: View {
    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var password = ""
    @State private var confirm = ""
    @State private var fileURL: URL?
    @State private var errorText: String?

    private var passwordOK: Bool { password.count >= 4 && password == confirm }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("加密导出备份")
                                .font(XMFont.rounded(22, weight: .heavy))
                                .foregroundStyle(XMColor.textPrimary)
                            Text("AES-256-GCM 完整归档 · 校验和防篡改 · 口令只在这台设备上使用")
                                .font(.system(size: 12.5))
                                .foregroundStyle(XMColor.textSecondary)
                        }
                        Spacer()
                        GlassIconButton(systemImage: "xmark", size: 36) { dismiss() }
                    }
                    .padding(.top, 6)

                    Text("设置一个至少 4 位的口令，导出的 .lgb 文件只有输入同一口令才能导入。口令不会被保存，忘记口令这份备份将无法恢复。")
                        .font(.system(size: 13.5))
                        .foregroundStyle(XMColor.textSecondary)
                        .lineSpacing(3)

                    VStack(spacing: 10) {
                        SecureField("设置口令", text: $password)
                            .textContentType(.newPassword)
                            .font(.system(size: 16))
                            .foregroundStyle(XMColor.textPrimary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 13)
                            .glassCard(radius: 18)
                        SecureField("再输入一次口令", text: $confirm)
                            .textContentType(.newPassword)
                            .font(.system(size: 16))
                            .foregroundStyle(XMColor.textPrimary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 13)
                            .glassCard(radius: 18)
                    }

                    if !confirm.isEmpty && password != confirm {
                        Text("两次输入的口令不一致")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(XMColor.red)
                    }
                    if let errorText {
                        Text(errorText)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(XMColor.red)
                    }

                    GlassPrimaryButton("生成加密备份", systemImage: "lock.shield.fill", isEnabled: passwordOK) {
                        generate()
                    }

                    if let fileURL {
                        ShareLink(item: fileURL) {
                            HStack(spacing: 8) {
                                Image(systemName: "square.and.arrow.up")
                                Text("分享 / 保存加密备份文件")
                            }
                            .font(XMFont.rounded(16, weight: .semibold))
                            .foregroundStyle(XMColor.blue)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .glassCard(radius: 24)
                        }
                        .buttonStyle(.plain)

                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(XMColor.green)
                            Text("已生成加密备份（\(fileURL.lastPathComponent)），分享到文件 / 网盘 / 传输助手保存即可。")
                                .font(.system(size: 12.5))
                                .foregroundStyle(XMColor.textSecondary)
                        }
                    }

                    Text("导入：在「导入备份」里选择这份 .lgb 文件，按提示输入口令即可解密恢复。")
                        .font(.system(size: 12))
                        .foregroundStyle(XMColor.textTertiary)
                        .padding(.bottom, 20)
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func generate() {
        errorText = nil
        guard let encrypted = store.exportFullBackup(password: password) else {
            errorText = "导出失败，请重试"
            return
        }
        do {
            let stamp = DateKey.todayKey()
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Ledger 加密备份_\(stamp).lgb")
            try encrypted.write(to: url, options: .atomic)
            fileURL = url
            store.showToast("加密归档已生成（含校验和）", style: .success)
        } catch {
            errorText = (error as? LocalizedError)?.errorDescription ?? "写入失败：\(error.localizedDescription)"
        }
    }
}