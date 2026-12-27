import XCTest
@testable import XiaoManLedger

// MARK: - v6.0 回归：智能收单 4.0 / 规则引擎 4.0 / 预算 5.0 / 资产全景 2.0 / 财务教练 5.0 / 家庭共享 3.0 / 系统生态 4.0 / 主题与动效 2.0 / 数据安全 4.0 / 发布与质量 3.0

@MainActor
final class V60RegressionTests: XCTestCase {

    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000) // 2027-01-15 08:00 UTC，周五

    // MARK: Fixtures

    private func makeCategories() -> [LedgerCategory] {
        [
            LedgerCategory(id: "food", name: "餐饮", icon: "🍜", colorHex: "#FF9F0A", type: .expense),
            LedgerCategory(id: "transport", name: "交通", icon: "🚌", colorHex: "#5AB8FF", type: .expense),
            LedgerCategory(id: "shopping", name: "购物", icon: "🛍️", colorHex: "#FF7AB6", type: .expense),
            LedgerCategory(id: "fun", name: "娱乐", icon: "🎮", colorHex: "#B58CFF", type: .expense),
            LedgerCategory(id: "other", name: "其他", icon: "✨", colorHex: "#9AA7BD", type: .expense),
            LedgerCategory(id: "salary", name: "工资", icon: "💰", colorHex: "#56D6B8", type: .income)
        ]
    }

    private func defaultAccount() -> LedgerAccount {
        LedgerAccount(id: "wx", name: "微信钱包", type: .virtual, icon: "💬", colorHex: "#5AB8FF", initial: 2000, creditLimit: 0)
    }

    private func makeData(txs: [Tx], budget: Double = 2000, categories: [LedgerCategory]? = nil,
                          accounts: [LedgerAccount]? = nil) -> LedgerData {
        LedgerData(transactions: txs, accounts: accounts ?? [defaultAccount()], categories: categories ?? makeCategories(),
                   goals: [], recurring: [], settings: LedgerSettings(isSample: false, totalBudget: budget))
    }

    private func tx(_ id: String, _ amount: Double, _ date: String, note: String = "", category: String? = "food",
                    type: TxType = .expense, goalId: String? = nil, account: String = "wx") -> Tx {
        Tx(id: id, type: type, amount: amount, categoryId: category, accountId: account, toAccountId: nil,
           date: date, note: note, goalId: goalId, recurringId: nil, createdAt: fixedNow)
    }

    private func cal() -> Calendar { Calendar(identifier: .gregorian) }

    private func key(monthsAgo: Int = 0, day: Int = 15) -> String {
        let base = cal().date(byAdding: .month, value: -monthsAgo, to: fixedNow) ?? fixedNow
        var comps = cal().dateComponents([.year, .month], from: base)
        comps.day = day
        comps.hour = 12
        let d = cal().date(from: comps) ?? base
        return DateKey.key(from: d)
    }

    private func key(daysAgo: Int) -> String {
        let d = cal().date(byAdding: .day, value: -daysAgo, to: fixedNow) ?? fixedNow
        return DateKey.key(from: d)
    }

    private func makeTempDir() -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("LedgerV60Tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: 1. 智能收单 4.0

    func testV60ReceiptParseAndSplit() {
        let text = """
        瑞幸咖啡
        2026-12-20 14:32
        生椰拿铁 18.00
        美式咖啡 12.00
        优惠 -5.00
        合计 25.00
        """
        let receipt = SmartReceiptV6.parse(text: text, categories: makeCategories(), defaultDate: fixedNow)
        XCTAssertEqual(receipt.merchant, "瑞幸咖啡")
        XCTAssertEqual(receipt.dateKey, "2026-12-20")
        XCTAssertEqual(receipt.total, 25, accuracy: 0.01)
        XCTAssertEqual(receipt.discount, 5, accuracy: 0.01)
        XCTAssertEqual(receipt.itemsSubtotal, 30, accuracy: 0.01)
        XCTAssertEqual(receipt.netTotal, 25, accuracy: 0.01)
        XCTAssertEqual(receipt.items.filter { !$0.isDiscount && !$0.isRefund }.count, 2)
        XCTAssertTrue(receipt.hasDiscount)
        XCTAssertFalse(receipt.isInvoice)
        XCTAssertGreaterThan(receipt.confidence, 0.8)
        XCTAssertEqual(receipt.suggestedCategoryId, "food")

        let drafts = SmartReceiptV6.splitDrafts(receipt, accountId: "wx", categories: makeCategories())
        XCTAssertEqual(drafts.count, 2)
        XCTAssertEqual(drafts.reduce(0.0) { $0 + (Double($1.amountText) ?? 0) }, 25, accuracy: 0.01)
        XCTAssertTrue(drafts.allSatisfy { $0.accountId == "wx" && $0.categoryId == "food" })
        XCTAssertTrue(drafts[0].note.contains("瑞幸咖啡") && drafts[0].note.contains("生椰拿铁"))
        XCTAssertEqual(Double(drafts[0].amountText) ?? 0, 15, accuracy: 0.01)
        XCTAssertEqual(Double(drafts[1].amountText) ?? 0, 10, accuracy: 0.01)
    }

    func testV60ReceiptParseInvoice() {
        let text = """
        电子发票（普通发票）
        发票号码：24512000000123456789
        开票日期：2026-12-21
        销售方：广州华夏便利超市有限公司
        购买方：陈先生
        项目 数量 单价 金额 税额
        牛奶 x2 ¥12.00
        面包 x1 ¥18.00
        价税合计（大写）肆拾陆元捌角陆分 （小写）¥46.86
        税额 ¥4.20
        """
        let receipt = SmartReceiptV6.parse(text: text, categories: makeCategories(), defaultDate: fixedNow)
        XCTAssertTrue(receipt.isInvoice)
        XCTAssertEqual(receipt.invoiceNumber, "24512000000123456789")
        XCTAssertEqual(receipt.dateKey, "2026-12-21")
        XCTAssertEqual(receipt.merchant, "广州华夏便利超市有限公司")
        XCTAssertEqual(receipt.total, 46.86, accuracy: 0.01)
        XCTAssertEqual(receipt.tax ?? 0, 4.2, accuracy: 0.01)
        XCTAssertEqual(receipt.items.count, 2, "税额行不应被当成商品行")
        XCTAssertEqual(receipt.items.first?.quantity ?? 0, 2, accuracy: 0.01)
        XCTAssertEqual(receipt.items.first?.name, "牛奶")
        XCTAssertEqual(receipt.items.last?.name, "面包")

        let drafts = SmartReceiptV6.splitDrafts(receipt, accountId: "wx", categories: makeCategories())
        XCTAssertEqual(drafts.count, 3, "2 个商品 + 1 个其他费用差额")
        XCTAssertEqual(drafts.reduce(0.0) { $0 + (Double($1.amountText) ?? 0) }, 46.86, accuracy: 0.01)
        XCTAssertTrue(drafts.last?.note.contains("其他费用") == true)
    }

    func testV60ReceiptSingleDraftAndCategory() {
        let receipt = SmartReceiptV6.parse(text: "瑞幸咖啡\n2026-12-20\n生椰拿铁 18.00\n合计 18.00",
                                           categories: makeCategories(), defaultDate: fixedNow)
        let draft = SmartReceiptV6.singleDraft(receipt, accountId: "wx", categories: makeCategories())
        XCTAssertNotNil(draft)
        XCTAssertEqual(Double(draft?.amountText ?? "") ?? 0, 18, accuracy: 0.01)
        XCTAssertEqual(draft?.categoryId, "food")
        XCTAssertEqual(draft?.note, "瑞幸咖啡")
        XCTAssertEqual(draft?.date, DateKey.date(from: "2026-12-20"))

        XCTAssertEqual(SmartReceiptV6.guessCategoryId(text: "地铁 公交", categories: makeCategories()), "transport")
        XCTAssertEqual(SmartReceiptV6.guessCategoryId(text: "电影票", categories: makeCategories()), "fun")
        XCTAssertEqual(SmartReceiptV6.guessCategoryId(text: "完全不相关的东西", categories: makeCategories()), "other")

        let empty = SmartReceiptV6.parse(text: "", categories: makeCategories(), defaultDate: fixedNow)
        XCTAssertEqual(empty.total, 0, accuracy: 0.01)
        XCTAssertNil(SmartReceiptV6.singleDraft(empty, accountId: "wx", categories: makeCategories()))
        XCTAssertTrue(SmartReceiptV6.splitDrafts(empty, accountId: "wx", categories: makeCategories()).isEmpty)
    }

    // MARK: 2. 规则引擎 4.0

    func testV60RulesConflictsAndExplain() {
        let r1 = AutomationRule(id: "r1", name: "瑞幸归餐饮", field: .merchant, keyword: "瑞幸", actionCategoryId: "food")
        let r2 = AutomationRule(id: "r2", name: "瑞幸归娱乐", field: .merchant, keyword: "瑞幸", actionCategoryId: "fun")
        let r3 = AutomationRule(id: "r3", name: "地铁归交通", field: .merchant, keyword: "地铁", actionCategoryId: "transport")
        let rules = [r1, r2, r3]
        let conflicts = RulesStudioV6.conflicts(rules: rules)
        XCTAssertEqual(conflicts.count, 1)
        XCTAssertEqual(conflicts.first?.higherPriorityRuleId, "r1")
        XCTAssertEqual(conflicts.first?.lowerPriorityRuleId, "r2")
        XCTAssertTrue(conflicts.first?.message.contains("调整优先级") == true)

        let data = makeData(txs: [
            tx("e1", 18, key(monthsAgo: 0, day: 10), note: "瑞幸咖啡 生椰拿铁", category: "other"),
            tx("e2", 22, key(monthsAgo: 0, day: 11), note: "瑞幸咖啡 拿铁", category: "other"),
            tx("e3", 4, key(monthsAgo: 0, day: 12), note: "地铁", category: "other"),
            tx("i1", 3000, key(monthsAgo: 0, day: 1), note: "工资", category: "salary", type: .income)
        ])
        let explanations = RulesStudioV6.explain(rules: rules, data: data)
        XCTAssertEqual(explanations.count, 3)
        XCTAssertEqual(explanations[0].priority, 1)
        XCTAssertEqual(explanations[0].estimatedHits, 2)
        XCTAssertEqual(explanations[2].estimatedHits, 1)
        XCTAssertTrue(explanations[0].conditionText.contains("瑞幸"))
        XCTAssertTrue(explanations[0].actions.contains("分类 → 餐饮"))
        XCTAssertTrue(explanations[0].summary.contains("历史命中约 2 笔"))
        XCTAssertTrue(RulesStudioV6.actionTexts(r3, data: data).contains("分类 → 娱乐") == false)
        XCTAssertEqual(RulesStudioV6.actionTexts(r3, data: data).first, "分类 → 交通")
    }

    func testV60RulesAliasesAndRename() {
        let txs = [
            tx("a1", 18, key(daysAgo: 2), note: "瑞幸咖啡", category: "food"),
            tx("a2", 20, key(daysAgo: 4), note: "瑞幸咖啡", category: "food"),
            tx("a3", 16, key(daysAgo: 6), note: "瑞幸", category: "other"),
            tx("a4", 9, key(daysAgo: 8), note: "地铁", category: "transport")
        ]
        let groups = RulesStudioV6.aliasSuggestions(txs: txs)
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups.first?.canonical, "瑞幸")
        XCTAssertEqual(groups.first?.variants, ["瑞幸咖啡"])
        XCTAssertEqual(groups.first?.totalCount, 3)
        XCTAssertTrue(groups.first?.suggestion.contains("合并为「瑞幸」") == true)

        let data = makeData(txs: txs)
        let books = [MerchantAliasBookV6(canonical: "瑞幸", aliases: ["瑞幸咖啡"])]
        let renamed = RulesStudioV6.renameNotes(data: data, books: books)
        XCTAssertEqual(renamed.changed, 2)
        XCTAssertEqual(renamed.data.transactions.first?.note, "瑞幸")
        XCTAssertEqual(renamed.data.transactions.first { $0.id == "a4" }?.note, "地铁")
        XCTAssertEqual(RulesStudioV6.applyAliases(note: "瑞幸咖啡 生椰拿铁", books: books), "瑞幸 生椰拿铁")
        XCTAssertEqual(RulesStudioV6.merchantKey("瑞幸咖啡 2026!"), "瑞幸咖啡")
    }

    func testV60RulesSubscriptionRise() {
        let txs = [
            tx("s1", 15, key(daysAgo: 40), note: "视频会员", category: "fun"),
            tx("s2", 25, key(daysAgo: 10), note: "视频会员", category: "fun"),
            tx("s3", 10, key(daysAgo: 35), note: "音乐会员", category: "fun"),
            tx("s4", 10, key(daysAgo: 5), note: "音乐会员", category: "fun")
        ]
        let rises = RulesStudioV6.subscriptionRises(txs: txs)
        XCTAssertEqual(rises.count, 1)
        XCTAssertEqual(rises.first?.merchantKey, "视频会员")
        XCTAssertEqual(rises.first?.previous ?? 0, 15, accuracy: 0.01)
        XCTAssertEqual(rises.first?.latest ?? 0, 25, accuracy: 0.01)
        XCTAssertEqual(rises.first?.deltaPercent ?? 0, 66.67, accuracy: 0.1)
        XCTAssertTrue(rises.first?.message.contains("要不要看看能不能换套餐") == true)
    }

    // MARK: 3. 预算 5.0 + 现金流日历

    func testV60BudgetZeroBased() {
        var cats = makeCategories()
        if let i = cats.firstIndex(where: { $0.id == "food" }) { cats[i].budget = 800 }
        if let i = cats.firstIndex(where: { $0.id == "transport" }) { cats[i].budget = 300 }
        let txs = [
            tx("e1", 500, key(monthsAgo: 0, day: 5), note: "聚餐", category: "food"),
            tx("e2", 100, key(monthsAgo: 0, day: 6), note: "地铁", category: "transport")
        ]
        let ym = String(key(monthsAgo: 0, day: 5).prefix(7))
        let plan = BudgetV6Engine.zeroBased(income: 2000, categories: cats, txs: txs, ym: ym)
        XCTAssertEqual(plan.income, 2000, accuracy: 0.01)
        XCTAssertEqual(plan.allocated, 1100, accuracy: 0.01)
        XCTAssertEqual(plan.unallocated, 900, accuracy: 0.01)
        XCTAssertEqual(plan.totalSpent, 600, accuracy: 0.01)
        XCTAssertEqual(plan.lines.count, 2)
        XCTAssertFalse(plan.isBalanced)
        XCTAssertTrue(plan.suggestion.contains("没分配"))
        XCTAssertEqual(plan.lines.first { $0.id == "food" }?.spent ?? 0, 500, accuracy: 0.01)
        XCTAssertEqual(plan.lines.first { $0.id == "food" }?.remaining ?? 0, 300, accuracy: 0.01)

        let balanced = BudgetV6Engine.zeroBased(income: 1100, categories: cats, txs: txs, ym: ym)
        XCTAssertTrue(balanced.isBalanced)
        XCTAssertEqual(balanced.unallocated, 0, accuracy: 0.01)
        XCTAssertTrue(balanced.suggestion.contains("平衡"))

        let over = BudgetV6Engine.zeroBased(income: 700, categories: cats, txs: txs, ym: ym)
        XCTAssertEqual(over.unallocated, -400, accuracy: 0.01)
        XCTAssertTrue(over.suggestion.contains("多出"))
    }

    func testV60BudgetWeekly() {
        let txs = [
            tx("w1", 100, key(daysAgo: 0), note: "今天午饭", category: "food"),
            tx("w2", 50, key(daysAgo: 0), note: "今天打车", category: "transport"),
            tx("w3", 80, key(daysAgo: 7), note: "上周", category: "food"),
            tx("w4", 200, key(daysAgo: 1), note: "存钱", category: "other", type: .transfer, goalId: "g1")
        ]
        let weekly = BudgetV6Engine.weekly(weeklyBudget: 500, txs: txs, now: fixedNow)
        XCTAssertEqual(weekly.weeklyBudget, 500, accuracy: 0.01)
        XCTAssertEqual(weekly.spent, 150, accuracy: 0.01)
        XCTAssertEqual(weekly.remaining, 350, accuracy: 0.01)
        XCTAssertFalse(weekly.isOver)
        XCTAssertEqual(weekly.daysLeft, 3)
        XCTAssertEqual(weekly.perDay, 116.67, accuracy: 0.02)
        XCTAssertEqual(weekly.weekStartKey, "2027-01-11")
        XCTAssertEqual(weekly.weekEndKey, "2027-01-17")

        let over = BudgetV6Engine.weekly(weeklyBudget: 100, txs: txs, now: fixedNow)
        XCTAssertTrue(over.isOver)
        XCTAssertEqual(over.remaining, -50, accuracy: 0.01)
        XCTAssertEqual(over.perDay, 0, accuracy: 0.01)
    }

    func testV60BudgetCalendarAndSafe() {
        let d3 = key(daysAgo: -3)
        let d10 = key(daysAgo: -10)
        let d40 = key(daysAgo: -40)
        let events = [
            CashflowEvent(id: "e1", date: d3, title: "房租", amount: 1200, icon: "🏠", kind: .recurring),
            CashflowEvent(id: "e2", date: d10, title: "视频会员", amount: 25, icon: "📺", kind: .recurring),
            CashflowEvent(id: "e3", date: d40, title: "分期", amount: 300, icon: "💳", kind: .installment),
            CashflowEvent(id: "e4", date: d10, title: "工资", amount: 3000, icon: "💰", kind: .recurring, isIncome: true)
        ]
        let calendar = BudgetV6Engine.calendar(events: events, now: fixedNow, days: 90)
        XCTAssertEqual(calendar.days.count, 90)
        XCTAssertEqual(calendar.days.first?.date, key(daysAgo: 0))
        XCTAssertEqual(calendar.next30Expense, 1225, accuracy: 0.01)
        XCTAssertEqual(calendar.next60Expense, 1525, accuracy: 0.01)
        XCTAssertEqual(calendar.next90Expense, 1525, accuracy: 0.01)
        XCTAssertEqual(calendar.next30Income, 3000, accuracy: 0.01)
        XCTAssertEqual(calendar.busiestDay?.date, d3)
        XCTAssertEqual(calendar.busiestDay?.expense ?? 0, 1200, accuracy: 0.01)
        XCTAssertEqual(calendar.upcomingCount, 3)

        let data = makeData(txs: [tx("e1", 500, key(daysAgo: 0), note: "吃饭", category: "food")], budget: 2000)
        let safe = BudgetV6Engine.safeToSpend(budget: 2000, data: data, upcoming: 1200, now: fixedNow)
        XCTAssertEqual(safe.spent, 500, accuracy: 0.01)
        XCTAssertLessThan(safe.available, 500)
        XCTAssertGreaterThan(safe.available, 0)

        let summary = BudgetV6Engine.sheetSummary(
            plan: BudgetV6Engine.zeroBased(income: 2000, categories: makeCategories(), txs: [], ym: "2027-01"),
            weekly: BudgetV6Engine.weekly(weeklyBudget: 500, txs: [], now: fixedNow),
            calendar: calendar
        )
        XCTAssertTrue(summary.contains("零基预算"))
        XCTAssertTrue(summary.contains("本周预算"))
        XCTAssertTrue(summary.contains("未来 30 天固定账单"))
    }

    // MARK: 4. 资产全景 2.0

    private func vipAssetFixture() -> (LedgerData, [InvestmentHolding], [Debt], [InstallmentPlan]) {
        let cash = LedgerAccount(id: "cash", name: "现金", type: .cash, icon: "💵", colorHex: "#5AB8FF", initial: 1000, creditLimit: 0)
        let credit = LedgerAccount(id: "credit", name: "信用卡", type: .credit, icon: "💳", colorHex: "#B58CFF", initial: 0, creditLimit: 20000)
        let txs = [tx("c1", 300, key(monthsAgo: 0, day: 10), note: "买鞋", category: "shopping", account: "credit")]
        let data = makeData(txs: txs, accounts: [cash, credit])
        let holding = InvestmentHolding(id: "h1", name: "宽基指数", code: "000300", kind: .fund,
                                        shares: 100, costPrice: 1, currentPrice: 1.5, updatedAt: fixedNow)
        let lend = Debt(id: "d1", counterparty: "小李", direction: .lend, amount: 200, paid: 0,
                        dateKey: key(daysAgo: 5), note: "垫付", createdAt: fixedNow)
        let borrow = Debt(id: "d2", counterparty: "小王", direction: .borrow, amount: 50, paid: 0,
                          dateKey: key(daysAgo: 5), note: "借的", createdAt: fixedNow)
        let plan = InstallmentPlan(id: "p1", name: "手机分期", total: 1200, months: 12, paidMonths: 2,
                                   startYM: "2026-10", accountId: "credit", categoryId: "shopping", icon: "📱", createdAt: fixedNow)
        return (data, [holding], [lend, borrow], [plan])
    }

    func testV60AssetSnapshotAndHidden() {
        let f = vipAssetFixture()
        let snapshot = AssetV6Engine.snapshot(data: f.0, investments: f.1, debts: f.2, debtMeta: [:],
                                              installments: f.3, hiddenAccountIds: [], cardMeta: [:], now: fixedNow)
        XCTAssertEqual(snapshot.cash, 1000, accuracy: 0.01)
        XCTAssertEqual(snapshot.investments, 150, accuracy: 0.01)
        XCTAssertEqual(snapshot.receivables, 200, accuracy: 0.01)
        XCTAssertEqual(snapshot.creditDebt, 300, accuracy: 0.01)
        XCTAssertEqual(snapshot.payables, 50, accuracy: 0.01)
        XCTAssertEqual(snapshot.assets, 1350, accuracy: 0.01)
        XCTAssertEqual(snapshot.liabilities, 350, accuracy: 0.01)
        XCTAssertEqual(snapshot.netWorth, 1000, accuracy: 0.01)
        XCTAssertEqual(snapshot.accountLines.count, 2)
        XCTAssertEqual(snapshot.hiddenCount, 0)
        XCTAssertEqual(snapshot.creditCards.count, 1)
        XCTAssertEqual(snapshot.creditCards.first?.balance ?? 0, 300, accuracy: 0.01)
        XCTAssertEqual(snapshot.installments.count, 1)
        XCTAssertEqual(snapshot.installments.first?.monthly ?? 0, 100, accuracy: 0.01)
        XCTAssertEqual(snapshot.installments.first?.remainingAmount ?? 0, 1000, accuracy: 0.01)
        XCTAssertFalse(snapshot.allocations.isEmpty)
        XCTAssertEqual(snapshot.allocations.reduce(0.0) { $0 + $1.amount }, snapshot.assets, accuracy: 0.02)

        let hidden = AssetV6Engine.snapshot(data: f.0, investments: f.1, debts: f.2, debtMeta: [:],
                                            installments: f.3, hiddenAccountIds: ["cash"], cardMeta: [:], now: fixedNow)
        XCTAssertEqual(hidden.hiddenCount, 1)
        XCTAssertEqual(hidden.cash, 0, accuracy: 0.01)
        XCTAssertEqual(hidden.assets, 350, accuracy: 0.01)
        XCTAssertEqual(hidden.netWorth, 0, accuracy: 0.01)
        XCTAssertTrue(hidden.accountLines.first { $0.id == "cash" }?.isHidden == true)
    }

    func testV60AssetPrepayAndInstallment() {
        let prepay = AssetV6Engine.prepayPlan(balance: 10000, aprPercent: 18, monthlyPayment: 500, extraMonthly: 500)
        XCTAssertNotNil(prepay)
        XCTAssertGreaterThan(prepay?.monthsSaved ?? 0, 0)
        XCTAssertGreaterThan(prepay?.interestSaved ?? 0, 0)
        XCTAssertLessThan(prepay?.newMonths ?? 999, prepay?.baselineMonths ?? 0)
        XCTAssertLessThan(prepay?.newInterest ?? 99999, prepay?.baselineInterest ?? 0)
        XCTAssertNil(AssetV6Engine.prepayPlan(balance: 0, aprPercent: 18, monthlyPayment: 500, extraMonthly: 100))

        let mortgage = AssetV6Engine.mortgagePlan(principal: 500000, aprPercent: 4.2, years: 20, extraMonthly: 500)
        XCTAssertNotNil(mortgage)
        XCTAssertGreaterThan(mortgage?.monthsSaved ?? 0, 0)
        XCTAssertGreaterThan(mortgage?.interestSaved ?? 0, 0)

        let quote = AssetV6Engine.installmentQuote(principal: 12000, monthlyPayment: 1060, months: 12)
        XCTAssertNotNil(quote)
        XCTAssertEqual(quote?.totalRepay ?? 0, 12720, accuracy: 0.01)
        XCTAssertEqual(quote?.totalFee ?? 0, 720, accuracy: 0.01)
        XCTAssertGreaterThan(quote?.effectiveAPR ?? 0, quote?.nominalAPR ?? 0)
        XCTAssertFalse(quote?.isHighCost ?? true)
        let feeQuote = AssetV6Engine.installmentQuoteFromFee(principal: 12000, totalFee: 720, months: 12)
        XCTAssertEqual(feeQuote?.totalFee ?? 0, 720, accuracy: 0.01)
        XCTAssertNil(AssetV6Engine.installmentQuote(principal: 0, monthlyPayment: 100, months: 12))
    }

    func testV60AssetMetaCodec() {
        let meta = ["credit": CardMetaV6(statementDay: 5, dueDay: 25, aprPercent: 12.5)]
        let rawMeta = AssetV6Engine.encodeCardMeta(meta)
        XCTAssertEqual(AssetV6Engine.decodeCardMeta(rawMeta), meta)
        XCTAssertEqual(AssetV6Engine.decodeCardMeta(Data("not-json".utf8)), [:])

        let hidden: Set<String> = ["cash", "wx", "vault"]
        let rawHidden = AssetV6Engine.encodeHidden(hidden)
        XCTAssertEqual(AssetV6Engine.decodeHidden(rawHidden), hidden)
        XCTAssertEqual(AssetV6Engine.decodeHidden(Data()), [])
    }

    // MARK: 5. 财务教练 5.0

    func testV60CoachGoalPlan() {
        let deadline = key(daysAgo: -90)
        let plan = FinanceCoachV6.goalPlan(target: 5000, saved: 1200, deadlineKey: deadline, now: fixedNow)
        XCTAssertEqual(plan.remaining, 3800, accuracy: 0.01)
        XCTAssertEqual(plan.daysLeft, 90)
        XCTAssertEqual(plan.monthsLeft, 3)
        XCTAssertEqual(plan.monthlyNeeded, 1266.67, accuracy: 0.02)
        XCTAssertEqual(plan.weeklyNeeded, 295.56, accuracy: 0.05)
        XCTAssertEqual(plan.dailyNeeded, 42.22, accuracy: 0.02)
        XCTAssertEqual(plan.progress, 0.24, accuracy: 0.001)
        XCTAssertFalse(plan.isAchieved)
        XCTAssertFalse(plan.isOverdue)
        XCTAssertTrue(plan.message.contains("每月存"))

        let achieved = FinanceCoachV6.goalPlan(target: 1000, saved: 1200, deadlineKey: deadline, now: fixedNow)
        XCTAssertTrue(achieved.isAchieved)
        XCTAssertEqual(achieved.progress, 1, accuracy: 0.001)
        XCTAssertEqual(achieved.monthlyNeeded, 0, accuracy: 0.001)

        let overdue = FinanceCoachV6.goalPlan(target: 5000, saved: 1200, deadlineKey: key(daysAgo: 1), now: fixedNow)
        XCTAssertTrue(overdue.isOverdue)
        XCTAssertTrue(overdue.message.contains("截止日期已过"))

        let noDeadline = FinanceCoachV6.goalPlan(target: 1200, saved: 0, deadlineKey: nil, now: fixedNow)
        XCTAssertEqual(noDeadline.monthsLeft, 12)
        XCTAssertTrue(noDeadline.message.contains("按 12 个月"))
        let zero = FinanceCoachV6.goalPlan(target: 0, saved: 0, deadlineKey: nil, now: fixedNow)
        XCTAssertEqual(zero.monthlyNeeded, 0, accuracy: 0.001)
    }

    func testV60CoachReports() {
        let txs = [
            tx("i1", 3000, key(daysAgo: 0), note: "工资", category: "salary", type: .income),
            tx("e1", 200, key(daysAgo: 0), note: "火锅", category: "food"),
            tx("e2", 100, key(daysAgo: 0), note: "球鞋", category: "shopping"),
            tx("e3", 888, key(monthsAgo: 1, day: 10), note: "上月消费", category: "fun")
        ]
        let data = makeData(txs: txs, budget: 2000)
        let monthly = FinanceCoachV6.monthlyReport(data: data, now: fixedNow)
        XCTAssertEqual(monthly.title, "本月财务教练报告")
        XCTAssertEqual(monthly.income, 3000, accuracy: 0.01)
        XCTAssertEqual(monthly.expense, 300, accuracy: 0.01)
        XCTAssertEqual(monthly.net, 2700, accuracy: 0.01)
        XCTAssertEqual(monthly.txCount, 3)
        XCTAssertEqual(monthly.topCategoryName, "餐饮")
        XCTAssertEqual(monthly.topCategoryAmount, 200, accuracy: 0.01)
        XCTAssertFalse(monthly.overBudget)
        XCTAssertEqual(monthly.score, 100)
        XCTAssertFalse(monthly.tips.isEmpty)
        XCTAssertTrue(monthly.shareText.contains("教练评分：100 分"))
        XCTAssertTrue(monthly.shareText.contains("最大支出：餐饮"))

        let weekly = FinanceCoachV6.weeklyReport(data: data, now: fixedNow)
        XCTAssertEqual(weekly.title, "本周财务教练报告")
        XCTAssertEqual(weekly.income, 3000, accuracy: 0.01)
        XCTAssertEqual(weekly.expense, 300, accuracy: 0.01)
        XCTAssertEqual(weekly.txCount, 3)
        XCTAssertEqual(weekly.score, 90)
        XCTAssertTrue(weekly.shareText.contains("本周财务教练报告"))

        let overData = makeData(txs: [tx("e1", 2500, key(daysAgo: 0), note: "大额", category: "shopping")], budget: 2000)
        let over = FinanceCoachV6.monthlyReport(data: overData, now: fixedNow)
        XCTAssertTrue(over.overBudget)
        XCTAssertTrue(over.tips.contains { $0.contains("已经超出预算") })
    }

    func testV60CoachHabitsAndQA() {
        let data = makeData(txs: [
            tx("e1", 25, key(daysAgo: 0), note: "午饭", category: "food"),
            tx("e2", 30, key(daysAgo: 1), note: "昨天午饭", category: "food")
        ], budget: 2000)
        let checkinKey = FinanceCoachV6.reviewCheckinKey(now: fixedNow)
        let habits = FinanceCoachV6.habits(data: data, now: fixedNow, checkins: [checkinKey])
        XCTAssertEqual(habits.count, 4)
        XCTAssertEqual(habits.map { $0.id }, ["record", "budget", "review", "regular"])
        XCTAssertTrue(habits[0].done)
        XCTAssertEqual(habits[0].streak, 2)
        XCTAssertTrue(habits[1].done)
        XCTAssertTrue(habits[2].done)
        XCTAssertTrue(habits[2].manual)
        XCTAssertFalse(habits[3].done, "2 笔未达到本月 12 笔的目标")
        let before = FinanceCoachV6.habits(data: data, now: fixedNow, checkins: [])
        XCTAssertFalse(before[2].done)

        var cats = makeCategories()
        if let i = cats.firstIndex(where: { $0.id == "food" }) { cats[i].budget = 300 }
        let qaData = makeData(txs: [
            tx("e1", 500, key(daysAgo: 0), note: "聚餐", category: "food"),
            tx("i1", 3000, key(daysAgo: 0), note: "工资", category: "salary", type: .income)
        ], budget: 2000, categories: cats)
        let overAnswer = FinanceCoachV6.answer("哪类超支最多", data: qaData, now: fixedNow)
        XCTAssertTrue(overAnswer.contains("餐饮"))
        XCTAssertTrue(overAnswer.contains("超支"))
        let safeAnswer = FinanceCoachV6.answer("这个月还能花多少", data: qaData, now: fixedNow)
        XCTAssertTrue(safeAnswer.contains("放心花"))
        XCTAssertTrue(safeAnswer.contains("1,500.00"), safeAnswer)
        XCTAssertTrue(FinanceCoachV6.answer("怎么存钱", data: qaData, now: fixedNow).contains("每月先存"))
        XCTAssertTrue(FinanceCoachV6.answer("本周周报怎么样", data: qaData, now: fixedNow).contains("本周财务教练报告"))
        XCTAssertTrue(FinanceCoachV6.answer("", data: qaData, now: fixedNow).contains("可以问我"))
        XCTAssertEqual(FinanceCoachV6.quickQuestions().count, 5)
    }

    // MARK: 6. 家庭共享 3.0

    private func familyMembers() -> [FamilyMember] {
        [
            FamilyMember(id: "me", name: "我", role: .owner, emoji: "👑", joinedAt: fixedNow),
            FamilyMember(id: "mom", name: "妈妈", role: .adult, emoji: "🙋", joinedAt: fixedNow),
            FamilyMember(id: "bro", name: "弟弟", role: .teen, emoji: "🧒", joinedAt: fixedNow)
        ]
    }

    private func familyState() -> FamilyLedgerState {
        FamilyLedgerState(
            members: familyMembers(),
            settlements: [
                FamilySettlement(id: "s1", fromMemberId: "mom", toMemberId: "me", amount: 300,
                                 date: key(daysAgo: 3), note: "聚餐垫付", settled: true),
                FamilySettlement(id: "s2", fromMemberId: "bro", toMemberId: "me", amount: 100,
                                 date: key(daysAgo: 1), note: "电影票", settled: false)
            ],
            sharedGoalName: "全家旅行基金", sharedGoalTarget: 1000,
            sharedMonthlyBudget: 1500, updatedAt: fixedNow
        )
    }

    func testV60FamilyPermissionsAndSplit() {
        let permissions = FamilyV6Engine.permissions()
        XCTAssertEqual(permissions.count, FamilyRole.allCases.count)
        XCTAssertEqual(permissions.count, 4)
        let owner = permissions.first { $0.role == .owner }
        let adult = permissions.first { $0.role == .adult }
        let viewer = permissions.first { $0.role == .viewer }
        XCTAssertTrue(owner?.canManageMembers == true)
        XCTAssertTrue(owner?.canApprove == true)
        XCTAssertTrue(owner?.canEditBudget == true)
        XCTAssertFalse(adult?.canManageMembers ?? true)
        XCTAssertTrue(adult?.canEditBudget == true)
        XCTAssertFalse(viewer?.canAddTx ?? true)
        XCTAssertFalse(viewer?.canExport ?? true)
        XCTAssertTrue(viewer?.canView == true)
        XCTAssertTrue(FamilyV6Engine.canApprove(role: .owner))
        XCTAssertFalse(FamilyV6Engine.canApprove(role: .adult))
        XCTAssertTrue(FamilyV6Engine.canEditBudget(role: .adult))
        XCTAssertFalse(FamilyV6Engine.canEditBudget(role: .teen))

        let members = familyMembers()
        let equal = FamilyV6Engine.splitBudget(total: 300, members: members)
        XCTAssertEqual(equal.count, 3)
        XCTAssertTrue(equal.allSatisfy { abs($0.amount - 100) < 0.01 })
        XCTAssertEqual(equal.reduce(0.0) { $0 + $1.amount }, 300, accuracy: 0.01)

        let weighted = FamilyV6Engine.splitBudget(total: 400, members: members, weights: ["me": 2, "mom": 1, "bro": 1])
        XCTAssertEqual(weighted.first { $0.id == "me" }?.amount ?? 0, 200, accuracy: 0.01)
        XCTAssertEqual(weighted.first { $0.id == "mom" }?.amount ?? 0, 100, accuracy: 0.01)
        XCTAssertEqual(weighted.first { $0.id == "me" }?.ratio ?? 0, 0.5, accuracy: 0.001)
        XCTAssertTrue(FamilyV6Engine.splitBudget(total: 300, members: []).isEmpty)
    }

    func testV60FamilySettleAA() {
        let members = [
            AAMemberV6(id: "me", name: "我", paid: 300),
            AAMemberV6(id: "a", name: "小王", paid: 0),
            AAMemberV6(id: "b", name: "小李", paid: 0)
        ]
        let transfers = FamilyV6Engine.settle(total: 300, members: members)
        XCTAssertEqual(transfers.count, 2)
        XCTAssertEqual(transfers.reduce(0.0) { $0 + $1.amount }, 200, accuracy: 0.01)
        XCTAssertTrue(transfers.allSatisfy { $0.toName == "我" })
        XCTAssertEqual(Set(transfers.map { $0.fromName }), ["小王", "小李"])
        XCTAssertTrue(transfers.allSatisfy { abs($0.amount - 100) < 0.01 })

        let weightedMembers = [
            AAMemberV6(id: "me", name: "我", paid: 300, weight: 1),
            AAMemberV6(id: "a", name: "小王", paid: 0, weight: 2),
            AAMemberV6(id: "b", name: "小李", paid: 0, weight: 1)
        ]
        let weighted = FamilyV6Engine.settle(total: 300, members: weightedMembers)
        XCTAssertEqual(weighted.count, 2)
        XCTAssertEqual(weighted[0].fromName, "小王")
        XCTAssertEqual(weighted[0].amount, 150, accuracy: 0.01)
        XCTAssertEqual(weighted[1].fromName, "小李")
        XCTAssertEqual(weighted[1].amount, 75, accuracy: 0.01)
        XCTAssertTrue(FamilyV6Engine.settle(total: 0, members: members).isEmpty)
        XCTAssertTrue(FamilyV6Engine.settle(total: 300, members: []).isEmpty)
    }

    func testV60FamilyBillInviteCodec() {
        let bill = SharedBillV6(title: "周末火锅", total: 360, dateKey: key(daysAgo: 0),
                                payerName: "我", participants: ["我", "小王", "小李"], note: "AA")
        XCTAssertEqual(bill.perPerson, 120, accuracy: 0.01)
        XCTAssertTrue(bill.summary.contains("我 垫付"))
        let code = FamilyV6Engine.encodeBill(bill)
        XCTAssertTrue(code.hasPrefix(FamilyV6Engine.billPrefix))
        let decoded = FamilyV6Engine.decodeBill(code)
        XCTAssertEqual(decoded, bill)
        XCTAssertNil(FamilyV6Engine.decodeBill("LDG6-BILL-@@@"))
        XCTAssertNil(FamilyV6Engine.decodeBill("LDG5-BILL-abc"))
        let badBill = SharedBillV6(title: "坏账单", total: -10, dateKey: key(daysAgo: 0),
                                   payerName: "我", participants: ["我"])
        XCTAssertNil(FamilyV6Engine.decodeBill(FamilyV6Engine.encodeBill(badBill)))

        let state = familyState()
        let inviteCode = FamilyV6Engine.encodeInvite(state: state, ownerName: "我", familyName: "陈家")
        XCTAssertNotNil(inviteCode)
        XCTAssertTrue(inviteCode?.hasPrefix(FamilyV6Engine.invitePrefix) == true)
        let invite = FamilyV6Engine.decodeInvite(inviteCode ?? "")
        XCTAssertEqual(invite?.familyName, "陈家")
        XCTAssertEqual(invite?.ownerName, "我")
        XCTAssertEqual(invite?.memberNames, ["我", "妈妈", "弟弟"])
        XCTAssertEqual(invite?.sharedGoalName, "全家旅行基金")
        XCTAssertEqual(invite?.sharedGoalTarget ?? 0, 1000, accuracy: 0.01)
        XCTAssertEqual(invite?.sharedMonthlyBudget ?? 0, 1500, accuracy: 0.01)
        XCTAssertNil(FamilyV6Engine.decodeInvite("LDG6-FAM-@@@"))
        XCTAssertNil(FamilyV6Engine.decodeInvite("LDG6-BILL-abc"))
    }

    func testV60FamilyMonthlyReport() {
        let state = familyState()
        let data = makeData(txs: [
            tx("f1", 800, key(daysAgo: 0), note: "家庭聚餐", category: "food"),
            tx("f2", 3000, key(daysAgo: 0), note: "工资", category: "salary", type: .income)
        ])
        let report = FamilyV6Engine.monthlyReport(state: state, data: data, now: fixedNow)
        XCTAssertEqual(report.ym, String(key(daysAgo: 0).prefix(7)))
        XCTAssertEqual(report.memberCount, 3)
        XCTAssertEqual(report.sharedBudget, 1500, accuracy: 0.01)
        XCTAssertEqual(report.used, 800, accuracy: 0.01)
        XCTAssertEqual(report.remaining, 700, accuracy: 0.01)
        XCTAssertEqual(report.usedRatio, 0.5333, accuracy: 0.001)
        XCTAssertEqual(report.goalName, "全家旅行基金")
        XCTAssertEqual(report.goalTarget, 1000, accuracy: 0.01)
        XCTAssertEqual(report.goalProgress, 0.3, accuracy: 0.001)
        XCTAssertEqual(report.pendingSettlementAmount, 100, accuracy: 0.01)
        XCTAssertEqual(report.pendingSettlementCount, 1)
        XCTAssertEqual(report.topContributorName, "我")
        XCTAssertEqual(report.lines.count, 3)
        XCTAssertEqual(report.lines.first?.name, "我")
        XCTAssertEqual(report.lines.first?.fronted ?? 0, 400, accuracy: 0.01)
        XCTAssertTrue(report.summary.contains("家庭月报"))
        XCTAssertTrue(report.summary.contains("待结算 1 笔"))
        XCTAssertTrue(report.summary.contains("预算还剩"))
    }

    // MARK: 7. 系统生态 4.0

    func testV60SystemEcoStatus() {
        let txs = [
            tx("e1", 120, key(daysAgo: 0), note: "今天", category: "food"),
            tx("e2", 30, key(daysAgo: 1), note: "昨天", category: "transport"),
            tx("e3", 50, key(daysAgo: 10), note: "上周边界外", category: "food")
        ]
        let data = makeData(txs: txs, budget: 2000)
        let weekly = SystemEcoV6.weeklySpent(txs: txs, now: fixedNow)
        XCTAssertEqual(weekly.total, 150, accuracy: 0.01)
        XCTAssertEqual(weekly.count, 2)
        XCTAssertEqual(weekly.weekStartKey, "2027-01-11")
        XCTAssertEqual(weekly.weekEndKey, "2027-01-17")

        var settings = data.settings
        settings.liveActivityEnabled = true
        let status = SystemEcoV6.status(data: data, settings: settings, upcoming: 100, now: fixedNow)
        XCTAssertTrue(status.liveActivityOn)
        XCTAssertEqual(status.todaySpent, 120, accuracy: 0.01)
        XCTAssertEqual(status.monthSpent, 200, accuracy: 0.01)
        XCTAssertEqual(status.budget, 2000, accuracy: 0.01)
        XCTAssertEqual(status.budgetRemaining, 1800, accuracy: 0.01)
        XCTAssertEqual(status.weekly.total, 150, accuracy: 0.01)
        XCTAssertEqual(status.entries.count, 8)
        XCTAssertEqual(status.activeCount, 8)
        XCTAssertTrue(status.summary.contains("8 / 8"))
        XCTAssertTrue(status.summary.contains("实时活动已开启"))
        XCTAssertGreaterThan(status.safeToday, 0)
        XCTAssertTrue(SystemEcoV6.entries(liveActivityOn: true).allSatisfy { $0.isActive })
        XCTAssertEqual(SystemEcoV6.entries(liveActivityOn: false).filter(\.isActive).count, 7)
        XCTAssertEqual(SystemEcoV6.deepLink("receipt"), "xiaoman://receipt")
        XCTAssertEqual(SystemEcoV6.deepLink("coach5"), "xiaoman://coach5")

        settings.liveActivityEnabled = false
        let off = SystemEcoV6.status(data: data, settings: settings, upcoming: 0, now: fixedNow)
        XCTAssertFalse(off.liveActivityOn)
        XCTAssertEqual(off.activeCount, 7)
        XCTAssertTrue(off.summary.contains("实时活动待开启"))
    }

    // MARK: 8. 主题与动效 2.0

    func testV60ThemeMotionThemesAndShare() {
        let ids = Set(ThemeCatalog.packs.map(\.id))
        XCTAssertEqual(ThemeCatalog.packs.count, 12)
        XCTAssertTrue(["glacier", "cream", "sodaPop", "aurora"].allSatisfy { ids.contains($0) })
        XCTAssertEqual(ThemeMotionV6.seasons.count, 4)
        XCTAssertEqual(ThemeMotionV6.seasons.map(\.themeID), ["glacier", "cream", "sodaPop", "aurora"])
        XCTAssertTrue(ThemeMotionV6.seasons.allSatisfy { ids.contains($0.themeID) && !$0.tagline.isEmpty })
        XCTAssertEqual(ThemeMotionV6.templates.count, 3)
        XCTAssertTrue(ThemeMotionV6.templates.allSatisfy { $0.colorsHex.count == 3 })

        let data = makeData(txs: [tx("e1", 180, key(daysAgo: 0), note: "烤肉", category: "food")])
        let text = ThemeMotionV6.shareText(data: data, template: ThemeMotionV6.templates[0], nickname: "小陈", now: fixedNow)
        XCTAssertTrue(text.contains("冰透玻璃"))
        XCTAssertTrue(text.contains("小陈"))
        XCTAssertTrue(text.contains("支出 ¥180.00"))
        XCTAssertTrue(text.contains("把日子记成喜欢的样子"))
        XCTAssertTrue(ThemeMotionV6.shareTextAllThemesHint().contains("12 套"))

        XCTAssertNil(ThemeMotionV6.easterEgg(now: fixedNow))
        var comps = DateComponents()
        comps.year = 2026
        comps.month = 12
        comps.day = 25
        comps.hour = 12
        if let xmas = cal().date(from: comps) {
            let egg = ThemeMotionV6.easterEgg(now: xmas)
            XCTAssertEqual(egg?.title, "圣诞彩蛋")
            XCTAssertEqual(egg?.emoji, "🎄")
        } else {
            XCTFail("无法构造圣诞日期")
        }

        XCTAssertEqual(ThemeMotionV6.accentHexSuggestions(forThemeID: "glacier"), [0x3EA5FF, 0x6FD3FF, 0x5B8CFF, 0x7CD8F0])
        XCTAssertEqual(ThemeMotionV6.accentHexSuggestions(forThemeID: "unknown").count, 4)
    }

    // MARK: 9. 数据安全 4.0

    func testV60SecurityRotationAuditRedactAndPassword() {
        let files = [
            "Ledger-Backup-20261201-0900.lgb",
            "Ledger-Backup-20261220-0900.lgb",
            "Ledger-Backup-20261210-0900.lgb"
        ]
        let rotation = SecurityV6Engine.rotation(fileNames: files, keep: 2)
        XCTAssertEqual(rotation.kept, ["Ledger-Backup-20261220-0900.lgb", "Ledger-Backup-20261210-0900.lgb"])
        XCTAssertEqual(rotation.removed, ["Ledger-Backup-20261201-0900.lgb"])
        XCTAssertTrue(rotation.summary.contains("可清理 1 份"))
        let keepAll = SecurityV6Engine.rotation(fileNames: Array(files.prefix(2)), keep: 14)
        XCTAssertTrue(keepAll.removed.isEmpty)
        XCTAssertTrue(keepAll.summary.contains("全部保留"))
        XCTAssertEqual(SecurityV6Engine.rotation(fileNames: files, keep: 0).kept.count, 1)

        let good = makeData(txs: [tx("e1", 30, key(daysAgo: 0), note: "午饭", category: "food")])
        let audit = SecurityV6Engine.audit(data: good, backupsCount: 2)
        XCTAssertTrue(audit.isHealthy, audit.issues.joined(separator: "；"))
        XCTAssertEqual(audit.score, 100)
        XCTAssertEqual(audit.level, "非常安全")
        XCTAssertTrue(audit.summary.contains("数据体检 100 分"))

        let empty = LedgerData()
        let badAudit = SecurityV6Engine.audit(data: empty, backupsCount: 0)
        XCTAssertFalse(badAudit.isHealthy)
        XCTAssertGreaterThanOrEqual(badAudit.issues.count, 3)
        XCTAssertLessThan(badAudit.score, 100)
        XCTAssertTrue(badAudit.issues.contains { $0.contains("没有任何账户") })
        XCTAssertTrue(badAudit.issues.contains { $0.contains("示例账本") })

        let red = SecurityV6Engine.redactDiagnostics("联系 user@example.com / 13800138000 金额 ¥123.45")
        XCTAssertFalse(red.contains("user@example.com"))
        XCTAssertTrue(red.contains("***@***"))
        XCTAssertFalse(red.contains("13800138000"))
        XCTAssertTrue(red.contains("138****8000"))
        XCTAssertFalse(red.contains("123.45"))

        XCTAssertEqual(SecurityV6Engine.passwordStrength("").score, 0)
        XCTAssertTrue(SecurityV6Engine.passwordStrength("").label.contains("未设置"))
        XCTAssertEqual(SecurityV6Engine.passwordStrength("abc").label, "弱")
        XCTAssertEqual(SecurityV6Engine.passwordStrength("Abcd1234").score, 3)
        let strong = SecurityV6Engine.passwordStrength("Ledger@2026Strong")
        XCTAssertGreaterThanOrEqual(strong.score, 3)
        XCTAssertEqual(strong.label, "很强")
        let fileName = SecurityV6Engine.backupFileName(now: fixedNow)
        XCTAssertTrue(fileName.hasPrefix("Ledger-Backup-"))
        XCTAssertTrue(fileName.hasSuffix(".lgb"))
    }

    // MARK: 10. 发布与质量 3.0

    func testV60ReleaseQualityAndGates() {
        XCTAssertEqual(ReleaseQualityV6.version, "6.0.0")
        XCTAssertEqual(ReleaseQualityV6.build, 600)
        XCTAssertTrue(ReleaseQualityV6.releaseTitle.contains("十项工程"))
        XCTAssertEqual(ReleaseQualityV6.features.count, 10)
        XCTAssertEqual(ReleaseQualityV6.features.map(\.index), Array(1...10))
        XCTAssertEqual(ReleaseQualityV6.totalAutomationTests, 86)
        XCTAssertEqual(ReleaseQualityV6.qaChecklist.count, 11)
        XCTAssertEqual(ReleaseQualityV6.appStoreHighlights().count, 6)
        let summary = ReleaseQualityV6.summaryText(nickname: "小陈", now: fixedNow)
        XCTAssertTrue(summary.contains("Ledger v6.0.0（Build 600）"))
        XCTAssertTrue(summary.contains("十项工程全部就位"))
        XCTAssertTrue(summary.contains("小陈"))

        let data = makeData(txs: [tx("e1", 30, key(daysAgo: 1), note: "午饭", category: "food")])
        var settings = data.settings
        settings.liveActivityEnabled = true
        let gates = ReleaseQualityV6.gates(data: data, backupsCount: 2, settings: settings, privacyMaskOn: false, now: fixedNow)
        XCTAssertEqual(gates.count, 8)
        XCTAssertEqual(gates.filter(\.isRequired).count, 5)
        XCTAssertTrue(gates.filter(\.isRequired).allSatisfy(\.passed))
        XCTAssertFalse(gates.first { $0.id == "privacy" }?.passed ?? true)
        XCTAssertTrue(gates.first { $0.id == "live" }?.passed == true)
        let gateText = ReleaseQualityV6.gateSummary(gates)
        XCTAssertTrue(gateText.contains("必选门禁 5/5"))
        XCTAssertTrue(gateText.contains("可以发布"))

        let badData = LedgerData()
        let badGates = ReleaseQualityV6.gates(data: badData, backupsCount: 0, settings: badData.settings, privacyMaskOn: false, now: fixedNow)
        XCTAssertFalse(badGates.filter(\.isRequired).allSatisfy(\.passed))
        XCTAssertTrue(ReleaseQualityV6.gateSummary(badGates).contains("待完成"))
    }

    // MARK: 11. Store 规则沙盒 → 应用 → 撤销闭环

    func testV60StoreRuleSandboxUndo() throws {
        let dir = makeTempDir()
        let repo = JSONFileLedgerRepository(fileURL: dir.appendingPathComponent("Ledger.json"))
        let data = makeData(txs: [tx("s1", 18, key(daysAgo: 0), note: "瑞幸咖啡 生椰拿铁", category: "food")])
        try repo.save(data)
        let store = LedgerStore(repository: repo, now: { self.fixedNow }, bookFileURL: dir.appendingPathComponent("Bookshelf.json"))
        XCTAssertEqual(store.data.transactions.count, 1)

        let invalid = AutomationRule(name: "", field: .merchant, keyword: "瑞幸", actionCategoryId: "fun")
        XCTAssertNotNil(store.saveAutomationRule(invalid))
        XCTAssertTrue(store.automationRules.isEmpty)

        let rule = AutomationRule(name: "瑞幸改娱乐", field: .merchant, keyword: "瑞幸", actionCategoryId: "fun")
        XCTAssertNil(store.saveAutomationRule(rule))
        XCTAssertEqual(store.automationRules.count, 1)
        let ruleID = store.automationRules[0].id

        let report = store.ruleSandbox()
        XCTAssertEqual(report.scanned, 1)
        XCTAssertEqual(report.affected, 1)
        XCTAssertEqual(report.unchanged, 0)
        XCTAssertEqual(report.items.first?.changed, true)
        XCTAssertEqual(report.items.first?.newCategoryId, "fun")

        let applied = store.applyRuleSandboxToHistory()
        XCTAssertEqual(applied, 1)
        XCTAssertEqual(store.data.transactions.first?.categoryId, "fun")
        XCTAssertTrue(store.canUndoRuleApply)

        XCTAssertTrue(store.undoRuleApply())
        XCTAssertEqual(store.data.transactions.first?.categoryId, "food")
        XCTAssertFalse(store.canUndoRuleApply)
        XCTAssertFalse(store.undoRuleApply())

        store.toggleAutomationRule(id: ruleID, enabled: false)
        XCTAssertEqual(store.ruleSandbox().affected, 0)
        store.toggleAutomationRule(id: ruleID, enabled: true)
        XCTAssertEqual(store.ruleSandbox().affected, 1)
        store.deleteAutomationRule(id: ruleID)
        XCTAssertTrue(store.automationRules.isEmpty)
    }
}