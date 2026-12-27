import XCTest
@testable import XiaoManLedger

// MARK: - v3.7 单测：订阅 2.0 / 债务规划 / 家庭榜单月报 / 自然语言查账 / 行情与多币种 / 汇率历史

@MainActor
final class InsightsV37Tests: XCTestCase {

    private func day(_ s: String) -> Date { DateKey.date(from: s) }

    private func tx(_ id: String, _ type: TxType, _ amount: Double, _ date: String, note: String = "视频会员",
                    category: String = "fun", account: String = "wx") -> Tx {
        Tx(id: id, type: type, amount: amount, categoryId: category, accountId: account, toAccountId: nil,
           date: date, note: note, goalId: nil, recurringId: nil, createdAt: day(date))
    }

    func testSubscriptionHistoryAndAnnualBill() {
        let now = day("2026-12-27")
        let txs = [tx("s1", .expense, 25, "2026-11-01"), tx("s2", .expense, 28, "2026-12-01")]
        let histories = SubscriptionIntelligence.histories(txs: txs, now: now)
        XCTAssertEqual(histories.count, 1)
        XCTAssertEqual(histories.first?.latestAmount, 28)
        XCTAssertEqual(histories.first?.changeAmount, 3)
        XCTAssertTrue(histories.first?.isPriceUp ?? false)

        let item = SubscriptionItem(id: "r1", name: "视频会员", amount: 28, day: 1, icon: "🎬", categoryName: "娱乐", accountName: "微信钱包")
        let bill = SubscriptionIntelligence.annualBill(year: 2026, subscriptions: [item], txs: txs, now: now)
        XCTAssertEqual(bill.paidTotal, 53)
        XCTAssertEqual(bill.projectedTotal, 0)
        let next = SubscriptionIntelligence.annualBill(year: 2027, subscriptions: [item], txs: txs, now: now)
        XCTAssertEqual(next.projectedTotal, 28 * 12)
        XCTAssertEqual(SubscriptionIntelligence.nextChargeDate(day: 31, now: now), "2026-12-31")
        XCTAssertEqual(SubscriptionIntelligence.nextChargeDate(day: 31, now: day("2027-01-05")), "2027-01-31")
        XCTAssertEqual(SubscriptionIntelligence.split(item, people: 3).perPerson, 9.33)
    }

    func testDebtSnowballAvalancheAndDueDates() {
        let now = day("2026-12-27")
        let debts = [
            DebtPlanInput(id: "a", name: "信用卡", balance: 1000, aprPercent: 0, minimumPayment: 100),
            DebtPlanInput(id: "b", name: "朋友", balance: 500, aprPercent: 0, minimumPayment: 50)
        ]
        let snow = DebtPlanner.plan(debts: debts, monthlyBudget: 200, strategy: .snowball)
        XCTAssertTrue(snow.feasible)
        XCTAssertEqual(snow.months, 8)
        XCTAssertEqual(snow.order.first?.id, "b")
        XCTAssertEqual(snow.order.first?.payoffMonth, 5)
        XCTAssertFalse(DebtPlanner.plan(debts: debts, monthlyBudget: 100, strategy: .snowball).feasible)

        let avalanche = DebtPlanner.plan(debts: [
            DebtPlanInput(id: "lo", name: "低息", balance: 1000, aprPercent: 6, minimumPayment: 100),
            DebtPlanInput(id: "hi", name: "高息", balance: 1000, aprPercent: 24, minimumPayment: 100)
        ], monthlyBudget: 300, strategy: .avalanche)
        XCTAssertEqual(avalanche.order.first?.id, "hi")
        XCTAssertGreaterThan(avalanche.totalInterest, 0)
        XCTAssertLessThan(avalanche.order.first!.payoffMonth, avalanche.order.last!.payoffMonth)

        let due = Debt(id: "d1", counterparty: "小王", direction: .borrow, amount: 200, paid: 0,
                       dateKey: "2026-12-01", note: "", createdAt: now, dueDateKey: "2026-12-30")
        XCTAssertEqual(DebtEngine.daysUntilDue(due, now: now), 3)
        XCTAssertFalse(DebtEngine.isOverdue(due, now: now))
        XCTAssertEqual(DebtEngine.dueSoon([due], within: 7, now: now).count, 1)
    }

    func testFamilyLeaderboardAndMonthlyReport() {
        let now = day("2026-12-27")
        var state = FamilyLedgerState()
        let added = FamilyEngine.addMember(state, name: "妈妈", role: .adult, emoji: "👩", colorHex: "#FFB27D", now: now)
        state = added.state
        let owner = state.members.first(where: { $0.role == .owner })!
        let mom = added.member!
        let s = FamilyEngine.addSettlement(state, from: owner.id, to: mom.id, amount: 120, note: "火锅", dateKey: "2026-12-27", now: now)
        state = s.state
        let board = FamilyEngine.leaderboard(state)
        XCTAssertEqual(board.first?.memberId, mom.id)
        XCTAssertEqual(board.first?.paidTotal, 120)
        XCTAssertEqual(board.first(where: { $0.memberId == owner.id })?.shareTotal, 120)
        let report = FamilyEngine.monthlyReport(state, ym: "2026-12")
        XCTAssertEqual(report.totalAmount, 120)
        XCTAssertEqual(report.perPerson, 60)
        XCTAssertTrue(report.summary.contains("妈妈"))
    }

    func testNaturalLanguageQueries() {
        let now = day("2026-12-27")
        var data = Defaults.sampleState(now: now)
        data.settings.totalBudget = 3000
        let parsed = NaturalQueryEngine.parse("上个月餐饮花了多少", categories: data.categories, now: now)
        XCTAssertEqual(parsed.scope, .lastMonth)
        if case .categoryTotal(_, let cid, _) = parsed.kind {
            XCTAssertEqual(cid, "food")
        } else {
            XCTFail("应该命中餐饮分类")
        }
        let month = NaturalQueryEngine.answer("本月支出多少", data: data, now: now)
        XCTAssertEqual(month.amount, LedgerMath.monthStats("2026-12", txs: data.transactions).expense)
        XCTAssertNotNil(NaturalQueryEngine.answer("本月花得最多的分类", data: data, now: now).amount)
        let budget = NaturalQueryEngine.answer("这个月预算还剩多少", data: data, now: now)
        XCTAssertEqual(budget.amount, Money.round2(3000 - (month.amount ?? 0)))
        XCTAssertTrue(NaturalQueryEngine.answer("搜索 瑞幸", data: data, now: now).text.contains("瑞幸"))
        XCTAssertNotNil(NaturalQueryEngine.answer("我的净资产是多少", data: data, now: now).amount)
        XCTAssertEqual(NaturalQueryEngine.answer("", data: data, now: now).suggestions.count, NaturalQueryEngine.sampleQueries.count)
    }

    func testQuoteImportMultiCurrencyAndFXHistory() {
        let now = day("2026-12-27")
        let holding = InvestmentHolding(id: "q1", name: "测试基金", code: "000001", kind: .fund,
                                        shares: 10, costPrice: 1, currentPrice: 1, note: "", updatedAt: now)
        let res = QuoteCenterEngine.apply("000001=1.23\nBAD=9", to: [holding], now: now)
        XCTAssertEqual(res.updatedCount, 1)
        XCTAssertEqual(res.holdings.first?.currentPrice, 1.23)
        XCTAssertEqual(res.skipped, ["BAD"])
        XCTAssertEqual(QuoteCenterEngine.parse("aapl=189.5; 000001，1.2345").count, 2)

        let usd = InvestmentHolding(id: "u1", name: "美股", code: "AAPL", kind: .stock,
                                    shares: 10, costPrice: 4, currentPrice: 5, note: "", updatedAt: now, currency: "USD")
        XCTAssertEqual(InvestmentEngine.marketValue(usd, now: now), 356, accuracy: 0.001)
        XCTAssertEqual(InvestmentEngine.cost(usd), 284.8, accuracy: 0.001)
        XCTAssertEqual(InvestmentEngine.profit(usd, now: now), 71.2, accuracy: 0.001)

        var snaps: [FXRateSnapshot] = []
        snaps = FXHistoryEngine.record(code: "USD", rate: 7.2, dateKey: "2026-12-01", into: snaps)
        snaps = FXHistoryEngine.record(code: "USD", rate: 7.1, dateKey: "2026-12-02", into: snaps)
        snaps = FXHistoryEngine.record(code: "USD", rate: 7.0, dateKey: "2026-12-02", into: snaps)
        XCTAssertEqual(FXHistoryEngine.series(code: "USD", in: snaps).count, 2)
        XCTAssertEqual(FXHistoryEngine.change(code: "USD", in: snaps, current: 7.0)?.delta ?? 0, -0.2, accuracy: 0.0001)
    }
}
