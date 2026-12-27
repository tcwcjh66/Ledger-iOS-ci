import XCTest
@testable import XiaoManLedger

// MARK: - v3.1 新能力单测：多账本 / 多币种 / 借还款 AA / 分期订阅 / 标签搜索 / CSV / 周报 / 自动备份 / 双语

@MainActor
final class InsightsV31Tests: XCTestCase {

    private func fixedNow() -> Date {
        var comps = DateComponents()
        comps.year = 2026; comps.month = 12; comps.day = 27; comps.hour = 10; comps.minute = 30
        return DateKey.calendar.date(from: comps) ?? Date()
    }

    // MARK: 多账本

    func testBookShelfCodecAndLegacyDecode() throws {
        let now = fixedNow()
        let data = Defaults.sampleState(now: now)
        let book = LedgerBook(id: "book-travel", name: "旅行账本", icon: "✈️", colorHex: "#5FE0C4", createdAt: now)
        let shelf = BookShelfFile(books: [BookFactory.defaultBook, book], activeId: "default", payloads: ["default": data],
                                  debts: [], installments: [], fxOverrides: [:])
        let back = try BookShelfCodec.decode(try BookShelfCodec.encode(shelf))
        XCTAssertEqual(back.books.count, 2)
        XCTAssertEqual(back.activeId, "default")
        XCTAssertEqual(back.payloads["default"]?.transactions.count, data.transactions.count)

        let legacy = "{\"schemaVersion\":1,\"books\":[],\"activeId\":\"default\",\"payloads\":{}}"
        let old = try BookShelfCodec.decode(Data(legacy.utf8))
        XCTAssertTrue(old.debts.isEmpty && old.installments.isEmpty && old.fxOverrides.isEmpty)

        let fresh = BookFactory.freshData(from: data, name: "旅行账本", now: now)
        XCTAssertTrue(fresh.transactions.isEmpty && fresh.goals.isEmpty && !fresh.settings.isSample)
        XCTAssertTrue(fresh.categories.allSatisfy { $0.budget == 0 })
        XCTAssertEqual(fresh.accounts.count, data.accounts.count)
    }

    // MARK: 多币种

    func testCurrencyConversionAndOverrides() {
        XCTAssertEqual(CurrencyBook.toCNY(100, code: "USD"), 712.0, accuracy: 0.0001)
        XCTAssertEqual(CurrencyBook.toCNY(100, code: "USD", overrides: ["USD": 7.5]), 750.0, accuracy: 0.0001)
        XCTAssertEqual(CurrencyBook.fromCNY(712, code: "USD"), 100.0, accuracy: 0.0001)
        XCTAssertEqual(CurrencyBook.parseOverrides("USD=7.2, jpy=0.05, BAD=1, CNY=2"), ["USD": 7.2, "JPY": 0.05])
        XCTAssertTrue(CurrencyBook.parseOverrides("USD=-1").isEmpty)
        XCTAssertEqual(CurrencyBook.format(1200, code: "JPY"), "¥1,200")
        var tx = Tx(id: "fx1", type: .expense, amount: 71.2, categoryId: "food", accountId: "wx", toAccountId: nil,
                    date: "2026-12-27", note: "[USD] coffee", goalId: nil, recurringId: nil, createdAt: fixedNow(),
                    currency: "USD", originalAmount: 10)
        XCTAssertTrue(tx.isForeignCurrency)
        XCTAssertEqual(tx.displayAmount, "$10.00")
        XCTAssertEqual(tx.convertedNote, "$10.00 ≈ ¥71.20")
        tx.currency = nil
        XCTAssertFalse(tx.isForeignCurrency)
        XCTAssertEqual(tx.displayAmount, "¥71.20")
    }

    // MARK: 借还款 / AA

    func testDebtsAndAASplit() {
        let now = fixedNow()
        var d = Debt(id: "d1", counterparty: "小明", direction: .lend, amount: 100, paid: 0, dateKey: "2026-12-27", note: "", createdAt: now)
        d = DebtEngine.repay(d, amount: 40)
        XCTAssertEqual(d.remaining, 60, accuracy: 0.001)
        XCTAssertFalse(d.settled)
        XCTAssertEqual(d.progress, 0.4, accuracy: 0.001)
        d = DebtEngine.repay(d, amount: 999)
        XCTAssertTrue(d.settled)
        XCTAssertEqual(d.remaining, 0, accuracy: 0.001)

        let borrow = Debt(id: "d2", counterparty: "小红", direction: .borrow, amount: 30, paid: 0, dateKey: "2026-12-27", note: "", createdAt: now)
        XCTAssertEqual(DebtEngine.netReceivable([d, borrow]), -30, accuracy: 0.001)
        XCTAssertEqual(DebtEngine.total([d, borrow], direction: .lend), 0, accuracy: 0.001)

        let aa = AACalculator.split(total: 200, people: 4, tipRate: 0.1, iPaid: true)
        XCTAssertEqual(aa.perPerson, 55)
        XCTAssertEqual(aa.othersOweMe, 165)
        XCTAssertEqual(aa.grandTotal, 220)
        XCTAssertNil(AACalculator.makeDebt(total: 200, people: 1, tipRate: 0, iPaid: true, note: "", now: now))
        let debt = AACalculator.makeDebt(total: 200, people: 4, tipRate: 0.1, iPaid: true, note: "火锅", now: now)
        XCTAssertEqual(debt?.amount, 165)
        XCTAssertEqual(debt?.direction, .lend)
    }

    // MARK: 分期与订阅

    func testInstallmentAndSubscriptions() {
        let now = fixedNow()
        let data = Defaults.sampleState(now: now)
        var plan = InstallmentPlan(id: "i1", name: "手机分期", total: 3000, months: 12, paidMonths: 0, startYM: "2026-12",
                                   accountId: "credit", categoryId: "shopping", icon: "📱", createdAt: now)
        XCTAssertEqual(plan.monthly, 250)
        XCTAssertEqual(plan.remainingAmount, 3000)
        XCTAssertEqual(plan.remainingMonths, 12)
        XCTAssertEqual(plan.endYM, "2027-11")
        plan.paidMonths = 3
        XCTAssertEqual(plan.remainingAmount, 2250)
        XCTAssertEqual(plan.remainingMonths, 9)
        plan.paidMonths = 12
        XCTAssertTrue(plan.isFinished)
        XCTAssertEqual(plan.remainingAmount, 0)

        let subs = SubscriptionEngine.subscriptions(from: data.recurring, categories: data.categories, accounts: data.accounts)
        XCTAssertFalse(subs.isEmpty)
        XCTAssertTrue(subs.allSatisfy { $0.amount > 0 })
        let fixed = SubscriptionEngine.fixedMonthlyTotal(subscriptions: subs, plans: [plan])
        XCTAssertEqual(fixed, SubscriptionEngine.subscriptionMonthlyTotal(subs))
        let days = SubscriptionEngine.daysUntilCharge(day: 1, now: now)
        XCTAssertTrue(days >= 1 && days <= 31)
    }

    // MARK: 标签与全局搜索

    func testTagsAndSearch() {
        XCTAssertEqual(TagEngine.tags(in: "和同学 #聚餐 #AA 火锅#夜宵，开心"), ["聚餐", "AA", "夜宵"])
        XCTAssertEqual(TagEngine.tags(in: "话题#重复#重复"), ["重复"])
        XCTAssertEqual(TagEngine.strippingTags("和同学 #聚餐 火锅"), "和同学  火锅")

        let now = fixedNow()
        let data = Defaults.sampleState(now: now)
        let t1 = Tx(id: "t1", type: .expense, amount: 10, categoryId: "food", accountId: "wx", toAccountId: nil, date: "2026-12-27", note: "#聚餐 午饭", goalId: nil, recurringId: nil, createdAt: now)
        let t2 = Tx(id: "t2", type: .expense, amount: 20, categoryId: "food", accountId: "wx", toAccountId: nil, date: "2026-12-27", note: "#聚餐 晚饭", goalId: nil, recurringId: nil, createdAt: now)
        XCTAssertEqual(TagEngine.allTags(in: [t1, t2]).first?.count, 2)

        let tagged = Tx(id: "tagged", type: .expense, amount: 88, categoryId: "food", accountId: "wx", toAccountId: nil, date: "2026-12-20", note: "生日 #聚会", goalId: nil, recurringId: nil, createdAt: now)
        let resTag = LedgerSearch.filter(data.transactions + [tagged], filter: SearchFilter(tag: "聚会"), data: data)
        XCTAssertEqual(resTag.map(\.id), ["tagged"])
        let resAmt = LedgerSearch.filter(data.transactions, filter: SearchFilter(type: .expense, minAmount: 500), data: data)
        XCTAssertTrue(resAmt.allSatisfy { $0.amount >= 500 && $0.type == .expense })
        let resQ = LedgerSearch.filter(data.transactions, filter: SearchFilter(query: "面馆", from: "2026-12-01", to: "2026-12-31"), data: data)
        XCTAssertFalse(resQ.isEmpty)
        XCTAssertTrue(resQ.allSatisfy { $0.note.contains("面馆") && $0.date.hasPrefix("2026-12") })
    }

    // MARK: CSV 导入

    func testCSVImport() throws {
        let data = Defaults.sampleState(now: fixedNow())
        let csv = """
        日期,类型,分类,账户,金额,备注
        2026-12-01,支出,餐饮,微信钱包,25.00,#午饭 面馆
        2026-12-02,收入,兼职,支付宝,300.00,#家教
        2026-12-03,支出,,支付宝,-18.50,地铁
        2026-12-04,转账,转账,银行卡,100,忽略
        """
        let drafts = try CSVImport.parse(csv, data: data)
        XCTAssertEqual(drafts.count, 3)
        XCTAssertEqual(drafts[0].type, .expense)
        XCTAssertEqual(drafts[0].amount, 25)
        XCTAssertEqual(drafts[0].categoryId, "food")
        XCTAssertEqual(drafts[0].accountId, "wx")
        XCTAssertEqual(drafts[1].type, .income)
        XCTAssertEqual(drafts[1].categoryId, "parttime")
        XCTAssertEqual(drafts[1].accountId, "alipay")
        XCTAssertEqual(drafts[2].amount, 18.5)
        XCTAssertEqual(drafts[2].type, .expense)
        XCTAssertFalse(drafts[2].categoryId.isEmpty)

        let exported = BackupCodec.encodeCSV(data)
        let reimported = try CSVImport.parse(exported, data: data)
        XCTAssertEqual(reimported.count, data.transactions.filter { $0.type != .transfer }.count)
        XCTAssertThrowsError(try CSVImport.parse("not a csv", data: data))
    }

    // MARK: 周报 / 环比 / 异常 / 预算建议

    func testWeeklyDigest() {
        let now = fixedNow()
        let data = Defaults.sampleState(now: now)
        let wk = DigestEngine.weekStats(now: now, txs: data.transactions)
        XCTAssertEqual(wk.startKey, "2026-12-21")
        XCTAssertEqual(wk.endKey, "2026-12-27")
        XCTAssertEqual(wk.dailyExpense.count, 7)
        XCTAssertGreaterThan(wk.expense, 0)

        let cmp = DigestEngine.monthCompare(ym: "2026-12", txs: data.transactions)
        XCTAssertEqual(cmp.prevYM, "2026-11")
        XCTAssertEqual(cmp.expense, LedgerMath.monthStats("2026-12", txs: data.transactions).expense, accuracy: 0.001)

        let sug = DigestEngine.budgetSuggestions(data: data, now: now)
        XCTAssertFalse(sug.isEmpty)
        XCTAssertTrue(sug.allSatisfy { $0.suggested >= $0.average && $0.suggested.truncatingRemainder(dividingBy: 10) == 0 })

        let anoms = DigestEngine.anomalies(ym: "2026-12", data: data, now: now)
        XCTAssertLessThanOrEqual(anoms.count, 2)
        XCTAssertTrue(DigestEngine.weekInsight(now: now, txs: data.transactions).text.contains("本周"))
    }

    // MARK: 自动备份滚动清理

    func testAutoBackupKeepSevenDays() throws {
        let now = fixedNow()
        let data = Defaults.sampleState(now: now)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ledger-v31-tests-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        for i in 0..<10 {
            XCTAssertNotNil(AutoBackup.write(data, to: dir, now: DateKey.addDays(-i, to: now)))
        }
        let backups = AutoBackup.list(in: dir)
        XCTAssertEqual(backups.count, 7)
        XCTAssertEqual(backups.first?.lastPathComponent, "Ledger-auto-2026-12-27.json")
        let raw = try Data(contentsOf: backups[0])
        XCTAssertEqual(try BackupCodec.decodeJSON(raw).transactions.count, data.transactions.count)
    }

    // MARK: 双语

    func testL10nTable() {
        XCTAssertEqual(L10n.t("首页", "en"), "Home")
        XCTAssertEqual(L10n.t("首页", "zh"), "首页")
        XCTAssertEqual(L10n.t("不存在的文案", "en"), "不存在的文案")
        XCTAssertEqual(AppLanguage.allCases.count, 2)
    }
}
