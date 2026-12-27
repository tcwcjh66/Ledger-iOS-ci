import Foundation

// MARK: - v3.8 周期账单与提醒中心（账单雷达 + 统一提醒流，纯 Foundation）

enum ReminderKind: String, CaseIterable, Sendable {
    case debt, recurring, detectedBill, budget, goal, priceWatch, subscription

    var emoji: String {
        switch self {
        case .debt: return "🤝"
        case .recurring: return "🔁"
        case .detectedBill: return "📡"
        case .budget: return "🎯"
        case .goal: return "🐷"
        case .priceWatch: return "📈"
        case .subscription: return "💳"
        }
    }

    func title(_ lang: String) -> String {
        let en = lang == AppLanguage.en.rawValue
        switch self {
        case .debt: return en ? "Debt" : "借还款"
        case .recurring: return en ? "Recurring" : "周期记账"
        case .detectedBill: return en ? "Detected Bill" : "账单雷达"
        case .budget: return en ? "Budget" : "预算"
        case .goal: return en ? "Savings Goal" : "存钱目标"
        case .priceWatch: return en ? "Price Rise" : "涨价提醒"
        case .subscription: return en ? "Subscription" : "订阅"
        }
    }
}

enum ReminderSeverity: Int, Comparable, Sendable {
    case info = 0, warning = 1, critical = 2

    static func < (a: ReminderSeverity, b: ReminderSeverity) -> Bool { a.rawValue < b.rawValue }
    func title(_ lang: String) -> String {
        let en = lang == AppLanguage.en.rawValue
        switch self {
        case .info: return en ? "Info" : "提醒"
        case .warning: return en ? "Soon" : "即将到期"
        case .critical: return en ? "Urgent" : "紧急"
        }
    }
}

struct ReminderItem: Identifiable, Equatable, Sendable {
    var id: String
    var kind: ReminderKind
    var severity: ReminderSeverity
    var title: String
    var detail: String
    var dateKey: String? = nil
    var daysUntil: Int? = nil
    var amount: Double? = nil
    var route: String? = nil
}

struct DetectedBill: Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var averageAmount: Double
    var cadenceDays: Int
    var cadenceTitle: String
    var occurrences: Int
    var lastDateKey: String
    var nextDateKey: String
    var daysUntilNext: Int
    var confidence: Double
    var alreadyTracked: Bool
    var categoryId: String
    var accountId: String
}

enum BillRadarEngine {

    /// 归一化备注：去掉数字 / 标点 / 空白，保留中英文，避免「视频会员 25」与「视频会员 30」被当成两个商户
    static func normalize(_ note: String) -> String {
        let lowered = note.lowercased()
        var out = ""
        for ch in lowered where ch.isLetter {
            out.append(ch)
        }
        return String(out.prefix(10))
    }

    private static func daysBetween(_ a: String, _ b: String) -> Int {
        let cal = DateKey.calendar
        return cal.dateComponents([.day], from: DateKey.date(from: a), to: DateKey.date(from: b)).day ?? 0
    }

    private static func cadence(for avgGap: Int) -> String? {
        switch avgGap {
        case 5...9: return "每周"
        case 12...17: return "每两周"
        case 26...35: return "每月"
        case 85...100: return "每季"
        case 350...380: return "每年"
        default: return nil
        }
    }

    private static func cadenceEN(_ title: String) -> String {
        switch title {
        case "每周": return "Weekly"
        case "每两周": return "Biweekly"
        case "每月": return "Monthly"
        case "每季": return "Quarterly"
        case "每年": return "Yearly"
        default: return title
        }
    }

    /// 从最近 13 个月支出里找固定周期账单：金额相近（±15% 或 ±2 元）、间隔规律（周 / 双周 / 月 / 季 / 年），至少出现 2 次
    static func detectBills(txs: [Tx], categories: [LedgerCategory], existing: [RecurringRule], now: Date = Date()) -> [DetectedBill] {
        let todayKey = DateKey.todayKey(now: now)
        let cutoff = DateKey.key(from: DateKey.addDays(-400, to: now))
        var groups: [String: [Tx]] = [:]
        for tx in txs where tx.type == .expense && tx.goalId == nil && tx.recurringId == nil && tx.date >= cutoff {
            let key = normalize(tx.note)
            guard !key.isEmpty else { continue }
            groups[key, default: []].append(tx)
        }
        var out: [DetectedBill] = []
        for (key, raw) in groups {
            guard raw.count >= 2 else { continue }
            // 金额聚类：以中位数为中心，保留 ±15% 或 ±2 元以内
            let asc = raw.sorted { ($0.date, $0.createdAt) < ($1.date, $1.createdAt) }
            let amounts = asc.map(\.amount).sorted()
            let median = amounts[amounts.count / 2]
            let cluster = asc.filter { abs($0.amount - median) <= max(2.0, median * 0.15) }
            guard cluster.count >= 2 else { continue }
            let taken = dedupeSameDay(cluster)
            guard taken.count >= 2 else { continue }
            var gaps: [Int] = []
            for i in 1..<taken.count { gaps.append(daysBetween(taken[i - 1].date, taken[i].date)) }
            guard let minGap = gaps.min(), let maxGap = gaps.max() else { continue }
            let avgGap = Int((Double(gaps.reduce(0, +)) / Double(gaps.count)).rounded())
            guard let cadence = cadence(for: avgGap) else { continue }
            let cadenceEN = self.cadenceEN(cadence)
            let tolerance = cadence == "每年" ? 20 : (cadence == "每月" ? 5 : 3)
            guard avgGap - minGap <= tolerance, maxGap - avgGap <= tolerance else { continue }
            let last = taken.last!
            let nextDate = DateKey.addDays(avgGap, to: DateKey.date(from: last.date))
            let nextKey = DateKey.key(from: nextDate)
            let daysUntil = daysBetween(todayKey, nextKey)
            let avgAmount = Money.round2(taken.reduce(0) { $0 + $1.amount } / Double(taken.count))
            let amountSpread = (taken.map(\.amount).max() ?? median) - (taken.map(\.amount).min() ?? median)
            let tracked = existing.contains { r in normalize(r.note) == key && abs(r.amount - avgAmount) <= max(2.0, avgAmount * 0.15) }
            let confidence = min(0.99, 0.5 + 0.08 * Double(taken.count) + (cadence == "每月" ? 0.15 : 0.05) - min(0.15, amountSpread / max(1, avgAmount) * 0.3))
            let cat = categories.first { $0.id == last.categoryId }
            let title = last.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? (cat?.name ?? "固定支出") : last.note.trimmingCharacters(in: .whitespacesAndNewlines)
            out.append(DetectedBill(id: "bill-\(key)", name: title, averageAmount: avgAmount, cadenceDays: avgGap, cadenceTitle: cadenceEN,
                                    occurrences: taken.count, lastDateKey: last.date, nextDateKey: nextKey, daysUntilNext: daysUntil,
                                    confidence: Money.round2(confidence * 100) / 100, alreadyTracked: tracked,
                                    categoryId: last.categoryId ?? "", accountId: last.accountId))
        }
        return out.sorted { ($0.daysUntilNext, -$0.confidence) < ($1.daysUntilNext, -$1.confidence) }
    }

    private static func dedupeSameDay(_ txs: [Tx]) -> [Tx] {
        var out: [Tx] = []
        for tx in txs {
            if out.last?.date == tx.date { out[out.count - 1] = tx } else { out.append(tx) }
        }
        return out
    }

    static func cadenceTitle(_ bill: DetectedBill, lang: String) -> String {
        lang == AppLanguage.en.rawValue ? bill.cadenceTitle : {
            switch bill.cadenceTitle {
            case "Weekly": return "每周"
            case "Biweekly": return "每两周"
            case "Monthly": return "每月"
            case "Quarterly": return "每季"
            case "Yearly": return "每年"
            default: return bill.cadenceTitle
            }
        }()
    }

    // MARK: 统一提醒流

    static func reminders(data: LedgerData, debts: [Debt], debtMeta: [String: DebtMeta], budgetPlan: BudgetPlan?, now: Date = Date(), lookaheadDays: Int = 7) -> [ReminderItem] {
        var items: [ReminderItem] = []
        let todayKey = DateKey.todayKey(now: now)

        // 1) 借还款到期 / 逾期
        for d in debts where !d.settled {
            guard let days = DebtEngine.daysUntilDue(d, now: now), days <= lookaheadDays else { continue }
            let sev: ReminderSeverity = days < 0 ? .critical : (days <= 2 ? .warning : .info)
            let due = d.dueDateKey ?? ""
            let title: String
            if days < 0 { title = "\(d.counterparty) 的\(d.direction == .borrow ? "还款" : "收款")已逾期 \(-days) 天" }
            else if days == 0 { title = "今天要\(d.direction == .borrow ? "还" : "收") \(d.counterparty) 的钱" }
            else { title = "还有 \(days) 天：\(d.counterparty) \(d.direction == .borrow ? "还款" : "收款")到期" }
            items.append(ReminderItem(id: "debt-\(d.id)-\(due)", kind: .debt, severity: sev, title: title,
                                      detail: "剩余 \(Money.symbol(d.remaining))\(d.note.isEmpty ? "" : " · \(d.note)")",
                                      dateKey: due, daysUntil: days, amount: d.remaining, route: "debts"))
        }

        // 2) 周期记账（3 天内）
        if let next = upcomingRecurring(data: data, within: 3, now: now) {
            for entry in next {
                let r = entry.rule
                let cat = data.category(r.categoryId)?.name ?? "周期记账"
                let days = DateKey.calendar.dateComponents([.day], from: DateKey.date(from: todayKey), to: DateKey.date(from: entry.nextKey)).day ?? 0
                let label = r.type == .income ? "收入" : "支出"
                let whenText = entry.nextKey == todayKey ? "今天" : "\(days) 天后"
                items.append(ReminderItem(id: "recurring-\(r.id)-\(entry.nextKey)", kind: .recurring, severity: days <= 1 ? .warning : .info,
                                          title: "\(whenText) 有周期\(label)",
                                          detail: "\(cat) \(Money.symbol(r.amount))\(r.note.isEmpty ? "" : " · \(r.note)")",
                                          dateKey: entry.nextKey, daysUntil: days, amount: r.amount, route: "recurring"))
            }
        }

        // 3) 账单雷达：未设周期规则、7 天内将扣款的自动发现账单
        let detected = detectBills(txs: data.transactions, categories: data.categories, existing: data.recurring, now: now)
        for b in detected where !b.alreadyTracked && b.daysUntilNext >= 0 && b.daysUntilNext <= lookaheadDays {
            items.append(ReminderItem(id: "bill-\(b.id)-\(b.nextDateKey)", kind: .detectedBill,
                                      severity: b.daysUntilNext <= 1 ? .warning : .info,
                                      title: b.daysUntilNext == 0 ? "「\(b.name)」可能今天扣款" : "「\(b.name)」预计 \(b.daysUntilNext) 天后扣款",
                                      detail: "\(cadenceTitle(b, lang: AppLanguage.zh.rawValue))约 \(Money.symbol(b.averageAmount)) · 已出现 \(b.occurrences) 次（置信度 \(Int(b.confidence * 100))%）",
                                      dateKey: b.nextDateKey, daysUntil: b.daysUntilNext, amount: b.averageAmount, route: "reminders"))
        }

        // 4) 预算风险 / 今日可花
        let f = BudgetForecastEngine.forecast(ym: DateKey.currentYM(now: now), data: data, budgetPlan: budgetPlan, now: now)
        if f.risk == .over {
            items.append(ReminderItem(id: "budget-over-\(f.ym)", kind: .budget, severity: .warning,
                                      title: "本月预算已超支", detail: "已花 \(Money.symbol(f.spent))，超出 \(Money.symbol(max(0, f.spent - f.monthBudget)))",
                                      dateKey: todayKey, daysUntil: 0, amount: f.spent, route: "budget"))
        } else if f.risk == .high || f.risk == .medium {
            items.append(ReminderItem(id: "budget-\(f.risk.rawValue)-\(f.ym)", kind: .budget, severity: f.risk == .high ? .warning : .info,
                                      title: "按当前节奏月底预计花 \(Money.symbol(f.projectedSpend))",
                                      detail: "预算 \(Money.symbol(f.monthBudget))，建议每天控制在 \(Money.symbol(f.safeDaily)) 内",
                                      dateKey: todayKey, daysUntil: 0, amount: f.projectedSpend, route: "budget"))
        } else if f.hasBudget && f.safeDaily > 0 {
            items.append(ReminderItem(id: "budget-safe-\(f.ym)", kind: .budget, severity: .info,
                                      title: "今天可花 \(Money.symbol(f.safeDaily))",
                                      detail: "本月还剩 \(Money.symbol(max(0, f.remaining))) · 月底预计剩 \(Money.symbol(max(0, f.projectedRemaining)))",
                                      dateKey: todayKey, daysUntil: 0, amount: f.safeDaily, route: "budget"))
        }

        // 5) 存钱目标：7 天内到期且未达成
        for p in BudgetForecastEngine.savingsPaces(goals: data.goals, data: data, now: now) where p.remaining > 0.005 {
            guard let d = p.daysLeft, d >= 0, d <= lookaheadDays else { continue }
            let whenText = d == 0 ? "今天" : "还有 \(d) 天"
            items.append(ReminderItem(id: "goal-\(p.id)-\(d)", kind: .goal, severity: d <= 1 ? .warning : .info,
                                      title: "「\(p.name)」\(whenText)截止",
                                      detail: "还差 \(Money.symbol(p.remaining))，进度 \(Int(p.progress * 100))%",
                                      dateKey: todayKey, daysUntil: d, amount: p.remaining, route: "goals"))
        }

        // 6) 订阅涨价提醒
        for alert in SubscriptionPriceWatch.alerts(txs: data.transactions, limit: 4) {
            items.append(ReminderItem(id: "price-\(alert.id)", kind: .priceWatch, severity: .warning,
                                      title: "「\(alert.merchantKey)」涨价了",
                                      detail: alert.message + "（\(Money.symbol(alert.previous)) → \(Money.symbol(alert.latest))）",
                                      dateKey: alert.latestDate, daysUntil: nil, amount: alert.latest, route: "rulesCenter"))
        }

        return items.sorted { a, b in
            if a.severity != b.severity { return a.severity > b.severity }
            let da = a.daysUntil ?? 999, db = b.daysUntil ?? 999
            if da != db { return da < db }
            return a.id < b.id
        }
    }

    private static func upcomingRecurring(data: LedgerData, within days: Int, now: Date) -> [(rule: RecurringRule, nextKey: String)]? {
        let today = DateKey.date(from: DateKey.todayKey(now: now))
        let currentYM = DateKey.currentYM(now: now)
        let nextYM = DateKey.shiftMonth(currentYM, by: 1)
        var out: [(RecurringRule, String)] = []
        for rule in data.recurring where rule.enabled {
            var best: String? = nil
            for ym in [currentYM, nextYM] {
                let dim = DateKey.daysInMonth(ym)
                let day = min(max(rule.day, 1), dim)
                let key = String(format: "%@-%02d", ym, day)
                let date = DateKey.date(from: key)
                let diff = DateKey.calendar.dateComponents([.day], from: today, to: date).day ?? 999
                if diff >= 0, diff <= days { best = key; break }
            }
            if let b = best { out.append((rule, b)) }
        }
        return out.isEmpty ? nil : out.map { (rule: $0.0, nextKey: $0.1) }
    }
}
