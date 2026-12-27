import XCTest
@testable import XiaoManLedger

// MARK: - v3.8 单测：同步 3.0 / 安全备份 2.0 / 自然语言 2.0 / 账单雷达 / 预算 4.0 / 规则 3.0 / 报告 3.0 / 场景账本 / 自动锁定

@MainActor
final class InsightsV38Tests: XCTestCase {

    private func now() -> Date {
        DateKey.calendar.date(from: DateComponents(year: 2026, month: 12, day: 27, hour: 10))!
    }

    func testSyncSchema3RoundTripAndLegacyUpgrade() throws {
        let data = Defaults.sampleState(now: now())
        let debt = Debt(id: "d38", counterparty: "小王", direction: .borrow, amount: 300, paid: 100, dateKey: "2026-12-01", note: "测试", createdAt: now(), dueDateKey: "2026-12-30")
        let bundle = SyncBundle(ledger: data, debts: [debt], fxOverrides: ["USD": 7.1], fxHistory: [FXRateSnapshot(code: "USD", rate: 7.12, dateKey: "2026-12-27")])
        let raw = try SyncBundleCodec.encode(bundle)
        let decoded = try SyncBundleCodec.decode(raw)
        XCTAssertEqual(decoded.schemaVersion, SyncBundle.currentSchemaVersion)
        XCTAssertEqual(decoded.debts.count, 1)
        XCTAssertEqual(decoded.fxOverrides["USD"], 7.1)

        let legacy = DataMigrationV3.legacyBundleJSON(ledger: data)
        let old = try SyncBundleCodec.decode(legacy)
        XCTAssertEqual(old.schemaVersion, 1)
        let upgraded = SyncV3Engine.upgraded(old)
        XCTAssertEqual(upgraded.schemaVersion, 3)
        XCTAssertTrue(upgraded.debts.isEmpty)
    }

    func testBackupArchiveChecksumAndInspect() throws {
        let data = Defaults.sampleState(now: now())
        let bundle = SyncBundle(ledger: data)
        let raw = try BackupArchiveCodec.encode(bundle, deviceName: "UnitTest", appVersion: "3.8.0", now: now())
        let info = BackupInspector.inspect(raw)
        XCTAssertEqual(info.kind, .archive)
        XCTAssertEqual(info.issueCount, 0)
        XCTAssertEqual(info.checksumOK, true)
        XCTAssertEqual(info.schemaVersion, 3)
        XCTAssertEqual(info.transactionCount, data.transactions.count)

        var tampered = raw
        tampered.append(Data("x".utf8))
        let bad = BackupInspector.inspect(tampered)
        XCTAssertGreaterThan(bad.issueCount, 0)
        XCTAssertThrowsError(try BackupArchiveCodec.decodeArchive(tampered))
    }

    func testDataAuditAndRepair() {
        let base = Defaults.sampleState(now: now())
        var broken = base
        let bad = Tx(id: "dup", type: .expense, amount: -5, categoryId: "ghost", accountId: "ghost", toAccountId: nil, date: "2026-13-40", note: "", goalId: nil, recurringId: nil, createdAt: now())
        let goodDup = Tx(id: "dup", type: .expense, amount: 20, categoryId: "ghost", accountId: "wx", toAccountId: nil, date: "2026-12-01", note: "", goalId: nil, recurringId: nil, createdAt: now())
        broken.transactions.append(contentsOf: [bad, goodDup])
        let audit = DataMigrationV3.audit(broken, debts: [], installments: [], fxHistory: [])
        XCTAssertFalse(audit.isHealthy)
        XCTAssertEqual(audit.duplicateTransactionIDs, 1)
        XCTAssertEqual(audit.invalidTransactionCount, 1)
        let repaired = DataMigrationV3.repair(broken)
        XCTAssertEqual(repaired.removed, 1)
        XCTAssertEqual(repaired.repaired, 1)
        XCTAssertTrue(DataMigrationV3.audit(repaired.data, debts: [], installments: [], fxHistory: []).isHealthy)
    }

    func testSmartEntryBatchAndChineseNumbers() {
        let data = Defaults.sampleState(now: now())
        let batch = SmartEntryEngine.parseBatch(SmartEntryEngine.batchExample, categories: data.categories, accounts: data.accounts, lastAccountId: "wx", now: now())
        XCTAssertEqual(batch.count, 3)
        XCTAssertTrue(batch.allSatisfy(\.isValid))
        let single = SmartEntryEngine.parseOne("三天前 午饭 三十五块五 微信 餐饮", categories: data.categories, accounts: data.accounts, lastAccountId: "wx", now: now())
        XCTAssertTrue(single.isValid)
        XCTAssertEqual(single.draft.amount, 35.5, accuracy: 0.001)
        XCTAssertEqual(single.draft.dateKey, "2026-12-24")
        XCTAssertEqual(single.draft.type, .expense)
    }

    func testBillRadarAndReminderCenter() {
        let data = Defaults.sampleState(now: now())
        let radarTx = [
            Tx(id: "b1", type: .expense, amount: 25, categoryId: "fun", accountId: "wx", toAccountId: nil, date: "2026-10-15", note: "视频会员", goalId: nil, recurringId: nil, createdAt: now()),
            Tx(id: "b2", type: .expense, amount: 25, categoryId: "fun", accountId: "wx", toAccountId: nil, date: "2026-11-15", note: "视频会员", goalId: nil, recurringId: nil, createdAt: now()),
            Tx(id: "b3", type: .expense, amount: 25, categoryId: "fun", accountId: "wx", toAccountId: nil, date: "2026-12-15", note: "视频会员", goalId: nil, recurringId: nil, createdAt: now())
        ]
        let bills = BillRadarEngine.detectBills(txs: radarTx, categories: data.categories, existing: [], now: now())
        XCTAssertEqual(bills.first?.name, "视频会员")
        XCTAssertEqual(bills.first?.occurrences, 3)
        XCTAssertFalse(bills.first?.alreadyTracked ?? true)
        let items = BillRadarEngine.reminders(data: data, debts: [], debtMeta: [:], budgetPlan: nil, now: now())
        XCTAssertFalse(items.isEmpty)
        XCTAssertTrue(items.allSatisfy { !$0.title.isEmpty })
    }

    func testBudgetForecastRuleSandboxAndReport() {
        let data = Defaults.sampleState(now: now())
        let plan = BudgetPlan(year: 2026, annualTotal: 24000, quarterly: ["2026-Q4": 6000], categoryAnnual: [:], commonMonthly: 1500, updatedAt: now())
        let f = BudgetForecastEngine.forecast(ym: "2026-12", data: data, budgetPlan: plan, now: now())
        XCTAssertEqual(f.monthBudget, 1500)
        XCTAssertTrue(f.hasBudget)
        XCTAssertGreaterThan(f.projectedSpend, 0)
        XCTAssertGreaterThanOrEqual(f.safeDaily, 0)

        let merchants = ReportV3Engine.merchants(txs: data.transactions, data: data, ym: "2026-12", limit: 50)
        XCTAssertFalse(merchants.isEmpty)
        XCTAssertEqual(merchants.reduce(0) { $0 + $1.share }, 1.0, accuracy: 0.01)
        let cmp = ReportV3Engine.monthComparison(txs: data.transactions, data: data, ym: "2026-12")
        XCTAssertEqual(cmp.previousYM, "2026-11")
        let highlights = ReportV3Engine.annualHighlights(txs: data.transactions, data: data, year: 2026)
        XCTAssertGreaterThan(highlights.transactionCount, 0)
        XCTAssertFalse(ReportV3Engine.shareText(year: 2026, txs: data.transactions, data: data, lang: "zh").isEmpty)
    }

    func testSceneBooksAndAutoLockPolicy() {
        let base = Defaults.sampleState(now: now())
        let travel = SceneBookEngine.makeData(scene: .travel, from: base, now: now())
        XCTAssertEqual(travel.accounts.count, Defaults.accounts(sample: false).count)
        XCTAssertTrue(travel.accounts.allSatisfy { $0.initial == 0 })
        XCTAssertEqual(travel.settings.totalBudget, BookScene.travel.defaultMonthlyBudget)
        XCTAssertFalse(travel.categories.isEmpty)
        XCTAssertEqual(BookScene.allCases.count, 5)
        XCTAssertEqual(AutoLockPolicy.options, [0, 30, 60, 300])
        let t0 = now()
        XCTAssertFalse(AutoLockPolicy.shouldLock(backgroundedAt: t0, now: t0.addingTimeInterval(20), timeoutSeconds: 30))
        XCTAssertTrue(AutoLockPolicy.shouldLock(backgroundedAt: t0, now: t0.addingTimeInterval(31), timeoutSeconds: 30))
        XCTAssertFalse(AutoLockPolicy.shouldLock(backgroundedAt: nil, now: t0, timeoutSeconds: 0))
    }

    func testLocalizedFormatting() {
        XCTAssertEqual(LedgerLocale.formatMoney(12.5, code: "CNY", lang: "zh"), "¥12.50")
        XCTAssertTrue(LedgerLocale.formatMoney(12.5, code: "USD", lang: "en").contains("12.50"))
        XCTAssertEqual(LedgerLocale.isEnglish("en"), true)
        XCTAssertEqual(LedgerLocale.isEnglish("zh"), false)
        XCTAssertFalse(L10n.t38("提醒中心", "en").isEmpty)
    }
}