import SwiftUI
import UIKit
import UserNotifications

// MARK: - v7.5 共用小组件

struct V75ChipButton: View {
    let title: String
    var systemImage: String? = nil
    var tint: Color = XMColor.blue
    var accessibilityID: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage { Image(systemName: systemImage).font(.system(size: 12, weight: .bold)) }
                Text(title).font(XMFont.rounded(13, weight: .bold))
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(tint.opacity(0.12), in: Capsule())
            .overlay(Capsule().strokeBorder(tint.opacity(0.20), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(accessibilityID ?? "")
    }
}

struct V75MetricTile: View {
    let title: String
    let value: String
    var tint: Color = XMColor.blue
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(2)
            Text(value).font(XMFont.rounded(18, weight: .heavy)).foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
        .background(Color.white.opacity(0.42), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

private func v75Color(_ status: CompatibilityStatusV75) -> Color {
    switch status {
    case .pass: return XMColor.green
    case .warn: return XMColor.orange
    case .fail: return XMColor.red
    case .manual: return XMColor.blue
    }
}

// MARK: - 1. iOS 27 兼容与真机验收 2.0

struct V75CompatibilityView: View {
    @Environment(LedgerStore.self) private var store
    @State private var manualDone: Set<String> = []
    @State private var refreshTick = 0

    private var report: CompatibilityReportV75 {
        _ = refreshTick
        return CompatibilityAuditV75.report(data: store.data, backupsCount: store.autoBackups().count, extraManualDone: manualDone)
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("iOS 27 兼容验收")
                    scoreCard
                    actionRow
                    ForEach(report.checks) { item in checkRow(item) }
                    Text("提示：真机确认项需要在 iPhone 上实际体验后手动勾选；模拟器与自动检查项由 App 实时读取，不做任何夸大。")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard(radius: 20)
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { loadManual() }
    }

    private var scoreCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                Text("\(report.score)")
                    .font(XMFont.rounded(44, weight: .heavy))
                    .foregroundStyle(.white)
                VStack(alignment: .leading, spacing: 3) {
                    Text("iOS 27 兼容分")
                        .font(XMFont.rounded(17, weight: .bold))
                        .foregroundStyle(.white)
                    Text("iOS \(report.osText) · \(report.sdkText)")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            Text(report.summary)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.95))
                .fixedSize(horizontal: false, vertical: true)
            ProgressBar(progress: Double(report.score) / 100.0, tint: .white, height: 7)
        }
        .padding(18)
        .heroBlue(radius: 28)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("iOS 27 兼容分 \(report.score) 分，\(report.summary)")
        .accessibilityIdentifier("v75.compat.summary")
    }

    private var actionRow: some View {
        HStack(spacing: 10) {
            ShareLink(item: report.shareText) {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 12, weight: .bold))
                    Text("分享验收报告").font(XMFont.rounded(13, weight: .bold))
                }
                .foregroundStyle(XMColor.blue)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(XMColor.blue.opacity(0.12), in: Capsule())
            }
            .accessibilityIdentifier("v75.compat.share")
            V75ChipButton(title: "重新检测", systemImage: "arrow.clockwise", accessibilityID: "v75.compat.refresh") {
                refreshTick += 1
            }
            Spacer(minLength: 0)
        }
    }

    private func checkRow(_ item: CompatibilityCheckV75) -> some View {
        Button {
            guard item.status == .manual || item.id.hasPrefix("manual_") else { return }
            toggleManual(item.id)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Text(item.status.symbol).font(.system(size: 18))
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(item.title)
                            .font(XMFont.rounded(15, weight: .bold))
                            .foregroundStyle(XMColor.textPrimary)
                        if item.isRequired {
                            Text("必选").font(.system(size: 10, weight: .bold)).foregroundStyle(XMColor.orange)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(XMColor.orange.opacity(0.12), in: Capsule())
                        }
                        Spacer(minLength: 0)
                        if item.status == .manual {
                            Text("点按确认").font(.system(size: 11, weight: .bold)).foregroundStyle(XMColor.blue)
                        } else if item.id.hasPrefix("manual_") && item.status == .pass {
                            Text("已确认").font(.system(size: 11, weight: .bold)).foregroundStyle(XMColor.green)
                        }
                    }
                    Text(item.detail)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(radius: 20)
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(v75Color(item.status).opacity(0.18), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("v75.compat.\(item.id)")
    }

    private func loadManual() {
        manualDone = Set(UserDefaults.standard.stringArray(forKey: "xm.v75.compat.manual") ?? [])
    }

    private func toggleManual(_ id: String) {
        guard id.hasPrefix("manual_") else { return }
        if manualDone.contains(id) { manualDone.remove(id) } else { manualDone.insert(id) }
        UserDefaults.standard.set(Array(manualDone).sorted(), forKey: "xm.v75.compat.manual")
        refreshTick += 1
    }
}

// MARK: - 2. 本地 AI 周报 / 月报 + 异常消费提醒

struct V75CoachView: View {
    @Environment(LedgerStore.self) private var store
    @State private var mode = 0
    @State private var refreshTick = 0
    @State private var message = ""

    private var report: CoachReportV75 {
        _ = refreshTick
        return mode == 0 ? LocalAICoachV75.weeklyReport(data: store.data) : LocalAICoachV75.monthlyReport(data: store.data)
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("本地 AI 周报与异常提醒")
                    Picker("报告周期", selection: $mode) {
                        Text("近 7 天周报").tag(0)
                        Text("本月月报").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("v75.coach.mode")
                    narrativeCard
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        V75MetricTile(title: "支出", value: Money.symbol(report.expense), tint: XMColor.orange)
                        V75MetricTile(title: "收入", value: Money.symbol(report.income), tint: XMColor.green)
                        V75MetricTile(title: "结余", value: Money.symbol(report.net), tint: report.net >= 0 ? XMColor.blue : XMColor.red)
                        V75MetricTile(title: "最大分类", value: "\(report.topCategoryName) \(Money.symbol(report.topCategoryAmount))", tint: XMColor.purple)
                    }
                    .accessibilityIdentifier("v75.coach.metrics")
                    anomaliesSection
                    suggestionsSection
                    actionRow
                    if !message.isEmpty {
                        Text(message).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                            .padding(12).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 18)
                            .accessibilityIdentifier("v75.coach.message")
                    }
                    Text("以上内容由设备端规则与统计模型本地生成，不联网、不上传账本；仅作为消费参考，不构成投资建议。")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard(radius: 20)
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: mode) { _, _ in refreshTick += 1 }
    }

    private var narrativeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                MascotOrb(emoji: "🧠", size: 44, gradientIndex: 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(report.title).font(XMFont.rounded(18, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                    Text("\(report.startKey) ~ \(report.endKey) · 共 \(report.transactionCount) 笔")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                }
                Spacer(minLength: 0)
            }
            Text(report.narrative)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(XMColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if let change = report.expenseChangePct {
                let pct = Int((abs(change) * 100).rounded())
                Text(change > 0 ? "支出较上期 +\(pct)%" : "支出较上期 -\(pct)%")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(change > 0 ? XMColor.orange : XMColor.green)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("v75.coach.narrative")
    }

    private var anomaliesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("异常消费提醒").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("\(report.anomalies.count) 条").font(.system(size: 12, weight: .bold)).foregroundStyle(report.anomalies.isEmpty ? XMColor.green : XMColor.orange)
            }
            if report.anomalies.isEmpty {
                Text("本周期未发现明显异常：没有重复记账、大额单笔或预算燃烧过快。")
                    .font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(report.anomalies) { a in
                    HStack(alignment: .top, spacing: 10) {
                        Text(a.icon).font(.system(size: 19))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(a.title).font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                            Text(a.detail).font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .background(Color.white.opacity(0.42), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
        .accessibilityIdentifier("v75.coach.anomalies")
    }

    private var suggestionsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("下一步建议").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            ForEach(Array(report.suggestions.enumerated()), id: \.offset) { idx, s in
                HStack(alignment: .top, spacing: 8) {
                    Text("\(idx + 1).").font(.system(size: 12.5, weight: .heavy)).foregroundStyle(XMColor.blue)
                    Text(s).font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textPrimary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
        .accessibilityIdentifier("v75.coach.suggestions")
    }

    private var actionRow: some View {
        HStack(spacing: 10) {
            ShareLink(item: report.shareText) {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 12, weight: .bold))
                    Text("分享报告").font(XMFont.rounded(13, weight: .bold))
                }
                .foregroundStyle(XMColor.blue)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(XMColor.blue.opacity(0.12), in: Capsule())
            }
            .accessibilityIdentifier("v75.coach.share")
            V75ChipButton(title: "刷新", systemImage: "arrow.clockwise", accessibilityID: "v75.coach.refresh") {
                refreshTick += 1
                message = "已按当前账本重新生成"
            }
            V75ChipButton(title: "通知异常", systemImage: "bell.badge.fill", tint: XMColor.orange, accessibilityID: "v75.coach.notify") {
                scheduleAnomalyNotification()
            }
            Spacer(minLength: 0)
        }
    }

    private func scheduleAnomalyNotification() {
        let body: String
        if let first = report.anomalies.first {
            body = "发现 \(report.anomalies.count) 条值得留意：\(first.title) — \(first.detail)"
        } else {
            body = "本周期暂未发现异常消费，节奏很稳。"
        }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            DispatchQueue.main.async {
                guard granted else {
                    message = "通知权限未开启，可到系统设置里允许 Ledger 发送通知"
                    return
                }
                let content = UNMutableNotificationContent()
                content.title = "Ledger 异常消费提醒"
                content.body = body
                content.sound = .default
                let req = UNNotificationRequest(identifier: "xm.v75.coach.anomaly", content: content, trigger: nil)
                UNUserNotificationCenter.current().add(req) { error in
                    DispatchQueue.main.async {
                        message = error == nil ? "已发送异常消费提醒" : "发送失败，请稍后再试"
                    }
                }
            }
        }
    }
}

// MARK: - 3. 备份加密轮换 2.0

struct V75BackupView: View {
    @Environment(LedgerStore.self) private var store
    @State private var plan: BackupRotationPlanV75? = nil
    @State private var passwordDays: Int? = nil
    @State private var message = ""

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("备份加密轮换 2.0")
                    policyCard
                    if let p = plan {
                        planCard(p)
                        backupRows(p)
                    } else {
                        Text("正在读取自动备份…").font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                            .padding(16).frame(maxWidth: .infinity).glassCard(radius: 20)
                    }
                    actionRow
                    if !message.isEmpty {
                        Text(message).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                            .padding(12).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 18)
                            .accessibilityIdentifier("v75.backup.message")
                    }
                    noteCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { reload() }
    }

    private var policyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text("🛡️").font(.system(size: 26))
                VStack(alignment: .leading, spacing: 2) {
                    Text("自动备份轮换策略").font(XMFont.rounded(18, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                    Text("最新一份永远保留，其余按时间轮换").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                V75MetricTile(title: "最多保留", value: "\(BackupRotationV75.maxCount) 份", tint: XMColor.blue)
                V75MetricTile(title: "最长保留", value: "\(BackupRotationV75.maxAgeDays) 天", tint: XMColor.purple)
                V75MetricTile(title: "密码建议轮换", value: "\(BackupRotationV75.passwordRotationDays) 天", tint: XMColor.orange)
            }
            HStack(spacing: 6) {
                Image(systemName: BackupRotationV75.passwordDue(days: passwordDays) ? "exclamationmark.triangle.fill" : "checkmark.seal.fill")
                    .foregroundStyle(BackupRotationV75.passwordDue(days: passwordDays) ? XMColor.orange : XMColor.green)
                Text(passwordLabel)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityIdentifier("v75.backup.passwordStatus")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var passwordLabel: String {
        guard let days = passwordDays else { return "尚未记录加密密码上次轮换时间；建议每 90 天更换一次导出密码。" }
        if BackupRotationV75.passwordDue(days: days) { return "加密密码已使用 \(days) 天，建议现在更换导出密码并重新导出一份加密备份。" }
        return "加密密码已使用 \(days) 天，距离建议轮换还有 \(max(0, BackupRotationV75.passwordRotationDays - days)) 天。"
    }

    private func planCard(_ p: BackupRotationPlanV75) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(p.summary).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                V75MetricTile(title: "备份占用", value: ByteCountFormatter.string(fromByteCount: p.totalBytes, countStyle: .file), tint: XMColor.blue)
                V75MetricTile(title: "可释放", value: ByteCountFormatter.string(fromByteCount: p.deleteBytes, countStyle: .file), tint: p.deleteBytes > 0 ? XMColor.orange : XMColor.green)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 22)
        .accessibilityIdentifier("v75.backup.summary")
    }

    private func backupRows(_ p: BackupRotationPlanV75) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(p.keep.prefix(6))) { f in row(f, kept: true) }
            ForEach(Array(p.delete.prefix(6))) { f in row(f, kept: false) }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 22)
    }

    private func row(_ f: BackupFileV75, kept: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: kept ? "checkmark.circle.fill" : "trash.circle.fill")
                .foregroundStyle(kept ? XMColor.green : XMColor.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(f.url.lastPathComponent).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary).lineLimit(1).truncationMode(.middle)
                Text("\(DateKey.key(from: f.modifiedAt)) · \(ByteCountFormatter.string(fromByteCount: f.bytes, countStyle: .file))")
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
            Spacer(minLength: 0)
            Text(kept ? "保留" : "待清理").font(.system(size: 10.5, weight: .bold)).foregroundStyle(kept ? XMColor.green : XMColor.orange)
        }
        .frame(minHeight: 40)
    }

    private var actionRow: some View {
        VStack(spacing: 10) {
            GlassPrimaryButton("立即备份一份", systemImage: "externaldrive.badge.plus", accessibilityID: "v75.backup.now") {
                let ok = store.backupNow()
                message = ok ? "已生成新的自动备份" : "备份失败，请检查存储空间"
                reload()
            }
            HStack(spacing: 10) {
                V75ChipButton(title: "按策略清理", systemImage: "scissors", tint: XMColor.orange, accessibilityID: "v75.backup.prune") {
                    guard let p = plan else { return }
                    let n = BackupRotationV75.apply(plan: p)
                    message = n > 0 ? "已清理 \(n) 份过期备份" : "没有需要清理的备份"
                    reload()
                }
                V75ChipButton(title: "标记密码已轮换", systemImage: "key.radiowaves.forward.fill", tint: XMColor.green, accessibilityID: "v75.backup.rotatePassword") {
                    BackupRotationV75.markPasswordRotated()
                    message = "已记录密码轮换日期，并重新生成一份备份"
                    _ = store.backupNow()
                    reload()
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var noteCard: some View {
        HStack(alignment: .top, spacing: 8) {
            Text("ℹ️").font(.system(size: 14))
            Text("加密导出请在「数据安全」中使用带密码的完整备份；本页只清理本地自动备份，不会删除当前账本流水。更换导出密码后旧备份仍可用旧密码打开，请自行妥善保管。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 20)
    }

    private func reload() {
        let files = BackupRotationV75.inspect(urls: store.autoBackups())
        plan = BackupRotationV75.plan(files: files)
        passwordDays = BackupRotationV75.daysSincePasswordRotation()
    }
}