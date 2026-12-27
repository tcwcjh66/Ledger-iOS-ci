import Foundation

// MARK: - v6.0 财务教练 5.0：目标拆解、周报 / 月报自动生成、习惯打卡、场景化问答（全部本地可解释计算）

struct GoalPlanV6: Equatable, Sendable {
    var target: Double
    var saved: Double
    var remaining: Double
    var daysLeft: Int
    var monthsLeft: Int
    var monthlyNeeded: Double
    var weeklyNeeded: Double
    var dailyNeeded: Double
    var progress: Double
    var isAchieved: Bool
    var isOverdue: Bool
    var message: String
}

struct CoachReportV6: Equatable, Sendable {
    var title: String
    var periodKey: String
    var startKey: String
    var endKey: String
    var income: Double
    var expense: Double
    var net: Double
    var savingsRate: Double
    var txCount: Int
    var topCategoryName: String
    var topCategoryAmount: Double
    var budget: Double
    var overBudget: Bool
    var score: Int
    var tips: [String]
    var shareText: String
}

struct CoachHabitV6: Identifiable, Equatable, Sendable {
    var id: String
    var title: String
    var emoji: String
    var detail: String
    var done: Bool
    var streak: Int
    var manual: Bool
}

enum FinanceCoachV6 {

    // MARK: 目标拆解

    static func goalPlan(target: Double, saved: Double, deadlineKey: String?, now: Date = Date()) -> GoalPlanV6 {
        let t = Money.round2(max(0, target))
        let s = Money.round2(max(0, saved))
        let remaining = Money.round2(max(0, t - s))
        let progress = t > 0 ? min(1, max(0, s / t)) : 0
        if t <= 0 {
            return GoalPlanV6(target: 0, saved: s, remaining: 0, daysLeft: 0, monthsLeft: 0,
                              monthlyNeeded: 0, weeklyNeeded: 0, dailyNeeded: 0, progress: 0,
                              isAchieved: false, isOverdue: false, message: "先填写目标金额，教练帮你拆成每月小目标。")
        }
        if remaining <= 0.005 {
            return GoalPlanV6(target: t, saved: s, remaining: 0, daysLeft: 0, monthsLeft: 0,
                              monthlyNeeded: 0, weeklyNeeded: 0, dailyNeeded: 0, progress: 1,
                              isAchieved: true, isOverdue: false, message: "目标已经达成 🎉 可以开启下一个心愿，或把结余转成长期储蓄。")
        }
        var daysLeft = 365
        var deadlineValid = false
        if let key = deadlineKey, DateKey.isValidKey(key) {
            deadlineValid = true
            let today = DateKey.calendar.startOfDay(for: now)
            let end = DateKey.calendar.startOfDay(for: DateKey.date(from: key))
            daysLeft = DateKey.calendar.dateComponents([.day], from: today, to: end).day ?? 0
            if daysLeft < 0 {
                return GoalPlanV6(target: t, saved: s, remaining: remaining, daysLeft: 0, monthsLeft: 0,
                                  monthlyNeeded: remaining, weeklyNeeded: remaining, dailyNeeded: remaining,
                                  progress: progress, isAchieved: false, isOverdue: true,
                                  message: "截止日期已过，还差 \(Money.symbol(remaining))。把期限往后顺延或先补一笔，别让目标烂尾。")
            }
        }
        let safeDays = max(1, daysLeft)
        let months = deadlineValid ? max(1, Int(ceil(Double(safeDays) / 30.0))) : 12
        let monthly = Money.round2(remaining / Double(months))
        let weekly = Money.round2(remaining / max(1.0, Double(safeDays) / 7.0))
        let daily = Money.round2(remaining / Double(safeDays))
        let prefix = deadlineValid ? "" : "还没设截止日期，先按 12 个月帮你拆："
        let message = "\(prefix)每月存 \(Money.symbol(monthly))，或每周 \(Money.symbol(weekly)) / 每天 \(Money.symbol(daily))，即可在 \(months) 个月内攒到 \(Money.symbol(t))。"
        return GoalPlanV6(target: t, saved: s, remaining: remaining, daysLeft: safeDays, monthsLeft: months,
                          monthlyNeeded: monthly, weeklyNeeded: weekly, dailyNeeded: daily,
                          progress: progress, isAchieved: false, isOverdue: false, message: message)
    }

    // MARK: 周报 / 月报

    static func weeklyReport(data: LedgerData, now: Date = Date()) -> CoachReportV6 {
        var cal = DateKey.calendar
        cal.firstWeekday = 2
        let interval = cal.dateInterval(of: .weekOfYear, for: now)
        let start = DateKey.key(from: interval?.start ?? now)
        let end = DateKey.key(from: interval?.end.addingTimeInterval(-1) ?? now)
        return report(title: "本周财务教练报告", periodKey: start, startKey: start, endKey: end,
                      txs: data.transactions, categories: data.categories, budget: 0, isMonthly: false, now: now)
    }

    static func monthlyReport(data: LedgerData, now: Date = Date()) -> CoachReportV6 {
        let ym = DateKey.currentYM(now: now)
        let start = "\(ym)-01"
        let end = "\(ym)-\(String(format: "%02d", DateKey.daysInMonth(ym)))"
        return report(title: "本月财务教练报告", periodKey: ym, startKey: start, endKey: end,
                      txs: data.transactions, categories: data.categories, budget: data.settings.totalBudget, isMonthly: true, now: now)
    }

    private static func report(title: String, periodKey: String, startKey: String, endKey: String, txs: [Tx],
                               categories: [LedgerCategory], budget: Double, isMonthly: Bool, now: Date) -> CoachReportV6 {
        let scoped = txs.filter { $0.date >= startKey && $0.date <= endKey && $0.goalId == nil }
        let income = Money.round2(scoped.filter { $0.type == .income }.reduce(0) { $0 + $1.amount })
        let expense = Money.round2(scoped.filter { $0.type == .expense }.reduce(0) { $0 + $1.amount })
        let net = Money.round2(income - expense)
        let rate = income > 0.005 ? net / income : 0
        var byCat: [String: Double] = [:]
        for t in scoped where t.type == .expense { byCat[t.categoryId ?? "other", default: 0] += t.amount }
        let top = byCat.max { $0.value < $1.value }
        let topName: String
        if let top {
            topName = categories.first(where: { $0.id == top.key })?.name ?? "未分类"
        } else {
            topName = "暂无支出"
        }
        let topAmount = Money.round2(top?.value ?? 0)
        var score = 60
        if rate >= 0.20 { score += 20 } else if rate >= 0 { score += 10 } else if income > 0 { score -= 10 }
        let over = budget > 0 && expense > budget
        if budget > 0 { score += over ? -10 : 10 }
        if scoped.count >= 3 { score += 10 }
        score = max(0, min(100, score))

        var tips: [String] = []
        if scoped.isEmpty {
            tips.append(isMonthly ? "本月还没有流水，先记下第一笔，教练才能给你画像。" : "本周还没有流水，先记下第一笔，周报才会更准。")
        } else {
            if budget > 0 {
                let used = expense / budget
                if used > 1 { tips.append("已经超出预算 \(Money.symbol(expense - budget))。先从最大支出「\(topName)」里砍掉 10%–20%，最容易见效。") }
                else if used > 0.85 { tips.append("预算已用 \(Int((used * 100).rounded()))%，后面每笔先看一眼剩余额度，优先保必要开支。") }
                else { tips.append("预算使用 \(Int((used * 100).rounded()))%，节奏健康，继续保持。") }
            }
            if income > 0 && rate < 0.1 {
                tips.append("结余率只有 \(Int(max(0, rate * 100).rounded()))%。试试发薪日先转走 \(Money.symbol(Money.round2(income * 0.15))) 到存钱罐。")
            } else if income > 0 && rate >= 0.2 {
                tips.append("结余率 \(Int((rate * 100).rounded()))% 很漂亮，可以把结余的 30% 放进长期目标。")
            }
            if topAmount > 0 {
                tips.append("最大支出是「\(topName)」\(Money.symbol(topAmount))，占总支出的 \(Int(min(100, topAmount / max(0.01, expense) * 100).rounded()))%。")
            }
            if let maxTx = scoped.filter({ $0.type == .expense }).max(by: { $0.amount < $1.amount }), maxTx.amount >= 500 {
                tips.append("有一笔大额支出 \(Money.symbol(maxTx.amount))（\(maxTx.note.isEmpty ? "无备注" : maxTx.note)），复盘一下是否值得重复。")
            }
        }
        let share = "📘 Ledger \(title)\n\(startKey) ~ \(endKey)\n收入 \(Money.symbol(income)) · 支出 \(Money.symbol(expense)) · 结余 \(Money.symbol(net))\n最大支出：\(topName) \(Money.symbol(topAmount))\n教练评分：\(score) 分\n\(tips.prefix(2).joined(separator: "\n"))"
        return CoachReportV6(title: title, periodKey: periodKey, startKey: startKey, endKey: endKey,
                             income: income, expense: expense, net: net, savingsRate: rate,
                             txCount: scoped.count, topCategoryName: topName, topCategoryAmount: topAmount,
                             budget: budget, overBudget: over, score: score, tips: tips, shareText: share)
    }

    // MARK: 习惯打卡

    static func reviewCheckinKey(now: Date = Date()) -> String {
        var cal = DateKey.calendar
        cal.firstWeekday = 2
        let start = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        return "review-\(DateKey.key(from: start))"
    }

    static func habits(data: LedgerData, now: Date = Date(), checkins: Set<String> = []) -> [CoachHabitV6] {
        let cal = DateKey.calendar
        var recordedDays = Set(data.transactions.map(\.date))
        let todayKey = DateKey.key(from: now)
        var recordStreak = 0
        var cursor = cal.startOfDay(for: now)
        if !recordedDays.contains(todayKey) { cursor = cal.date(byAdding: .day, value: -1, to: cursor) ?? cursor }
        while recordedDays.contains(DateKey.key(from: cursor)) && recordStreak < 999 {
            recordStreak += 1
            cursor = cal.date(byAdding: .day, value: -1, to: cursor) ?? cursor
        }
        let ym = DateKey.currentYM(now: now)
        let spent = LedgerMath.monthStats(ym, txs: data.transactions).expense
        let budget = data.settings.totalBudget
        let budgetOnTrack = budget > 0 && spent <= budget
        let ymStr = DateKey.currentYM(now: now)
        let report = monthlyReport(data: data, now: now)
        let reviewKey = reviewCheckinKey(now: now)
        let reviewDone = checkins.contains(reviewKey)
        return [
            CoachHabitV6(id: "record", title: "连续记账", emoji: "✍️",
                         detail: recordStreak > 0 ? "已连续 \(recordStreak) 天，今天也记一笔保持手感" : "今天还没记账，30 秒记一笔就能点亮",
                         done: recordedDays.contains(todayKey), streak: recordStreak, manual: false),
            CoachHabitV6(id: "budget", title: "守住本月预算", emoji: "🛡️",
                         detail: budget > 0 ? "已花 \(Money.symbol(spent)) / 预算 \(Money.symbol(budget))" : "先设一个月度总预算",
                         done: budgetOnTrack, streak: budgetOnTrack ? 1 : 0, manual: false),
            CoachHabitV6(id: "review", title: "本周复盘打卡", emoji: "🔍",
                         detail: reviewDone ? "本周已复盘：结余 \(Money.symbol(report.net))，评分 \(report.score)" : "看完周报后点一下打卡，养成每周复盘习惯",
                         done: reviewDone, streak: reviewDone ? 1 : 0, manual: true),
            CoachHabitV6(id: "regular", title: "记账频率", emoji: "📅",
                         detail: "本月已记 \(report.txCount) 笔，目标 12 笔以上",
                         done: report.txCount >= 12, streak: min(30, report.txCount), manual: false)
        ]
    }

    // MARK: 场景化问答

    static func answer(_ question: String, data: LedgerData, now: Date = Date()) -> String {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return "可以问我：这个月还能花多少、哪类超支最多、怎么存钱、本周周报怎么样。" }
        if q.contains("还能花") || q.contains("还能用") || q.contains("放心花") || q.contains("剩多少") || q.contains("可以花多少") {
            let budget = data.settings.totalBudget
            let ym = DateKey.currentYM(now: now)
            let stats = LedgerMath.monthStats(ym, txs: data.transactions)
            guard budget > 0 else { return "还没有设置本月预算。本月已花 \(Money.symbol(stats.expense))，先到预算 5.0 设一个总预算吧。" }
            let events = CashflowEngine.events(recurring: data.recurring, installments: [], now: now, days: 30)
            let upcoming = CashflowEngine.upcomingTotal(events, ym: ym)
            let safe = CashflowEngine.safeToSpend(budget: budget, spent: stats.expense, upcoming: upcoming, now: now)
            if safe.available < 0 {
                return "本月预算 \(Money.symbol(budget))，已花 \(Money.symbol(stats.expense))，还要预留固定账单 \(Money.symbol(upcoming))，目前超出 \(Money.symbol(-safe.available))。建议先暂停非必要消费。"
            }
            return "本月预算 \(Money.symbol(budget))，已花 \(Money.symbol(stats.expense))，预留固定账单 \(Money.symbol(upcoming)) 后，今天起还能放心花 \(Money.symbol(safe.available))，日均约 \(Money.symbol(safe.perDay))（剩 \(safe.daysLeft) 天）。"
        }
        if q.contains("超支") || q.contains("哪类超") || q.contains("花最多") || q.contains("最大支出") || q.contains("花钱最多") {
            let ym = DateKey.currentYM(now: now)
            let expenses = data.categories.filter { $0.type == .expense }
            var spent: [String: Double] = [:]
            for t in data.transactions where t.type == .expense && t.ym == ym && t.goalId == nil {
                spent[t.categoryId ?? "other", default: 0] += t.amount
            }
            let overs = expenses.compactMap { cat -> (LedgerCategory, Double, Double)? in
                guard cat.budget > 0, let s = spent[cat.id], s > cat.budget else { return nil }
                return (cat, s, s - cat.budget)
            }.sorted { $0.2 > $1.2 }
            if let first = overs.first {
                let rest = overs.dropFirst().prefix(2).map { "\($0.0.name)超 \(Money.symbol($0.2))" }.joined(separator: "、")
                return "本月超支最多的是「\(first.0.name)」：已花 \(Money.symbol(first.1))，预算 \(Money.symbol(first.0.budget))，超支 \(Money.symbol(first.2))。" + (rest.isEmpty ? "" : "另外还有：\(rest)。") + " 可以从结余分类调拨，或后面几天优先压缩它。"
            }
            if let top = spent.max(by: { $0.value < $1.value }) {
                let name = data.categoryName(top.key)
                let cat = expenses.first(where: { $0.id == top.key })
                let budgetText = (cat?.budget ?? 0) > 0 ? "，预算 \(Money.symbol(cat?.budget ?? 0)) 还没超" : ""
                return "目前没有分类超支。本月花得最多的是「\(name)」\(Money.symbol(top.value))\(budgetText)。"
            }
            return "本月还没有支出记录，暂时没有超支分类。"
        }
        if q.contains("周报") || q.contains("本周") || q.contains("这周") {
            let r = weeklyReport(data: data, now: now)
            return "\(r.title)：收入 \(Money.symbol(r.income))，支出 \(Money.symbol(r.expense))，结余 \(Money.symbol(r.net))，评分 \(r.score) 分。\(r.tips.first ?? "")"
        }
        if q.contains("月报") || q.contains("本月") || q.contains("这个月") {
            let r = monthlyReport(data: data, now: now)
            return "\(r.title)：收入 \(Money.symbol(r.income))，支出 \(Money.symbol(r.expense))，结余 \(Money.symbol(r.net))，最大支出「\(r.topCategoryName)」\(Money.symbol(r.topCategoryAmount))。\(r.tips.first ?? "")"
        }
        if q.contains("怎么存") || q.contains("存钱") || q.contains("攒钱") || q.contains("储蓄") {
            let r = monthlyReport(data: data, now: now)
            let base = r.income > 0 ? r.income : max(0, data.settings.totalBudget)
            let monthlySave = Money.round2(max(base * 0.15, max(0, r.net) * 0.6))
            if base <= 0 { return "先记下本月收入，教练就能按 15%–20% 帮你拆出每月存钱额度。" }
            return "按你的收入 \(Money.symbol(r.income)) 和本月结余 \(Money.symbol(r.net))，建议每月先存 \(Money.symbol(monthlySave))，发薪日自动转入存钱罐；坚持 12 个月约可攒 \(Money.symbol(monthlySave * 12))。"
        }
        return AIFinanceButlerV5.answer(question: q, data: data, now: now)
    }

    static func quickQuestions() -> [String] {
        ["这个月还能花多少", "哪类超支最多", "怎么存钱", "本周周报怎么样", "这个月月报"]
    }
}