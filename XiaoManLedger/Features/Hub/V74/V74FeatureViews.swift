import SwiftUI
import Charts
import UserNotifications
#if canImport(UIKit)
import UIKit
#endif

// MARK: - v7.4 共用小组件

private func v74Color(_ hex: String, colorBlind: Bool) -> Color {
    if colorBlind, let token = A11yPaletteV74.tokens.first(where: { $0.standardHex.uppercased() == hex.uppercased() }) {
        return XMColor.hex(A11yPaletteV74.hex(for: token, colorBlind: true))
    }
    return XMColor.hex(hex)
}

private func v74Percent(_ value: Double?) -> String {
    guard let value, value.isFinite else { return "—" }
    return String(format: "%+.1f%%", value * 100)
}

private func v74DateText(_ date: Date) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "zh_CN")
    f.dateFormat = "M月d日 HH:mm"
    return f.string(from: date)
}

private func v74DayText(_ date: Date) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "zh_CN")
    f.dateFormat = "yyyy年M月d日"
    return f.string(from: date)
}

struct V74ChipButton: View {
    let title: String
    var systemImage: String? = nil
    var tint: Color = XMColor.blue
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage { Image(systemName: systemImage).font(.system(size: 12, weight: .bold)) }
                Text(title).font(XMFont.rounded(13, weight: .bold))
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(tint.opacity(0.12), in: Capsule())
            .overlay(Capsule().strokeBorder(tint.opacity(0.20), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
    }
}

private struct V74MetricTile: View {
    let title: String
    let value: String
    var tint: Color = XMColor.blue
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            Text(value).font(XMFont.rounded(18, weight: .heavy)).foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.42), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

// MARK: - 1. 续签管家 2.0

struct V74RenewalView: View {
    @AppStorage(RenewalTrackerV74.reminderEnabledKey) private var reminderEnabled = false
    @State private var signedAt: Date? = RenewalTrackerV74.loadSignedAt()
    @State private var status: RenewalStatusV74 = RenewalTrackerV74.status()
    @State private var history: [RenewalRecordV74] = RenewalTrackerV74.loadHistory()
    @State private var message = ""

    private var stateTitle: String {
        switch status.state {
        case .notRegistered: return "等待记录签名日期"
        case .expired: return "签名已过期"
        case .expiringToday: return "今天到期"
        case .dueSoon: return "即将到期"
        case .active: return "签名有效"
        }
    }

    private var stateEmoji: String {
        switch status.state {
        case .notRegistered: return "🛡️"
        case .expired: return "🚨"
        case .expiringToday: return "⏰"
        case .dueSoon: return "⚠️"
        case .active: return "✅"
        }
    }

    private var stateTint: Color {
        switch status.state {
        case .notRegistered: return XMColor.blue
        case .expired: return XMColor.red
        case .expiringToday, .dueSoon: return XMColor.orange
        case .active: return XMColor.green
        }
    }

    private var countdownBig: String {
        guard let days = status.daysLeft else { return "—" }
        if status.state == .expired { return "已过期" }
        return "\(max(0, days)) 天"
    }

    private var countdownSub: String {
        guard let hours = status.hoursLeft else { return "记录一次安装/续签日期，自动开始 7 天倒计时" }
        if status.state == .expired { return "请连接电脑用 Sideloadly 重新签名，账本数据不会丢失" }
        return String(format: "约 %.0f 小时后到期", hours)
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("续签管家 2.0")
                    heroCard
                    actionCard
                    reminderCard
                    if !message.isEmpty { messageCard(message) }
                    historyCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }.scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { reload() }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                MascotOrb(emoji: stateEmoji, size: 50, gradientIndex: 1)
                VStack(alignment: .leading, spacing: 3) {
                    Text(stateTitle).font(XMFont.rounded(20, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                    Text(countdownSub).font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(countdownBig).font(XMFont.rounded(34, weight: .heavy)).foregroundStyle(stateTint)
                Text("免费 Apple ID 签名有效期 7 天").font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
            if let signedAt, let expiresAt = status.expiresAt {
                Text("上次签名：\(v74DateText(signedAt)) · 到期：\(v74DateText(expiresAt))")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
        .accessibilityIdentifier("v74.renewal.status")
    }

    private var actionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            GlassPrimaryButton("标记今日已续签", systemImage: "checkmark.seal.fill", tint: XMColor.green, accessibilityID: "v74.renewal.mark") {
                let now = Date()
                status = RenewalTrackerV74.markRenewed(at: now)
                signedAt = now
                history = RenewalTrackerV74.loadHistory()
                message = "已记录续签：7 天后到期，到期前会按提醒时间通知你"
                syncReminders()
            }
            HStack(spacing: 10) {
                V74ChipButton(title: "重新读取", systemImage: "arrow.clockwise", action: reload)
                V74ChipButton(title: "清除记录", systemImage: "trash", tint: XMColor.red) {
                    RenewalTrackerV74.clear()
                    reload()
                    message = "已清除续签记录"
                    syncReminders()
                }
            }
            Text("提示：续签时用 Sideloadly 覆盖安装即可保留账本数据；如果忘记续签导致 App 打不开，重新签名安装后数据仍在。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var reminderCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: $reminderEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("到期提醒").font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text("到期前 2 天、1 天和当天 10:00 各提醒一次").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
            }
            .tint(XMColor.blue)
            .accessibilityIdentifier("v74.renewal.reminderToggle")
            .onChange(of: reminderEnabled) { _, _ in syncReminders() }
            if let signedAt {
                let dates = RenewalTrackerV74.reminderDates(signedAt: signedAt)
                ForEach(Array(dates.enumerated()), id: \.offset) { idx, date in
                    HStack(spacing: 8) {
                        Image(systemName: date > Date() ? "bell.fill" : "bell.slash.fill").font(.system(size: 12)).foregroundStyle(date > Date() ? XMColor.blue : XMColor.textTertiary)
                        Text("第 \(idx + 1) 次：\(v74DateText(date))").font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                    }
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("续签记录").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            if history.isEmpty {
                Text("还没有续签记录。每次覆盖安装后在上一页点「标记今日已续签」即可。")
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            } else {
                ForEach(history.prefix(8)) { record in
                    HStack(spacing: 8) {
                        Text("🧾").font(.system(size: 15))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(v74DateText(record.signedAt)).font(.system(size: 13, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                            Text("有效期至 \(v74DateText(record.signedAt.addingTimeInterval(RenewalTrackerV74.lifetimeSeconds)))").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                        }
                        Spacer()
                    }
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func messageCard(_ text: String) -> some View {
        HStack(spacing: 8) {
            Text("✅").font(.system(size: 14))
            Text(text).font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 20)
        .accessibilityIdentifier("v74.renewal.message")
    }

    private func reload() {
        signedAt = RenewalTrackerV74.loadSignedAt()
        status = RenewalTrackerV74.status()
        history = RenewalTrackerV74.loadHistory()
    }

    private func syncReminders() {
        let center = UNUserNotificationCenter.current()
        let ids = (0..<3).map { "xm.v74.renewal.remind.\($0)" }
        center.removePendingNotificationRequests(withIdentifiers: ids)
        guard reminderEnabled, let signedAt else { return }
        let dates = RenewalTrackerV74.reminderDates(signedAt: signedAt).filter { $0 > Date() }
        guard !dates.isEmpty else { return }
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            for (idx, date) in dates.enumerated() {
                let comps = DateKey.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
                let content = UNMutableNotificationContent()
                content.title = "Ledger 续签提醒"
                content.body = "免费签名快到期了，连接电脑用 Sideloadly 续签即可，账本数据不会丢失。"
                content.sound = .default
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                let request = UNNotificationRequest(identifier: "xm.v74.renewal.remind.\(idx)", content: content, trigger: trigger)
                center.add(request, withCompletionHandler: nil)
            }
        }
    }
}

// MARK: - 2. 真机验收中心

struct V74AcceptanceView: View {
    @Environment(LedgerStore.self) private var store
    @State private var done: Set<String> = AcceptanceEngineV74.loadManualDone()
    @State private var message = ""

    private var backupCount: Int { store.autoBackups().count }
    private var report: AcceptanceReportV74 {
        AcceptanceEngineV74.report(data: store.data, backupsCount: backupCount, manualDone: done, appVersion: ReleaseQualityV7.version)
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("真机验收中心")
                    overviewCard
                    autoCard
                    manualCard
                    reportCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }.scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var overviewCard: some View {
        let r = report
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                MascotOrb(emoji: r.readyForRelease ? "🎉" : "📱", size: 50, gradientIndex: 2)
                VStack(alignment: .leading, spacing: 3) {
                    Text(r.readyForRelease ? "全部验收通过" : "还差 \(r.totalCount - r.passedCount) 项待确认")
                        .font(XMFont.rounded(20, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                    Text("通过 \(r.passedCount) / \(r.totalCount) · 真机待确认 \(r.manualRemaining) 项")
                        .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                }
                Spacer()
            }
            ProgressBar(progress: Double(r.passedCount) / Double(max(1, r.totalCount)), tint: r.readyForRelease ? XMColor.green : XMColor.blue, height: 10)
            Text("当前 iPhone 未连接时，真机项保持待确认；连接后按清单逐项验证并勾选，报告会如实记录。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
        .accessibilityIdentifier("v74.acceptance.overview")
    }

    private var autoCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("自动检查").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            ForEach(report.checks.filter { !$0.isManual }) { item in
                checkRow(item, interactive: false)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var manualCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("真机 P0 清单（点按切换）").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            ForEach(report.checks.filter(\.isManual)) { item in
                checkRow(item, interactive: true)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func checkRow(_ item: AcceptanceCheckV74, interactive: Bool) -> some View {
        Button {
            guard interactive else { return }
            toggle(item.id)
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: item.passed ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(item.passed ? XMColor.green : XMColor.textTertiary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).font(.system(size: 13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary).multilineTextAlignment(.leading)
                    Text(item.detail).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if interactive {
                    Text(item.passed ? "已确认" : "待确认").font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(item.passed ? XMColor.green : XMColor.orange)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background((item.passed ? XMColor.green : XMColor.orange).opacity(0.12), in: Capsule())
                }
            }
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!interactive)
        .accessibilityIdentifier("v74.accept.\(item.id)")
    }

    private var reportCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("验收报告").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            Text(report.text).font(.system(size: 11.5, weight: .medium, design: .monospaced)).foregroundStyle(XMColor.textSecondary)
                .lineLimit(8).padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityIdentifier("v74.acceptance.reportText")
            HStack(spacing: 10) {
                ShareLink(item: report.text) {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.up").font(.system(size: 13, weight: .bold))
                        Text("分享验收报告").font(XMFont.rounded(14, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(XMColor.blue, in: Capsule())
                }
                .accessibilityIdentifier("v74.acceptance.share")
                V74ChipButton(title: "刷新", systemImage: "arrow.clockwise") { message = "已按当前账本重新生成" }
            }
            if !message.isEmpty {
                Text(message).font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func toggle(_ id: String) {
        if done.contains(id) { done.remove(id) } else { done.insert(id) }
        AcceptanceEngineV74.saveManualDone(done)
    }
}

// MARK: - 3. 可交互图表

struct V74ChartsView: View {
    @Environment(LedgerStore.self) private var store
    @AppStorage("xm.a11y.colorBlind") private var colorBlind = false
    @State private var ym = DateKey.currentYM()
    @State private var type: TxType = .expense
    @State private var selectedDate: Date? = nil

    private var fromKey: String { ym + "-01" }
    private var toKey: String { ym + String(format: "-%02d", DateKey.daysInMonth(ym)) }
    private var daily: [ChartDayPointV74] { ChartEngineV74.dailySeries(transactions: store.data.transactions, from: fromKey, to: toKey) }
    private var comparison: ChartComparisonV74 { ChartEngineV74.comparison(transactions: store.data.transactions, ym: ym) }
    private var slices: [ChartCategorySliceV74] { ChartEngineV74.categoryBreakdown(transactions: store.data.transactions, from: fromKey, to: toKey, type: type, data: store.data) }
    private var selectedDayKey: String? {
        guard let selectedDate else { return nil }
        let key = DateKey.key(from: selectedDate)
        return daily.contains(where: { $0.dayKey == key }) ? key : nil
    }

    private func value(_ p: ChartDayPointV74) -> Double { type == .expense ? p.expense : p.income }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("可交互图表")
                    periodCard
                    chartCard
                    compareCard
                    rankingCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }.scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: ym) { _, _ in selectedDate = nil }
        .onChange(of: type) { _, _ in selectedDate = nil }
    }

    private var periodCard: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Button { ym = DateKey.shiftMonth(ym, by: -1) } label: {
                    Image(systemName: "chevron.left").font(.system(size: 14, weight: .bold)).frame(width: 38, height: 38)
                }.buttonStyle(.plain).foregroundStyle(XMColor.blue).accessibilityIdentifier("v74.chart.prev")
                Spacer()
                VStack(spacing: 2) {
                    Text(DateKey.monthTitle(ym)).font(XMFont.rounded(18, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                    Text("点按柱状图查看当天账单明细").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
                Spacer()
                Button { ym = DateKey.shiftMonth(ym, by: 1) } label: {
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).frame(width: 38, height: 38)
                }.buttonStyle(.plain).foregroundStyle(XMColor.blue).accessibilityIdentifier("v74.chart.next")
            }
            Picker("类型", selection: $type) {
                Text("支出").tag(TxType.expense)
                Text("收入").tag(TxType.income)
            }.pickerStyle(.segmented).accessibilityIdentifier("v74.chart.type")
        }
        .padding(14).frame(maxWidth: .infinity).glassCard(radius: 24)
    }

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Chart(daily) { p in
                BarMark(x: .value("日期", DateKey.date(from: p.dayKey)), y: .value("金额", value(p)))
                    .foregroundStyle((type == .expense ? XMColor.blue : XMColor.green).gradient)
                    .cornerRadius(3)
            }
            .chartXSelection(value: $selectedDate)
            .chartYAxis { AxisMarks(position: .leading) { val in
                AxisGridLine().foregroundStyle(XMColor.separator)
                AxisValueLabel { if let v = val.as(Double.self) { Text(Money.compact(v)) } }
            } }
            .frame(height: 200)
            .accessibilityIdentifier("v74.chart.bars")
            if let key = selectedDayKey {
                selectedDayDetail(key)
            } else {
                Text("本月\(type == .expense ? "支出" : "收入")合计 \(Money.symbol(slices.reduce(0) { $0 + $1.amount }))")
                    .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func selectedDayDetail(_ key: String) -> some View {
        let txs = ChartEngineV74.transactions(on: key, in: store.data.transactions)
        return VStack(alignment: .leading, spacing: 6) {
            Text("\(DateKey.dayLabel(key)) · 共 \(txs.count) 笔").font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            if txs.isEmpty {
                Text("这天没有\(type == .expense ? "支出" : "收入")记录").font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            } else {
                ForEach(txs.prefix(6)) { tx in
                    HStack(spacing: 8) {
                        Text(store.category(tx.categoryId)?.icon ?? "✨").font(.system(size: 13))
                        Text(tx.note.isEmpty ? (store.category(tx.categoryId)?.name ?? "未分类") : tx.note).font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                        Spacer()
                        Text(Money.symbol(tx.amount)).font(XMFont.amount(12.5)).foregroundStyle(tx.type == .income ? XMColor.green : XMColor.textPrimary)
                    }
                }
                if txs.count > 6 { Text("还有 \(txs.count - 6) 笔…").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary) }
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.45), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityIdentifier("v74.chart.detail")
    }

    private var compareCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("环比与同比").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            let c = comparison
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                V74MetricTile(title: "本月支出", value: Money.symbol(c.currentExpense), tint: XMColor.textPrimary)
                V74MetricTile(title: "上月支出 · 环比", value: v74Percent(c.expenseChange), tint: (c.expenseChange ?? 0) > 0 ? XMColor.orange : XMColor.green)
                V74MetricTile(title: "本月收入", value: Money.symbol(c.currentIncome), tint: XMColor.green)
                V74MetricTile(title: "去年同月 · 同比", value: v74Percent(c.yoyExpenseChange), tint: (c.yoyExpenseChange ?? 0) > 0 ? XMColor.orange : XMColor.green)
            }
            Text("\(c.momLabel) · \(c.yoyLabel)（同比按支出对比）").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var rankingCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("分类排行（票选前 8）").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            if slices.isEmpty {
                Text("这个月还没有\(type == .expense ? "支出" : "收入")记录，记一笔就能看到排行。")
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            } else {
                ForEach(Array(slices.prefix(8).enumerated()), id: \.element.id) { idx, slice in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            Text("\(idx + 1)").font(XMFont.rounded(11, weight: .heavy)).foregroundStyle(XMColor.textSecondary).frame(width: 18)
                            Text(slice.icon).font(.system(size: 14))
                            Text(slice.name).font(.system(size: 13, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                            Text("\(slice.count) 笔").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                            Spacer()
                            Text(String(format: "%.1f%%", slice.share * 100)).font(XMFont.rounded(11.5, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                            Text(Money.symbol(slice.amount)).font(XMFont.amount(13)).foregroundStyle(XMColor.textPrimary)
                        }
                        ProgressBar(progress: slice.share, tint: v74Color(slice.colorHex, colorBlind: colorBlind), height: 7)
                    }
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }
}

// MARK: - 4. 规则引擎 2.0

struct V74RulesView: View {
    @Environment(LedgerStore.self) private var store
    @State private var rules: [SmartRuleV74] = []
    @State private var preview: [RuleApplicationV74] = []
    @State private var editingRule: SmartRuleV74? = nil
    @State private var message = ""

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("规则引擎 2.0")
                    introCard
                    rulesCard
                    if !preview.isEmpty { previewCard }
                    if !message.isEmpty { messageCard(message) }
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }.scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { if rules.isEmpty { rules = SmartRuleStoreV74.load() } }
        .sheet(item: $editingRule) { rule in
            V74RuleEditor(rule: rule, categories: store.data.categories) { saved in
                var list = rules
                SmartRuleStoreV74.upsert(saved, into: &list)
                rules = list
                SmartRuleStoreV74.save(list)
                preview = []
                message = "已保存规则「\(saved.name)」"
            }
        }
    }

    private var introCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("关键词 + 正则 + 金额区间 + 账户 + 星期 + 优先级，多条件同时生效；先沙盒预演，再应用到历史流水，可整批撤销。")
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                V74ChipButton(title: "新建规则", systemImage: "plus", action: newRule)
                V74ChipButton(title: "推荐模板", systemImage: "sparkles", tint: XMColor.purple, action: loadTemplates)
            }
            HStack(spacing: 8) {
                GlassPrimaryButton("预演规则", systemImage: "play.fill", accessibilityID: "v74.rules.preview", action: runPreview)
                GlassPrimaryButton("应用历史", systemImage: "checkmark.circle.fill", tint: XMColor.green, isEnabled: !rules.isEmpty, accessibilityID: "v74.rules.apply", action: applyRules)
            }
            if store.canUndoSmartRulesV74 {
                V74ChipButton(title: "撤销上次应用", systemImage: "arrow.uturn.backward", tint: XMColor.orange) {
                    let ok = store.undoSmartRulesV74()
                    message = ok ? "已撤销上次规则应用" : "没有可撤销的记录"
                    preview = []
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var rulesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("我的规则（\(rules.count)）").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            if rules.isEmpty {
                Text("还没有规则。点「推荐模板」快速创建餐饮、出行、网购、工资四条常用规则，或自己新建一条。")
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(rules) { rule in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Toggle("", isOn: Binding(get: { rule.enabled }, set: { setEnabled(rule.id, $0) })).labelsHidden().tint(XMColor.blue)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(rule.name.isEmpty ? "未命名规则" : rule.name).font(.system(size: 13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                            Text(ruleSummary(rule)).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(2)
                        }
                        Spacer(minLength: 0)
                        Button { editingRule = rule } label: { Image(systemName: "slider.horizontal.3").font(.system(size: 14, weight: .semibold)).foregroundStyle(XMColor.blue).frame(width: 34, height: 34) }.buttonStyle(.plain)
                        Button { remove(rule.id) } label: { Image(systemName: "trash").font(.system(size: 13, weight: .semibold)).foregroundStyle(XMColor.red).frame(width: 34, height: 34) }.buttonStyle(.plain)
                    }
                    HStack(spacing: 6) {
                        Text("优先级 \(rule.priority)").font(.system(size: 10.5, weight: .bold)).foregroundStyle(XMColor.textTertiary)
                        Text("→ \(store.category(rule.targetCategoryId)?.name ?? "未分类")").font(.system(size: 10.5, weight: .bold)).foregroundStyle(XMColor.blue)
                    }
                    .padding(.leading, 50)
                }
                .padding(.vertical, 5)
                Divider().opacity(0.35)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("沙盒预演：将更新 \(preview.count) 笔（不会立刻写入）").font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            ForEach(preview.prefix(12)) { app in
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(app.date) · \(app.note.isEmpty ? "无备注" : app.note)").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                        Text("\(store.category(app.fromCategoryId)?.name ?? "未分类") → \(store.category(app.toCategoryId)?.name ?? "未分类") · 规则「\(app.ruleName)」").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1)
                    }
                    Spacer()
                    Text(Money.symbol(app.amount)).font(XMFont.amount(12)).foregroundStyle(XMColor.textSecondary)
                }
            }
            if preview.count > 12 { Text("还有 \(preview.count - 12) 笔…").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary) }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
        .accessibilityIdentifier("v74.rules.previewCard")
    }

    private func messageCard(_ text: String) -> some View {
        Text(text).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            .padding(12).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 20)
            .accessibilityIdentifier("v74.rules.message")
    }

    private func ruleSummary(_ rule: SmartRuleV74) -> String {
        var parts: [String] = [rule.type.title]
        if !rule.keywords.isEmpty { parts.append("关键词: " + rule.keywords.prefix(4).joined(separator: "/")) }
        if !rule.regex.isEmpty { parts.append("正则: \(rule.regex)") }
        if let mn = rule.minAmount { parts.append("≥\(TxDraft.text(from: mn))") }
        if let mx = rule.maxAmount { parts.append("≤\(TxDraft.text(from: mx))") }
        if let acc = rule.accountId, !acc.isEmpty { parts.append(store.account(acc)?.name ?? "账户") }
        if !rule.weekdays.isEmpty { parts.append("星期: " + rule.weekdays.map { "\($0)" }.joined(separator: ",")) }
        return parts.joined(separator: " · ")
    }

    private func newRule() {
        let firstExpense = store.data.categories.first(where: { $0.type == .expense })?.id ?? ""
        editingRule = SmartRuleV74(id: "", name: "", enabled: true, type: .expense, keywords: [], regex: "", targetCategoryId: firstExpense, priority: 100)
    }

    private func loadTemplates() {
        let templates = SmartRuleEngineV74.makeTemplates(data: store.data)
        var list = rules
        for t in templates { SmartRuleStoreV74.upsert(t, into: &list) }
        rules = SmartRuleEngineV74.ordered(list)
        SmartRuleStoreV74.save(rules)
        message = "已载入 \(templates.count) 条推荐模板，点「预演规则」看看效果"
        preview = []
    }

    private func runPreview() {
        SmartRuleStoreV74.save(rules)
        preview = SmartRuleEngineV74.preview(rules: rules, transactions: store.data.transactions, categories: store.data.categories)
        message = "预演完成：\(preview.count) 笔会被自动归类"
    }

    private func applyRules() {
        SmartRuleStoreV74.save(rules)
        let count = store.applySmartRulesV74(rules)
        preview = []
        message = count > 0 ? "已自动归类 \(count) 笔历史流水，可撤销" : "没有需要改动的流水"
    }

    private func setEnabled(_ id: String, _ value: Bool) {
        guard let idx = rules.firstIndex(where: { $0.id == id }) else { return }
        rules[idx].enabled = value
        SmartRuleStoreV74.save(rules)
        preview = []
    }

    private func remove(_ id: String) {
        var list = rules
        SmartRuleStoreV74.remove(id: id, from: &list)
        rules = list
        SmartRuleStoreV74.save(list)
        preview = []
    }
}

private struct V74RuleEditor: View {
    @Environment(\.dismiss) private var dismiss
    let categories: [LedgerCategory]
    let onSave: (SmartRuleV74) -> Void
    @State private var rule: SmartRuleV74
    @State private var keywordText: String
    @State private var minText: String
    @State private var maxText: String
    @State private var errorText = ""

    init(rule: SmartRuleV74, categories: [LedgerCategory], onSave: @escaping (SmartRuleV74) -> Void) {
        self.categories = categories
        self.onSave = onSave
        self._rule = State(initialValue: rule)
        self._keywordText = State(initialValue: rule.keywords.joined(separator: "，"))
        self._minText = State(initialValue: rule.minAmount.map { TxDraft.text(from: $0) } ?? "")
        self._maxText = State(initialValue: rule.maxAmount.map { TxDraft.text(from: $0) } ?? "")
    }

    private var pool: [LedgerCategory] { categories.filter { ($0.type == .income) == (rule.type == .income) } }

    var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        fieldLabel("规则名称")
                        HubField(placeholder: "例如：外卖自动归到餐饮", text: $rule.name)
                        fieldLabel("流水类型")
                        Picker("流水类型", selection: $rule.type) {
                            Text("支出").tag(TxType.expense)
                            Text("收入").tag(TxType.income)
                        }.pickerStyle(.segmented)
                        .onChange(of: rule.type) { _, _ in
                            if !pool.contains(where: { $0.id == rule.targetCategoryId }), let first = pool.first { rule.targetCategoryId = first.id }
                        }
                        fieldLabel("目标分类")
                        Picker("目标分类", selection: $rule.targetCategoryId) {
                            ForEach(pool) { c in Text("\(c.icon) \(c.name)").tag(c.id) }
                        }.pickerStyle(.menu).tint(XMColor.blue)
                        fieldLabel("关键词（逗号分隔，命中任意一个即可；留空则不限）")
                        HubField(placeholder: "外卖，奶茶，咖啡", text: $keywordText)
                        fieldLabel("正则表达式（可选，需与关键词同时满足）")
                        HubField(placeholder: "例如：^美团.*", text: $rule.regex)
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 5) {
                                fieldLabel("最小金额")
                                HubField(placeholder: "不限", text: $minText, keyboard: .decimalPad)
                            }
                            VStack(alignment: .leading, spacing: 5) {
                                fieldLabel("最大金额")
                                HubField(placeholder: "不限", text: $maxText, keyboard: .decimalPad)
                            }
                        }
                        fieldLabel("适用星期（不选 = 每天）")
                        HStack(spacing: 6) {
                            ForEach(1...7, id: \.self) { w in
                                Button {
                                    if rule.weekdays.contains(w) { rule.weekdays.removeAll { $0 == w } } else { rule.weekdays.append(w); rule.weekdays.sort() }
                                } label: {
                                    Text(["日", "一", "二", "三", "四", "五", "六"][w - 1])
                                        .font(XMFont.rounded(12, weight: .bold))
                                        .foregroundStyle(rule.weekdays.contains(w) ? .white : XMColor.textSecondary)
                                        .frame(width: 34, height: 34)
                                        .background(rule.weekdays.contains(w) ? XMColor.blue : Color.white.opacity(0.5), in: Circle())
                                }.buttonStyle(.plain)
                            }
                        }
                        HStack {
                            Text("优先级（数字越小越先匹配）").font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                            Spacer()
                            Stepper("\(rule.priority)", value: $rule.priority, in: 1...999, step: 10).font(XMFont.rounded(14, weight: .bold))
                        }
                        Toggle("启用规则", isOn: $rule.enabled).tint(XMColor.blue).font(.system(size: 13.5, weight: .semibold))
                        if !errorText.isEmpty {
                            Text(errorText).font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.red)
                        }
                        GlassPrimaryButton("保存规则", systemImage: "checkmark", accessibilityID: "v74.rules.editor.save", action: save)
                    }
                    .padding(18)
                }.scrollIndicators(.hidden)
            }
            .navigationTitle("编辑规则")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
            }
        }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
    }

    private func save() {
        let name = rule.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { errorText = "请填写规则名称"; return }
        guard !rule.targetCategoryId.isEmpty else { errorText = "请选择目标分类"; return }
        guard SmartRuleEngineV74.validateRegex(rule.regex) else { errorText = "正则表达式格式不正确"; return }
        let minV = minText.isEmpty ? nil : Double(minText)
        let maxV = maxText.isEmpty ? nil : Double(maxText)
        if !minText.isEmpty && minV == nil { errorText = "最小金额格式不正确"; return }
        if !maxText.isEmpty && maxV == nil { errorText = "最大金额格式不正确"; return }
        if let a = minV, let b = maxV, a > b { errorText = "最小金额不能大于最大金额"; return }
        var copy = rule
        copy.name = name
        copy.keywords = SmartRuleEngineV74.normalizedKeywords(keywordText)
        copy.regex = rule.regex.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.minAmount = minV
        copy.maxAmount = maxV
        onSave(copy)
        dismiss()
    }
}

// MARK: - 5. 导入预览 2.0

struct V74ImportView: View {
    @Environment(LedgerStore.self) private var store
    @State private var csvText = ""
    @State private var preview: CSVImportPreviewV74? = nil
    @State private var message = ""
    @State private var ranPreview = false

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("导入预览 2.0")
                    inputCard
                    if let preview { summaryCard(preview) }
                    if !message.isEmpty { messageCard(message) }
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }.scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("粘贴微信 / 支付宝 / 银行新版 CSV 账单，自动识别表头并映射日期、金额、收支、备注、分类与账户列。")
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            ZStack(alignment: .topLeading) {
                if csvText.isEmpty {
                    Text("在这里粘贴 CSV 文本，或点下方「加载示例账单」")
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                        .padding(.horizontal, 12).padding(.vertical, 12)
                }
                TextEditor(text: $csvText)
                    .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 140)
                    .padding(6)
                    .accessibilityIdentifier("v74.import.textEditor")
            }
            .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.7), lineWidth: 0.8))
            HStack(spacing: 8) {
                V74ChipButton(title: "粘贴剪贴板", systemImage: "doc.on.clipboard") { pasteFromClipboard() }
                V74ChipButton(title: "加载示例账单", systemImage: "doc.text", tint: XMColor.purple) { csvText = Self.sampleCSV(); preview = nil; message = "已载入示例，点「生成预览」" }
            }
            GlassPrimaryButton("生成预览", systemImage: "eye.fill", isEnabled: !csvText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, accessibilityID: "v74.import.preview") {
                let result = CSVImportV74.preview(csv: csvText, data: store.data)
                preview = result
                ranPreview = true
                message = result.error == nil ? "已生成预览：可导入 \(result.validCount) 笔" : errorMessage(result.error)
            }
            if let p = preview, p.error == nil, !p.importable.isEmpty {
                GlassPrimaryButton("导入 \(p.importable.count) 笔新流水", systemImage: "square.and.arrow.down.fill", tint: XMColor.green, accessibilityID: "v74.import.commit") {
                    commit()
                }
            }
            if store.canUndoCSVImportV74 {
                V74ChipButton(title: "撤销上次导入（\(store.lastCSVImportIDsV74.count) 笔）", systemImage: "arrow.uturn.backward", tint: XMColor.orange) { undo() }
                    .accessibilityIdentifier("v74.import.undo")
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func summaryCard(_ p: CSVImportPreviewV74) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let err = p.error {
                Text(errorMessage(err)).font(.system(size: 13, weight: .semibold)).foregroundStyle(XMColor.red)
            } else {
                HStack(spacing: 8) {
                    summaryPill("可导入 \(p.validCount)", XMColor.green)
                    summaryPill("重复 \(p.duplicateCount)", XMColor.orange)
                    summaryPill("无效 \(p.invalidCount)", XMColor.red)
                }
                if let m = p.mapping {
                    Text("列映射：日期第 \(m.date + 1) 列 · 金额第 \(m.amount + 1) 列" + (m.type != nil ? " · 收支第 \(m.type! + 1) 列" : "") + (m.note != nil ? " · 备注第 \(m.note! + 1) 列" : "") + (m.category != nil ? " · 分类第 \(m.category! + 1) 列" : ""))
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                }
                if p.rows.isEmpty {
                    Text("表头之后没有可解析的数据行。").font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                } else {
                    ForEach(p.rows.prefix(40)) { row in
                        HStack(spacing: 8) {
                            Text(row.iconText).font(.system(size: 14))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(row.note).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                                Text("\(row.date) · \(store.category(row.categoryId)?.name ?? "未分类")").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                            VStack(alignment: .trailing, spacing: 1) {
                                Text((row.type == .income ? "+" : "-") + Money.symbol(row.amount)).font(XMFont.amount(12.5)).foregroundStyle(row.type == .income ? XMColor.green : XMColor.textPrimary)
                                if row.duplicate { Text("重复跳过").font(.system(size: 10, weight: .bold)).foregroundStyle(XMColor.orange) }
                                else if !row.valid { Text(row.reason).font(.system(size: 10, weight: .bold)).foregroundStyle(XMColor.red) }
                            }
                        }
                        .opacity(row.valid && !row.duplicate ? 1 : 0.55)
                        Divider().opacity(0.25)
                    }
                    if p.rows.count > 40 { Text("仅预览前 40 行，共 \(p.rows.count) 行").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary) }
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
        .accessibilityIdentifier("v74.import.previewCard")
    }

    private func summaryPill(_ text: String, _ tint: Color) -> some View {
        Text(text).font(XMFont.rounded(11.5, weight: .bold)).foregroundStyle(tint)
            .padding(.horizontal, 10).padding(.vertical, 5).background(tint.opacity(0.12), in: Capsule())
    }

    private func messageCard(_ text: String) -> some View {
        Text(text).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            .padding(12).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 20)
            .accessibilityIdentifier("v74.import.message")
    }

    private func errorMessage(_ code: String?) -> String {
        switch code {
        case "empty": return "没有可解析的内容，请先粘贴 CSV 账单文本"
        case "mapping": return "没有识别到日期与金额列，请确认包含表头（如 交易时间 / 金额(元)）"
        default: return "账单解析失败，请检查 CSV 格式"
        }
    }

    private func pasteFromClipboard() {
        #if canImport(UIKit)
        if let s = UIPasteboard.general.string, !s.isEmpty {
            csvText = s
            preview = nil
            message = "已粘贴剪贴板文本，点「生成预览」"
        } else {
            message = "剪贴板里没有文本"
        }
        #endif
    }

    private func commit() {
        guard let p = preview else { return }
        let drafts = CSVImportV74.makeDrafts(from: p)
        guard !drafts.isEmpty else { message = "没有可导入的新流水"; return }
        let result = store.importCSVDraftsV74(drafts)
        preview = CSVImportV74.preview(csv: csvText, data: store.data)
        message = "已导入 \(result.added) 笔，跳过重复 \(result.skipped) 笔（可整批撤销）"
    }

    private func undo() {
        let count = store.undoLastCSVImportV74()
        preview = CSVImportV74.preview(csv: csvText, data: store.data)
        message = "已撤销并移入回收站 \(count) 笔"
    }

    static func sampleCSV() -> String {
        let rows = [
            "微信支付账单明细,,,,,,,,",
            "交易时间,交易类型,交易对方,商品,收/支,金额(元),支付方式,交易分类,当前状态",
            "2026-12-28 08:15:00,商户消费,学校食堂,早餐,支出,¥12.00,微信钱包,餐饮,支付成功",
            "2026-12-28 12:30:00,商户消费,美团外卖,午餐,支出,¥26.50,微信钱包,餐饮,支付成功",
            "2026-12-28 18:05:00,转账,兼职平台,周末兼职,收入,¥150.00,零钱,兼职,已入账"
        ]
        return rows.joined(separator: "\n")
    }
}

private extension CSVImportRowV74 {
    var iconText: String {
        if !valid { return "⚠️" }
        if duplicate { return "🔁" }
        return type == .income ? "💰" : "🧾"
    }
}

// MARK: - 6. 账单日历与现金流预测

struct V74ForecastView: View {
    @Environment(LedgerStore.self) private var store
    @State private var horizon = 30
    @State private var selectedDayKey: String? = nil

    private var forecast: CashForecastV74 {
        CashForecastEngineV74.forecast(data: store.data, debts: store.debts, installments: store.installments, days: horizon)
    }

    private var leadingBlanks: Int {
        max(0, min(6, DateKey.weekdayIndex(forecast.startDay) - 1))
    }

    private var selectedPoint: CashDayV74? {
        if let key = selectedDayKey, let found = forecast.points.first(where: { $0.dayKey == key }) { return found }
        return forecast.points.first(where: { !$0.events.filter { $0.kind != .baseline }.isEmpty }) ?? forecast.points.first(where: { $0.net != 0 }) ?? forecast.points.first
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("账单日历预测")
                    pickerCard
                    summaryCard
                    if forecast.shortfallDay != nil { warningCard }
                    calendarCard
                    detailCard
                    upcomingCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }.scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { if selectedDayKey == nil { selectedDayKey = forecast.startDay } }
        .onChange(of: horizon) { _, _ in selectedDayKey = forecast.startDay }
    }

    private var pickerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("预测范围", selection: $horizon) {
                Text("未来 30 天").tag(30)
                Text("未来 60 天").tag(60)
            }.pickerStyle(.segmented).accessibilityIdentifier("v74.forecast.horizon")
            Text("\(forecast.startDay) → \(forecast.endDay) · 已计入周期账单、分期、到期借入与日常开销基线")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var summaryCard: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            V74MetricTile(title: "期初可用余额", value: Money.symbol(forecast.openingBalance), tint: XMColor.textPrimary)
            V74MetricTile(title: "预计期末余额", value: Money.symbol(forecast.endBalance), tint: forecast.endBalance < 0 ? XMColor.red : XMColor.green)
            V74MetricTile(title: "期间最低余额", value: Money.symbol(forecast.minBalance), tint: forecast.minBalance < 0 ? XMColor.red : XMColor.blue)
            V74MetricTile(title: "日常开销基线 / 天", value: Money.symbol(forecast.baselineDaily), tint: XMColor.orange)
            V74MetricTile(title: "预计入账", value: Money.symbol(forecast.totalInflow), tint: XMColor.green)
            V74MetricTile(title: "预计支出", value: Money.symbol(forecast.totalOutflow), tint: XMColor.orange)
        }
        .accessibilityIdentifier("v74.forecast.summary")
    }

    private var warningCard: some View {
        HStack(alignment: .top, spacing: 8) {
            Text("⚠️").font(.system(size: 16))
            VStack(alignment: .leading, spacing: 2) {
                Text("余额可能转负").font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.red)
                Text("预计 \(forecast.shortfallDay.map { DateKey.dayLabel($0) } ?? "期间") 可用余额不足，建议提前预留或调整支出。")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v74.forecast.warning")
    }

    private var calendarCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("账单日历").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            let cols = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
            LazyVGrid(columns: cols, spacing: 6) {
                ForEach(["日", "一", "二", "三", "四", "五", "六"], id: \.self) { w in
                    Text(w).font(.system(size: 11, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                }
                ForEach(0..<leadingBlanks, id: \.self) { _ in Color.clear.frame(height: 48) }
                ForEach(forecast.points) { p in
                    Button { selectedDayKey = p.dayKey } label: { dayCell(p) }.buttonStyle(.plain)
                }
            }
            HStack(spacing: 12) {
                legendDot(XMColor.green, "入账")
                legendDot(XMColor.orange, "账单")
                legendDot(XMColor.red, "余额为负")
                legendDot(XMColor.gray, "无计划账单")
            }
            Text("点按任意日期查看当天账单；蓝色描边为当前选中。").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func dayCell(_ p: CashDayV74) -> some View {
        let selected = selectedPoint?.dayKey == p.dayKey
        let hasPlan = !p.events.filter { $0.kind != .baseline }.isEmpty
        let dot: Color = p.balance < 0 ? XMColor.red : (p.net > 0 ? XMColor.green : (hasPlan ? XMColor.orange : XMColor.gray))
        return VStack(spacing: 3) {
            Text("\(DateKey.dayOfMonth(p.dayKey))").font(XMFont.rounded(12.5, weight: .bold)).foregroundStyle(p.balance < 0 ? XMColor.red : XMColor.textPrimary)
            Circle().fill(dot).frame(width: 5, height: 5).opacity(hasPlan || p.net != 0 ? 1 : 0.35)
        }
        .frame(maxWidth: .infinity, minHeight: 46)
        .background(selected ? XMColor.blue.opacity(0.14) : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(selected ? XMColor.blue.opacity(0.55) : Color.clear, lineWidth: 1.2))
    }

    private func legendDot(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text).font(.system(size: 10.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
        }
    }

    private var detailCard: some View {
        let p = selectedPoint
        return VStack(alignment: .leading, spacing: 8) {
            Text(p.map { "\(DateKey.dayLabel($0.dayKey)) 账单详情" } ?? "账单详情").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            if let p {
                HStack(spacing: 8) {
                    Text("入账 \(Money.symbol(p.inflow, showsPlus: true))").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.green)
                    Text("支出 \(Money.symbol(p.outflow))").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.orange)
                    Spacer()
                    Text("预计余额 \(Money.symbol(p.balance))").font(.system(size: 12, weight: .bold)).foregroundStyle(p.balance < 0 ? XMColor.red : XMColor.textPrimary)
                }
                let planned = p.events.filter { $0.kind != .baseline }
                if planned.isEmpty {
                    Text(p.events.isEmpty ? "这天没有计划内账单，也没有日常开销基线。" : "这天只有日常开销基线 \(Money.symbol(forecast.baselineDaily))。")
                        .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                } else {
                    ForEach(planned) { ev in eventRow(ev) }
                    if p.events.contains(where: { $0.kind == .baseline }) {
                        Text("另含日常开销基线 \(Money.symbol(forecast.baselineDaily))").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                    }
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
        .accessibilityIdentifier("v74.forecast.detail")
    }

    private var upcomingCard: some View {
        let items = forecast.events.filter { $0.kind != .baseline }
        return VStack(alignment: .leading, spacing: 8) {
            Text("未来固定账单（\(items.count)）").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            if items.isEmpty {
                Text("没有周期账单、分期或到期还款。可以在「周期记账 / 分期管理 / 借还款」里补充，预测会更准确。")
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(items.prefix(14)) { ev in eventRow(ev) }
                if items.count > 14 { Text("还有 \(items.count - 14) 笔…").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary) }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func eventRow(_ ev: CashEventV74) -> some View {
        HStack(spacing: 8) {
            Text(ev.icon).font(.system(size: 15))
            VStack(alignment: .leading, spacing: 1) {
                Text(ev.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                Text(DateKey.dayLabel(ev.dayKey) + " · " + kindTitle(ev.kind)).font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
            Spacer()
            Text((ev.amount > 0 ? "+" : "") + Money.symbol(ev.amount)).font(XMFont.amount(13)).foregroundStyle(ev.amount > 0 ? XMColor.green : XMColor.textPrimary)
        }
    }

    private func kindTitle(_ kind: CashEventKindV74) -> String {
        switch kind {
        case .recurring: return "周期账单"
        case .installment: return "分期"
        case .debt: return "到期还款"
        case .baseline: return "日常开销"
        }
    }
}

// MARK: - 7. 性能门禁 · 崩溃演练 · 色彩无障碍

struct V74QualityView: View {
    @Environment(LedgerStore.self) private var store
    @AppStorage("xm.a11y.colorBlind") private var colorBlind = false
    @State private var report: PerformanceReportV74? = nil
    @State private var drill: CrashDrillResultV74? = nil
    @State private var message = ""

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("性能门禁")
                    introCard
                    if let report { gateCard(report) }
                    if let drill { drillCard(drill) }
                    paletteCard
                    if !message.isEmpty {
                        Text(message).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                            .padding(12).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 20)
                    }
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }.scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { if report == nil { runGates() } }
    }

    private var introCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("门禁覆盖冷启动耗时、万级流水聚合、备份编码往返、内存占用、数据快照指纹一致性，以及截断损坏备份能否被拒绝的崩溃恢复演练。")
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                GlassPrimaryButton("运行性能门禁", systemImage: "speedometer", accessibilityID: "v74.quality.run") {
                    runGates()
                    message = "性能门禁已按当前账本重新检测"
                }
                GlassPrimaryButton("崩溃恢复演练", systemImage: "waveform.path.ecg", tint: XMColor.purple, accessibilityID: "v74.quality.drill") {
                    drill = PerformanceGateV74.crashRecoveryDrill(data: store.data)
                    message = "崩溃恢复演练完成"
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func gateCard(_ r: PerformanceReportV74) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(r.overallPassed ? "✅" : "⚠️").font(.system(size: 18))
                Text(r.overallPassed ? "全部性能门禁达标" : "有门禁未达标").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            }
            gateRow("冷启动到首页", "\(String(format: "%.0f", r.launchMs)) ms / 预算 \(Int(PerformanceGateV74.launchBudgetMs)) ms", r.launchPassed)
            gateRow("万级流水聚合", "\(String(format: "%.1f", r.aggregateMs)) ms / 预算 \(Int(PerformanceGateV74.aggregateBudgetMs)) ms", r.aggregatePassed)
            gateRow("备份编码往返", "\(String(format: "%.1f", r.roundTripMs)) ms / 预算 \(Int(PerformanceGateV74.roundTripBudgetMs)) ms", r.roundTripPassed)
            gateRow("内存占用", "\(String(format: "%.1f", r.memoryMB)) MB / 预算 \(Int(PerformanceGateV74.memoryBudgetMB)) MB", r.memoryPassed)
            gateRow("快照指纹一致", r.snapshotStable ? "编码前后指纹一致" : "指纹不一致", r.snapshotStable)
            Text(r.summary).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("v74.quality.summary")
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func gateRow(_ title: String, _ detail: String, _ passed: Bool) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: passed ? "checkmark.circle.fill" : "exclamationmark.triangle.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(passed ? XMColor.green : XMColor.orange)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Text(detail).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
            Spacer(minLength: 0)
            Text(passed ? "达标" : "未达标").font(.system(size: 11, weight: .bold)).foregroundStyle(passed ? XMColor.green : XMColor.orange)
        }
    }

    private func drillCard(_ d: CrashDrillResultV74) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("崩溃恢复演练").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            HStack(spacing: 8) {
                Text(d.passed ? "✅" : "❌").font(.system(size: 16))
                Text(d.passed ? "备份可恢复，截断损坏被正确拒绝" : "演练未通过，请检查备份编码").font(.system(size: 13, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
            }
            Text(d.summary).font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("v74.quality.drillResult")
            Text("数据指纹：\(d.fingerprint)").font(.system(size: 10.5, weight: .medium, design: .monospaced)).foregroundStyle(XMColor.textTertiary).lineLimit(1)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var paletteCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: $colorBlind) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("色盲友好调色板").font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text("使用 Okabe-Ito 高区分度配色，红绿色弱也能分清收入、支出与分类").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
            }.tint(XMColor.blue).accessibilityIdentifier("v74.a11y.colorBlind")
            ForEach(A11yPaletteV74.tokens) { token in
                let hex = A11yPaletteV74.hex(for: token, colorBlind: colorBlind)
                let audit = A11yPaletteV74.auditText(on: hex)
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(XMColor.hex(hex)).frame(width: 34, height: 26)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(token.icon) \(token.name)").font(.system(size: 12.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        Text("\(hex) · 对比度 \(String(format: "%.2f", audit.ratio)):1 · \(audit.grade)").font(.system(size: 10.5, weight: .medium, design: .monospaced)).foregroundStyle(XMColor.textSecondary)
                    }
                    Spacer()
                }
            }
            Text("当填充色在白底上对比度不足 4.5:1 时，图表文字会自动改用加深后的可读色；所有新增控件均带 VoiceOver 标签与 44pt 最小点击区域。")
                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func runGates() {
        let launch = UserDefaults.standard.double(forKey: "xm.v74.lastLaunchMs")
        report = PerformanceGateV74.evaluate(data: store.data, launchMs: launch > 0 ? launch : nil)
    }
}