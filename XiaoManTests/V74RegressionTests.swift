import XCTest
@testable import XiaoManLedger

// MARK: - v7.4 工程回归：记一笔 2.0 / 保存筛选 / 自然语言搜索 / 图表 / 规则 2.0 / CSV 预览 / 现金流预测 / 续签管家 / 真机验收 / 性能门禁 / 色盲调色板

@MainActor
final class V74MemoryRepository: LedgerRepository {
    var ledger: LedgerData
    init(_ ledger: LedgerData) { self.ledger = ledger }
    func load() throws -> LedgerData? { ledger }
    func save(_ data: LedgerData) throws { ledger = data }
    func clear() throws { ledger = LedgerData() }
}

@MainActor
final class V74RegressionTests: XCTestCase {

    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000) // 2027-01-15 08:00 UTC

    // MARK: Fixtures

    private func makeCategories() -> [LedgerCategory] {
        [
            LedgerCategory(id: "food", name: "餐饮", icon: "🍜", colorHex: "#FF9F0A", type: .expense, budget: 800),
            LedgerCategory(id: "transport", name: "交通", icon: "🚌", colorHex: "#5AB8FF", type: .expense),
            LedgerCategory(id: "shopping", name: "购物", icon: "🛍️", colorHex: "#AF52DE", type: .expense),
            LedgerCategory(id: "salary", name: "工资", icon: "💰", colorHex: "#56D6B8", type: .income)
        ]
    }

    private func makeAccounts() -> [LedgerAccount] {
        [
            LedgerAccount(id: "wx", name: "微信钱包", type: .virtual, icon: "💬", colorHex: "#5AB8FF", initial: 2000, creditLimit: 0),
            LedgerAccount(id: "bank", name: "银行卡", type: .debit, icon: "🏦", colorHex: "#34C759", initial: 5000, creditLimit: 0)
        ]
    }

    private func makeData(txs: [Tx] = [], lastAccountId: String? = "wx") -> LedgerData {
        LedgerData(transactions: txs, accounts: makeAccounts(), categories: makeCategories(), goals: [], recurring: [],
                   settings: LedgerSettings(isSample: false, lastAccountId: lastAccountId, totalBudget: 2000))
    }

    private func tx(_ id: String, _ amount: Double, _ date: String, note: String = "", category: String? = "food",
                    type: TxType = .expense, account: String = "wx", createdAt: Date? = nil) -> Tx {
        Tx(id: id, type: type, amount: amount, categoryId: category, accountId: account, toAccountId: nil,
           date: date, note: note, goalId: nil, recurringId: nil, createdAt: createdAt ?? fixedNow, currency: nil, originalAmount: nil)
    }

    private func day(_ y: Int, _ m: Int, _ d: Int, hour: Int = 12) -> Date {
        var comps = DateComponents()
        comps.year = y; comps.month = m; comps.day = d; comps.hour = hour; comps.minute = 0; comps.second = 0
        return DateKey.calendar.date(from: comps) ?? Date(timeIntervalSince1970: 1_800_000_000)
    }

    private func tempDir() -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("LedgerV74Tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func makeStore(data: LedgerData) -> LedgerStore {
        let dir = tempDir()
        let repo = V74MemoryRepository(data)
        let now = fixedNow
        return LedgerStore(repository: repo, now: { now }, bookFileURL: dir.appendingPathComponent("Ledger.json"),
                           autoBackupDir: dir.appendingPathComponent("AutoBackups", isDirectory: true))
    }

    private func freshDefaults() -> UserDefaults {
        let name = "LedgerV74Tests-\(UUID().uuidString)"
        return UserDefaults(suiteName: name)!
    }

    // MARK: 1. 金额表达式：四则运算与优先级

    func testV74ExpressionPrecedenceAndOperators() {
        let a = LedgerExpressionV74.evaluate("12+8")
        XCTAssertEqual(a.value, 20, accuracy: 0.001)
        XCTAssertEqual(a.formatted, "20")
        XCTAssertTrue(a.isComplete)
        XCTAssertTrue(a.hasOperator)
        XCTAssertNil(a.error)

        XCTAssertEqual(LedgerExpressionV74.evaluate("35-6").value, 29, accuracy: 0.001)
        XCTAssertEqual(LedgerExpressionV74.evaluate("12×3").value, 36, accuracy: 0.001)
        XCTAssertEqual(LedgerExpressionV74.evaluate("100÷4").value, 25, accuracy: 0.001)
        XCTAssertEqual(LedgerExpressionV74.evaluate("2+3×4").value, 14, accuracy: 0.001)
        XCTAssertEqual(LedgerExpressionV74.evaluate("0.1+0.2").value, 0.3, accuracy: 0.001)
        XCTAssertEqual(LedgerExpressionV74.evaluate("1,200+300").value, 1500, accuracy: 0.001)

        let negative = LedgerExpressionV74.evaluate("5-9")
        XCTAssertEqual(negative.value, 0, accuracy: 0.001, "结果不允许为负，钳制到 0")
        XCTAssertEqual(negative.formatted, "0")
    }

    // MARK: 2. 金额表达式：非法 / 除零 / 尾随运算符

    func testV74ExpressionInvalidTrailingDivision() {
        let empty = LedgerExpressionV74.evaluate("")
        XCTAssertEqual(empty.value, 0)
        XCTAssertFalse(empty.isComplete)
        XCTAssertNil(empty.error)

        let trailing = LedgerExpressionV74.evaluate("12+")
        XCTAssertFalse(trailing.isComplete)
        XCTAssertEqual(trailing.error, "incomplete")
        XCTAssertEqual(trailing.value, 12, accuracy: 0.001, "尾随运算符时先给出当前结果")

        let trailingMul = LedgerExpressionV74.evaluate("12×3+")
        XCTAssertFalse(trailingMul.isComplete)
        XCTAssertEqual(trailingMul.value, 36, accuracy: 0.001)

        let divideZero = LedgerExpressionV74.evaluate("10÷0")
        XCTAssertEqual(divideZero.error, "invalid")
        XCTAssertFalse(divideZero.isComplete)
        XCTAssertEqual(divideZero.value, 0)

        XCTAssertEqual(LedgerExpressionV74.evaluate("abc").error, "invalid")
        XCTAssertEqual(LedgerExpressionV74.evaluate("1.2.3").error, "invalid")
        XCTAssertEqual(LedgerExpressionV74.evaluate("+").error, "incomplete")
    }

    // MARK: 3. 金额表达式：键盘输入规则

    func testV74ExpressionAppendRules() {
        XCTAssertEqual(LedgerExpressionV74.append("+", to: ""), "", "开头不能是运算符")
        XCTAssertEqual(LedgerExpressionV74.append(".", to: ""), "0.")
        XCTAssertEqual(LedgerExpressionV74.append("0", to: ""), "0")
        XCTAssertEqual(LedgerExpressionV74.append("5", to: "0"), "5")
        XCTAssertEqual(LedgerExpressionV74.append("2", to: "1"), "12")
        XCTAssertEqual(LedgerExpressionV74.append("×", to: "12"), "12×")
        XCTAssertEqual(LedgerExpressionV74.append("3", to: "12×"), "12×3")
        XCTAssertEqual(LedgerExpressionV74.append("×", to: "12+"), "12×", "连续运算符替换而不是叠加")
        XCTAssertEqual(LedgerExpressionV74.append("+", to: "12×3"), "12×3+")
        XCTAssertEqual(LedgerExpressionV74.append("⌫", to: "12×"), "12")
        XCTAssertEqual(LedgerExpressionV74.append("AC", to: "12+8"), "")
        XCTAssertEqual(LedgerExpressionV74.append("=", to: "12+8"), "12+8")

        var decimal = "0."
        decimal = LedgerExpressionV74.append("0", to: decimal)
        decimal = LedgerExpressionV74.append("5", to: decimal)
        XCTAssertEqual(decimal, "0.05")
        XCTAssertEqual(LedgerExpressionV74.append("9", to: decimal), "0.05", "最多两位小数")
        XCTAssertEqual(LedgerExpressionV74.append(".", to: "12"), "12.")
        XCTAssertEqual(LedgerExpressionV74.append(".", to: "12.3"), "12.3", "同一数字不能出现两个小数点")
        XCTAssertEqual(LedgerExpressionV74.append("0", to: "12+"), "12+0")
        XCTAssertEqual(LedgerExpressionV74.append("9", to: "12+0"), "12+9")
    }

    // MARK: 4. TxDraft 表达式兼容与旧小数行为

    func testV74TxDraftUsesExpressionAndLegacyDecimal() {
        var draft = TxDraft.new()
        for key in ["1", "2", "+", "8"] { draft.press(key) }
        XCTAssertEqual(draft.amountText, "12+8")
        XCTAssertTrue(draft.expression.hasOperator)
        XCTAssertEqual(draft.amount, 20, accuracy: 0.001)
        XCTAssertEqual(draft.expression.formatted, "20")

        var legacy = TxDraft.new()
        for key in ["1", "2", ".", "3", "4", "5", "6"] { legacy.press(key) }
        XCTAssertEqual(legacy.amountText, "12.34")
        XCTAssertEqual(legacy.amount, 12.34, accuracy: 0.001)
        XCTAssertFalse(legacy.expression.hasOperator)

        var zero = TxDraft.new()
        zero.press("."); zero.press("0"); zero.press("0"); zero.press("0"); zero.press("5")
        XCTAssertEqual(zero.amountText, "0.00")
        zero.press("⌫"); zero.press("5")
        XCTAssertEqual(zero.amountText, "0.05")
        XCTAssertEqual(zero.amount, 0.05, accuracy: 0.001)
    }

    // MARK: 5. 智能记账记忆

    func testV74SmartEntryMemorySuggestion() {
        let data = makeData(txs: [
            tx("t1", 12, "2026-12-01", note: "食堂早餐", category: "food", account: "wx"),
            tx("t2", 15, "2026-12-03", note: "食堂午餐", category: "food", account: "wx"),
            tx("t3", 8, "2026-12-05", note: "地铁", category: "transport", account: "wx")
        ])

        let exact = SmartEntryMemoryV74.suggest(type: .expense, note: "  食堂早餐 ", data: data)
        XCTAssertEqual(exact?.categoryId, "food")
        XCTAssertEqual(exact?.reason, "sameNote")
        XCTAssertEqual(exact?.score, 100)

        let similar = SmartEntryMemoryV74.suggest(type: .expense, note: "食堂", data: data)
        XCTAssertEqual(similar?.categoryId, "food")
        XCTAssertEqual(similar?.reason, "similarNote")
        XCTAssertEqual(similar?.score, 90)

        let lastAccount = SmartEntryMemoryV74.suggest(type: .expense, note: "星巴克", data: data)
        XCTAssertEqual(lastAccount?.categoryId, "transport", "无匹配时取该账户最近一笔的分类")
        XCTAssertEqual(lastAccount?.reason, "lastAccount")
        XCTAssertEqual(lastAccount?.score, 60)

        let bankFallback = SmartEntryMemoryV74.suggest(type: .expense, note: "星巴克", data: data, accountId: "bank")
        XCTAssertEqual(bankFallback?.categoryId, "transport")
        XCTAssertEqual(bankFallback?.reason, "recent")
        XCTAssertEqual(bankFallback?.score, 40)

        XCTAssertNil(SmartEntryMemoryV74.suggest(type: .transfer, note: "转账", data: data))
        XCTAssertNil(SmartEntryMemoryV74.suggest(type: .expense, note: "咖啡", data: makeData()))
        XCTAssertEqual(SmartEntryMemoryV74.lastUsedAccount(data: data), "wx")
        XCTAssertEqual(SmartEntryMemoryV74.lastUsedCategoryId(type: .expense, data: data), "transport")
        XCTAssertNil(SmartEntryMemoryV74.lastUsedCategoryId(type: .transfer, data: data))
    }

    // MARK: 6. 保存筛选：新增 / 同名更新 / 上限 / 删除

    func testV74SavedSearchAddUpdateRemoveCap() {
        var items: [SavedSearchV74] = []
        var empty = SearchFilter()
        XCTAssertNil(SavedSearchStoreV74.add(name: "空", filter: empty, to: &items))
        var foodFilter = SearchFilter(); foodFilter.categoryId = "food"
        XCTAssertNil(SavedSearchStoreV74.add(name: "   ", filter: foodFilter, to: &items))

        let first = SavedSearchStoreV74.add(name: "餐饮", filter: foodFilter, to: &items)
        XCTAssertNotNil(first)
        XCTAssertEqual(items.count, 1)
        XCTAssertTrue(first?.id.hasPrefix("sf_") ?? false)

        var updatedFilter = foodFilter; updatedFilter.minAmount = 50; updatedFilter.query = "咖啡"
        let updated = SavedSearchStoreV74.add(name: "餐饮", filter: updatedFilter, to: &items)
        XCTAssertEqual(items.count, 1, "同名筛选更新而不是新增")
        XCTAssertEqual(updated?.filter.minAmount, 50)
        XCTAssertEqual(updated?.filter.query, "咖啡")
        XCTAssertEqual(items.first?.id, first?.id)

        for i in 0..<15 {
            var f = SearchFilter(); f.query = "关键词\(i)"; f.minAmount = Double(i + 1)
            SavedSearchStoreV74.add(name: "筛选\(i)", filter: f, to: &items)
        }
        XCTAssertEqual(items.count, SavedSearchStoreV74.maxCount)
        XCTAssertEqual(items.first?.name, "筛选14")

        if let id = items.first?.id {
            SavedSearchStoreV74.remove(id: id, from: &items)
            XCTAssertEqual(items.count, SavedSearchStoreV74.maxCount - 1)
            XCTAssertFalse(items.contains { $0.id == id })
        }
    }

    // MARK: 7. 保存筛选：持久化 + 账户组合搜索

    func testV74SavedSearchRoundTripAndAccountFilter() throws {
        let suite = freshDefaults()
        defer { suite.removeObject(forKey: SavedSearchStoreV74.key) }
        XCTAssertTrue(SavedSearchStoreV74.load(from: suite).isEmpty)

        let filter = SearchFilter(query: "咖啡", tag: nil, type: .expense, categoryId: "food",
                                  accountId: "wx", from: "2026-12-01", to: "2026-12-31", minAmount: 5, maxAmount: 50)
        var items: [SavedSearchV74] = []
        let added = SavedSearchStoreV74.add(name: "微信餐饮咖啡", filter: filter, to: &items, now: fixedNow)
        XCTAssertNotNil(added)
        SavedSearchStoreV74.save(items, to: suite)

        let loaded = SavedSearchStoreV74.load(from: suite)
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded.first?.name, "微信餐饮咖啡")
        XCTAssertEqual(loaded.first?.filter, filter)

        let roundTrip = try JSONDecoder().decode(SearchFilter.self, from: JSONEncoder().encode(filter))
        XCTAssertEqual(roundTrip, filter)
        XCTAssertTrue(SavedSearchStoreV74.summary(filter).contains("wx"))
        XCTAssertGreaterThan(SavedSearchStoreV74.summary(filter).count, 8)

        let data = makeData(txs: [
            tx("t1", 20, "2026-12-20", note: "咖啡", category: "food", account: "wx"),
            tx("t2", 20, "2026-12-20", note: "咖啡", category: "food", account: "bank"),
            tx("t3", 10, "2026-12-20", note: "地铁", category: "transport", account: "wx")
        ])
        let results = LedgerSearch.filter(data.transactions, filter: filter, data: data)
        XCTAssertEqual(results.map(\.id), ["t1"])
        var accountOnly = SearchFilter(); accountOnly.accountId = "bank"
        XCTAssertEqual(LedgerSearch.filter(data.transactions, filter: accountOnly, data: data).map(\.id), ["t2"])
        XCTAssertFalse(accountOnly.isEmpty)
        XCTAssertTrue(SearchFilter().isEmpty)
    }

    // MARK: 8. 自然语言搜索解析

    func testV74NaturalSearchParserChinese() {
        let now = day(2026, 12, 28)
        let today = DateKey.todayKey(now: now)
        let yesterday = DateKey.key(from: DateKey.addDays(-1, to: now))
        let prevYM = DateKey.shiftMonth(DateKey.currentYM(now: now), by: -1)

        XCTAssertTrue(NaturalSearchParserV74.parse("", now: now).isEmpty)

        let a = NaturalSearchParserV74.parse("昨天 支出 餐饮 #聚餐 大于100", now: now)
        XCTAssertEqual(a.type, .expense)
        XCTAssertEqual(a.tag, "聚餐")
        XCTAssertEqual(a.from, yesterday)
        XCTAssertEqual(a.to, yesterday)
        XCTAssertEqual(a.minAmount ?? -1, 100, accuracy: 0.001)
        XCTAssertEqual(a.query, "餐饮")

        let b = NaturalSearchParserV74.parse("上个月 收入 1000到2000", now: now)
        XCTAssertEqual(b.type, .income)
        XCTAssertEqual(b.from, prevYM + "-01")
        XCTAssertEqual(b.to, prevYM + String(format: "-%02d", DateKey.daysInMonth(prevYM)))
        XCTAssertEqual(b.minAmount ?? -1, 1000, accuracy: 0.001)
        XCTAssertEqual(b.maxAmount ?? -1, 2000, accuracy: 0.001)
        XCTAssertTrue(b.query.isEmpty)

        let c = NaturalSearchParserV74.parse("今天 小于50 交通", now: now)
        XCTAssertNil(c.type)
        XCTAssertEqual(c.from, today)
        XCTAssertEqual(c.to, today)
        XCTAssertEqual(c.maxAmount ?? -1, 50, accuracy: 0.001)
        XCTAssertEqual(c.query, "交通")

        let d = NaturalSearchParserV74.parse("近7天", now: now)
        XCTAssertEqual(d.from, DateKey.key(from: DateKey.addDays(-6, to: now)))
        XCTAssertEqual(d.to, today)
    }

    // MARK: 9. 可交互图表：日序列与点选明细

    func testV74ChartDailySeriesAndSelection() {
        let txs = [
            tx("t1", 20, "2026-12-02", note: "午饭", category: "food"),
            tx("t2", 100, "2026-12-02", note: "兼职", category: "salary", type: .income),
            tx("t3", 30, "2026-12-04", note: "打车", category: "transport"),
            tx("t4", 15, "2026-11-30", note: "上月", category: "food")
        ]
        let points = ChartEngineV74.dailySeries(transactions: txs, from: "2026-12-01", to: "2026-12-05")
        XCTAssertEqual(points.count, 5)
        XCTAssertEqual(points.first?.dayKey, "2026-12-01")
        XCTAssertEqual(points.last?.dayKey, "2026-12-05")
        XCTAssertEqual(points[0].net, 0, accuracy: 0.001)
        XCTAssertEqual(points[1].expense, 20, accuracy: 0.001)
        XCTAssertEqual(points[1].income, 100, accuracy: 0.001)
        XCTAssertEqual(points[1].net, 80, accuracy: 0.001)
        XCTAssertEqual(points[3].expense, 30, accuracy: 0.001)
        XCTAssertEqual(points[3].net, -30, accuracy: 0.001)

        let dayTxs = ChartEngineV74.transactions(on: "2026-12-02", in: txs)
        XCTAssertEqual(dayTxs.count, 2)
        XCTAssertEqual(Set(dayTxs.map(\.id)), ["t1", "t2"])
        XCTAssertTrue(ChartEngineV74.transactions(on: "2026-12-03", in: txs).isEmpty)
    }

    // MARK: 10. 可交互图表：分类排行与占比

    func testV74ChartCategoryBreakdown() {
        let data = makeData()
        let txs = [
            tx("t1", 60, "2026-12-01", note: "午餐", category: "food"),
            tx("t2", 40, "2026-12-02", note: "晚午餐", category: "transport"),
            tx("t3", 100, "2026-12-03", note: "工资", category: "salary", type: .income),
            tx("t4", 25, "2026-12-04", note: "咖啡", category: "food")
        ]
        let slices = ChartEngineV74.categoryBreakdown(transactions: txs, from: "2026-12-01", to: "2026-12-31", type: .expense, data: data)
        XCTAssertEqual(slices.count, 2)
        XCTAssertEqual(slices.first?.id, "food")
        XCTAssertEqual(slices.first?.name, "餐饮")
        XCTAssertEqual(slices.first?.amount ?? 0, 85, accuracy: 0.001)
        XCTAssertEqual(slices.first?.share ?? 0, 0.68, accuracy: 0.001)
        XCTAssertEqual(slices.first?.count, 2)
        XCTAssertEqual(slices.last?.id, "transport")
        XCTAssertEqual(slices.last?.share ?? 0, 0.32, accuracy: 0.001)
        XCTAssertEqual(slices.reduce(0.0) { $0 + $1.share }, 1.0, accuracy: 0.001)
        XCTAssertTrue(ChartEngineV74.categoryBreakdown(transactions: [], from: "2026-12-01", to: "2026-12-31", type: .expense, data: data).isEmpty)
    }

    // MARK: 11. 可交互图表：环比与同比

    func testV74ChartComparisonMomYoy() {
        let txs = [
            tx("t1", 120, "2026-12-10", note: "本月支出", category: "food"),
            tx("t2", 600, "2026-12-12", note: "本月收入", category: "salary", type: .income),
            tx("t3", 100, "2026-11-10", note: "上月支出", category: "food"),
            tx("t4", 500, "2026-11-12", note: "上月收入", category: "salary", type: .income),
            tx("t5", 80, "2025-12-10", note: "去年支出", category: "food"),
            tx("t6", 1000, "2025-12-12", note: "去年收入", category: "salary", type: .income)
        ]
        let c = ChartEngineV74.comparison(transactions: txs, ym: "2026-12")
        XCTAssertEqual(c.currentYM, "2026-12")
        XCTAssertEqual(c.previousYM, "2026-11")
        XCTAssertEqual(c.sameMonthLastYear, "2025-12")
        XCTAssertEqual(c.currentExpense, 120, accuracy: 0.001)
        XCTAssertEqual(c.previousExpense, 100, accuracy: 0.001)
        XCTAssertEqual(c.currentIncome, 600, accuracy: 0.001)
        XCTAssertEqual(c.expenseChange ?? 0, 0.2, accuracy: 0.001)
        XCTAssertEqual(c.incomeChange ?? 0, 0.2, accuracy: 0.001)
        XCTAssertEqual(c.lastYearExpense, 80, accuracy: 0.001)
        XCTAssertEqual(c.yoyExpenseChange ?? 0, 0.5, accuracy: 0.001)
        XCTAssertEqual(c.yoyIncomeChange ?? 0, -0.4, accuracy: 0.001)
        XCTAssertEqual(c.momLabel, "2026-11 → 2026-12")
        XCTAssertEqual(c.yoyLabel, "2025-12 → 2026-12")

        let totals = ChartEngineV74.totals(txs, ym: "2026-12")
        XCTAssertEqual(totals.expense, 120, accuracy: 0.001)
        XCTAssertEqual(totals.income, 600, accuracy: 0.001)
        XCTAssertNil(ChartEngineV74.change(50, from: 0), "上期为 0 不计算百分比")
        XCTAssertEqual(ChartEngineV74.change(75, from: 50) ?? 0, 0.5, accuracy: 0.001)
    }

    // MARK: 12. 规则 2.0：多条件组合匹配

    func testV74RuleMatchingMultiCondition() {
        let date = "2026-12-28"
        let weekday = DateKey.weekdayIndex(date)
        var rule = SmartRuleV74(id: "r1", name: "咖啡规则", enabled: true, type: .expense,
                                keywords: ["咖啡", "奶茶"], regex: "瑞幸|星巴克", minAmount: 10, maxAmount: 50,
                                accountId: "wx", weekdays: [weekday], targetCategoryId: "food", priority: 10)
        let hit = tx("t1", 18, date, note: "瑞幸咖啡", category: "transport", account: "wx")
        XCTAssertTrue(SmartRuleEngineV74.match(rule: rule, tx: hit))

        XCTAssertFalse(SmartRuleEngineV74.match(rule: rule, tx: tx("t2", 18, date, note: "瑞幸咖啡", category: "transport", type: .income)))
        XCTAssertFalse(SmartRuleEngineV74.match(rule: rule, tx: tx("t3", 18, date, note: "瑞幸果汁", category: "transport")), "关键词不命中")
        XCTAssertFalse(SmartRuleEngineV74.match(rule: rule, tx: tx("t4", 18, date, note: "奶茶小铺", category: "transport")), "正则不命中")
        XCTAssertFalse(SmartRuleEngineV74.match(rule: rule, tx: tx("t5", 5, date, note: "瑞幸咖啡", category: "transport")), "金额低于下限")
        XCTAssertFalse(SmartRuleEngineV74.match(rule: rule, tx: tx("t6", 55, date, note: "瑞幸咖啡", category: "transport")), "金额高于上限")
        XCTAssertFalse(SmartRuleEngineV74.match(rule: rule, tx: tx("t7", 18, date, note: "瑞幸咖啡", category: "transport", account: "bank")), "账户不匹配")
        XCTAssertFalse(SmartRuleEngineV74.match(rule: rule, tx: tx("t8", 18, "2026-12-29", note: "瑞幸咖啡", category: "transport")), "星期不匹配")

        rule.enabled = false
        XCTAssertFalse(SmartRuleEngineV74.match(rule: rule, tx: hit), "停用规则不匹配")
        rule.enabled = true
        rule.weekdays = []
        rule.regex = ""
        XCTAssertTrue(SmartRuleEngineV74.match(rule: rule, tx: hit), "可选条件留空时不限制")
        XCTAssertTrue(SmartRuleEngineV74.validateRegex("^[0-9]+$"))
        XCTAssertFalse(SmartRuleEngineV74.validateRegex("("))
        XCTAssertTrue(SmartRuleEngineV74.validateRegex(""))
        XCTAssertEqual(SmartRuleEngineV74.normalizedKeywords("咖啡，奶茶、咖啡; 茶\n"), ["咖啡", "奶茶", "茶"])
    }

    // MARK: 13. 规则 2.0：优先级与推荐模板

    func testV74RulePriorityAndTemplates() {
        let data = makeData()
        let low = SmartRuleV74(id: "low", name: "兜底", keywords: ["咖啡"], targetCategoryId: "shopping", priority: 200)
        let high = SmartRuleV74(id: "high", name: "优先", keywords: ["咖啡"], targetCategoryId: "food", priority: 10)
        let sameA = SmartRuleV74(id: "a", name: "A", keywords: ["地铁"], targetCategoryId: "transport", priority: 50)
        let sameB = SmartRuleV74(id: "b", name: "B", keywords: ["地铁"], targetCategoryId: "shopping", priority: 50)
        let ordered = SmartRuleEngineV74.ordered([low, sameA, high, sameB])
        XCTAssertEqual(ordered.map(\.id), ["high", "a", "b", "low"])
        let target = tx("t1", 18, "2026-12-28", note: "咖啡", category: "transport")
        XCTAssertEqual(SmartRuleEngineV74.firstMatch(rules: [low, high], tx: target)?.id, "high")
        XCTAssertEqual(SmartRuleEngineV74.firstMatch(rules: [sameA, sameB], tx: tx("t2", 5, "2026-12-28", note: "地铁", category: "food"))?.id, "a")

        let templates = SmartRuleEngineV74.makeTemplates(data: data)
        XCTAssertEqual(templates.count, 4)
        XCTAssertEqual(Set(templates.map(\.id)), ["tpl_food", "tpl_transport", "tpl_shopping", "tpl_salary"])
        XCTAssertEqual(templates.first { $0.id == "tpl_food" }?.targetCategoryId, "food")
        XCTAssertTrue(templates.first { $0.id == "tpl_food" }?.keywords.contains("咖啡") ?? false)
        XCTAssertEqual(templates.first { $0.id == "tpl_salary" }?.type, .income)

        let limited = makeDataWithCategories([LedgerCategory(id: "food", name: "餐饮", icon: "🍜", colorHex: "#FF9F0A", type: .expense),
                                              LedgerCategory(id: "salary", name: "工资", icon: "💰", colorHex: "#56D6B8", type: .income)])
        XCTAssertEqual(SmartRuleEngineV74.makeTemplates(data: limited).count, 2)

        var rules: [SmartRuleV74] = []
        var blank = SmartRuleV74(id: "", name: "新规则", targetCategoryId: "food")
        let inserted = SmartRuleStoreV74.upsert(blank, into: &rules)
        XCTAssertTrue(inserted.id.hasPrefix("rule_"))
        XCTAssertEqual(rules.count, 1)
        blank.id = inserted.id; blank.name = "改名"
        SmartRuleStoreV74.upsert(blank, into: &rules)
        XCTAssertEqual(rules.count, 1)
        XCTAssertEqual(rules.first?.name, "改名")
        SmartRuleStoreV74.remove(id: inserted.id, from: &rules)
        XCTAssertTrue(rules.isEmpty)
    }

    private func makeDataWithCategories(_ categories: [LedgerCategory]) -> LedgerData {
        LedgerData(transactions: [], accounts: makeAccounts(), categories: categories, goals: [], recurring: [],
                   settings: LedgerSettings(isSample: false, totalBudget: 1000))
    }

    // MARK: 14. 规则 2.0：沙盒预演 / 批量应用 / 撤销

    func testV74RulePreviewApplyAndStoreUndo() {
        let txs = [
            tx("t1", 18, "2026-12-28", note: "瑞幸咖啡", category: "transport"),
            tx("t2", 15, "2026-12-27", note: "食堂午餐", category: "transport"),
            tx("t3", 60, "2026-12-26", note: "咖啡豆", category: "food")
        ]
        let rules = [
            SmartRuleV74(id: "r1", name: "咖啡归类", keywords: ["咖啡"], targetCategoryId: "food", priority: 10),
            SmartRuleV74(id: "r2", name: "食堂归类", keywords: ["食堂"], targetCategoryId: "food", priority: 20)
        ]
        let preview = SmartRuleEngineV74.preview(rules: rules, transactions: txs, categories: makeCategories())
        XCTAssertEqual(Set(preview.map(\.txId)), ["t1", "t2"])
        XCTAssertEqual(preview.count, 2, "已在目标分类的 t3 不应重复应用")
        XCTAssertEqual(preview.first { $0.txId == "t1" }?.ruleId, "r1")
        XCTAssertEqual(preview.first { $0.txId == "t1" }?.fromCategoryId, "transport")
        XCTAssertEqual(preview.first { $0.txId == "t1" }?.toCategoryId, "food")

        var data = makeData(txs: txs)
        let apps = SmartRuleEngineV74.apply(rules: rules, to: &data)
        XCTAssertEqual(apps.count, 2)
        XCTAssertEqual(data.transactions.first { $0.id == "t1" }?.categoryId, "food")
        XCTAssertEqual(data.transactions.first { $0.id == "t2" }?.categoryId, "food")
        XCTAssertEqual(data.transactions.first { $0.id == "t3" }?.categoryId, "food")

        let store = makeStore(data: makeData(txs: txs))
        XCTAssertFalse(store.canUndoSmartRulesV74)
        let applied = store.applySmartRulesV74(rules)
        XCTAssertEqual(applied, 2)
        XCTAssertTrue(store.canUndoSmartRulesV74)
        XCTAssertEqual(store.data.transactions.first { $0.id == "t1" }?.categoryId, "food")
        XCTAssertEqual(store.data.transactions.first { $0.id == "t2" }?.categoryId, "food")
        XCTAssertTrue(store.undoSmartRulesV74())
        XCTAssertFalse(store.canUndoSmartRulesV74)
        XCTAssertEqual(store.data.transactions.first { $0.id == "t1" }?.categoryId, "transport")
        XCTAssertEqual(store.data.transactions.first { $0.id == "t2" }?.categoryId, "transport")
        XCTAssertEqual(store.data.transactions.first { $0.id == "t3" }?.categoryId, "food")
        XCTAssertFalse(store.undoSmartRulesV74())
        XCTAssertEqual(store.applySmartRulesV74([]), 0)
    }

    // MARK: 15. CSV 解析 / 表头映射 / 日期金额解析

    func testV74CSVParserAndMapping() {
        let rows = CSVImportV74.parseRows("a,b\n\"x,y\",\"he said \"\"hi\"\"\"\n1,2")
        XCTAssertEqual(rows.count, 3)
        XCTAssertEqual(rows[1], ["x,y", "he said \"hi\""])
        XCTAssertEqual(rows[2], ["1", "2"])

        let headers = ["交易时间", "交易类型", "交易对方", "商品", "收/支", "金额(元)", "支付方式", "交易分类", "当前状态"]
        let mapping = CSVImportV74.detectMapping(headers: headers)
        XCTAssertNotNil(mapping)
        XCTAssertEqual(mapping?.date, 0)
        XCTAssertEqual(mapping?.amount, 5)
        XCTAssertEqual(mapping?.type, 4)
        XCTAssertEqual(mapping?.note, 3)
        XCTAssertEqual(mapping?.category, 7)
        XCTAssertEqual(mapping?.account, 6)
        XCTAssertNil(CSVImportV74.detectMapping(headers: ["foo", "bar"]))

        XCTAssertEqual(CSVImportV74.parseDate("2026/12/3 10:20"), "2026-12-03")
        XCTAssertEqual(CSVImportV74.parseDate("2026年12月5日"), "2026-12-05")
        XCTAssertEqual(CSVImportV74.parseDate("2026-12-28T08:00:00"), "2026-12-28")
        XCTAssertNil(CSVImportV74.parseDate("2026-13-40"))
        XCTAssertNil(CSVImportV74.parseDate("bad"))

        XCTAssertEqual(CSVImportV74.parseAmount("¥1,234.50") ?? 0, 1234.5, accuracy: 0.001)
        XCTAssertEqual(CSVImportV74.parseAmount("-20") ?? 0, -20, accuracy: 0.001)
        XCTAssertEqual(CSVImportV74.parseAmount("(30.5)") ?? 0, -30.5, accuracy: 0.001)
        XCTAssertEqual(CSVImportV74.parseAmount("￥88元") ?? 0, 88, accuracy: 0.001)
        XCTAssertNil(CSVImportV74.parseAmount("abc"))
        XCTAssertNil(CSVImportV74.parseAmount(""))
    }

    // MARK: 16. CSV 预览：去重 / 无效行 / 不计收支 / 生成草稿

    func testV74CSVPreviewDedupInvalidAndDrafts() {
        let data = makeData(txs: [tx("old", 25, "2026-12-28", note: "食堂早餐", category: "food", account: "wx")])
        let csv = """
        交易时间,交易类型,交易对方,商品,收/支,金额(元),支付方式,交易分类,当前状态
        2026-12-28 08:00:00,商户消费,食堂,食堂早餐,支出,¥25.00,微信钱包,餐饮,支付成功
        2026-12-28 09:00:00,商户消费,食堂,新午餐,支出,¥12.50,微信钱包,餐饮,支付成功
        2026-12-28 10:00:00,商户消费,食堂,新午餐,支出,¥12.50,微信钱包,餐饮,支付成功
        bad-date,商户消费,食堂,坏日期,支出,¥5.00,微信钱包,餐饮,支付成功
        2026-12-28 11:00:00,转账,银行,不计收支测试,不计收支,¥99.00,银行卡,其他,支付成功
        2026-12-29 09:00:00,收款,老板,奖金,收入,¥200.00,银行卡,工资,已收款
        """
        let preview = CSVImportV74.preview(csv: csv, data: data, now: fixedNow)
        XCTAssertNil(preview.error)
        XCTAssertEqual(preview.headers.first, "交易时间")
        XCTAssertEqual(preview.rows.count, 6)
        XCTAssertEqual(preview.validCount, 2)
        XCTAssertEqual(preview.duplicateCount, 2)
        XCTAssertEqual(preview.invalidCount, 2)
        XCTAssertEqual(preview.importable.count, 2)

        let dupExisting = preview.rows[0]
        XCTAssertTrue(dupExisting.duplicate)
        XCTAssertTrue(dupExisting.valid)
        XCTAssertEqual(dupExisting.note, "食堂早餐")

        let fresh = preview.rows[1]
        XCTAssertTrue(fresh.valid)
        XCTAssertFalse(fresh.duplicate)
        XCTAssertEqual(fresh.amount, 12.5, accuracy: 0.001)
        XCTAssertEqual(fresh.categoryId, "food")
        XCTAssertEqual(fresh.accountId, "wx")
        XCTAssertEqual(fresh.date, "2026-12-28")

        XCTAssertTrue(preview.rows[2].duplicate, "同批重复行也要去重")
        XCTAssertFalse(preview.rows[3].valid)
        XCTAssertEqual(preview.rows[3].reason, "date")
        XCTAssertFalse(preview.rows[4].valid)
        XCTAssertEqual(preview.rows[4].reason, "neutral")
        XCTAssertTrue(preview.rows[5].valid)
        XCTAssertFalse(preview.rows[5].duplicate)
        XCTAssertEqual(preview.rows[5].type, .income)
        XCTAssertEqual(preview.rows[5].categoryId, "salary")
        XCTAssertEqual(preview.rows[5].accountId, "bank")
        XCTAssertEqual(preview.rows[5].amount, 200, accuracy: 0.001)

        let drafts = CSVImportV74.makeDrafts(from: preview)
        XCTAssertEqual(drafts.count, 2)
        XCTAssertEqual(drafts.first?.note, "新午餐")
        XCTAssertEqual(drafts.first?.amount ?? 0, 12.5, accuracy: 0.001)
        XCTAssertEqual(drafts.first?.categoryId, "food")
        XCTAssertEqual(drafts.first?.accountId, "wx")
        XCTAssertEqual(DateKey.key(from: drafts.first?.date ?? Date()), "2026-12-28")
        XCTAssertEqual(drafts.last?.type, .income)
        XCTAssertEqual(drafts.last?.note, "奖金")
        XCTAssertEqual(drafts.last?.categoryId, "salary")

        XCTAssertEqual(CSVImportV74.preview(csv: "", data: data).error, "empty")
        XCTAssertEqual(CSVImportV74.preview(csv: "foo,bar\n1,2", data: data).error, "mapping")
    }

    // MARK: 17. CSV 导入 Store 与整批撤销

    func testV74CSVImportAndUndoStore() {
        let store = makeStore(data: makeData())
        XCTAssertFalse(store.canUndoCSVImportV74)
        XCTAssertEqual(store.undoLastCSVImportV74(), 0)

        let date = DateKey.date(from: "2026-12-28")
        let d1 = TxDraft(id: nil, type: .expense, amountText: "12.50", categoryId: "food", accountId: "wx", toAccountId: "", date: date, note: "CSV午餐")
        let d2 = TxDraft(id: nil, type: .income, amountText: "200", categoryId: "salary", accountId: "bank", toAccountId: "", date: date, note: "CSV奖金")
        let bad = TxDraft(id: nil, type: .expense, amountText: "10", categoryId: "nope", accountId: "wx", toAccountId: "", date: date, note: "坏分类")
        let result = store.importCSVDraftsV74([d1, d2, bad])
        XCTAssertEqual(result.added, 2)
        XCTAssertEqual(result.skipped, 1)
        XCTAssertEqual(store.data.transactions.count, 2)
        XCTAssertEqual(store.lastCSVImportIDsV74.count, 2)
        XCTAssertTrue(store.canUndoCSVImportV74)

        let moved = store.undoLastCSVImportV74()
        XCTAssertEqual(moved, 2)
        XCTAssertTrue(store.data.transactions.isEmpty)
        XCTAssertFalse(store.canUndoCSVImportV74)
        XCTAssertEqual(store.undoLastCSVImportV74(), 0)
    }

    // MARK: 18. 现金流预测：周期账单 / 分期 / 还款

    func testV74CashForecastRecurringInstallmentDebt() {
        let now = day(2026, 12, 28)
        var data = makeData()
        data.recurring = [
            RecurringRule(id: "rec-salary", type: .income, amount: 3000, categoryId: "salary", accountId: "bank", day: 1, note: "月薪", enabled: true, sinceYM: "2026-01", createdAt: now),
            RecurringRule(id: "rec-rent", type: .expense, amount: 500, categoryId: "food", accountId: "wx", day: 1, note: "房租", enabled: true, sinceYM: "2026-01", createdAt: now),
            RecurringRule(id: "rec-off", type: .expense, amount: 999, categoryId: "food", accountId: "wx", day: 1, note: "停用", enabled: false, sinceYM: "2026-01", createdAt: now)
        ]
        let plans = [
            InstallmentPlan(id: "inst1", name: "耳机分期", total: 600, months: 3, paidMonths: 1, startYM: "2026-12",
                            accountId: "wx", categoryId: "shopping", icon: "🎧", createdAt: day(2026, 11, 15)),
            InstallmentPlan(id: "inst-done", name: "已还清", total: 300, months: 3, paidMonths: 3, startYM: "2026-09",
                            accountId: "wx", categoryId: "shopping", icon: "✅", createdAt: day(2026, 8, 10))
        ]
        let debts = [
            Debt(id: "d1", counterparty: "小王", direction: .borrow, amount: 500, paid: 100, dateKey: "2026-12-01", note: "借钱", createdAt: now, dueDateKey: "2027-01-10"),
            Debt(id: "d2", counterparty: "小李", direction: .lend, amount: 300, paid: 0, dateKey: "2026-12-01", note: "借出", createdAt: now, dueDateKey: "2027-01-05"),
            Debt(id: "d3", counterparty: "已还", direction: .borrow, amount: 200, paid: 200, dateKey: "2026-12-01", note: "结清", createdAt: now, dueDateKey: "2027-01-06")
        ]
        let f = CashForecastEngineV74.forecast(data: data, debts: debts, installments: plans, averageDailyExpense: 0, days: 30, now: now)
        XCTAssertEqual(f.days, 30)
        XCTAssertEqual(f.startDay, "2026-12-28")
        XCTAssertEqual(f.endDay, "2027-01-26")
        XCTAssertEqual(f.points.count, 30)
        XCTAssertEqual(f.openingBalance, 7000, accuracy: 0.001)
        XCTAssertEqual(f.totalInflow, 3000, accuracy: 0.001)
        XCTAssertEqual(f.totalOutflow, 1100, accuracy: 0.001, "房租 500 + 分期 200 + 还款 400")
        XCTAssertEqual(f.endBalance, 8900, accuracy: 0.001)
        XCTAssertNil(f.shortfallDay)
        XCTAssertEqual(f.minBalance, 7000, accuracy: 0.001, "期初余额为最低点")
        XCTAssertEqual(f.minBalanceDay, "2026-12-28")
        XCTAssertEqual(f.events.filter { $0.kind == .recurring }.count, 2)
        XCTAssertEqual(f.events.filter { $0.kind == .installment }.count, 1)
        XCTAssertEqual(f.events.filter { $0.kind == .debt }.count, 1)
        XCTAssertEqual(f.events.first { $0.kind == .installment }?.dayKey, "2027-01-15")
        XCTAssertEqual(f.events.first { $0.kind == .installment }?.amount ?? 0, -200, accuracy: 0.001)
        XCTAssertEqual(f.events.first { $0.kind == .debt }?.dayKey, "2027-01-10")
        XCTAssertEqual(f.events.first { $0.kind == .debt }?.amount ?? 0, -400, accuracy: 0.001)
        XCTAssertEqual(f.baselineDaily, 0, accuracy: 0.001)
    }

    // MARK: 19. 现金流预测：日常开销基线与缺口日

    func testV74CashForecastShortfallAndBaseline() {
        let now = day(2026, 12, 28)
        var data = makeData()
        data.accounts = [
            LedgerAccount(id: "wx", name: "微信钱包", type: .virtual, icon: "💬", colorHex: "#5AB8FF", initial: 100, creditLimit: 0),
            LedgerAccount(id: "card", name: "信用卡", type: .credit, icon: "💳", colorHex: "#FF453A", initial: 0, creditLimit: 10000)
        ]
        XCTAssertEqual(CashForecastEngineV74.liquidOpeningBalance(data: data), 100, accuracy: 0.001, "信用卡额度不计入可用余额")

        let healthy = CashForecastEngineV74.forecast(data: data, averageDailyExpense: 10, days: 5, now: now)
        XCTAssertEqual(healthy.baselineDaily, 10, accuracy: 0.001)
        XCTAssertEqual(healthy.totalOutflow, 50, accuracy: 0.001)
        XCTAssertEqual(healthy.endBalance, 50, accuracy: 0.001)
        XCTAssertNil(healthy.shortfallDay)
        XCTAssertEqual(healthy.minBalance, 50, accuracy: 0.001)

        let risky = CashForecastEngineV74.forecast(data: data, averageDailyExpense: 30, days: 5, now: now)
        XCTAssertEqual(risky.totalOutflow, 150, accuracy: 0.001)
        XCTAssertEqual(risky.endBalance, -50, accuracy: 0.001)
        XCTAssertEqual(risky.shortfallDay, "2026-12-31", "100 - 30×3 = 10，第 4 天（12-31）转负")
        XCTAssertEqual(risky.minBalance, -50, accuracy: 0.001)
        XCTAssertEqual(risky.minBalanceDay, "2027-01-01")
        XCTAssertEqual(risky.points.first { $0.dayKey == "2026-12-30" }?.balance ?? 0, 10, accuracy: 0.001)
        XCTAssertEqual(risky.points.first { $0.dayKey == "2026-12-30" }?.events.count, 1)
        XCTAssertEqual(risky.points.first { $0.dayKey == "2026-12-31" }?.balance ?? 0, -20, accuracy: 0.001)

        XCTAssertEqual(CashForecastEngineV74.forecast(data: data, averageDailyExpense: 10, days: 999, now: now).days, 180, "预测上限 180 天")
    }

    // MARK: 20. 续签管家：7 天状态机与提醒日期

    func testV74RenewalStatusAndReminders() {
        let signed = day(2026, 12, 28, hour: 12)
        XCTAssertEqual(RenewalTrackerV74.lifetimeDays, 7)
        XCTAssertEqual(RenewalTrackerV74.status(signedAt: nil, now: signed).state, .notRegistered)

        let active = RenewalTrackerV74.status(signedAt: signed, now: signed.addingTimeInterval(3600))
        XCTAssertEqual(active.state, .active)
        XCTAssertEqual(active.daysLeft, 7)
        XCTAssertEqual(active.expiresAt, signed.addingTimeInterval(7 * 24 * 3600))

        let dueSoon = RenewalTrackerV74.status(signedAt: signed, now: signed.addingTimeInterval(5 * 24 * 3600))
        XCTAssertEqual(dueSoon.state, .dueSoon)
        XCTAssertEqual(dueSoon.daysLeft, 2)

        let expiringToday = RenewalTrackerV74.status(signedAt: signed, now: signed.addingTimeInterval(7 * 24 * 3600 - 7200))
        XCTAssertEqual(expiringToday.state, .expiringToday)
        XCTAssertEqual(expiringToday.hoursLeft ?? 0, 2, accuracy: 0.01)

        let expired = RenewalTrackerV74.status(signedAt: signed, now: signed.addingTimeInterval(7 * 24 * 3600 + 1))
        XCTAssertEqual(expired.state, .expired)
        XCTAssertEqual(expired.daysLeft, 0)
        XCTAssertEqual(expired.hoursLeft ?? 1, 0, accuracy: 0.001)

        let reminders = RenewalTrackerV74.reminderDates(signedAt: signed, calendar: DateKey.calendar)
        XCTAssertEqual(reminders.count, 3)
        XCTAssertEqual(reminders, reminders.sorted())
        let comps = reminders.map { DateKey.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: $0) }
        XCTAssertTrue(comps.allSatisfy { $0.hour == 10 && $0.minute == 0 })
        XCTAssertEqual(comps.map { $0.day ?? 0 }, [2, 3, 4], "12 月 28 日签 → 1 月 2 / 3 / 4 日提醒")
        XCTAssertTrue(reminders.allSatisfy { $0 > signed })
    }

    // MARK: 21. 续签管家：标记续签与历史持久化

    func testV74RenewalMarkHistoryDefaults() {
        let suite = freshDefaults()
        defer { suite.removeObject(forKey: RenewalTrackerV74.signedAtKey); suite.removeObject(forKey: RenewalTrackerV74.historyKey) }
        RenewalTrackerV74.clear(defaults: suite)
        XCTAssertEqual(RenewalTrackerV74.status(now: fixedNow, defaults: suite).state, .notRegistered)
        XCTAssertTrue(RenewalTrackerV74.loadHistory(defaults: suite).isEmpty)

        let firstDate = Date(timeIntervalSince1970: 1_800_000_000)
        let first = RenewalTrackerV74.markRenewed(at: firstDate, note: "首次续签", defaults: suite)
        XCTAssertEqual(first.state, .active)
        XCTAssertEqual(first.signedAt, firstDate)
        XCTAssertEqual(RenewalTrackerV74.loadSignedAt(defaults: suite), firstDate)
        XCTAssertEqual(RenewalTrackerV74.loadHistory(defaults: suite).count, 1)
        XCTAssertEqual(RenewalTrackerV74.loadHistory(defaults: suite).first?.note, "首次续签")

        _ = RenewalTrackerV74.markRenewed(at: firstDate, note: "重复覆盖", defaults: suite)
        XCTAssertEqual(RenewalTrackerV74.loadHistory(defaults: suite).count, 1, "同一秒内重复续签只保留一条")
        XCTAssertEqual(RenewalTrackerV74.loadHistory(defaults: suite).first?.note, "重复覆盖")

        _ = RenewalTrackerV74.markRenewed(at: firstDate.addingTimeInterval(60), note: "第二次续签", defaults: suite)
        let history = RenewalTrackerV74.loadHistory(defaults: suite)
        XCTAssertEqual(history.count, 2)
        XCTAssertEqual(history.first?.note, "第二次续签", "最新记录排在最前")
        XCTAssertEqual(RenewalTrackerV74.loadSignedAt(defaults: suite), firstDate.addingTimeInterval(60))

        RenewalTrackerV74.clear(defaults: suite)
        XCTAssertNil(RenewalTrackerV74.loadSignedAt(defaults: suite))
        XCTAssertTrue(RenewalTrackerV74.loadHistory(defaults: suite).isEmpty)
    }

    // MARK: 22. 真机验收中心：自动检查 / 手工清单 / 报告

    func testV74AcceptanceAutoAndManualReport() {
        let data = makeData(txs: [tx("t1", 20, "2026-12-27", note: "午饭", category: "food")])
        XCTAssertEqual(AcceptanceEngineV74.manualItems.count, 8)
        let auto = AcceptanceEngineV74.autoChecks(data: data, backupsCount: 1, now: fixedNow)
        XCTAssertEqual(auto.count, 4)
        XCTAssertTrue(auto.allSatisfy { !$0.isManual })
        XCTAssertEqual(auto.first { $0.id == "auto_schema" }?.passed, true)
        XCTAssertEqual(auto.first { $0.id == "auto_sample" }?.passed, true)
        XCTAssertEqual(auto.first { $0.id == "auto_backup" }?.passed, true)
        let healthCheck = auto.first { $0.id == "auto_health" }
        XCTAssertNotNil(healthCheck)
        XCTAssertTrue(healthCheck?.detail.contains("健康分") ?? false)

        let noBackup = AcceptanceEngineV74.autoChecks(data: data, backupsCount: 0, now: fixedNow)
        XCTAssertEqual(noBackup.first { $0.id == "auto_backup" }?.passed, false)
        var sample = data; sample.settings.isSample = true
        XCTAssertEqual(AcceptanceEngineV74.autoChecks(data: sample, backupsCount: 1, now: fixedNow).first { $0.id == "auto_sample" }?.passed, false)

        let partial = Set(["device_paired", "install_ok"])
        let checks = AcceptanceEngineV74.checks(data: data, backupsCount: 1, manualDone: partial, now: fixedNow)
        XCTAssertEqual(checks.count, 12)
        XCTAssertEqual(checks.filter(\.isManual).count, 8)
        XCTAssertTrue(checks.first { $0.id == "device_paired" }?.passed ?? false)
        XCTAssertFalse(checks.first { $0.id == "launch_ok" }?.passed ?? true)
        XCTAssertFalse(checks.first { $0.id == "clear_sample" }?.passed ?? true)

        let report = AcceptanceEngineV74.report(data: data, backupsCount: 1, manualDone: partial, appVersion: "7.4.0", now: fixedNow)
        XCTAssertEqual(report.totalCount, 12)
        XCTAssertEqual(report.manualRemaining, 6)
        XCTAssertEqual(report.passedCount, auto.filter(\.passed).count + 2)
        XCTAssertFalse(report.readyForRelease)
        XCTAssertTrue(report.text.contains("Ledger v7.4.0 真机验收报告"))
        XCTAssertTrue(report.text.contains("[✓] 真机 · iPhone 连接并信任电脑 — "))
        XCTAssertTrue(report.text.contains("[ ] 真机 · 清空示例数据正常 — "))
        XCTAssertTrue(report.text.contains("自动"))

        let allManual = Set(AcceptanceEngineV74.manualItems.map(\.id))
        let full = AcceptanceEngineV74.report(data: data, backupsCount: 1, manualDone: allManual, appVersion: "7.4.0", now: fixedNow)
        XCTAssertEqual(full.manualRemaining, 0)
        let autoAllPassed = auto.allSatisfy(\.passed)
        XCTAssertEqual(full.readyForRelease, autoAllPassed)

        let suite = freshDefaults()
        defer { suite.removeObject(forKey: "xm.v74.acceptance.manual") }
        XCTAssertTrue(AcceptanceEngineV74.loadManualDone(defaults: suite).isEmpty)
        AcceptanceEngineV74.saveManualDone(partial, defaults: suite)
        XCTAssertEqual(AcceptanceEngineV74.loadManualDone(defaults: suite), partial)
    }

    // MARK: 23. 性能门禁与崩溃恢复演练

    func testV74PerformanceGateAndCrashDrill() {
        XCTAssertEqual(PerformanceGateV74.launchBudgetMs, 2500, accuracy: 0.001)
        XCTAssertEqual(PerformanceGateV74.aggregateBudgetMs, 3000, accuracy: 0.001)
        XCTAssertEqual(PerformanceGateV74.roundTripBudgetMs, 1500, accuracy: 0.001)
        XCTAssertEqual(PerformanceGateV74.memoryBudgetMB, 300, accuracy: 0.001)

        var data = makeData()
        data.transactions = (0..<80).map { i -> Tx in
            let amount = Double((i % 50) + 1)
            let date = String(format: "2026-12-%02d", (i % 27) + 1)
            let note = "压测 \(i)"
            let category = i % 2 == 0 ? "food" : "transport"
            let account = i % 3 == 0 ? "bank" : "wx"
            return tx("p\(i)", amount, date, note: note, category: category, account: account)
        }
        let ok = PerformanceGateV74.evaluate(data: data, launchMs: 1200, measuredMemoryMB: 120)
        XCTAssertEqual(ok.launchMs, 1200, accuracy: 0.001)
        XCTAssertTrue(ok.launchPassed)
        XCTAssertTrue(ok.aggregatePassed)
        XCTAssertTrue(ok.roundTripPassed)
        XCTAssertTrue(ok.memoryPassed)
        XCTAssertTrue(ok.snapshotStable)
        XCTAssertTrue(ok.overallPassed)
        XCTAssertEqual(ok.dataFingerprint, DataHealthV73.fingerprint(data))
        XCTAssertFalse(ok.dataFingerprint.isEmpty)
        XCTAssertTrue(ok.summary.contains("启动 1200 ms"))
        XCTAssertTrue(ok.summary.contains("全部达标"))

        let slow = PerformanceGateV74.evaluate(data: data, launchMs: 4000, measuredMemoryMB: 500)
        XCTAssertFalse(slow.launchPassed)
        XCTAssertFalse(slow.memoryPassed)
        XCTAssertFalse(slow.overallPassed)
        XCTAssertTrue(slow.summary.contains("有项目未达标"))

        let missingLaunch = PerformanceGateV74.evaluate(data: data, launchMs: nil, measuredMemoryMB: 50)
        XCTAssertEqual(missingLaunch.launchMs, 0)
        XCTAssertFalse(missingLaunch.launchPassed, "未记录启动耗时时门禁不算通过")

        let drill = PerformanceGateV74.crashRecoveryDrill(data: data)
        XCTAssertTrue(drill.encodedOK)
        XCTAssertTrue(drill.restoredMatches)
        XCTAssertTrue(drill.truncatedRejected)
        XCTAssertTrue(drill.passed)
        XCTAssertGreaterThan(drill.backupBytes, 0)
        XCTAssertEqual(drill.fingerprint, DataHealthV73.fingerprint(data))
        XCTAssertTrue(drill.summary.contains("恢复一致 是"))
    }

    // MARK: 24. 色盲调色板 / 对比度审计 / v7.4 双语文案

    func testV74A11yPaletteContrastAndLocalization() {
        XCTAssertEqual(A11yPaletteV74.tokens.count, 6)
        XCTAssertEqual(Set(A11yPaletteV74.tokens.map(\.name)).count, 6)
        for token in A11yPaletteV74.tokens {
            XCTAssertEqual(A11yPaletteV74.hex(for: token, colorBlind: false), token.standardHex)
            XCTAssertEqual(A11yPaletteV74.hex(for: token, colorBlind: true), token.colorBlindHex)
            let hex = A11yPaletteV74.readableOnWhite(token.standardHex)
            let audit = A11yPaletteV74.auditText(on: hex)
            XCTAssertTrue(audit.passesAA, "\(token.name) 加深后应满足 AA：\(hex) \(audit.ratio)")
            XCTAssertNotEqual(hex, "#FF9F0A", "浅色填充需要被加深")
        }
        let parsed = A11yPaletteV74.parseHex("#FFFFFF")
        XCTAssertEqual(parsed?.r ?? 0, 1, accuracy: 0.001)
        XCTAssertEqual(parsed?.g ?? 0, 1, accuracy: 0.001)
        XCTAssertEqual(parsed?.b ?? 0, 1, accuracy: 0.001)
        XCTAssertNil(A11yPaletteV74.parseHex("bad"))
        XCTAssertNil(A11yPaletteV74.parseHex("#12345"))
        XCTAssertEqual(A11yPaletteV74.relativeLuminance("#FFFFFF"), 1, accuracy: 0.001)
        XCTAssertEqual(A11yPaletteV74.relativeLuminance("#000000"), 0, accuracy: 0.001)
        XCTAssertEqual(A11yPaletteV74.contrastRatio("#000000", "#FFFFFF"), 21, accuracy: 0.05)

        let black = A11yPaletteV74.auditText(on: "#000000")
        XCTAssertTrue(black.passesAA)
        XCTAssertTrue(black.passesAAA)
        XCTAssertEqual(black.grade, "AAA")
        let light = A11yPaletteV74.auditText(on: "#EEEEEE")
        XCTAssertFalse(light.passesAA)
        XCTAssertFalse(light.passesAAA)
        XCTAssertEqual(light.grade, "不足")
        XCTAssertEqual(A11yPaletteV74.readableOnWhite("#000000"), "#000000")
        XCTAssertEqual(A11yPaletteV74.readableOnWhite("not-a-color"), "not-a-color")

        XCTAssertEqual(L10n.v74Table.count, 13)
        XCTAssertEqual(L10n.t74("体验与质量中心", AppLanguage.en.rawValue), "Experience & Quality Hub")
        XCTAssertEqual(L10n.t74("体验与质量中心", AppLanguage.zh.rawValue), "体验与质量中心")
        XCTAssertEqual(L10n.t74("未收录的键", AppLanguage.en.rawValue), "未收录的键")
        XCTAssertTrue(L10n.v74Table.values.allSatisfy { !$0.isEmpty })
    }
}