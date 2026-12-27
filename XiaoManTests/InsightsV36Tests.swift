import XCTest
@testable import XiaoManLedger

// MARK: - v3.6 单测：投资交易 / 信用卡 / 净资产 / 自动规则 / 家庭 2.0 / CSV 搬家 / 预算 3.0 / 鱼干商店 / 同步信封 v2

@MainActor
final class InsightsV36Tests: XCTestCase {

    private func day(_ s: String) -> Date { DateKey.date(from: s) }

    private func fund(_ updated: Date = DateKey.date(from: "2026-12-27")) -> InvestmentHolding {
        InvestmentHolding(id: "inv-fund", name: "沪深300指数基金", code: "510300", kind: .fund,
                          shares: 1000, costPrice: 1.0, currentPrice: 1.25, updatedAt: updated)
    }

    private func tx(_ id: String, _ type: TxType, _ amount: Double, _ date: String, note: String = "",
                    category: String = "food", account: String = "wx") -> Tx {
        Tx(id: id, type: type, amount: amount, categoryId: category, accountId: account, toAccountId: nil,
           date: date, note: note, goalId: nil, recurringId: nil, createdAt: day(date))
    }

    // MARK: 资产与负债 2.0

    func testPortfolioCreditAndNetWorth() {
        let now = day("2026-12-27")
        let f = fund(now)
        let buy = InvestmentTrade(id: "trd-1", holdingId: "inv-fund", kind: .buy, shares: 1000, price: 1.0, fee: 1, date: "2026-11-01", createdAt: now)
        let sell = InvestmentTrade(id: "trd-2", holdingId: "inv-fund", kind: .sell, shares: 500, price: 1.3, fee: 2, date: "2026-12-01", createdAt: now)
        let div = InvestmentTrade(id: "trd-3", holdingId: "inv-fund", kind: .dividend, amount: 20, date: "2026-12-10", createdAt: now)
        XCTAssertNil(PortfolioEngine.validate(buy))
        XCTAssertNotNil(PortfolioEngine.validate(InvestmentTrade(holdingId: "inv-fund", kind: .sell, shares: 0, price: 1, date: "2026-12-01")))
        let summary = PortfolioEngine.summary(trades: [buy, sell, div], holdings: [f], now: now)
        XCTAssertEqual(summary.tradeCount, 3)
        XCTAssertEqual(summary.realizedGross, 150)
        XCTAssertEqual(summary.dividends, 20)
        XCTAssertEqual(summary.fees, 3)
        XCTAssertEqual(summary.realizedNet, 167)
        XCTAssertEqual(summary.unrealized, 250)
        XCTAssertEqual(summary.totalProfit, 417)
        XCTAssertEqual(summary.totalReturnRate, 0.417, accuracy: 0.0001)
        XCTAssertEqual(PortfolioEngine.merge(local: [buy, sell], incoming: [sell, div]).count, 3)
        XCTAssertEqual(PortfolioFileCodec.decode(PortfolioFileCodec.encode([buy, sell, div])).count, 3)

        let credit = LedgerAccount(id: "cc-1", name: "测试信用卡", type: .credit, icon: "💳", colorHex: "#5AB8FF", initial: 0, creditLimit: 10000)
        let cardTx = tx("cc-tx", .expense, 800, "2026-12-20", note: "刷卡", account: "cc-1")
        let status = CreditCardEngine.status(account: credit, txs: [cardTx], now: now)
        XCTAssertEqual(status.balance, 800)
        XCTAssertEqual(status.utilization, 0.08, accuracy: 0.0001)
        XCTAssertEqual(status.minimumPayment, 80)
        XCTAssertEqual(status.dueDateKey, "2027-01-10")
        XCTAssertEqual(CreditCardEngine.minimumPayment(balance: 5), 5)
        XCTAssertEqual(CreditCardEngine.payoffPlan(balance: 1000, aprPercent: 0, monthlyPayment: 100)?.months, 10)
        XCTAssertNil(CreditCardEngine.payoffPlan(balance: 1000, aprPercent: 18, monthlyPayment: 10))

        let data = LedgerData(transactions: [cardTx], accounts: [credit], categories: [])
        let breakdown = NetWorthEngine.breakdown(data: data, investments: [f], debts: [], now: now)
        XCTAssertEqual(breakdown.investments, 1250)
        XCTAssertEqual(breakdown.liabilities, 800)
        XCTAssertEqual(breakdown.net, 450)
        XCTAssertEqual(NetWorthEngine.trend(data: data, investments: [f], debts: [], months: 6, now: now).count, 6)
    }

    // MARK: 自动规则 / 退款 / 涨价

    func testAutomationRefundAndPriceWatch() {
        let rule = AutomationRule(id: "rule-1", name: "瑞幸自动归类", field: .merchant, keyword: "瑞幸", maxAmount: 50, actionCategoryId: "drink", actionTag: "咖啡")
        XCTAssertNil(AutomationRuleEngine.validate(rule))
        let applied = AutomationRuleEngine.apply(rules: [rule], type: .expense, amount: 9.9, note: "瑞幸咖啡 生椰拿铁", categoryId: "food", accountId: "wx")
        XCTAssertTrue(applied.applied)
        XCTAssertEqual(applied.categoryId, "drink")
        XCTAssertTrue(applied.note.contains("#咖啡"))
        XCTAssertFalse(AutomationRuleEngine.apply(rules: [rule], type: .expense, amount: 88, note: "瑞幸咖啡", categoryId: "food", accountId: "wx").applied)
        XCTAssertFalse(AutomationRuleEngine.apply(rules: [rule], type: .income, amount: 9.9, note: "瑞幸咖啡", categoryId: "food", accountId: "wx").applied)
        XCTAssertEqual(AutomationRuleFileCodec.decode(AutomationRuleFileCodec.encode([rule])).first?.actionTag, "咖啡")

        let exp = tx("rf-e", .expense, 25, "2026-12-10", note: "美团外卖 午饭")
        let inc = tx("rf-i", .income, 25, "2026-12-12", note: "美团外卖 退款", category: "refund")
        let late = tx("rf-l", .income, 25, "2027-02-10", note: "美团退款", category: "refund")
        let matches = RefundMatcher.find(txs: [exp, inc, late])
        XCTAssertEqual(matches.count, 1)
        XCTAssertEqual(matches.first?.expense.id, "rf-e")
        XCTAssertEqual(matches.first?.daysApart, 2)
        XCTAssertGreaterThan(matches.first?.confidence ?? 0, 0.9)

        let sub1 = tx("sub-1", .expense, 25, "2026-11-01", note: "视频会员")
        let sub2 = tx("sub-2", .expense, 28, "2026-12-01", note: "视频会员")
        let alerts = SubscriptionPriceWatch.alerts(txs: [sub1, sub2])
        XCTAssertEqual(alerts.count, 1)
        XCTAssertEqual(alerts.first?.previous, 25)
        XCTAssertEqual(alerts.first?.latest, 28)
        let tiny = tx("sub-3", .expense, 25.5, "2026-12-01", note: "视频会员")
        XCTAssertTrue(SubscriptionPriceWatch.alerts(txs: [sub1, tiny]).isEmpty)
    }

    // MARK: 家庭账本 2.0

    func testFamilyEngine() {
        let now = day("2026-12-27")
        var state = FamilyLedgerState()
        let added = FamilyEngine.addMember(state, name: "妈妈", role: .adult, emoji: "👩", colorHex: "#FFB27D", now: now)
        state = added.state
        let mom = added.member!
        let owner = state.members.first { $0.role == .owner }!
        XCTAssertNotNil(FamilyEngine.addMember(state, name: "第二管理员", role: .owner, now: now).error)
        XCTAssertNotNil(FamilyEngine.removeMember(state, id: owner.id).error)

        let res = FamilyEngine.addSettlement(state, from: owner.id, to: mom.id, amount: 120, note: "火锅", dateKey: "2026-12-27", now: now)
        state = res.state
        XCTAssertNotNil(FamilyEngine.addSettlement(state, from: owner.id, to: owner.id, amount: 10, dateKey: "2026-12-27").error)
        let balances = FamilyEngine.balances(state)
        XCTAssertEqual(balances.first { $0.memberId == owner.id }?.balance, -120)
        XCTAssertEqual(balances.first { $0.memberId == mom.id }?.balance, 120)
        let suggestions = FamilyEngine.suggestedTransfers(state)
        XCTAssertEqual(suggestions.count, 1)
        XCTAssertEqual(suggestions.first?.fromMemberId, owner.id)
        XCTAssertEqual(suggestions.first?.amount, 120)

        let settled = FamilyEngine.markSettled(state, settlementId: state.settlements[0].id, now: now)
        XCTAssertTrue(FamilyEngine.balances(settled).allSatisfy { abs($0.balance) < 0.01 })
        let merged = FamilyEngine.merge(local: state, incoming: settled)
        XCTAssertEqual(merged.settlements.first?.settled, true)
        XCTAssertEqual(FamilyEngine.setSharedGoal(state, name: "全家旅行", target: 10000, now: now).sharedGoalTarget, 10000)
        XCTAssertEqual(FamilyFileCodec.decode(FamilyFileCodec.encode(state)).members.count, 2)
    }

    // MARK: 数据搬家中心

    func testMigrationCSV() {
        let now = day("2026-12-27")
        let csv = "交易时间,分类,金额,备注,收支,账户\n2026-12-01 12:30,餐饮,25.00,\"午饭,牛肉面\",支出,微信钱包\n2026-12-02 09:00,工资,3000.00,兼职工资,收入,银行卡\nbad,餐饮,10,坏日期,支出,微信钱包"
        let rows = MigrationEngine.parseCSV(csv)
        XCTAssertEqual(rows.count, 4)
        XCTAssertEqual(rows[1][3], "午饭,牛肉面")
        XCTAssertEqual(MigrationEngine.parseDate("2026/12/1"), "2026-12-01")
        XCTAssertEqual(MigrationEngine.parseDate("2026年12月1日"), "2026-12-01")
        XCTAssertEqual(MigrationEngine.parseDate("12/1/2026"), "2026-12-01")
        XCTAssertEqual(MigrationEngine.parseDate("20261201"), "2026-12-01")
        XCTAssertNil(MigrationEngine.parseDate("2026-02-30"))
        XCTAssertEqual(MigrationEngine.parseAmount("¥1,234.50"), 1234.5)
        XCTAssertEqual(MigrationEngine.parseAmount("-25.00"), -25)
        XCTAssertNil(MigrationEngine.parseAmount("abc"))

        let preview = MigrationEngine.buildPreview(text: csv, source: .qianji, defaultAccountId: "wx",
                                                   defaultExpenseCategoryId: "food", defaultIncomeCategoryId: "salary",
                                                   categories: [], accounts: [], now: now)
        XCTAssertEqual(preview.totalRows, 3)
        XCTAssertEqual(preview.drafts.count, 2)
        XCTAssertEqual(preview.skippedRows, 1)
        XCTAssertEqual(preview.errors.count, 1)
        XCTAssertEqual(preview.drafts[0].amount, 25)
        XCTAssertEqual(preview.drafts[0].note, "午饭,牛肉面")
        XCTAssertEqual(preview.drafts[1].type, .income)
        let existing = preview.drafts.map {
            tx("m-\($0.amount)", $0.type, $0.amount, DateKey.key(from: $0.date), note: $0.note, category: $0.categoryId, account: $0.accountId)
        }
        XCTAssertTrue(MigrationEngine.filterDuplicates(preview.drafts, existing: existing).isEmpty)
    }

    // MARK: 预算 3.0

    func testBudgetPlan() {
        let now = day("2026-12-27")
        var data = Defaults.sampleState(now: now)
        data.accounts.append(LedgerAccount(id: "cc", name: "信用卡", type: .credit, icon: "💳", colorHex: "#5AB8FF", initial: 0, creditLimit: 5000))
        let plan = BudgetPlan(year: 2026, annualTotal: 24000, quarterly: ["2026-Q4": 6000], categoryAnnual: ["food": 3000], commonMonthly: 1500)
        XCTAssertEqual(BudgetPlanEngine.quarterKey(ym: "2026-12"), "2026-Q4")
        XCTAssertEqual(BudgetPlanEngine.quarterMonths("2026-Q4"), ["2026-10", "2026-11", "2026-12"])
        let y = BudgetPlanEngine.yearProgress(plan: plan, data: data, now: now)
        let q = BudgetPlanEngine.quarterProgress(plan: plan, data: data, now: now)
        let m = BudgetPlanEngine.monthProgress(plan: plan, data: data, now: now)
        XCTAssertEqual(y.budget, 24000)
        XCTAssertEqual(q.budget, 6000)
        XCTAssertEqual(m.budget, 1500)
        XCTAssertGreaterThan(m.spent, 0)
        XCTAssertGreaterThan(BudgetPlanEngine.suggestedAnnual(data: data, now: now), 0)
        let cats = BudgetPlanEngine.categoryProgress(plan: plan, data: data, now: now)
        XCTAssertTrue(cats.contains { $0.categoryId == "food" && $0.budget == 3000 })
        XCTAssertEqual(BudgetPlanFileCodec.decode(BudgetPlanFileCodec.encode(plan))?.quarterly["2026-Q4"], 6000)
    }

    // MARK: 小鲸鱼鱼干商店 + 同步信封 v2

    func testWhaleShopAndSyncBundleV2() throws {
        var state = MascotState()
        state.fish = 30
        state.totalFish = 30
        let bought = WhaleShopEngine.buy(state: state, itemId: "wizard")
        XCTAssertTrue(bought.ok)
        XCTAssertEqual(bought.state.fish, 12)
        XCTAssertTrue(bought.state.ownedAccessoryIds.contains("wizard"))
        XCTAssertFalse(WhaleShopEngine.buy(state: bought.state, itemId: "wizard").ok)
        XCTAssertFalse(WhaleShopEngine.buy(state: bought.state, itemId: "diamond").ok)
        XCTAssertEqual(WhaleShopEngine.allAccessories().count, MascotEngine.accessories.count + 6)

        let now = day("2026-12-27")
        let buy = InvestmentTrade(id: "trd-1", holdingId: "inv-fund", kind: .buy, shares: 1000, price: 1.0, date: "2026-11-01", createdAt: now)
        var fam = FamilyLedgerState()
        fam = FamilyEngine.addMember(fam, name: "妈妈", role: .adult, now: now).state
        let bundle = SyncBundle(exportedAt: now, deviceName: "iPhone-36", ledger: LedgerData(transactions: [], accounts: [], categories: []),
                                investments: [fund(now)], investmentTrades: [buy], family: fam)
        let round = try SyncBundleCodec.decode(try SyncBundleCodec.encode(bundle))
        XCTAssertEqual(round.schemaVersion, SyncBundle.currentSchemaVersion)
        XCTAssertEqual(round.debts.count, 0)
        XCTAssertEqual(round.investmentTrades.count, 1)
        XCTAssertEqual(round.family.members.count, 2)

        var raw = try JSONSerialization.jsonObject(with: SyncBundleCodec.encode(bundle)) as! [String: Any]
        raw.removeValue(forKey: "investmentTrades")
        raw.removeValue(forKey: "family")
        let legacy = try SyncBundleCodec.decode(try JSONSerialization.data(withJSONObject: raw))
        XCTAssertTrue(legacy.investmentTrades.isEmpty)
        XCTAssertTrue(legacy.family.members.isEmpty)

        let remote = SyncBundle(exportedAt: DateKey.addDays(1, to: now), deviceName: "iPhone-B",
                                ledger: LedgerData(transactions: [], accounts: [], categories: []), investments: [fund(now)],
                                investmentTrades: [InvestmentTrade(id: "trd-new", holdingId: "inv-fund", kind: .buy, shares: 100, price: 1.2, date: "2026-12-20", createdAt: now)],
                                family: fam)
        let merged = SyncEngine.merge(localLedger: LedgerData(transactions: [], accounts: [], categories: []),
                                      localInvestments: [fund(now)], localTrades: [buy], localFamily: fam, remote: remote)
        XCTAssertEqual(merged.investmentTrades.count, 2)
        XCTAssertEqual(merged.report.tradeAdded, 1)
        XCTAssertTrue(merged.report.summary.contains("交易 新增 1"))
    }
}
