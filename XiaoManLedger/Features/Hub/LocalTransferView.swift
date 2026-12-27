import SwiftUI
import UniformTypeIdentifiers

// MARK: - v3.3 本地加密传输：AES-256 加密账本 → AirDrop / 文件 → 另一台 iPhone 离线恢复（不经过任何服务器）

struct LocalTransferView: View {
    @Environment(LedgerStore.self) private var store
    @State private var password = ""
    @State private var exportURL: URL?
    @State private var errorText: String?
    @State private var isExporting = false
    @State private var showImporter = false
    @State private var pendingEncrypted: Data?
    @State private var decryptPassword = ""
    @State private var decryptError: String?
    @State private var pendingPlain: Data?
    @State private var incomingName = ""

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("加密传输")
                    introCard
                    exportCard
                    receiveCard
                    if let pendingEncrypted { decryptCard(pendingEncrypted) }
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.data, .item], allowsMultipleSelection: false) { result in
            handleFile(result)
        }
        .confirmationDialog("用这份备份覆盖当前账本？", isPresented: Binding(get: { pendingPlain != nil }, set: { if !$0 { pendingPlain = nil } }), titleVisibility: .visible) {
            Button("解密并恢复（覆盖当前账本）") { restorePending() }
            Button("取消", role: .cancel) { pendingPlain = nil }
        } message: {
            Text("恢复后当前账本会被替换，建议先到「自动备份」点一次「立即备份」。")
        }
    }

    private var introCard: some View {
        HStack(alignment: .top, spacing: 12) {
            MascotOrb(emoji: "📡", size: 44, gradientIndex: 1)
            VStack(alignment: .leading, spacing: 3) {
                Text("隔空投送账本，不经过任何服务器").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Text("导出时用 AES-256-GCM + 口令加密成 .lgb 文件，通过 AirDrop、微信/QQ 面对面文件、iCloud Drive 文件或数据线发到另一台 iPhone；对方在下方选择文件并输入同一口令即可恢复。没有账号、没有云端同步、没有第三方服务器。")
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(3)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var exportCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("📤").font(.system(size: 18))
                Text("发送这台手机的账本").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            }
            Text("设置一个至少 4 位的传输口令（不要和锁屏密码相同），对方接收时需要输入它。").font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            SecureField("传输口令（至少 4 位）", text: $password)
                .textContentType(.password)
                .padding(.horizontal, 14).frame(height: 46)
                .background(Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(.white.opacity(0.85), lineWidth: 1))
            GlassPrimaryButton(isExporting ? "加密中…" : "生成加密账本文件", systemImage: "lock.doc.fill", isEnabled: !isExporting && password.count >= 4) {
                exportFile()
            }
            if let errorText {
                Text(errorText).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.red)
            }
            if let exportURL {
                HStack(spacing: 10) {
                    Text("🔐").font(.system(size: 24))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(exportURL.lastPathComponent).font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                        Text("已加密 · 只有同一口令能打开").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.green)
                    }
                    Spacer()
                    ShareLink(item: exportURL) {
                        Text("隔空投送 / 分享").font(.system(size: 12.5, weight: .heavy)).foregroundStyle(.white)
                            .padding(.horizontal, 11).padding(.vertical, 8).background(XMColor.blue, in: Capsule())
                    }.buttonStyle(.plain)
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(XMColor.green.opacity(0.10), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private var receiveCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("📥").font(.system(size: 18))
                Text("接收另一台手机的账本").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            }
            Text("先通过 AirDrop 或「文件」App 把对方的 .lgb 文件存到这台 iPhone，再点下面选择它。支持 Ledger 加密 .lgb 与普通 JSON 备份。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            GlassSecondaryButton("选择加密账本文件（.lgb / .json）", systemImage: "folder.fill") {
                showImporter = true
            }
            if let incomingName, !incomingName.isEmpty {
                Text("已读取：\(incomingName)").font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func decryptCard(_ raw: Data) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("🔓").font(.system(size: 18))
                Text("输入对方设置的传输口令").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            }
            SecureField("传输口令", text: $decryptPassword)
                .textContentType(.password)
                .padding(.horizontal, 14).frame(height: 46)
                .background(Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            if let decryptError {
                Text(decryptError).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.red)
            }
            HStack(spacing: 8) {
                GlassPrimaryButton("解密并预览", systemImage: "lock.open.fill", isEnabled: !decryptPassword.isEmpty) {
                    do {
                        let plain = try BackupCrypto.decrypt(raw, password: decryptPassword)
                        decryptError = nil
                        pendingPlain = plain
                    } catch {
                        decryptError = "口令不对，或文件已损坏，请确认后重试"
                        Haptics.warning()
                    }
                }
                GlassSecondaryButton("取消") {
                    pendingEncrypted = nil; decryptPassword = ""; decryptError = ""
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func exportFile() {
        isExporting = true
        errorText = nil
        defer { isExporting = false }
        guard let plain = store.exportJSON() else { errorText = "当前没有可导出的账本数据"; return }
        do {
            let enc = try BackupCrypto.encrypt(plain, password: password)
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "yyyyMMdd-HHmm"
            let name = "Ledger-加密账本-\(f.string(from: Date())).lgb"
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
            try enc.write(to: url, options: .atomic)
            exportURL = url
            Haptics.success()
            store.showToast("加密完成，点「隔空投送 / 分享」发给另一台手机", style: .success)
        } catch {
            errorText = "加密失败：\(error.localizedDescription)"
        }
    }

    private func handleFile(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else {
                store.showToast("读取文件失败，换一个文件试试", style: .warning)
                return
            }
            incomingName = url.lastPathComponent
            decryptError = nil
            pendingPlain = nil
            if BackupCrypto.isEncrypted(data) {
                pendingEncrypted = data
                decryptPassword = ""
            } else {
                pendingEncrypted = nil
                pendingPlain = data
            }
        case .failure(let err):
            store.showToast("选择文件失败：\(err.localizedDescription)", style: .warning)
        }
    }

    private func restorePending() {
        guard let plain = pendingPlain else { return }
        if let err = store.importJSON(plain) {
            store.showToast(err, style: .warning)
            Haptics.warning()
        } else {
            store.showToast("已恢复这份加密账本 ✨", style: .success)
            Haptics.success()
            FunStore.shared.celebrate(message: "账本已安全送达这台 iPhone", emoji: "📡")
            pendingEncrypted = nil
            decryptPassword = ""
            pendingPlain = nil
        }
    }
}
