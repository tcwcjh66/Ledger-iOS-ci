import Foundation

// MARK: - 分期与订阅管理

/// 分期计划（花呗/信用卡分期等）：按月等额本金，记录已还期数
struct InstallmentPlan: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    var total: Double          // 本金总额
    var months: Int            // 总期数
    var paidMonths: Int        // 已还期数
    var startYM: String        // 首期账期 yyyy-MM
    var accountId: String
    var categoryId: String
    var icon: String
    var createdAt: Date

    var monthly: Double { months > 0 ? Money.round2(total / Double(months)) : 0 }
    var paidAmount: Double { Money.round2(min(total, monthly * Double(min(paidMonths, months)))) }
    var remainingAmount: Double { max(0, Money.round2(total - paidAmount)) }
    var remainingMonths: Int { max(0, months - paidMonths) }
    var progress: Double { months > 0 ? min(1, max(0, Double(paidMonths) / Double(months))) : 0 }
    var endYM: String { DateKey.shiftMonth(startYM, by: max(0, months - 1)) }
    var isFinished: Bool { paidMonths >= months }
}

struct SubscriptionItem: Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var amount: Double
    var day: Int
    var icon: String
    var categoryName: String
    var accountName: String
}

enum SubscriptionEngine {
    /// 把周期记账里的支出规则当作「订阅 / 固定支出」
    static func subscriptions(from rules: [RecurringRule], categories: [LedgerCategory], accounts: [LedgerAccount]) -> [SubscriptionItem] {
        rules.filter { $0.enabled && $0.type == .expense }.map { r in
            let cat = categories.first { $0.id == r.categoryId }
            let acc = accounts.first { $0.id == r.accountId }
            return SubscriptionItem(id: r.id, name: r.note.isEmpty ? (cat?.name ?? "固定支出") : r.note,
                                    amount: r.amount, day: r.day, icon: cat?.icon ?? "🔁",
                                    categoryName: cat?.name ?? "其他", accountName: acc?.name ?? "未绑定账户")
        }.sorted { $0.amount > $1.amount }
    }

    static func subscriptionMonthlyTotal(_ items: [SubscriptionItem]) -> Double {
        Money.round2(items.reduce(0) { $0 + $1.amount })
    }

    /// 订阅年度成本
    static func subscriptionAnnualTotal(_ items: [SubscriptionItem]) -> Double {
        Money.round2(subscriptionMonthlyTotal(items) * 12)
    }

    /// 订阅日均成本（按 30 天/月）
    static func subscriptionDailyAverage(_ items: [SubscriptionItem]) -> Double {
        Money.round2(subscriptionMonthlyTotal(items) / 30.0)
    }

    /// 本地取消 / 降级步骤指南（通用建议，不联网、不替用户操作）
    static func cancelGuide(for item: SubscriptionItem) -> [String] {
        [
            "先确认下次扣款日：每月 \(item.day) 日，还有 \(daysUntilCharge(day: item.day, now: Date())) 天。",
            "打开对应的 App 或支付平台（如 App Store 订阅、微信/支付宝自动扣费、运营商/视频会员中心），找到「自动续费 / 订阅管理」。",
            "选择「\(item.name)」→ 关闭自动续费或取消订阅；部分服务需要提前 24 小时取消才来得及。",
            "截图保存取消成功的页面，并在 Ledger 的「周期记账」里停用这条规则，避免账单继续自动补记。",
            "如果只是暂时不用，优先考虑降级套餐或利用学生优惠；年付通常比月付便宜，但记得先确认会长期使用。",
            "取消后若又被扣款，保留截图通过平台客服申诉；不要点击陌生链接，也不要向任何人透露验证码。"
        ]
    }

    static func installmentMonthlyTotal(_ plans: [InstallmentPlan]) -> Double {
        Money.round2(plans.filter { !$0.isFinished }.reduce(0) { $0 + $1.monthly })
    }

    /// 每月固定支出 = 订阅 + 未还完的分期
    static func fixedMonthlyTotal(subscriptions: [SubscriptionItem], plans: [InstallmentPlan]) -> Double {
        Money.round2(subscriptionMonthlyTotal(subscriptions) + installmentMonthlyTotal(plans))
    }

    /// 本月剩余还要还的分期总额
    static func installmentRemainingTotal(_ plans: [InstallmentPlan]) -> Double {
        Money.round2(plans.reduce(0) { $0 + $1.remainingAmount })
    }

    /// 距离下次扣款还有几天（1...31），已过则下月
    static func daysUntilCharge(day: Int, now: Date) -> Int {
        let cal = DateKey.calendar
        let today = cal.startOfDay(for: now)
        let dim = DateKey.daysInMonth(DateKey.currentYM(now: now))
        let clamped = min(max(1, day), dim)
        var comps = cal.dateComponents([.year, .month], from: today)
        comps.day = clamped
        guard let thisMonth = cal.date(from: comps) else { return 0 }
        if thisMonth >= today { return cal.dateComponents([.day], from: today, to: thisMonth).day ?? 0 }
        guard let next = cal.date(byAdding: .month, value: 1, to: thisMonth) else { return 0 }
        return cal.dateComponents([.day], from: today, to: next).day ?? 0
    }
}
