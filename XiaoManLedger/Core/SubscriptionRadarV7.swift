import Foundation

// MARK: - v7.0 订阅与固定支出雷达 2.0：隐藏订阅、年费折算、涨价历史、试用到期、扣款提醒、取消清单

enum RadarRiskV7: String, Equatable, Sendable {
    case normal, priceUp, trialSoon, unused, dueSoon

    var title: String {
        switch self {
        case .normal: return "正常"
        case .priceUp: return "涨价"
        case .trialSoon: return "试用到期"
        case .unused: return "疑似闲置"
        case .dueSoon: return "即将扣款"
        }
    }

    var emoji: String {
        switch self {
        case .normal: return "🟢"
        case .priceUp: return "📈"
        case .trialSoon: return "⏳"
        case .unused: return "💤"
        case .dueSoon: return "⏰"
        }
    }

    var sortOrder: Int {
        switch self {
        case .trialSoon: return 0
        case .dueSoon: return 1
        case .priceUp: return 2
        case .unused: return 3
        case .normal: return 4
        }
    }
}

struct SubscriptionRadarItemV7: Identifiable, Equatable, Sendable {
    var id: String
    var title: String
    var emoji: String
    var monthlyCost: Double
    var annualCost: Double
    var nextChargeDate: String
    var daysUntilCharge: Int
    var historySummary: String
    var priceDelta: Double
    var source: String
    var risk: RadarRiskV7
    var action: String
    var cancelSteps: [String]
    var reminderDays: Int
}

struct SubscriptionRadarReportV7: Equatable, Sendable {
    var items: [SubscriptionRadarItemV7]
    var monthlyTotal: Double
    var annualTotal: Double
    var potentialAnnualSaving: Double
    var healthScore: Int
    var healthLabel: String
    var dueSoonCount: Int
    var priceUpCount: Int
    var trialCount: Int
    var unusedCount: Int
    var summary: String
    var cancelChecklist: [String]
}

enum SubscriptionRadarV7 {

    static func monthlyEquivalent(amount: Double, cycleMonths: Int = 1) -> Double {
        let m = max(1, cycleMonths)
        return Money.round2(amount / Double(m))
    }

    static func cancelTips(for title: String) -> [String] {
        let t = title.lowercased()
        var tips = [
            "先确认本期是否还会使用，避免冲动取消后又重新订阅",
            "在扣款日前 2–3 天去「设置 → Apple ID → 订阅」或对应 App 内关闭自动续费",
            "取消后截图保存「已取消」页面，防止下期仍被扣款",
            "若本期刚扣款，检查是否有试用 / 退款政策"
        ]
        if t.contains("apple") || t.contains("icloud") || t.contains("music") || t.contains("tv") {
            tips.insert("Apple 订阅统一在 设置 → [你的名字] → 订阅 管理", at: 0)
        } else if t.contains("微信") {
            tips.insert("微信：我 → 服务 → 钱包 → 支付设置 → 自动续费", at: 0)
        } else if t.contains("支付宝") {
            tips.insert("支付宝：我的 → 设置 → 支付设置 → 免密支付/自动扣款", at: 0)
        } else if t.contains("爱奇艺") || t.contains("腾讯") || t.contains("优酷") || t.contains("bilibili") || t.contains("b站") {
            tips.insert("视频会员：App 内「我的 → 会员中心 → 自动续费管理」关闭", at: 0)
        } else if t.contains("网易云") || t.contains("qq音乐") || t.contains("音乐") || t.contains("spotify") {
            tips.insert("音乐会员：App 内「我的 → 会员中心 → 续费管理」关闭自动续费", at: 0)
        }
        return tips
    }

    static func analyze(data: LedgerData, now: Date = Date(), reminderDays: Int = 3) -> SubscriptionRadarReportV7 {
        let subs = SubscriptionEngine.subscriptions(from: data.recurring, categories: data.categories, accounts: data.accounts)
        let detected = SubscriptionDetector.detect(txs: data.transactions, categories: data.categories,
                                                   existing: data.recurring, now: now).filter { !$0.alreadyTracked }
        let catMap = Dictionary(uniqueKeysWithValues: data.categories.map { ($0.id, $0) })
        var items: [SubscriptionRadarItemV7] = []
        var knownTitles = Set<String>()

        for sub in subs {
            knownTitles.insert(SubscriptionDetector.normalize(sub.name))
            let history = SubscriptionIntelligence.history(for: sub.name, txs: data.transactions)
            let nextDate = SubscriptionIntelligence.nextChargeDate(day: sub.day, now: now)
            let days = SubscriptionIntelligence.daysUntilNextCharge(day: sub.day, now: now)
            let recentCount = data.transactions.filter {
                SubscriptionDetector.normalize($0.note).contains(SubscriptionDetector.normalize(sub.name))
                    && abs($0.amount - sub.amount) <= 0.01
            }.count
            var risk: RadarRiskV7 = .normal
            var action = "保持观察，扣款前 1 天提醒"
            if let h = history, h.isPriceUp {
                risk = .priceUp
                action = "已涨价 \(Money.symbol(h.changeAmount))，考虑年付或换同类工具"
            } else if days <= reminderDays {
                risk = .dueSoon
                action = days == 0 ? "今天扣款，确认是否继续订阅" : "\(days) 天后扣款，提前检查是否需要取消"
            } else if recentCount == 0 && history == nil {
                risk = .unused
                action = "近 60 天没有匹配扣款记录，疑似已闲置"
            }
            let histSummary = history?.summary ?? "固定扣款 \(Money.symbol(sub.amount)) / 月"
            items.append(SubscriptionRadarItemV7(id: "radar-\(sub.id)", title: sub.name, emoji: sub.icon,
                                                  monthlyCost: sub.amount, annualCost: Money.round2(sub.amount * 12),
                                                  nextChargeDate: nextDate, daysUntilCharge: days,
                                                  historySummary: histSummary, priceDelta: history?.changeAmount ?? 0,
                                                  source: "固定订阅", risk: risk, action: action,
                                                  cancelSteps: cancelTips(for: sub.name), reminderDays: reminderDays))
        }

        for d in detected {
            let key = SubscriptionDetector.normalize(d.title)
            guard !key.isEmpty, !knownTitles.contains(key) else { continue }
            knownTitles.insert(key)
            let history = SubscriptionIntelligence.history(for: d.title, txs: data.transactions)
            let nextDate = SubscriptionIntelligence.nextChargeDate(day: d.day, now: now)
            let days = SubscriptionIntelligence.daysUntilNextCharge(day: d.day, now: now)
            let cat = catMap[d.categoryId]
            var risk: RadarRiskV7 = .normal
            var action = "连续 \(d.occurrences) 个月自动扣款，考虑加入固定支出"
            if let h = history, h.isPriceUp {
                risk = .priceUp
                action = "隐藏订阅且已涨价 \(Money.symbol(h.changeAmount))，重点核查"
            } else if days <= reminderDays {
                risk = .dueSoon
                action = "\(days) 天后可能扣款，提前确认是否还需要"
            }
            items.append(SubscriptionRadarItemV7(id: "radar-det-\(d.id)", title: d.title, emoji: cat?.icon ?? "🔄",
                                                  monthlyCost: d.amount, annualCost: Money.round2(d.amount * 12),
                                                  nextChargeDate: nextDate, daysUntilCharge: days,
                                                  historySummary: history?.summary ?? "自动识别 · 已连续 \(d.occurrences) 次，置信度 \(Int((d.confidence * 100).rounded()))%",
                                                  priceDelta: history?.changeAmount ?? 0,
                                                  source: "隐藏订阅", risk: risk, action: action,
                                                  cancelSteps: cancelTips(for: d.title), reminderDays: reminderDays))
        }

        // 试用 / 首月体验识别：近 14 天备注含试用关键词的支出
        let trialTxs = data.transactions.filter { tx in
            let note = tx.note
            let hasKey = note.contains("试用") || note.contains("体验") || note.contains("免费试") || note.contains("首月")
            let days = abs(DateKey.calendar.dateComponents([.day], from: DateKey.calendar.startOfDay(for: DateKey.date(from: tx.date)),
                                                           to: DateKey.calendar.startOfDay(for: now)).day ?? 99)
            return tx.type == .expense && hasKey && days <= 14
        }
        for tx in trialTxs {
            let title = tx.note.isEmpty ? "试用订阅" : tx.note
            guard !knownTitles.contains(SubscriptionDetector.normalize(title)) else { continue }
            knownTitles.insert(SubscriptionDetector.normalize(title))
            let daysSince = DateKey.calendar.dateComponents([.day], from: DateKey.calendar.startOfDay(for: DateKey.date(from: tx.date)),
                                                            to: DateKey.calendar.startOfDay(for: now)).day ?? 0
            items.append(SubscriptionRadarItemV7(id: "radar-trial-\(tx.id)", title: title, emoji: "🎁",
                                                  monthlyCost: tx.amount, annualCost: Money.round2(tx.amount * 12),
                                                  nextChargeDate: "试用期第 14 天左右", daysUntilCharge: max(0, 14 - daysSince),
                                                  historySummary: "\(tx.date) 试用 / 体验扣款 \(Money.symbol(tx.amount))",
                                                  priceDelta: 0, source: "试用订阅", risk: .trialSoon,
                                                  action: "试用到期前决定去留，不续费请提前 2 天取消",
                                                  cancelSteps: cancelTips(for: title), reminderDays: reminderDays))
        }

        items.sort { a, b in
            if a.risk.sortOrder != b.risk.sortOrder { return a.risk.sortOrder < b.risk.sortOrder }
            return a.annualCost > b.annualCost
        }

        let monthly = Money.round2(items.reduce(0) { $0 + $1.monthlyCost })
        let annual = Money.round2(items.reduce(0) { $0 + $1.annualCost })
        let saving = Money.round2(items.reduce(0) { partial, item in
            switch item.risk {
            case .unused: return partial + item.annualCost
            case .trialSoon: return partial + item.annualCost
            case .priceUp: return partial + max(0, item.priceDelta) * 12
            default: return partial
            }
        })
        let monthlyIncome = LedgerMath.monthStats(DateKey.currentYM(now: now), txs: data.transactions).income
        let score = SubscriptionDetector.healthScore(items: subs, monthlyIncome: monthlyIncome)
        let label = SubscriptionDetector.healthLabel(score: score)
        let due = items.filter { $0.risk == .dueSoon }.count
        let up = items.filter { $0.risk == .priceUp }.count
        let trial = items.filter { $0.risk == .trialSoon }.count
        let unused = items.filter { $0.risk == .unused }.count
        let summary = items.isEmpty
            ? "还没有发现订阅或固定支出。添加周期记账后，雷达会自动追踪扣款日、涨价和试用。"
            : "共 \(items.count) 项固定支出，每月 \(Money.symbol(monthly))（年化 \(Money.symbol(annual))）。发现 \(trial + up + unused) 个值得检查的项目，预计每年可省 \(Money.symbol(saving))。"
        let checklist = items.filter { $0.risk != .normal || $0.annualCost >= 200 }.map { item in
            "\(item.risk.emoji) \(item.title) · \(Money.symbol(item.monthlyCost))/月 · \(item.action)"
        }
        return SubscriptionRadarReportV7(items: items, monthlyTotal: monthly, annualTotal: annual,
                                         potentialAnnualSaving: saving, healthScore: score, healthLabel: label,
                                         dueSoonCount: due, priceUpCount: up, trialCount: trial, unusedCount: unused,
                                         summary: summary, cancelChecklist: checklist)
    }
}