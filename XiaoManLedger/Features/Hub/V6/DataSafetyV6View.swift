import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - v6.0 数据安全 4.0：备份轮转、数据体检、加密导出/恢复、体检修复、隐私遮罩、日志脱敏

struct RawBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data, .json, .zip] }
    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct DataSafetyV6View: View {
    @Environment(LedgerStore.self) private var store
    @AppStorage(PrivacyTools.maskKey) private var privacyMask = false
    @State private var password = ""
    @State private var restorePassword = ""
    @State private var backups: [URL] = []
    @State private var diagnostics: [DiagnosticEventV5] = []
    @State private var exportDocument: RawBackupDocument?
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var importedData: Data?
    @State private var inspection: BackupInspection?
    @State private var restoreError: String?
    @State private var pendingRestoreURL: URL?
    @State private var showRestoreAutoConfirm = false
    @State private var showRestoreFileConfirm = false

    private var audit: SecurityAuditV6 {
        SecurityV6Engine.audit(data: store.data, backupsCount: backups.count)
    }
    private var rotation: SecurityRotationV6 {
        SecurityV6Engine.rotation(fileNames: backups.map(\.lastPathComponent))
    }
    private var strength: PasswordStrengthV6 {
        SecurityV6Engine.passwordStrength(password)
    }
    private var redactedLogText: String {
        SecurityV6Engine.redactDiagnostics(DiagnosticsV5.exportText())
    }

    var body: some View {
        let a = audit
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("数据安全 4.0")
                    auditCard(a)
                    backupCard
                    exportCard
                    restoreCard
                    privacyCard
                    logCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            refreshBackups()
            diagnostics = DiagnosticsV5.events()
        }
        .fileExporter(isPresented: $showExporter, document: exportDocument, contentType: .data,
                      defaultFilename: SecurityV6Engine.backupFileName()) { result in
            switch result {
            case .success:
                store.showToast("备份文件已导出，请妥善保管", style: .success)
                Haptics.success()
            case .failure:
                store.showToast("导出已取消或失败", style: .info)
            }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.data, .json, .zip]) { result in
            handleImport(result)
        }
        .confirmationDialog("恢复自动备份？", isPresented: $showRestoreAutoConfirm, titleVisibility: .visible) {
            Button("覆盖恢复当前账本", role: .destructive) {
                if let url = pendingRestoreURL {
                    if let err = store.restoreAutoBackup(url) {
                        store.showToast(err, style: .warning)
                    } else {
                        store.showToast("已从 \(url.lastPathComponent) 恢复", style: .success)
                        Haptics.success()
                    }
                    refreshBackups()
                }
                pendingRestoreURL = nil
            }
            Button("取消", role: .cancel) { pendingRestoreURL = nil }
        } message: {
            Text(pendingRestoreURL?.lastPathComponent ?? "")
        }
        .confirmationDialog("覆盖恢复这份文件？", isPresented: $showRestoreFileConfirm, titleVisibility: .visible) {
            Button("确认覆盖恢复", role: .destructive) { confirmRestoreFile() }
            Button("取消", role: .cancel) {}
        } message: {
            Text(inspection?.summary ?? "恢复会覆盖当前账本，建议先导出一次备份。")
        }
    }

    private func auditCard(_ a: SecurityAuditV6) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().stroke(XMColor.track, lineWidth: 8)
                    Circle().trim(from: 0, to: CGFloat(max(0, min(1, Double(a.score) / 100))))
                        .stroke(a.score >= 90 ? XMColor.green : (a.score >= 70 ? XMColor.blue : XMColor.orange),
                                style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(a.score)")
                        .font(XMFont.amount(21, weight: .heavy))
                        .foregroundStyle(XMColor.textPrimary)
                }
                .frame(width: 68, height: 68)
                VStack(alignment: .leading, spacing: 3) {
                    Text("数据体检 · \(a.level)")
                        .font(XMFont.rounded(16, weight: .bold))
                        .foregroundStyle(XMColor.textPrimary)
                    Text(a.summary)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            if !a.issues.isEmpty {
                ForEach(a.issues, id: \.self) { issue in
                    HStack(alignment: .top, spacing: 6) {
                        Text("⚠️").font(.system(size: 12))
                        Text(issue)
                            .font(.system(size: 12.2, weight: .medium))
                            .foregroundStyle(XMColor.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            if !a.passed.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(a.passed.prefix(5), id: \.self) { p in
                        HStack(spacing: 5) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(XMColor.green)
                            Text(p)
                                .font(.system(size: 11.8, weight: .medium))
                                .foregroundStyle(XMColor.textSecondary)
                        }
                    }
                    if a.passed.count > 5 {
                        Text("另有 \(a.passed.count - 5) 项检查通过")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(XMColor.textTertiary)
                    }
                }
            }
            GlassSecondaryButton("一键修复可修复的数据问题", systemImage: "wrench.and.screwdriver.fill", tint: XMColor.blue) {
                let msg = store.repairCurrentData()
                if msg.contains("没有发现问题") { store.showToast(msg, style: .success) }
                refreshBackups()
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var backupCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "本地自动备份 · 轮转策略", trailingText: "\(backups.count) 份")
            Text(rotation.summary)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(XMColor.textPrimary)
            Text("策略：保留最近 \(SecurityV6Engine.defaultKeepBackups) 份，旧版本自动归入可清理清单；同一天多次修改只保留当天最新一份。")
                .font(.system(size: 11.8, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                GlassPrimaryButton("立即备份", systemImage: "externaldrive.fill.badge.plus") {
                    let ok = store.backupNow()
                    refreshBackups()
                    store.showToast(ok ? "已生成一份新的本地备份" : "备份失败，请检查存储空间", style: ok ? .success : .warning)
                    if ok { Haptics.success() }
                }
                GlassSecondaryButton("回滚最新健康备份", systemImage: "clock.arrow.circlepath", tint: XMColor.orange) {
                    if let msg = store.restoreLatestValidAutoBackup() {
                        store.showToast(msg, style: .warning)
                    } else {
                        store.showToast("已从最新健康备份恢复", style: .success)
                        Haptics.success()
                    }
                    refreshBackups()
                }
            }
            if backups.isEmpty {
                V6InfoBanner(icon: "🗂️", title: "还没有自动备份",
                             message: "点「立即备份」创建第一份本地快照；之后每次修改账本也会自动更新当天快照。",
                             color: XMColor.blue)
            } else {
                ForEach(backups.prefix(6), id: \.self) { url in
                    HStack(spacing: 9) {
                        Text("🗂️").font(.system(size: 16))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(url.lastPathComponent)
                                .font(XMFont.rounded(12.5, weight: .semibold))
                                .foregroundStyle(XMColor.textPrimary)
                                .lineLimit(1)
                            Text(fileSizeText(url))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(XMColor.textTertiary)
                        }
                        Spacer(minLength: 4)
                        Button("恢复") {
                            pendingRestoreURL = url
                            showRestoreAutoConfirm = true
                        }
                        .font(XMFont.rounded(12.5, weight: .bold))
                        .foregroundStyle(XMColor.blue)
                        .padding(.horizontal, 11).padding(.vertical, 6)
                        .background(Color.white.opacity(0.62), in: Capsule())
                        .buttonStyle(.plain)
                    }
                    .padding(9)
                    .background(Color.white.opacity(0.46), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                }
                if backups.count > 6 {
                    Text("只显示最近 6 份，其余 \(backups.count - 6) 份已纳入轮转清单")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(XMColor.textTertiary)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var exportCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "加密备份导出", trailingText: "AES-256-GCM · .lgb")
            SecureField("设置导出密码（推荐 10 位以上）", text: $password)
                .font(XMFont.rounded(14, weight: .semibold))
                .foregroundStyle(XMColor.textPrimary)
                .padding(.horizontal, 12).padding(.vertical, 11)
                .background(Color.white.opacity(0.58), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.75), lineWidth: 0.8))
            HStack(spacing: 8) {
                V6Tag(text: strength.emoji + " " + strength.label, color: strength.score >= 3 ? XMColor.green : (strength.score == 2 ? XMColor.orange : XMColor.red))
                Text(strength.tips.first ?? "")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(password.isEmpty ? "未设置密码：导出的 JSON 为明文，只适合自己临时保存。" : "已设置密码：导出文件为 .lgb 加密归档，恢复时必须输入同一密码。")
                .font(.system(size: 11.8, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            GlassPrimaryButton(password.isEmpty ? "导出明文 JSON" : "导出加密 .lgb 备份", systemImage: "lock.doc.fill") {
                guard let raw = store.exportFullBackup(password: password.isEmpty ? nil : password) else {
                    store.showToast("导出失败，请稍后重试", style: .warning)
                    return
                }
                exportDocument = RawBackupDocument(data: raw)
                showExporter = true
                Haptics.soft()
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var restoreCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "从备份文件恢复", trailingText: "支持 .lgb / JSON / Zip")
            SecureField("加密备份密码（明文可留空）", text: $restorePassword)
                .font(XMFont.rounded(14, weight: .semibold))
                .foregroundStyle(XMColor.textPrimary)
                .padding(.horizontal, 12).padding(.vertical, 11)
                .background(Color.white.opacity(0.58), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.75), lineWidth: 0.8))
            GlassSecondaryButton("选择备份文件并体检", systemImage: "folder.badge.gearshape", tint: XMColor.blue) {
                showImporter = true
            }
            if let err = restoreError {
                Text("❌ \(err)")
                    .font(.system(size: 12.2, weight: .semibold))
                    .foregroundStyle(XMColor.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let info = inspection {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        V6Tag(text: info.kind.title, color: info.issueCount == 0 ? XMColor.green : XMColor.orange, emoji: info.issueCount == 0 ? "✅" : "⚠️")
                        if !info.appVersion.isEmpty {
                            Text("v\(info.appVersion) · Schema \(info.schemaVersion)")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(XMColor.textTertiary)
                        }
                    }
                    Text(info.summary)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(XMColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    if info.createdAt != nil {
                        Text("备份时间：\(formattedDate(info.createdAt))")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(XMColor.textSecondary)
                    }
                    if !info.issues.isEmpty {
                        ForEach(info.issues, id: \.self) { issue in
                            Text("• \(issue)")
                                .font(.system(size: 11.8, weight: .medium))
                                .foregroundStyle(XMColor.orange)
                        }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                if importedData != nil, info.kind != .unknown, info.issueCount == 0 {
                    GlassPrimaryButton("覆盖恢复这份备份", systemImage: "arrow.counterclockwise.circle.fill") {
                        showRestoreFileConfirm = true
                    }
                } else if importedData != nil, info.kind == .encrypted, info.issueCount > 0 {
                    Text("请在上方输入正确的加密密码后重新选择文件体检。")
                        .font(.system(size: 11.8, weight: .medium))
                        .foregroundStyle(XMColor.textTertiary)
                }
            }
            Text("恢复是覆盖式操作，建议先点上方「立即备份」或导出一次当前账本。")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(XMColor.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var privacyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "隐私保护", trailingText: "本机优先")
            Toggle(isOn: $privacyMask) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("全局金额遮罩")
                        .font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text("首页与主要卡片金额显示为 ¥••••，适合公共场合")
                        .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
            }
            .tint(XMColor.blue)
            Divider().opacity(0.3)
            Toggle(isOn: Binding(
                get: { store.data.settings.faceIDLock },
                set: { on in
                    store.setFaceIDLock(on)
                    Haptics.tap()
                    store.showToast(on ? "已开启 Face ID 启动锁（下次启动生效）" : "已关闭 Face ID 启动锁", style: on ? .success : .info)
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Face ID 启动锁")
                        .font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text("打开 App 时先验证面容，保护账本隐私")
                        .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
            }
            .tint(XMColor.blue)
            V6InfoBanner(icon: "🧯", title: "只在本机处理",
                         message: "账本数据、OCR 文本识别和 AI 教练都在设备本地运行；导出的文件由你自行保管，不会上传云端。",
                         color: XMColor.teal)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var logCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHeader(title: "诊断日志 · 自动脱敏", trailingText: "\(diagnostics.count) 条")
            if diagnostics.isEmpty {
                Text("暂无诊断日志；遇到异常时这里会记录非致命事件，导出前会自动隐藏邮箱、手机号与金额。")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(diagnostics.prefix(4)) { ev in
                        Text("[\(ev.category)] \(SecurityV6Engine.redactDiagnostics(ev.message))")
                            .font(.system(size: 11.2, weight: .medium, design: .monospaced))
                            .foregroundStyle(XMColor.textSecondary)
                            .lineLimit(2)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.48), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            HStack(spacing: 8) {
                GlassSecondaryButton("复制脱敏日志", systemImage: "doc.on.doc", tint: XMColor.blue) {
                    UIPasteboard.general.string = redactedLogText
                    store.showToast("脱敏日志已复制，可安全发送给开发者", style: .success)
                }
                GlassSecondaryButton("清空日志", systemImage: "trash", tint: XMColor.orange) {
                    DiagnosticsV5.clear()
                    diagnostics = []
                    store.showToast("诊断日志已清空", style: .info)
                }
            }
            if !redactedLogText.isEmpty {
                Text("脱敏预览：\(SecurityV6Engine.redactDiagnostics("邮箱 user@example.com 手机 13800138000 金额 ¥123.45"))")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(XMColor.textTertiary)
                    .lineLimit(2)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private func refreshBackups() {
        backups = store.autoBackups()
    }

    private func fileSizeText(_ url: URL) -> String {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attrs?[.size] as? NSNumber)?.intValue ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    }

    private func formattedDate(_ date: Date?) -> String {
        guard let date else { return "未知" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.string(from: date)
    }

    private func handleImport(_ result: Result<URL, Error>) {
        restoreError = nil
        importedData = nil
        inspection = nil
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let raw = try Data(contentsOf: url)
            importedData = raw
            let info = store.inspectBackup(raw, password: restorePassword.isEmpty ? nil : restorePassword)
            inspection = info
            if info.kind == .unknown || info.issueCount > 0 {
                restoreError = info.issues.first ?? "备份文件无法识别或口令不正确"
            }
        } catch {
            restoreError = "读取文件失败：\(error.localizedDescription)"
        }
    }

    private func confirmRestoreFile() {
        guard let raw = importedData else { return }
        if let err = store.restoreFullBackup(raw, password: restorePassword.isEmpty ? nil : restorePassword) {
            restoreError = err
            store.showToast(err, style: .warning)
        } else {
            restoreError = nil
            inspection = nil
            importedData = nil
            refreshBackups()
            diagnostics = DiagnosticsV5.events()
            Haptics.success()
        }
    }
}