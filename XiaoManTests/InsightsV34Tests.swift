import XCTest
@testable import XiaoManLedger

// MARK: - v3.4 单测：现金流日历 / 订阅自动发现 / 预算 2.0 / 账本合并 / 商户规则与 PDF 账单解析

@MainActor
final class InsightsV34Tests: XCTestCase {

    private func day(_ s: String) -> Date { DateKey.date(from: s) }

    private func tx(_ id: String, _ amount: Double, _ date: String, cat: String = "food", note: String = "", type: TxType = .expense) -> Tx {
        Tx(id: id, type: type, amount: amount, categoryId: cat, accountId: "wx", toAccountId: nil,
           date: date, note: note, goalId: nil, recurringId: nil, createdAt: day(date))
    }

    // MARK: 现金流

    func testCashflowOccurrencesClampMonthEnd() {
        let dates = CashflowEngine.occurrences(day: 31, from: day("2026-01-15"), days: 46)
        XCTAssertTrue(dates.contains("2026-01-31"))
        XCTAssertTrue(dates.contains("2026-02-28")) // 2026 非闰年
    }

    func testCashflowEventsAndSafeToSpend() {
        let now = day("2026-12-01")
        let rule = RecurringRule(id: "rent", type: .expense, amount: 800, categoryId: "home", accountId: "bank",
                                 day: 5, note: "房租", enabled: true, sinceYM: "2026-12", createdAt: now)
        let plan = InstallmentPlan(id: "ip1", name: "平板分期", total: 1200, months: 12, paidMonths: 0,
                                   startYM: "2026-12", accountId: "card", categoryId: "digital", icon: "💳", createdAt: now)
        let events = CashflowEngine.events(recurring: [rule], installments: [plan], now: now, days: 30)
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(events.first?.date, "2026-12-05")
        XCTAssertEqual(events.last?.date, "2026-12-10")
        XCTAssertEqual(CashflowEngine.upcomingTotal(events, ym: "2026-12"), 900)
        XCTAssertEqual(CashflowEngine.groupedByDate(events).count, 2)

        let safe = CashflowEngine.safeToSpend(budget: 2000, spent: 500, upcoming: 350, now: now)
        XCTAssertEqual(safe.available, 1150)
        XCTAssertEqual(safe.daysLeft, 31)
        XCTAssertEqual(safe.perDay, 37.1, accuracy: 0.01)
        XCTAssertFalse(safe.isOver)

        let over = CashflowEngine.safeToSpend(budget: 500, spent: 600, upcoming: 0, now: now)
        XCTAssertTrue(over.isOver)
        XCTAssertEqual(over.perDay, 0)
        XCTAssertEqual(over.available, -100)
    }

    // MARK: 订阅自动发现

    func testSubscriptionDetectAndHealth() {
        let txs = ["2026-10-15", "2026-11-15", "2026-12-15"].map { tx("s-\($0)", 25, $0, cat: "fun", note: "爱奇艺会员") }
        let cats = [LedgerCategory(id: "fun", name: "娱乐", icon: "🎮", colorHex: "#FF7EB6", type: .expense, budget: 200)]
        let found = SubscriptionDetector.detect(txs: txs, categories: cats, existing: [], now: day("2026-12-27"))
        XCTAssertEqual(found.count, 1)
        XCTAssertEqual(found.first?.title, "爱奇艺会员")
        XCTAssertEqual(found.first?.occurrences, 3)
        XCTAssertEqual(found.first?.day, 15)
        XCTAssertEqual(found.first?.amount, 25)
        XCTAssertEqual(found.first?.alreadyTracked, false)

        let rule = RecurringRule(id: "r1", type: .expense, amount: 25, categoryId: "fun", accountId: "wx",
                                 day: 15, note: "爱奇艺会员", enabled: true, sinceYM: "2026-10", createdAt: day("2026-10-15"))
        XCTAssertEqual(SubscriptionDetector.detect(txs: txs, categories: cats, existing: [rule], now: day("2026-12-27")).first?.alreadyTracked, true)
        XCTAssertEqual(SubscriptionDetector.normalize("爱奇艺 会员！VIP-25"), "爱奇艺会员vip")
        XCTAssertEqual(SubscriptionDetector.healthScore(items: [], monthlyIncome: 3000), 96)
        XCTAssertEqual(SubscriptionDetector.healthScore(items: [], monthlyIncome: 0), 100)
        XCTAssertEqual(SubscriptionDetector.healthLabel(score: 96), SubscriptionDetector.healthLabel(score: 96))
    }

    // MARK: 预算 2.0

    func testEnvelopeBudgetAndRollover() {
        let alloc = EnvelopeBudgetEngine.allocate(income: 5000)
        XCTAssertEqual(alloc.needs, 2500)
        XCTAssertEqual(alloc.wants, 1500)
        XCTAssertEqual(alloc.savings, 1000)
        XCTAssertEqual(EnvelopeBudgetEngine.allocate(income: 0).savings, 0)

        let cats = [
            LedgerCategory(id: "food", name: "餐饮", icon: "🍜", colorHex: "#FF9F0A", type: .expense, budget: 1000),
            LedgerCategory(id: "play", name: "娱乐", icon: "🎮", colorHex: "#FF7EB6", type: .expense, budget: 300),
            LedgerCategory(id: "big", name: "大额", icon: "💎", colorHex: "#B69CFF", type: .expense, budget: 500)
        ]
        let txs = [
            tx("e1", 300, "2026-12-10", cat: "food", note: "饭"),
            tx("e2", 500, "2026-12-11", cat: "play", note: "游戏"),
            tx("e3", 600, "2026-12-12", cat: "big", note: "大件")
        ]
        let envs = EnvelopeBudgetEngine.envelopes(categories: cats, carry: ["food": 100], txs: txs, ym: "2026-12")
        XCTAssertEqual(envs.count, 3)
        XCTAssertEqual(envs[0].available, 800)
        XCTAssertTrue(envs[1].isOver)
        XCTAssertEqual(envs[1].overspend, 200)
        XCTAssertEqual(EnvelopeBudgetEngine.totalBudget(envelopes: envs), 1800)
        XCTAssertEqual(EnvelopeBudgetEngine.totalAvailable(envelopes: envs), 500)

        let hints = EnvelopeBudgetEngine.rebalanceHints(envelopes: envs)
        XCTAssertFalse(hints.isEmpty)
        XCTAssertTrue(hints[0].contains("娱乐"))
        XCTAssertTrue(hints[0].contains("餐饮"))

        let carry = EnvelopeBudgetEngine.rolloverCarry(categories: cats, previousCarry: [:], txs: txs, prevYM: "2026-12")
        XCTAssertEqual(carry["food"], 700)
        XCTAssertNil(carry["play"]) // 超支不滚存
        XCTAssertEqual(EnvelopeBudgetEngine.bucket(for: "房租"), "need")
        XCTAssertEqual(EnvelopeBudgetEngine.bucket(for: "奶茶"), "want")
    }

    // MARK: 账本合并

    func testLedgerMergeAddConflict() {
        let local = LedgerData(transactions: [tx("a", 10, "2026-12-01", note: "local")], accounts: [], categories: [])
        let incoming = LedgerData(transactions: [
            tx("a", 10, "2026-12-01", note: "local"),
            tx("b", 20, "2026-12-02", note: "remote")
        ], accounts: [], categories: [])
        let merged = LedgerMergeEngine.merge(local: local, incoming: incoming)
        XCTAssertEqual(merged.report.added, 1)
        XCTAssertEqual(merged.report.unchanged, 1)
        XCTAssertEqual(merged.data.transactions.count, 2)

        var newer = tx("a", 12, "2026-12-01", note: "updated")
        newer.createdAt = DateKey.addDays(1, to: day("2026-12-01"))
        let conflict = LedgerMergeEngine.merge(local: local, incoming: LedgerData(transactions: [newer], accounts: [], categories: []))
        XCTAssertEqual(conflict.report.updated, 1)
        XCTAssertEqual(conflict.report.conflicts, 1)
        XCTAssertEqual(conflict.data.transactions.first?.amount, 12)

        XCTAssertTrue(LedgerMergeEngine.isIdentical(local, local))
        let raw = try? BackupCodec.encodeJSON(local)
        XCTAssertNotNil(raw)
        if let raw {
            XCTAssertEqual(try? LedgerMergeEngine.decodeIncoming(raw).transactions.count, 1)
        }
    }

    // MARK: 商户规则与账单解析

    func testMerchantRulesLearnAndMatch() {
        let learned = MerchantRuleBook.learn([], note: "瑞幸咖啡 2026-12-27", categoryId: "drink")
        XCTAssertEqual(learned.first?.keyword, "瑞幸咖啡")
        XCTAssertEqual(MerchantRuleBook.match(learned, note: "瑞幸咖啡 订单"), "drink")
        XCTAssertNil(MerchantRuleBook.match(learned, note: "星巴克"))

        let updated = MerchantRuleBook.learn(learned, note: "瑞幸咖啡 12-28", categoryId: "coffee")
        XCTAssertEqual(updated.count, 1)
        XCTAssertEqual(updated.first?.categoryId, "coffee")
        XCTAssertEqual(updated.first?.hitCount, 2)
        XCTAssertEqual(MerchantRuleBook.decode(MerchantRuleBook.encode(updated)), updated)
    }

    func testReceiptDetailsAndBankStatement() {
        let d = ReceiptDetailsParser.parse(lines: ["星巴克咖啡", "2026-12-20 14:32", "美式 28.00", "实付 ¥28.00", "税额 ¥1.60"], fallbackDate: "2026-12-27")
        XCTAssertEqual(d.merchant, "星巴克咖啡")
        XCTAssertEqual(d.dateKey, "2026-12-20")
        XCTAssertEqual(d.time, "14:32")
        XCTAssertEqual(d.tax, 1.6)
        XCTAssertEqual(d.total, 28)

        let bank = BankStatementParser.parse(text: "交易日期 摘要 金额\n2026-12-05 超市消费 -123.45\n2026-12-08 工资收入 +3,000.00\n合计 2876.55")
        XCTAssertEqual(bank.count, 2)
        XCTAssertEqual(bank[0].type, .expense)
        XCTAssertEqual(bank[0].amount, 123.45)
        XCTAssertEqual(bank[0].dateKey, "2026-12-05")
        XCTAssertEqual(bank[1].type, .income)
        XCTAssertEqual(bank[1].amount, 3000)
        XCTAssertEqual(bank[1].dateKey, "2026-12-08")
        XCTAssertTrue(BankStatementParser.parse(text: "没有日期和金额的一行文字").isEmpty)
    }
}
