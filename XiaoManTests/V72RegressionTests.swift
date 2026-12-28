import XCTest
@testable import XiaoManLedger

// MARK: - v7.2 工程回归：标签搜索 / 性能压测 / 诊断 / 债务策略 / 存钱挑战 / 订阅 / 家庭 / 旅行 / 分享 / 备份 / 自动备份 / 本地化 / Watch 快照 / 迁移 / 发布门禁

@MainActor
final class V72RegressionTests: XCTestCase {

    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000) // 2027-01-15 08:00 UTC

    // MARK: Fixtures

    private func makeCategories() -> [LedgerCategory] {
        [
            LedgerCategory(id: "food", name: "餐饮", icon: "🍜", colorHex: "#FF9F0A", type: .expense),
            LedgerCategory(id: "transport", name: "交通", icon: "🚌", colorHex: "#5AB8FF", type: .expense),
            LedgerCategory(id: "shopping", name: "购物", icon: "🛍️", colorHex: "#FF7AB6", type: .expense),
            LedgerCategory(id: "fun", name: "娱乐", icon: "🎮", colorHex: "#B58CFF", type: .expense),
            LedgerCategory(id: "other", name: "其他", icon: "✨", colorHex: "#9AA7BD", type: .expense),
            LedgerCategory(id: "other_in", name: "其他收入", icon: "✨", colorHex: "#56D6B8", type: .income),
            LedgerCategory(id: "salary", name: "工资", icon: "💰", colorHex: "#56D6B8", type: .income)
        ]
    }

    private func makeAccounts() -> [LedgerAccount] {
        [
            LedgerAccount(id: "wx", name: "微信钱包", type: .virtual, icon: "💬", colorHex: "#5AB8FF", initial: 2000, creditLimit: 0),
            LedgerAccount(id: "bank", name: "银行卡", type: .debit, icon: "🏦", colorHex: "#34C759", initial: 5000, creditLimit: 0)
        ]
    }

    private func makeData(txs: [Tx] = [], budget: Double = 2000, categories: [LedgerCategory]? = nil,
                          accounts: [LedgerAccount]? = nil) -> LedgerData {
        LedgerData(transactions: txs, accounts: accounts ?? makeAccounts(), categories: categories ?? makeCategories(),
                   goals: [], recurring: [], settings: LedgerSettings(isSample: false, totalBudget: budget))
    }

    private func tx(_ id: String, _ amount: Double, _ date: String, note: String = "", category: String? = "food",
                    type: TxType = .expense, account: String = "wx", currency: String? = nil,
                    originalAmount: Double? = nil, goalId: String? = nil) -> Tx {
        Tx(id: id, type: type, amount: amount, categoryId: category, accountId: account, toAccountId: nil,
           date: date, note: note, goalId: goalId, recurringId: nil, createdAt: fixedNow,
           currency: currency, originalAmount: originalAmount)
    }

    private func suite() -> UserDefaults {
        UserDefaults(suiteName: "LedgerV72Tests-\(UUID().uuidString)")!
    }

    private func tempDir() -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("LedgerV72Tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: 1. 标签引擎

    func testV72TagsExtractDedupeStripAndRank() {
        let tags = TagEngine.tags(in: "和同学 #聚餐 #AA，周末 #聚餐 #超长标签ABCDEFGHIJKLMNOPQRST")
        XCTAssertEqual(tags.prefix(2).map { $0 }, ["聚餐", "AA"])
        XCTAssertEqual(tags.count, 3, "重复标签应去重")
        XCTAssertEqual(tags[2].count, 16, "单个标签最多保留 16 个字")
        XCTAssertTrue(tags[2].hasPrefix("超长标签ABCD"))
        let stripped = TagEngine.strippingTags("和同学 #聚餐 #AA 周末")
        XCTAssertFalse(stripped.contains("#"))
        XCTAssertTrue(stripped.contains("和同学") && stripped.contains("周末"))
        XCTAssertTrue(TagEngine.tags(in: "没有标签的备注").isEmpty)

        let txs = [
            tx("t1", 30, "2026-12-20", note: "#聚餐 火锅"),
            tx("t2", 18, "2026-12-21", note: "#AA #聚餐 奶茶"),
            tx("t3", 8, "2026-12-22", note: "#奶茶")
        ]
        let ranked = TagEngine.allTags(in: txs)
        XCTAssertEqual(ranked.first?.tag, "聚餐")
        XCTAssertEqual(ranked.first?.count, 2)
        XCTAssertEqual(ranked.dropFirst().map(\.tag), ["AA", "奶茶"])
        XCTAssertEqual(ranked.first { $0.tag == "聚餐" }?.count, 2)
    }

    // MARK: 2. 全局搜索筛选

    func testV72SearchFilterCombined() {
        let data = makeData(txs: [
            tx("t1", 25, "2026-12-20", note: "午饭 #聚餐", category: "food"),
            tx("t2", 300, "2026-12-21", note: "商场 #购物", category: "shopping"),
            tx("t3", 3000, "2026-12-22", note: "工资", category: "salary", type: .income),
            tx("t4", 18, "2026-12-25", note: "地铁", category: "transport")
        ])
        XCTAssertTrue(SearchFilter().isEmpty)
        XCTAssertFalse(SearchFilter(query: "午饭").isEmpty)

        var f = SearchFilter(query: "午餐")
        XCTAssertTrue(LedgerSearch.filter(data.transactions, filter: f, data: data).isEmpty)

        f = SearchFilter(tag: "聚餐")
        XCTAssertEqual(LedgerSearch.filter(data.transactions, filter: f, data: data).map(\.id), ["t1"])

        f = SearchFilter(type: .expense, minAmount: 100, maxAmount: 500)
        XCTAssertEqual(LedgerSearch.filter(data.transactions, filter: f, data: data).map(\.id), ["t2"])

        f = SearchFilter(categoryId: "transport", from: "2026-12-21", to: "2026-12-25")
        XCTAssertEqual(LedgerSearch.filter(data.transactions, filter: f, data: data).map(\.id), ["t4"])

        f = SearchFilter(query: "微信")
        XCTAssertEqual(LedgerSearch.filter(data.transactions, filter: f, data: data).count, 4, "应按账户名命中全部流水")
        // 按日期倒序
        XCTAssertEqual(LedgerSearch.filter(data.transactions, filter: SearchFilter(query: "微信"), data: data).map(\.id),
                       ["t4", "t3", "t2", "t1"])
    }

    // MARK: 3. 单遍聚合

    func testV72FastAggregateExcludesGoalAndTransfer() {
        let data = makeData(txs: [
            tx("e1", 100, "2026-12-01", category: "food"),
            tx("e2", 50, "2026-12-02", category: "food"),
            tx("g1", 500, "2026-12-03", category: "other", goalId: "goal1"),
            tx("i1", 1000, "2026-12-04", category: "salary", type: .income),
            tx("tr", 300, "2026-12-05", category: nil, type: .transfer)
        ])
        let agg = LedgerFastAggregate.snapshot(data: data)
        XCTAssertEqual(agg.txCount, 5)
        XCTAssertEqual(agg.expense, 150, accuracy: 0.001)
        XCTAssertEqual(agg.income, 1000, accuracy: 0.001)
        XCTAssertEqual(agg.net, 850, accuracy: 0.001)
        XCTAssertEqual(agg.categoryTotals["food"] ?? 0, 150, accuracy: 0.001)
        XCTAssertNil(agg.categoryTotals["other"])
        XCTAssertEqual(agg.monthTotals["2026-12"], 150)
        XCTAssertEqual(agg.activeDays, 5)
    }

    // MARK: 4. 10,000 笔数据压力测试

    func testV72StressBenchmarkTenThousandRows() {
        let stress = LedgerFastAggregate.makeStressData(count: 10_000, now: fixedNow)
        XCTAssertEqual(stress.transactions.count, 10_000)
        XCTAssertEqual(Set(stress.transactions.map(\.id)).count, 10_000)
        XCTAssertTrue(stress.transactions.allSatisfy { $0.amount >= 5 && $0.amount <= 485 })

        let bench = LedgerFastAggregate.benchmark(data: stress, label: "v7.2 压测", budgetMs: 3000)
        XCTAssertEqual(bench.txCount, 10_000)
        XCTAssertGreaterThan(bench.expense, 0)
        XCTAssertGreaterThan(bench.categoryCount, 0)
        XCTAssertTrue(bench.passed, "10,000 笔聚合耗时 \(bench.elapsedMs) ms，超过 3000ms 压测门槛")
        XCTAssertLessThan(bench.elapsedMs, 3000)
    }

    // MARK: 5. 诊断日志

    func testV72DiagnosticsRecordCapExportClear() {
        DiagnosticsV5.clear()
        XCTAssertTrue(DiagnosticsV5.events().isEmpty)
        for i in 0..<130 {
            DiagnosticsV5.record(category: "stress", message: "event-\(i)", now: fixedNow.addingTimeInterval(Double(i)))
        }
        let events = DiagnosticsV5.events()
        XCTAssertEqual(events.count, 120, "诊断日志应封顶 120 条")
        XCTAssertEqual(events.first?.message, "event-129", "最新事件应排在最前")
        let text = DiagnosticsV5.exportText()
        XCTAssertTrue(text.contains("Ledger 诊断日志（120 条）"))
        XCTAssertTrue(text.contains("event-129"))
        DiagnosticsV5.clear()
        XCTAssertTrue(DiagnosticsV5.events().isEmpty)
    }

    // MARK: 6. 债务策略

    func testV72DebtStrategySnowballAvalancheAndInfeasible() {
        let debts = [
            Debt(id: "d1", counterparty: "信用卡", direction: .borrow, amount: 1000, paid: 0,
                 dateKey: "2026-12-01", note: "", createdAt: fixedNow),
            Debt(id: "d2", counterparty: "消费贷", direction: .borrow, amount: 600, paid: 0,
                 dateKey: "2026-12-01", note: "", createdAt: fixedNow),
            Debt(id: "d3", counterparty: "朋友", direction: .lend, amount: 400, paid: 0,
                 dateKey: "2026-12-01", note: "", createdAt: fixedNow)
        ]
        let meta = [
            "d1": DebtMeta(aprPercent: 18, minimumPayment: 100),
            "d2": DebtMeta(aprPercent: 6, minimumPayment: 60)
        ]
        let avalanche = DebtStrategyEngine.plan(debts: debts, meta: meta, monthlyBudget: 500, now: fixedNow, method: .avalanche)
        XCTAssertTrue(avalanche.feasible)
        XCTAssertEqual(avalanche.totalBalance, 1600, accuracy: 0.001)
        XCTAssertEqual(avalanche.totalMinimum, 160, accuracy: 0.001)
        XCTAssertEqual(avalanche.items.first?.id, "d1", "雪崩法应优先高利率债务")
        XCTAssertGreaterThan(avalanche.monthsToDebtFree, 0)
        XCTAssertGreaterThan(avalanche.totalInterest, 0)
        XCTAssertTrue(avalanche.items.first?.isHighRate == true)

        let snowball = DebtStrategyEngine.plan(debts: debts, meta: meta, monthlyBudget: 500, now: fixedNow, method: .snowball)
        XCTAssertTrue(snowball.feasible)
        XCTAssertEqual(snowball.items.first?.id, "d2", "雪球法应优先余额最小的债务")
        XCTAssertLessThanOrEqual(snowball.monthsToDebtFree, 6)

        let infeasible = DebtStrategyEngine.plan(debts: debts, meta: meta, monthlyBudget: 50, now: fixedNow, method: .avalanche)
        XCTAssertFalse(infeasible.feasible)
        XCTAssertEqual(infeasible.monthsToDebtFree, 0)
        XCTAssertTrue(infeasible.note.contains("小于最低还款"))

        let empty = DebtStrategyEngine.plan(debts: [debts[2]], meta: meta, monthlyBudget: 500, now: fixedNow)
        XCTAssertTrue(empty.feasible)
        XCTAssertTrue(empty.items.isEmpty)
    }

    // MARK: 7. 存钱挑战与愿望清单

    func testV72SavingsChallengeStampsStreakAndWishes() {
        var state = SavingsChallengeState()
        XCTAssertTrue(SavingsChallengeEngine.addStamp(&state, kind: .daily365, dayKey: "2027-01-13", amount: 10, now: fixedNow))
        XCTAssertTrue(SavingsChallengeEngine.addStamp(&state, kind: .daily365, dayKey: "2027-01-14", amount: 20, now: fixedNow))
        XCTAssertTrue(SavingsChallengeEngine.addStamp(&state, kind: .daily365, dayKey: "2027-01-15", amount: 30, now: fixedNow))
        XCTAssertFalse(SavingsChallengeEngine.addStamp(&state, kind: .daily365, dayKey: "2027-01-15", amount: 30), "同一天同一挑战不可重复盖章")
        XCTAssertFalse(SavingsChallengeEngine.addStamp(&state, kind: .weekly52, dayKey: "2027-01-16", amount: 0))
        XCTAssertEqual(SavingsChallengeEngine.totalSaved(state), 60, accuracy: 0.001)
        XCTAssertEqual(SavingsChallengeEngine.totalSaved(state, kind: .daily365), 60, accuracy: 0.001)
        XCTAssertEqual(SavingsChallengeEngine.currentStreak(state, today: "2027-01-15"), 3)
        XCTAssertEqual(SavingsChallengeEngine.currentStreak(state, today: "2027-01-17"), 0)

        let a = SavingsChallengeEngine.blindBoxAmount(seed: "2027-01-15")
        let b = SavingsChallengeEngine.blindBoxAmount(seed: "2027-01-15")
        XCTAssertEqual(a, b)
        XCTAssertTrue((5...88).contains(a))
        XCTAssertEqual(a * 2, (a * 2).rounded(), "盲盒金额应为 0.5 的整数倍")

        let wish = SavingsChallengeEngine.addWish(&state, name: " 相机 ", emoji: "", target: 3000, now: fixedNow)
        XCTAssertEqual(wish?.name, "相机")
        XCTAssertEqual(wish?.emoji, "🎁")
        XCTAssertTrue(SavingsChallengeEngine.saveToWish(&state, id: wish?.id ?? "", amount: 1200))
        XCTAssertEqual(state.wishes.first?.progress ?? 0, 0.4, accuracy: 0.001)
        XCTAssertEqual(state.wishes.first?.remaining ?? 0, 1800, accuracy: 0.001)
        XCTAssertFalse(state.wishes.first?.isDone ?? true)
        XCTAssertTrue(SavingsChallengeEngine.saveToWish(&state, id: wish?.id ?? "", amount: 1800))
        XCTAssertTrue(state.wishes.first?.isDone ?? false)

        let decoded = SavingsChallengeEngine.decode(SavingsChallengeEngine.encode(state))
        XCTAssertEqual(decoded.stamps.count, 3)
        XCTAssertEqual(decoded.wishes.first?.saved ?? 0, 3000, accuracy: 0.001)
    }

    // MARK: 8. 订阅智能

    func testV72SubscriptionHistoryScheduleAndAnnualBill() {
        let txs = [
            tx("s1", 15, "2026-10-15", note: "网易云音乐 会员", category: "fun"),
            tx("s2", 15, "2026-11-15", note: "网易云音乐会员", category: "fun"),
            tx("s3", 25, "2026-12-15", note: "网易云音乐 会员", category: "fun")
        ]
        let histories = SubscriptionIntelligence.histories(txs: txs, now: fixedNow)
        XCTAssertEqual(histories.count, 1)
        let h = histories[0]
        XCTAssertEqual(h.firstAmount, 15, accuracy: 0.001)
        XCTAssertEqual(h.latestAmount, 25, accuracy: 0.001)
        XCTAssertEqual(h.changeAmount, 10, accuracy: 0.001)
        XCTAssertTrue(h.isPriceUp)
        XCTAssertEqual(h.monthsTracked, 3)
        XCTAssertTrue(h.summary.contains("↑"))

        let feb = DateKey.date(from: "2027-02-10")
        XCTAssertEqual(SubscriptionIntelligence.nextChargeDate(day: 31, now: feb), "2027-02-28")
        XCTAssertGreaterThanOrEqual(SubscriptionIntelligence.daysUntilNextCharge(day: 15, now: fixedNow), 0)
        XCTAssertEqual(SubscriptionIntelligence.nextTwelveMonthsCost(amount: 25), 300, accuracy: 0.001)

        let subs = [
            SubscriptionItem(id: "sub1", name: "网易云音乐 会员", amount: 25, day: 15, icon: "🎵", categoryName: "娱乐", accountName: "微信钱包")
        ]
        let bill = SubscriptionIntelligence.annualBill(year: 2027, subscriptions: subs, txs: txs, now: fixedNow)
        XCTAssertEqual(bill.year, 2027)
        XCTAssertEqual(bill.months.count, 12)
        XCTAssertEqual(bill.paidTotal, 0, accuracy: 0.001)
        XCTAssertEqual(bill.total, 300, accuracy: 0.001)
        XCTAssertEqual(bill.averageMonthly, 25, accuracy: 0.001)
        XCTAssertTrue(bill.months.allSatisfy { $0.total == 25 })
    }

    // MARK: 9. 家庭共享 2.0

    func testV72FamilyPlusSnapshotAndPermissions() {
        let members = [
            FamilyMember(id: "me", name: "我", role: .owner, emoji: "👑", joinedAt: fixedNow),
            FamilyMember(id: "mom", name: "妈妈", role: .adult, emoji: "🙋", joinedAt: fixedNow),
            FamilyMember(id: "bro", name: "弟弟", role: .teen, emoji: "🧒", joinedAt: fixedNow)
        ]
        let state = FamilyLedgerState(
            members: members,
            settlements: [
                FamilySettlement(id: "s1", fromMemberId: "mom", toMemberId: "me", amount: 300, date: "2026-12-25", note: "聚餐", settled: true),
                FamilySettlement(id: "s2", fromMemberId: "bro", toMemberId: "me", amount: 100, date: "2026-12-27", note: "电影", settled: false)
            ],
            sharedGoalName: "旅行基金", sharedGoalTarget: 1000, sharedMonthlyBudget: 1500, updatedAt: fixedNow
        )
        let snap = FamilyPlusEngine.snapshot(state: state)
        XCTAssertEqual(snap.memberCount, 3)
        XCTAssertEqual(snap.pendingCount, 1)
        XCTAssertEqual(snap.settledCount, 1)
        XCTAssertEqual(snap.pendingAmount, 100, accuracy: 0.001)
        XCTAssertEqual(snap.settledAmount, 300, accuracy: 0.001)
        XCTAssertEqual(snap.settlementRate, 0.5, accuracy: 0.001)
        XCTAssertEqual(snap.goalProgress, 0.3, accuracy: 0.001)
        XCTAssertEqual(snap.budgetPerMember, 500, accuracy: 0.001)
        XCTAssertEqual(snap.contributions.first?.memberId, "me")
        XCTAssertEqual(snap.contributions.first?.fronted ?? 0, 400, accuracy: 0.001)
        XCTAssertEqual(snap.permissions.count, 4)
        XCTAssertTrue(snap.insights.contains { $0.contains("买单王") })
        XCTAssertFalse(snap.balances.isEmpty)
    }

    // MARK: 10. 旅行 / 外币模式

    func testV72TravelMathFiltersAndStats() {
        let start = DateKey.key(from: DateKey.addDays(-2, to: fixedNow))
        let end = DateKey.key(from: DateKey.addDays(2, to: fixedNow))
        let trip = TravelTrip(destination: "东京", currencyCode: "JPY", budgetCNY: 1000,
                              startDate: DateKey.date(from: start), endDate: DateKey.date(from: end))
        let txs = [
            tx("t1", 200, start, note: "拉面 \(trip.tag)", category: "food", currency: "JPY", originalAmount: 4200),
            tx("t2", 300, DateKey.key(from: fixedNow), note: "药妆 #旅行", category: "shopping", currency: "JPY", originalAmount: 6300),
            tx("t3", 999, DateKey.key(from: DateKey.addDays(-5, to: fixedNow)), note: "出发前 \(trip.tag)"),
            tx("t4", 88, DateKey.key(from: fixedNow), note: "非旅行消费")
        ]
        let matched = TravelMath.tripTransactions(trip: trip, all: txs, now: fixedNow)
        XCTAssertEqual(matched.map(\.id), ["t1", "t2"])

        let stats = TravelMath.stats(trip: trip, all: txs, overrides: ["JPY": 0.05], now: fixedNow)
        XCTAssertEqual(stats.spentCNY, 500, accuracy: 0.001)
        XCTAssertEqual(stats.remainingCNY, 500, accuracy: 0.001)
        XCTAssertEqual(stats.progress, 0.5, accuracy: 0.001)
        XCTAssertEqual(stats.txCount, 2)
        XCTAssertEqual(stats.daysElapsed, 3)
        XCTAssertEqual(stats.daysLeft, 3)
        XCTAssertEqual(stats.foreignSpent, 10500, accuracy: 0.001)
        XCTAssertEqual(stats.dailyAverageCNY, 166.67, accuracy: 0.01)
        XCTAssertEqual(stats.dailyAllowanceCNY, 166.67, accuracy: 0.01)
        XCTAssertEqual(stats.budgetInForeign, 20000, accuracy: 0.001)
        XCTAssertEqual(stats.foreignSymbol, "¥")
    }

    // MARK: 11. 离线家庭分享

    func testV72OfflineFamilyShareRoundTripAndTamper() throws {
        let data = makeData(txs: [tx("t1", 18.8, "2026-12-27", note: "家庭聚餐")])
        let bundle = SyncBundle(exportedAt: fixedNow, deviceName: "TestPhone", ledger: data)

        let file = try OfflineFamilyShareCodec.encodeFile(bundle)
        let fromFile = try OfflineFamilyShareCodec.decodeFile(file)
        XCTAssertEqual(fromFile.ledger.transactions.first?.amount ?? 0, 18.8, accuracy: 0.001)
        XCTAssertTrue(OfflineFamilyShareCodec.summary(of: bundle).contains("TestPhone"))

        var tampered = file
        tampered[tampered.count - 1] ^= 0xFF
        XCTAssertThrowsError(try OfflineFamilyShareCodec.decodeFile(tampered)) { error in
            guard case OfflineFamilyShareError.checksumMismatch = error else {
                return XCTFail("篡改内容应校验失败，实际：\(error)")
            }
        }

        let qr = try XCTUnwrap(OfflineFamilyShareCodec.encodeQRString(bundle, maxLength: 6000))
        XCTAssertTrue(qr.hasPrefix(OfflineFamilyShareCodec.prefix))
        let fromQR = try OfflineFamilyShareCodec.decodeQRString(qr)
        XCTAssertEqual(fromQR.ledger.transactions.count, 1)
        XCTAssertNotNil(OfflineFamilyShareCodec.qrImage(from: qr, scale: 4))

        XCTAssertThrowsError(try OfflineFamilyShareCodec.decodeQRString("NOT-A-LEDGER-CODE")) { error in
            guard case OfflineFamilyShareError.invalidCode = error else {
                return XCTFail("非法前缀应报 invalidCode，实际：\(error)")
            }
        }
    }

    // MARK: 12. 备份编解码与 AES 加密

    func testV72BackupCodecAndCryptoRoundTrip() throws {
        let data = makeData(txs: [
            tx("t1", 25.5, "2026-12-27", note: "午饭, 加了\"引号\""),
            tx("t2", 3000, "2026-12-27", note: "工资", category: "salary", type: .income)
        ])
        let raw = try BackupCodec.encodeJSON(data, pretty: true)
        let decoded = try BackupCodec.decodeJSON(raw)
        XCTAssertEqual(decoded.transactions.count, 2)
        XCTAssertEqual(decoded.transactions.first?.amount ?? 0, 25.5, accuracy: 0.001)

        let csv = BackupCodec.encodeCSV(data)
        XCTAssertTrue(csv.hasPrefix("\u{FEFF}"))
        XCTAssertTrue(csv.contains("日期,类型,分类,账户,金额,备注"))
        XCTAssertTrue(csv.contains("\"午饭, 加了\"\"引号\"\"\""), "CSV 逗号与引号应按 RFC 4180 转义")

        let password = "Ledger#2026"
        let sealed = try BackupCrypto.encrypt(raw, password: password)
        XCTAssertTrue(BackupCrypto.isEncrypted(sealed))
        XCTAssertEqual(try BackupCrypto.decrypt(sealed, password: password), raw)
        XCTAssertThrowsError(try BackupCrypto.decrypt(sealed, password: "wrong"))
        XCTAssertThrowsError(try BackupCrypto.encrypt(raw, password: ""))
        XCTAssertThrowsError(try BackupCrypto.decrypt(Data("plain".utf8), password: password))

        XCTAssertThrowsError(try BackupCodec.decodeJSON(Data("not-json".utf8)))
        var future = data
        future.schemaVersion = 99
        let futureRaw = try BackupCodec.encodeJSON(future)
        XCTAssertThrowsError(try BackupCodec.decodeJSON(futureRaw)) { error in
            XCTAssertTrue(error.localizedDescription.contains("v99"))
        }
    }

    // MARK: 13. 自动本地备份

    func testV72AutoBackupWritesAndPrunes() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let data = makeData(txs: [tx("t1", 42, "2026-12-27", note: "自动备份")])

        for offset in 0..<9 {
            let day = DateKey.addDays(-offset, to: fixedNow)
            XCTAssertNotNil(AutoBackup.write(data, to: dir, now: day))
        }
        let files = AutoBackup.list(in: dir)
        XCTAssertEqual(files.count, AutoBackup.keepDays, "自动备份只保留最近 7 天")
        XCTAssertTrue(AutoBackup.isBackupFile(files[0]))
        XCTAssertTrue(files[0].lastPathComponent > files[1].lastPathComponent)
        let restored = try BackupCodec.decodeJSON(Data(contentsOf: files[0]))
        XCTAssertEqual(restored.transactions.first?.note, "自动备份")
    }

    // MARK: 14. 本地化格式化

    func testV72LocalizationFormatting() {
        XCTAssertEqual(LedgerLocale.formatMoney(1234.5, lang: "zh-Hans"), "¥1,234.50")
        XCTAssertEqual(LedgerLocale.formatMoney(-20, code: "USD", lang: "en"), "-$20.00")
        XCTAssertEqual(LedgerLocale.formatMoney(20, code: "USD", lang: "en", showsPlus: true), "+$20.00")
        XCTAssertEqual(LedgerLocale.formatMoney(.nan, lang: "zh-Hans"), "¥0.00")
        XCTAssertEqual(LedgerLocale.formatDate("2026-12-27", lang: "en"), "Dec 27")
        XCTAssertEqual(LedgerLocale.formatFullDate("2026-12-27", lang: "zh-Hans"), "2026年12月27日")
        XCTAssertEqual(LedgerLocale.formatDate("bad-date", lang: "en"), "bad-date")
        XCTAssertEqual(LedgerLocale.formatMonth("2026-12", lang: "en"), "Dec 2026")
        XCTAssertEqual(LedgerLocale.formatPercent(0.256, lang: "zh-Hans"), "25.6%")
        XCTAssertTrue(LedgerLocale.formatCompactMoney(123_456, lang: "zh-Hans").hasSuffix("万"))
        XCTAssertEqual(LedgerLocale.relativeDate("2026-12-27", lang: "en", now: DateKey.date(from: "2026-12-27")), "Today")
        XCTAssertEqual(LedgerLocale.relativeDate("2026-12-26", lang: "en", now: DateKey.date(from: "2026-12-27")), "Yesterday")
    }

    // MARK: 15. Watch 快照与小组件载荷兼容

    func testV72WatchSnapshotISO8601RoundTrip() throws {
        let snapshot = WatchSnapshot(
            monthTitle: "12月", monthExpense: 1827.89, monthIncome: 2000, totalBudget: 2200,
            netWorth: 4274.29, topCategoryName: "餐饮", goalSaved: 500, goalTarget: 3000,
            updatedAt: fixedNow, isSample: false, mascotLevel: 3, streakDays: 7, fishCount: 12,
            todayExpense: 45.5, recent7Days: [30, 0, 18, 45.5, 12, 8, 45.5],
            travelName: "东京", travelCurrency: "JPY", travelBudgetProgress: 0.4
        )
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        let raw = try enc.encode(snapshot)
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let decoded = try dec.decode(WatchSnapshot.self, from: raw)
        XCTAssertEqual(decoded, snapshot)
        XCTAssertEqual(decoded.recent7Days?.count, 7)

        // 旧版载荷缺失可选字段时仍能解码
        let legacy = """
        {"monthTitle":"12月","monthExpense":100,"monthIncome":0,"totalBudget":500,"netWorth":0,"topCategoryName":"","goalSaved":0,"goalTarget":0,"updatedAt":"2027-01-15T08:00:00Z","isSample":false}
        """
        let old = try dec.decode(WatchSnapshot.self, from: Data(legacy.utf8))
        XCTAssertEqual(old.monthExpense, 100, accuracy: 0.001)
        XCTAssertNil(old.todayExpense)
        XCTAssertNil(old.travelName)
    }

    // MARK: 16. 数据迁移中心

    func testV72MigrationPreviewAndDuplicateFilter() {
        let preview = MigrationEngine.buildPreview(
            text: MigrationEngine.sampleCSV(.qianji), source: .qianji,
            defaultAccountId: "wx", defaultExpenseCategoryId: "food", defaultIncomeCategoryId: "salary",
            categories: makeCategories(), accounts: makeAccounts(), now: fixedNow
        )
        XCTAssertFalse(preview.isEmpty)
        XCTAssertEqual(preview.drafts.count, 2)
        XCTAssertEqual(preview.drafts[0].amount, 25, accuracy: 0.001)
        XCTAssertEqual(preview.drafts[0].type, .expense)
        XCTAssertEqual(preview.drafts[1].amount, 3000, accuracy: 0.001)
        XCTAssertEqual(preview.drafts[1].type, .income)
        XCTAssertTrue(MigrationEngine.parseCSV("a,b\n\"x,1\",\"y\"\n").count >= 2)
        XCTAssertEqual(MigrationEngine.parseAmount("-25.00"), -25)
        XCTAssertEqual(MigrationEngine.parseAmount("¥1,234.50"), 1234.5)
        XCTAssertEqual(MigrationEngine.detectSource(csv: "钱迹导出"), .qianji)
    }

    // MARK: 17. 报销与异常输入

    func testV72ReimburseEngineAndInvalidBackup() throws {
        let txs = [
            tx("r1", 100, "2026-12-27", note: "差旅"),
            tx("r2", 50, "2026-12-27", note: "打车"),
            tx("r3", 30, "2026-12-27", note: "退款", type: .income)
        ]
        let map: [String: ReimburseStatus] = ["r1": .pending, "r2": .done, "r3": .refunded]
        XCTAssertEqual(ReimburseEngine.total(map, statuses: [.pending], txs: txs), 100, accuracy: 0.001)
        XCTAssertEqual(ReimburseEngine.total(map, statuses: [.pending, .done], txs: txs), 150, accuracy: 0.001)
        XCTAssertEqual(ReimburseEngine.count(map, status: .refunded), 1)
        XCTAssertEqual(ReimburseEngine.parse("done"), .done)
        XCTAssertNil(ReimburseEngine.parse("unknown"))
        XCTAssertEqual(ReimburseFile.decode(ReimburseFile.encode(["r1": "pending"]))["r1"], "pending")
    }

    // MARK: 18. 发布门禁与版本元数据

    func testV72ReleaseMetadataAndGates() {
        XCTAssertEqual(ReleaseQualityV7.version, "7.5.0")
        XCTAssertEqual(ReleaseQualityV7.build, 750)
        XCTAssertTrue(ReleaseQualityV7.changelog.first?.contains("7.5.0") ?? false)
        XCTAssertGreaterThanOrEqual(ReleaseQualityV7.testCoverage.last?.count ?? 0, 27, "按钮级 UI 自动化应达到 27 条")
        XCTAssertGreaterThanOrEqual(ReleaseQualityV7.totalAutomationTests, 284)
        XCTAssertTrue(ReleaseQualityV7.qaChecklist.contains { $0.contains("v7.4.0") })

        let categories = makeCategories()
        let data = makeData(txs: [tx("t1", 30, "2026-12-27")], budget: 3000, categories: categories)
        var settings = data.settings
        settings.isSample = false
        settings.totalBudget = 3000
        settings.faceIDLock = true
        let gates = ReleaseQualityV7.gates(data: data, backupsCount: 1, settings: settings, privacyEnabled: true, stabilityPassed: true, now: fixedNow)
        XCTAssertEqual(gates.count, 7)
        XCTAssertEqual(gates.filter(\.isRequired).count, 5)
        XCTAssertTrue(gates.allSatisfy(\.passed))
        XCTAssertTrue(ReleaseQualityV7.gateSummary(gates).contains("可以发布"))
        XCTAssertEqual(AppUpdateChecker.compareVersions("7.3.0", "7.2.9"), 1)
    }
}
