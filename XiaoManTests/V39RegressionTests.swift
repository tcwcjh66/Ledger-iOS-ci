import XCTest
@testable import XiaoManLedger

// MARK: - v3.9 回归：回收站、JSON 持久化、清空示例、数据不丢

@MainActor
final class V39RegressionTests: XCTestCase {

    private func makeData(now: Date) -> LedgerData {
        let cats = [
            LedgerCategory(id: "food", name: "餐饮", icon: "🍜", colorHex: "#FF9F0A", type: .expense),
            LedgerCategory(id: "salary", name: "工资", icon: "💰", colorHex: "#56D6B8", type: .income)
        ]
        let accounts = [
            LedgerAccount(id: "wx", name: "微信钱包", type: .virtual, icon: "💬", colorHex: "#5AB8FF", initial: 2000, creditLimit: 0)
        ]
        let txs = [
            Tx(id: "v39-t1", type: .expense, amount: 28.5, categoryId: "food", accountId: "wx", toAccountId: nil,
               date: "2026-12-27", note: "午餐", goalId: nil, recurringId: nil, createdAt: now),
            Tx(id: "v39-t2", type: .income, amount: 3000, categoryId: "salary", accountId: "wx", toAccountId: nil,
               date: "2026-12-27", note: "兼职工资", goalId: nil, recurringId: nil, createdAt: now)
        ]
        return LedgerData(transactions: txs, accounts: accounts, categories: cats, goals: [], recurring: [],
                          settings: LedgerSettings(isSample: false, totalBudget: 2000))
    }

    private func makeTempDir() -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("LedgerV39Tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func testRecycleBinCodecRoundTrip() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let tx = makeData(now: now).transactions[0]
        let raw = RecycleBinCodec.encode([DeletedTx(tx: tx, deletedAt: now)])
        let decoded = RecycleBinCodec.decode(raw)
        XCTAssertEqual(decoded.count, 1)
        XCTAssertEqual(decoded.first?.tx.id, tx.id)
        XCTAssertEqual(decoded.first?.tx.amount ?? 0, 28.5, accuracy: 0.001)
        XCTAssertEqual(decoded.first?.tx.note, "午餐")
    }

    func testJSONRepositoryRoundTrip() throws {
        let dir = makeTempDir()
        let url = dir.appendingPathComponent("Ledger.json")
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let repo = JSONFileLedgerRepository(fileURL: url)
        try repo.save(makeData(now: now))
        let loaded = try repo.load()
        XCTAssertEqual(loaded?.transactions.count, 2)
        XCTAssertEqual(loaded?.accounts.first?.name, "微信钱包")
        XCTAssertEqual(loaded?.settings.totalBudget ?? 0, 2000, accuracy: 0.001)
    }

    func testDeleteMovesToRecycleBinAndRestore() throws {
        let dir = makeTempDir()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let repo = JSONFileLedgerRepository(fileURL: dir.appendingPathComponent("Ledger.json"))
        try repo.save(makeData(now: now))
        let store = LedgerStore(repository: repo, now: { now }, bookFileURL: dir.appendingPathComponent("Bookshelf.json"))
        XCTAssertEqual(store.data.transactions.count, 2)

        let err = store.deleteTransaction(id: "v39-t1")
        XCTAssertNil(err)
        XCTAssertEqual(store.data.transactions.count, 1)
        XCTAssertEqual(store.recycled.count, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("Trash.json").path))

        let restoreErr = store.restoreRecycled(id: "v39-t1")
        XCTAssertNil(restoreErr)
        XCTAssertEqual(store.data.transactions.count, 2)
        XCTAssertTrue(store.recycled.isEmpty)
    }

    func testClearSamplePersistsEmptyLedger() throws {
        let dir = makeTempDir()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let repo = JSONFileLedgerRepository(fileURL: dir.appendingPathComponent("Ledger.json"))
        try repo.save(makeData(now: now))
        let store = LedgerStore(repository: repo, now: { now }, bookFileURL: dir.appendingPathComponent("Bookshelf.json"))
        store.clearSample()
        XCTAssertTrue(store.data.transactions.isEmpty)
        XCTAssertTrue(store.recycled.isEmpty)

        // 重新冷启动，确认不会回退到示例数据
        let reloaded = try repo.load()
        XCTAssertEqual(reloaded?.transactions.count ?? -1, 0)
        let store2 = LedgerStore(repository: repo, now: { now }, bookFileURL: dir.appendingPathComponent("Bookshelf.json"))
        XCTAssertTrue(store2.data.transactions.isEmpty)
    }

    func testMonthStatsAfterRestore() throws {
        let dir = makeTempDir()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let repo = JSONFileLedgerRepository(fileURL: dir.appendingPathComponent("Ledger.json"))
        try repo.save(makeData(now: now))
        let store = LedgerStore(repository: repo, now: { now }, bookFileURL: dir.appendingPathComponent("Bookshelf.json"))
        _ = store.deleteTransaction(id: "v39-t1")
        XCTAssertEqual(store.data.transactions.count, 1)
        let restored = store.restoreRecycled(id: "v39-t1")
        XCTAssertNil(restored)
        let stats = store.monthStats("2026-12")
        XCTAssertEqual(store.data.transactions.count, 2)
        XCTAssertGreaterThanOrEqual(stats.expense, 28.5)
    }
}