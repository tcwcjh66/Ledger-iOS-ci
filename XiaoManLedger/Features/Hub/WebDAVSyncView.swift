import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - 加密 WebDAV 多端同步 + 文件 App 离线交换

struct WebDAVSyncView: View {
    @Environment(LedgerStore.self) private var store
    @StateObject private var manager = WebDAVSyncManager.shared

    @State private var mode: WebDAVSyncMode = .twoWay
    @State private var testResult: String?
    @State private var testing = false
    @State private var pendingRestore: WebDAVHistoryEntry?
    @State private var exportURL: URL?
    @State private var exportError: String?
    @State private var showImporter = false
    @State private var importMessage: String?

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("加密多端同步")
                    heroCard
                    configCard
                    actionCard
                    fileAppCard
                    historyCard
                    privacyCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog("恢复这份快照？", isPresented: Binding(
            get: { pendingRestore != nil },
            set: { if !$0 { pendingRestore = nil } }
        ), presenting: pendingRestore) { entry in
            Button("恢复（覆盖当前账本）", role: .destructive) {
                if let err = manager.restoreHistory(entry, store: store) { manager.errorText = err }
                pendingRestore = nil
            }
            Button("取消", role: .cancel) { pendingRestore = nil }
        } message: { entry in
            Text("将回到 \(entry.date.formatted(date: .abbreviated, time: .shortened)) 的 \(entry.txCount) 笔流水。建议先「仅上传本机」留一份云端备份。")
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.data, .json], allowsMultipleSelection: false) { result in
            handleImport(result)
        }
    }

    // MARK: 顶部

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("🔐 Ledger 加密同步").font(XMFont.rounded(14, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
                Spacer()
                FunPill(text: manager.isReady ? "已配置" : "待配置", emoji: manager.isReady ? "🛰️" : "🧩", index: manager.isReady ? 1 : 2)
            }
            Text(manager.statusText)
                .font(XMFont.rounded(22, weight: .heavy)).foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            Text("AES-256-GCM 端到端加密 · 同步信封自动合并去重 · 最近 5 份同步前快照可回滚")
                .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(0.94)).lineSpacing(2)
            if let last = manager.lastSyncAt {
                Text("上次同步：\(last.formatted(date: .abbreviated, time: .shortened))")
                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(0.82))
            }
            if let err = manager.errorText {
                Text("⚠️ \(err)").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.22), radius: 16, y: 8)
    }

    // MARK: 配置

    private var configCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("⚙️").font(.system(size: 17))
                Text("WebDAV 服务器").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("坚果云 / Nextcloud / NAS").font(.system(size: 11, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
            }
            HubField(placeholder: "服务器地址，如 https://dav.jianguoyun.com/dav/", text: $manager.config.serverURL, keyboard: .URL)
            HubField(placeholder: "账号（邮箱 / 用户名）", text: $manager.config.username)
            SecureField("App 密码 / 应用专用密码", text: $manager.password)
                .font(.system(size: 15.5, weight: .medium))
                .foregroundStyle(XMColor.textPrimary)
                .padding(.horizontal, 14).padding(.vertical, 12)
                .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.7), lineWidth: 0.8))
            HubField(placeholder: "远端文件路径，默认 Ledger/ledger.enc", text: $manager.config.remotePath)
            Toggle(isOn: $manager.config.autoSync) {
                Text("下次打开自动同步").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            }
            .tint(XMColor.blue)
            HStack(spacing: 8) {
                CandyButton(title: testing ? "测试中…" : "测试连接", emoji: "📡", index: 0, enabled: manager.isReady && !testing) {
                    testing = true
                    testResult = nil
                    Task {
                        do {
                            let msg = try await manager.testConnection()
                            testResult = "✅ \(msg)"
                            Haptics.success()
                        } catch {
                            testResult = "❌ \(error.localizedDescription)"
                        }
                        testing = false
                    }
                }
                if let testResult {
                    Text(testResult).font(.system(size: 11.8, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Text("密码只保存在本机 Keychain，不会写进日志或上传；账本文件在上传前已在本机加密成密文。")
                .font(.system(size: 11.5)).foregroundStyle(XMColor.textTertiary).lineSpacing(2)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    // MARK: 同步动作

    private var actionCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Text("🔄").font(.system(size: 17))
                Text("同步方式").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            }
            GlassSegmented(options: WebDAVSyncMode.allCases.map { ($0, $0.rawValue) }, selection: $mode)
            GlassPrimaryButton(manager.isSyncing ? "同步中…" : "开始\(mode.rawValue)", systemImage: "arrow.triangle.2.circlepath", isEnabled: manager.isReady && !manager.isSyncing) {
                Task { await manager.sync(store: store, mode: mode) }
            }
            Text(modeHint)
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            HStack(spacing: 6) {
                Text("📦").font(.system(size: 13))
                Text("当前本机：\(store.data.transactions.count) 笔流水 · \(store.data.accounts.count) 个账户 · \(store.data.categories.count) 个分类")
                    .font(.system(size: 11.8, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var modeHint: String {
        switch mode {
        case .twoWay: return "双向同步：先拉取远端并去重合并到本机，再把合并后的完整账本加密上传。"
        case .pullOnly: return "仅拉取合并：只把远端较新的内容合并过来，不改动远端文件。"
        case .pushOnly: return "仅上传本机：把当前本机账本加密覆盖到远端（会先自动留一份本机历史快照）。"
        }
    }

    // MARK: 文件 App 离线同步

    private var fileAppCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("📁").font(.system(size: 17))
                Text("文件 App / AirDrop 离线交换").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                FunPill(text: "无需服务器", emoji: "✈️", index: 3)
            }
            Text("用上面的 App 密码把整本账本加密成 .ledgerenc 文件，通过「存储到文件」放进 iCloud Drive / 文件 App，或在另一台 iPhone 上选择这个文件合并。")
                .font(.system(size: 12.2, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            HStack(spacing: 10) {
                CandyButton(title: "生成加密文件", emoji: "🔐", index: 1, enabled: manager.isReady) {
                    exportEncryptedFile()
                }
                CandyButton(title: "从文件合并", emoji: "📥", index: 4, enabled: manager.isReady) {
                    importMessage = nil
                    showImporter = true
                }
                Spacer(minLength: 0)
            }
            if let exportURL {
                ShareLink(item: exportURL) {
                    HStack(spacing: 7) {
                        Image(systemName: "square.and.arrow.up")
                        Text("分享 / 存储到文件 App（\(exportURL.lastPathComponent)）")
                    }
                    .font(XMFont.rounded(14, weight: .semibold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(XMColor.blue, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            if let exportError {
                Text("⚠️ \(exportError)").font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.red)
            }
            if let importMessage {
                Text(importMessage).font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func exportEncryptedFile() {
        exportError = nil
        guard !manager.password.isEmpty else { exportError = "请先在 WebDAV 配置里填写 App 密码（作为加密口令）"; return }
        guard let raw = store.exportJSON(), !raw.isEmpty else { exportError = "账本为空"; return }
        do {
            let bundle = store.makeSyncBundle(deviceName: UIDevice.current.name)
            let sealed = try BackupCrypto.encrypt(try SyncBundleCodec.encode(bundle), password: manager.password)
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("LedgerExport", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let url = dir.appendingPathComponent("Ledger-\(Int(Date().timeIntervalSince1970)).ledgerenc")
            try sealed.write(to: url, options: .atomic)
            exportURL = url
        } catch {
            exportError = error.localizedDescription
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let e):
            importMessage = "❌ 选择文件失败：\(e.localizedDescription)"
        case .success(let urls):
            guard let url = urls.first else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let raw = try Data(contentsOf: url)
                let plain = try BackupCrypto.decrypt(raw, password: manager.password)
                let bundle = try SyncBundleCodec.decode(plain)
                let res = store.mergeRemoteBundle(bundle)
                if res.changed { Haptics.success() }
                importMessage = "✅ 已合并：\(res.report.summary)"
                store.showToast("文件同步完成：\(res.report.summary)", style: .success)
            } catch BackupCryptoError.wrongPassword {
                importMessage = "❌ 解密失败：当前 App 密码与导出时不一致"
            } catch {
                importMessage = "❌ 导入失败：\(error.localizedDescription)"
            }
        }
    }

    // MARK: 历史快照

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("🕰️ 同步前快照（最近 5 份）").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                if !manager.history.isEmpty {
                    Button("清空") { manager.clearHistory() }
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.red)
                        .buttonStyle(.plain)
                }
            }
            if manager.history.isEmpty {
                Text("完成一次双向同步后，会自动加密保存同步前的本机账本，最多保留 5 份，可一键整体回滚。")
                    .font(.system(size: 12.2, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            } else {
                ForEach(manager.history) { entry in
                    HStack(spacing: 10) {
                        Text("📦").font(.system(size: 17))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(entry.date.formatted(date: .abbreviated, time: .shortened)) · \(entry.txCount) 笔")
                                .font(.system(size: 13, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                            Text("\(entry.deviceName) · 加密快照")
                                .font(.system(size: 11)).foregroundStyle(XMColor.textTertiary)
                        }
                        Spacer(minLength: 0)
                        Button("恢复") { pendingRestore = entry }
                            .font(.system(size: 12.5, weight: .bold)).foregroundStyle(XMColor.blue)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(XMColor.blue.opacity(0.10), in: Capsule())
                            .buttonStyle(.plain)
                    }
                    if entry.id != manager.history.last?.id { Divider().opacity(0.25) }
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var privacyCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("🔒 端到端加密说明").font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            Text("• 密钥由你的 App 密码 + 随机盐经 5000 轮 SHA-256 派生，采用 AES-256-GCM 认证加密。\n• 服务器只看到乱码密文和修改时间，看不到任何账单、商户、金额。\n• 忘掉 App 密码将无法解密云端文件，请务必备份密码。\n• 坚果云：在「安全选项 → 第三方应用管理」生成应用密码，服务器填 https://dav.jianguoyun.com/dav/。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(3)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
    }
}