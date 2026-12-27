import AppIntents
import SwiftUI
import UIKit

// MARK: - v6.0 系统生态 4.0：本周支出 / 今天还能放心花 / 直达 v6 新中心（独立 AppIntent，不占用 10 个 AppShortcut 名额）

struct WeeklySpentIntent: AppIntent {
    static var title: LocalizedStringResource = "本周花了多少"
    static var description: IntentDescription = IntentDescription("查询 Ledger 本周一至今天的支出合计与笔数，不修改任何数据。")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let reply: String = await MainActor.run {
            let repository = JSONFileLedgerRepository()
            let store = LedgerStore(repository: repository)
            let w = SystemEcoV6.weeklySpent(txs: store.data.transactions)
            if w.count == 0 { return "本周还没有记支出，点开 Ledger 记一笔吧" }
            return "本周（\(w.weekStartKey) 至 \(w.weekEndKey)）已记 \(w.count) 笔支出，共 \(Money.symbol(w.total))"
        }
        return .result(dialog: IntentDialog(stringLiteral: reply))
    }
}

struct CanSpendTodayIntent: AppIntent {
    static var title: LocalizedStringResource = "今天还能放心花多少"
    static var description: IntentDescription = IntentDescription("按本月预算、已花金额和剩余固定账单，计算今天起每天可以放心花多少。")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let reply: String = await MainActor.run {
            let repository = JSONFileLedgerRepository()
            let store = LedgerStore(repository: repository)
            let budget = store.settings.totalBudget
            guard budget > 0 else { return "还没有设置本月预算，点开 Ledger 到预算 5.0 设一个吧" }
            let ym = DateKey.currentYM()
            let stats = LedgerMath.monthStats(ym, txs: store.data.transactions)
            let events = CashflowEngine.events(recurring: store.data.recurring, installments: store.installments, now: Date(), days: 30)
            let upcoming = CashflowEngine.upcomingTotal(events, ym: ym)
            let safe = CashflowEngine.safeToSpend(budget: budget, spent: stats.expense, upcoming: upcoming, now: Date())
            if safe.available < 0 {
                return "本月预算 \(Money.symbol(budget))，已花 \(Money.symbol(stats.expense))，预留固定账单后已超 \(Money.symbol(-safe.available))，今天先别花啦"
            }
            return "本月已花 \(Money.symbol(stats.expense))，预留固定账单 \(Money.symbol(upcoming)) 后还能花 \(Money.symbol(safe.available))，今天起日均 \(Money.symbol(safe.perDay))，剩 \(safe.daysLeft) 天"
        }
        return .result(dialog: IntentDialog(stringLiteral: reply))
    }
}

private enum V6DeepLinkIntent {
    static func open(_ host: String) async {
        await MainActor.run {
            if let url = URL(string: "\(LedgerShared.deepLinkScheme)://\(host)") {
                UIApplication.shared.open(url)
            }
        }
    }
}

struct OpenReceiptV6Intent: AppIntent {
    static var title: LocalizedStringResource = "打开智能收单 4.0"
    static var description: IntentDescription = IntentDescription("打开 Ledger 的小票 / 电子发票解析与多商品拆行页面。")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await V6DeepLinkIntent.open("receipt")
        return .result(dialog: "智能收单 4.0 已打开 🧾")
    }
}

struct OpenBudgetV6Intent: AppIntent {
    static var title: LocalizedStringResource = "打开预算 5.0"
    static var description: IntentDescription = IntentDescription("打开 Ledger 的零基预算、周预算与 90 天现金流日历。")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await V6DeepLinkIntent.open("budget5")
        return .result(dialog: "预算 5.0 与现金流日历已打开 📅")
    }
}

struct OpenCoachV6Intent: AppIntent {
    static var title: LocalizedStringResource = "打开财务教练 5.0"
    static var description: IntentDescription = IntentDescription("打开 Ledger 的财务教练：目标拆解、习惯打卡、周报月报与问答。")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await V6DeepLinkIntent.open("coach5")
        return .result(dialog: "财务教练 5.0 已打开 🧑‍🏫")
    }
}