import XCTest
@testable import XiaoManLedger

// MARK: - v3.5 单测：投资资产估值 / 同步信封合并 / 家庭共享码 / 家庭加密 / 日期校验

@MainActor
final class InsightsV35Tests: XCTestCase {

    private func day(_ s: String) -> Date { DateKey.date(from: s) }

    private func tx(_ id: String, _ amount: Double, _ date: String, note: String = "") -> Tx {
        Tx(id: id, type: .expense, amount: amount, categoryId: "food", accountId: "wx", toAccountId: nil,
           date: date, note: note, goalId: nil, recurringId: nil, createdAt: day(date))
    }

    private func fund(_ updated: Date = DateKey.date(from: "2026-12-27")) -> InvestmentHolding {
        InvestmentHolding(id: "inv-fund", name: "沪深300指数基金", code: "510300", kind: .fund,
                          shares: 1000, costPrice: 1.0, currentPrice: 1.25, updatedAt: updated)
    }

    // MARK: 投资估值

    func testInvestmentValuationAndSummary() {
        let now = day("2026-12-27")
        let f = fund(now)
        let s = InvestmentHolding(id: "inv-stock", name: "某股票", code: "AAPL", kind: .stock,
                                  shares: 20, costPrice: 50, currentPrice: 45, updatedAt: now)
        let d = InvestmentHolding(id: "inv-dep", name: "一年定期", kind: .deposit,
                                  shares: 10000, costPrice: 1, currentPrice: 1,
                                  annualRate: 3.65, startDate: "2026-01-01", termMonths: 12, updatedAt: now)

        XCTAssertEqual(InvestmentEngine.cost(f), 1000)
        XCTAssertEqual(InvestmentEngine.marketValue(f, now: now), 1250)
        XCTAssertEqual(InvestmentEngine.profit(f, now: now), 250)
        XCTAssertEqual(InvestmentEngine.profitRate(f, now: now), 0.25, accuracy: 0.0001)

        XCTAssertEqual(InvestmentEngine.cost(s), 1000)
        XCTAssertEqual(InvestmentEngine.marketValue(s, now: now), 900)
        XCTAssertEqual(InvestmentEngine.profit(s, now: now), -100)
        XCTAssertEqual(InvestmentEngine.profitRate(s, now: now), -0.1, accuracy: 0.0001)

        XCTAssertEqual(InvestmentEngine.cost(d), 10000)
        XCTAssertEqual(InvestmentEngine.marketValue(d, now: now), 10360, accuracy: 0.02)
        XCTAssertEqual(InvestmentEngine.marketValue(d, now: day("2027-06-01")), 10365, accuracy: 0.01)
        XCTAssertFalse(InvestmentEngine.isMatured(d, now: now))
        XCTAssertTrue(InvestmentEngine.isMatured(d, now: day("2027-01-02")))

        let sum = InvestmentEngine.summary([f, s, d], now: now)
        XCTAssertEqual(sum.count, 3)
        XCTAssertEqual(sum.cost, 12000)
        XCTAssertEqual(sum.marketValue, 12510)
        XCTAssertEqual(sum.profit, 510)
        XCTAssertEqual(sum.profitRate, 0.0425, accuracy: 0.0001)

        let alloc = InvestmentEngine.allocation([f, s, d], now: now)
        XCTAssertEqual(alloc.count, 3)
        XCTAssertEqual(alloc.first?.kind, .deposit)
        XCTAssertEqual(alloc.first?.ratio ?? 0, 10360.0 / 12510.0, accuracy: 0.001)
    }

    func testInvestmentValidationAndMerge() {
        XCTAssertNotNil(InvestmentEngine.validate(InvestmentHolding(name: "", kind: .fund, shares: 1, costPrice: 1)))
        XCTAssertNotNil(InvestmentEngine.validate(InvestmentHolding(name: "x", kind: .fund, shares: 0, costPrice: 1)))
        XCTAssertNotNil(InvestmentEngine.validate(InvestmentHolding(name: "x", kind: .deposit, shares: 100, annualRate: 2, startDate: "2026-01-01", termMonths: 0)))
        XCTAssertNotNil(InvestmentEngine.validate(InvestmentHolding(name: "x", kind: .fund, shares: 10, costPrice: 0, currentPrice: 0)))
        let d = InvestmentHolding(name: "定期", kind: .deposit, shares: 1000, annualRate: 2, startDate: "2026-01-01", termMonths: 12)
        XCTAssertNil(InvestmentEngine.validate(d))

        let old = fund()
        let newer = InvestmentHolding(id: "inv-fund", name: "沪深300ETF", code: "510300", kind: .fund,
                                      shares: 1000, costPrice: 1.0, currentPrice: 1.30, updatedAt: day("2026-12-28"))
        let merged = InvestmentEngine.merge(local: [old], incoming: [newer])
        XCTAssertEqual(merged.count, 1)
        XCTAssertEqual(merged.first?.name, "沪深300ETF")

        let round = InvestmentFileCodec.decode(InvestmentFileCodec.encode([old]))
        XCTAssertEqual(round.count, 1)
        XCTAssertEqual(round.first?.code, "510300")
    }

    // MARK: 同步信封

    func testSyncBundleRoundtripAndLegacyFallback() throws {
        let now = day("2026-12-27")
        let ledger = LedgerData(transactions: [tx("a", 10, "2026-12-01")], accounts: [], categories: [])
        let bundle = SyncBundle(exportedAt: now, deviceName: "iPhone-A", ledger: ledger, investments: [fund(now)])
        let raw = try SyncBundleCodec.encode(bundle)
        let back = try SyncBundleCodec.decode(raw)
        XCTAssertEqual(back.deviceName, "iPhone-A")
        XCTAssertEqual(back.ledger.transactions.count, 1)
        XCTAssertEqual(back.investments.count, 1)

        let legacyRaw = try BackupCodec.encodeJSON(ledger)
        let legacy = try SyncBundleCodec.decode(legacyRaw)
        XCTAssertEqual(legacy.ledger.transactions.count, 1)
        XCTAssertTrue(legacy.investments.isEmpty)
        XCTAssertEqual(legacy.deviceName, "旧版备份")
    }

    func testSyncEngineMergesLedgerAndInvestments() {
        let now = day("2026-12-27")
        let local = LedgerData(transactions: [tx("a", 10, "2026-12-01")], accounts: [], categories: [])
        let remoteLedger = LedgerData(transactions: [
            tx("a", 10, "2026-12-01"),
            tx("b", 20, "2026-12-02", note: "remote")
        ], accounts: [], categories: [])
        let newerFund = InvestmentHolding(id: "inv-fund", name: "沪深300ETF", code: "510300", kind: .fund,
                                          shares: 1000, costPrice: 1.0, currentPrice: 1.30, updatedAt: day("2026-12-28"))
        let stock = InvestmentHolding(id: "inv-stock", name: "某股票", kind: .stock,
                                      shares: 20, costPrice: 50, currentPrice: 45, updatedAt: now)
        let remote = SyncBundle(exportedAt: now, deviceName: "iPhone-B", ledger: remoteLedger, investments: [newerFund, stock])

        let merged = SyncEngine.merge(localLedger: local, localInvestments: [fund()], remote: remote)
        XCTAssertEqual(merged.ledger.transactions.count, 2)
        XCTAssertEqual(merged.investments.count, 2)
        XCTAssertEqual(merged.report.added, 1)
        XCTAssertEqual(merged.report.investmentAdded, 1)
        XCTAssertEqual(merged.report.investmentUpdated, 1)
        XCTAssertTrue(merged.report.summary.contains("投资 新增 1 / 更新 1"))
    }

    // MARK: 家庭共享码

    func testFamilyCodeAndEncryption() throws {
        let code = FamilyLedgerCode.generate()
        XCTAssertEqual(code.count, 6)
        XCTAssertTrue(code.allSatisfy { FamilyLedgerCode.alphabet.contains($0) })
        XCTAssertEqual(FamilyLedgerCode.normalize("ab-cd ef"), "ABCDEF")
        XCTAssertNil(FamilyLedgerCode.normalize("ABCDE0"))
        XCTAssertNil(FamilyLedgerCode.normalize("ABCDE"))
        let rec = FamilyLedgerCode.recordName(for: "ab-cd ef")
        XCTAssertEqual(rec, FamilyLedgerCode.recordName(for: "ABCDEF"))
        XCTAssertTrue(rec.hasPrefix("family-"))
        XCTAssertEqual(rec.count, 23)
        XCTAssertFalse(rec.contains("ABCDEF"))

        let ledger = LedgerData(transactions: [tx("a", 10, "2026-12-01")], accounts: [], categories: [])
        let bundle = SyncBundle(exportedAt: day("2026-12-27"), deviceName: "iPhone-A", ledger: ledger, investments: [fund()])
        let sealed = try FamilyLedgerCodec.encrypt(bundle, code: "abcdef")
        XCTAssertTrue(BackupCrypto.isEncrypted(sealed))
        let back = try FamilyLedgerCodec.decrypt(sealed, code: "ABCDEF")
        XCTAssertEqual(back.ledger.transactions.count, 1)
        XCTAssertEqual(back.investments.count, 1)
        XCTAssertThrowsError(try FamilyLedgerCodec.decrypt(sealed, code: "GHJKLM"))
        XCTAssertThrowsError(try FamilyLedgerCodec.encrypt(bundle, code: "BAD"))
    }

    func testDateKeyValidation() {
        XCTAssertTrue(DateKey.isValidKey("2026-02-28"))
        XCTAssertTrue(DateKey.isValidKey("2028-02-29"))
        XCTAssertFalse(DateKey.isValidKey("2026-02-29"))
        XCTAssertFalse(DateKey.isValidKey("2026-13-01"))
        XCTAssertFalse(DateKey.isValidKey("2026-1-1"))
        XCTAssertFalse(DateKey.isValidKey(""))
    }
}