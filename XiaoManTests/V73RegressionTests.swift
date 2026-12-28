import XCTest
@testable import XiaoManLedger

// MARK: - v7.3 工程回归：旧版升级 / 数据健康 3.0 / 损坏备份 / 低磁盘回滚 / 日期与超大值 / 10 万压测 / 脱敏 / 本地化 / 性能预算 / 发布门禁

@MainActor
final class FailingRepositoryV73: LedgerRepository {
    var ledger: LedgerData
    var shouldFail = false

    init(_ ledger: LedgerData) { self.ledger = ledger }

    func load() throws -> LedgerData? { ledger }

    func save(_ data: LedgerData) throws {
        if shouldFail {
            throw NSError(domain: "LedgerV73Tests", code: 28, userInfo: [NSLocalizedDescriptionKey: "磁盘空间不足"])
        }
        ledger = data
    }

    func clear() throws { ledger = LedgerData() }
}

@MainActor
final class V73RegressionTests: XCTestCase {

    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000) // 2027-01-15 08:00 UTC

    // MARK: Fixtures

    private func makeCategories() -> [LedgerCategory] {
        [
            LedgerCategory(id: "food", name: "餐饮", icon: "🍜", colorHex: "#FF9F0A", type: .expense, budget: 800),
            LedgerCategory(id: "transport", name: "交通", icon: "🚌", colorHex: "#5AB8FF", type: .expense),
            LedgerCategory(id: "salary", name: "工资", icon: "💰", colorHex: "#56D6B8", type: .income)
        ]
    }

    private func makeAccounts() -> [LedgerAccount] {
        [
            LedgerAccount(id: "wx", name: "微信钱包", type: .virtual, icon: "💬", colorHex: "#5AB8FF", initial: 2000, creditLimit: 0),
            LedgerAccount(id: "bank", name: "银行卡", type: .debit, icon: "🏦", colorHex: "#34C759", initial: 5000, creditLimit: 0)
        ]
    }

    private func makeData(txs: [Tx] = []) -> LedgerData {
        LedgerData(transactions: txs, accounts: makeAccounts(), categories: makeCategories(), goals: [], recurring: [],
                   settings: LedgerSettings(isSample: false, totalBudget: 2000))
    }

    private func tx(_ id: String, _ amount: Double, _ date: String, note: String = "", category: String? = "food",
                    type: TxType = .expense, account: String = "wx") -> Tx {
        Tx(id: id, type: type, amount: amount, categoryId: category, accountId: account, toAccountId: nil,
           date: date, note: note, goalId: nil, recurringId: nil, createdAt: fixedNow, currency: nil, originalAmount: nil)
    }

    private func tempDir() -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("LedgerV73Tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func makeStore(repo: FailingRepositoryV73, dir: URL) -> LedgerStore {
        let now = fixedNow
        return LedgerStore(repository: repo, now: { now }, bookFileURL: dir.appendingPathComponent("Ledger.json"),
                           autoBackupDir: dir.appendingPathComponent("AutoBackups", isDirectory: true))
    }

    // MARK: 1. v3.8 旧版 JSON 字段缺失兼容

    func testV73LegacyV38PayloadDefaults() throws {
        let original = makeData(txs: [tx("t1", 25.5, "2026-12-28", note: "旧版本午饭"), tx("t2", 3000, "2026-12-28", note: "工资", category: "salary", type: .income)])
        let legacy = LedgerUpgradeV73.makeLegacyPayload(from: original)
        let decoded = try BackupCodec.decodeJSON(legacy)
        XCTAssertEqual(decoded.schemaVersion, 1, "未写 schemaVersion 时应回落到 1")
        XCTAssertEqual(decoded.transactions.count, 2)
        XCTAssertEqual(decoded.transactions.first?.amount ?? 0, 25.5, accuracy: 0.001)
        XCTAssertEqual(decoded.transactions.first?.note, "旧版本午饭")
        XCTAssertNil(decoded.transactions.first?.currency)
        XCTAssertNil(decoded.transactions.first?.originalAmount)
        XCTAssertEqual(decoded.categories.first { $0.id == "food" }?.budget, 0)
        XCTAssertEqual(decoded.settings.autoLockSeconds, 60)
        XCTAssertEqual(decoded.settings.totalBudget, 2000, accuracy: 0.001)
        XCTAssertEqual(decoded.settings.nickname, "Ledger 用户")
        XCTAssertTrue(decoded.goals.isEmpty)
        XCTAssertTrue(decoded.recurring.isEmpty)
    }

    // MARK: 2. 极简 v1 账本仍可读取与归档

    func testV73MinimalV1LedgerDecodesAndBackupRoundTrip() throws {
        let json = """
        {"schemaVersion":1,"transactions":[{"id":"t1","type":"expense","amount":12.5,"accountId":"wx","date":"2026-12-20"}],"accounts":[{"id":"wx"}],"categories":[{"id":"food"}]}
        """
        let decoded = try BackupCodec.decodeJSON(Data(json.utf8))
        XCTAssertEqual(decoded.transactions.count, 1)
        XCTAssertEqual(decoded.transactions.first?.note, "")
        XCTAssertEqual(decoded.accounts.first?.name, "账户")
        XCTAssertEqual(decoded.accounts.first?.type, .debit)
        XCTAssertEqual(decoded.categories.first?.type, .expense)
        XCTAssertEqual(decoded.settings.faceIDLock, false)

        let upgraded = try LedgerUpgradeV73.upgrade(Data(json.utf8))
        XCTAssertEqual(upgraded.outcome.schemaBefore, 1)
        XCTAssertEqual(upgraded.outcome.schemaAfter, SyncBundle.currentSchemaVersion)
        XCTAssertEqual(upgraded.data.schemaVersion, SyncBundle.currentSchemaVersion)
        let reencoded = try BackupCodec.encodeJSON(upgraded.data)
        let again = try BackupCodec.decodeJSON(reencoded)
        XCTAssertEqual(again.transactions.first?.amount ?? 0, 12.5, accuracy: 0.001)
    }

    // MARK: 3. 升级幂等 + 指纹稳定

    func testV73UpgradeIdempotentFingerprintStable() throws {
        let original = makeData(txs: [tx("t1", 18, "2026-12-27"), tx("t2", 42.5, "2026-12-28", note: "超市")])
        let raw = LedgerUpgradeV73.makeLegacyPayload(from: original)
        let first = try LedgerUpgradeV73.upgrade(raw).data
        let second = try LedgerUpgradeV73.upgrade(try BackupCodec.encodeJSON(first)).data
        XCTAssertEqual(DataHealthV73.fingerprint(first), DataHealthV73.fingerprint(second))
        XCTAssertEqual(first.transactions.map(\.id), second.transactions.map(\.id))
        XCTAssertEqual(first.transactions.map(\.amount), second.transactions.map(\.amount))
        let before = DataHealthV73.fingerprint(first)
        var changed = first
        changed.transactions[0].amount += 1
        XCTAssertNotEqual(before, DataHealthV73.fingerprint(changed))
    }

    // MARK: 4. 数据健康检查发现新增问题

    func testV73DataHealthDetectsIssues() {
        var data = makeData(txs: [
            tx("dup", 10, "2026-12-27"),
            tx("dup", 20, "2026-12-27", note: "重复 ID"),
            tx("bad", -5, "2026-12-27", note: String(repeating: "长", count: 2500))
        ])
        data.accounts.append(data.accounts[0])
        data.categories.append(data.categories[0])
        data.categories[0].budget = -10
        data.settings.totalBudget = -5
        data.goals = [Goal(id: "g1", name: "坏目标", target: 0, icon: "🎯", colorHex: "#5AB8FF", deadline: nil, createdAt: fixedNow)]
        let report = DataHealthV73.audit(data, now: fixedNow)
        let ids = Set(report.extra.map(\.id))
        XCTAssertTrue(ids.contains("dup.account"))
        XCTAssertTrue(ids.contains("dup.category"))
        XCTAssertTrue(ids.contains("budget.total"))
        XCTAssertTrue(ids.contains("budget.category"))
        XCTAssertTrue(ids.contains("note.length"))
        XCTAssertTrue(ids.contains("goal.target"))
        XCTAssertGreaterThan(report.base.issues.count, 0)
        XCTAssertGreaterThan(report.fixableCount, 0)
        XCTAssertFalse(report.isHealthy)
        XCTAssertLessThan(report.score, 100)
        XCTAssertGreaterThanOrEqual(report.score, 0)
        XCTAssertFalse(report.summary.isEmpty)
    }

    // MARK: 5. 一键修复收敛且幂等

    func testV73DataHealthRepairFixesAndIsIdempotent() {
        var data = makeData(txs: [
            tx("dup", 10, "2026-12-27"),
            tx("dup", 20, "2026-12-27"),
            tx("orphan", 30, "2026-02-30", category: "missing", account: "missing"),
            tx("long", 15, "2026-12-27", note: String(repeating: "字", count: 2600))
        ])
        data.accounts.append(data.accounts[0])
        data.categories.append(data.categories[0])
        data.categories[0].budget = -1
        data.settings.totalBudget = -100
        data.schemaVersion = 1
        data.goals = []
        let before = DataHealthV73.audit(data, now: fixedNow).score
        let first = DataHealthV73.repair(&data, now: fixedNow)
        XCTAssertGreaterThan(first.fixedCount, 0)
        XCTAssertGreaterThanOrEqual(first.afterScore, before)
        let after = DataHealthV73.audit(data, now: fixedNow)
        XCTAssertEqual(after.score, 100, "修复后应回到 100 分，剩余：\(after.base.issues.map { $0.title }) / \(after.extra.map { $0.title })")
        XCTAssertTrue(after.isHealthy)
        XCTAssertEqual(Set(data.accounts.map(\.id)).count, data.accounts.count)
        XCTAssertEqual(Set(data.categories.map(\.id)).count, data.categories.count)
        XCTAssertEqual(data.transactions.count, 3, "重复 ID 仅保留一条、非法金额移除；orphan 修复引用后保留，long 保留")
        XCTAssertTrue(data.transactions.allSatisfy { $0.note.count <= 2000 })
        XCTAssertEqual(data.schemaVersion, SyncBundle.currentSchemaVersion)
        let fingerprint = DataHealthV73.fingerprint(data)
        let second = DataHealthV73.repair(&data, now: fixedNow)
        XCTAssertEqual(second.fixedCount, 0, "再次修复应完全幂等")
        XCTAssertEqual(DataHealthV73.fingerprint(data), fingerprint)
    }

    // MARK: 6. 压测样本本身结构健康

    func testV73StressDataAuditHealthy() {
        let sample = StressDataV73.make(count: 1000, now: fixedNow)
        let report = DataHealthV73.audit(sample, now: fixedNow)
        XCTAssertTrue(report.base.issues.isEmpty, "压测样本不应有结构问题：\(report.base.issues.map { $0.title })")
        XCTAssertTrue(report.extra.isEmpty, "压测样本不应有额外问题：\(report.extra.map { $0.title })")
        XCTAssertEqual(report.score, 100)
    }

    // MARK: 7. 损坏 / 截断 / 篡改备份全部拒绝

    func testV73BackupCorruptionAndTamperRejected() throws {
        let data = makeData(txs: [tx("t1", 99, "2026-12-27", note: "完整性测试")])
        let bundle = SyncBundle(exportedAt: fixedNow, deviceName: "V73Test", ledger: data)
        let archive = try BackupArchiveCodec.encode(bundle, deviceName: "V73Test", appVersion: "7.3.0", now: fixedNow)
        let decoded = try BackupArchiveCodec.decodeAny(archive)
        XCTAssertEqual(decoded.bundle.ledger.transactions.first?.amount ?? 0, 99, accuracy: 0.001)

        // 截断归档
        let truncated = archive.prefix(archive.count / 2)
        XCTAssertThrowsError(try BackupArchiveCodec.decodeAny(Data(truncated)))

        // 篡改 checksum
        var obj = try XCTUnwrap(JSONSerialization.jsonObject(with: archive) as? [String: Any])
        obj["checksum"] = "0000000000000000"
        let tampered = try JSONSerialization.data(withJSONObject: obj)
        XCTAssertThrowsError(try BackupArchiveCodec.decodeAny(tampered)) { error in
            guard case BackupV3Error.checksumMismatch = error else { return XCTFail("应报 checksumMismatch，实际 \(error)") }
        }

        // 加密备份：错误口令 / 截断 / 翻转字节 / 空数据
        let raw = try BackupCodec.encodeJSON(data)
        let sealed = try BackupCrypto.encrypt(raw, password: "Ledger#73")
        XCTAssertEqual(try BackupCrypto.decrypt(sealed, password: "Ledger#73"), raw)
        XCTAssertThrowsError(try BackupCrypto.decrypt(sealed, password: "wrong"))
        XCTAssertThrowsError(try BackupCrypto.decrypt(Data(sealed.dropLast(8)), password: "Ledger#73"))
        var flipped = sealed
        flipped[flipped.count - 1] ^= 0x01
        XCTAssertThrowsError(try BackupCrypto.decrypt(flipped, password: "Ledger#73"))
        XCTAssertThrowsError(try BackupCrypto.decrypt(Data(), password: "Ledger#73"))
        XCTAssertThrowsError(try BackupCrypto.encrypt(raw, password: ""))
    }

    // MARK: 8. 低磁盘写入失败：新增 / 编辑均回滚

    func testV73LowDiskSaveFailureRollsBackEditAndAdd() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let seed = makeData(txs: [tx("t1", 50, "2026-12-27", note: "原始备注")])
        let repo = FailingRepositoryV73(seed)
        let store = makeStore(repo: repo, dir: dir)
        XCTAssertEqual(store.data.transactions.count, 1)
        repo.shouldFail = true

        var add = TxDraft.new(type: .expense, categoryId: "food", accountId: "wx", date: fixedNow)
        add.amountText = "25"
        add.note = "低磁盘新增"
        let addError = store.saveTransaction(add)
        XCTAssertNotNil(addError, "写入失败必须返回错误")
        XCTAssertEqual(store.data.transactions.count, 1, "新增失败不得留在内存")
        XCTAssertNil(store.data.transactions.first { $0.note == "低磁盘新增" })

        var edit = TxDraft.editing(seed.transactions[0], accounts: seed.accounts)
        edit.note = "修改后备注"
        let editError = store.saveTransaction(edit)
        XCTAssertNotNil(editError)
        XCTAssertEqual(store.data.transactions.first?.note, "原始备注", "编辑失败必须恢复原备注")
        XCTAssertEqual(repo.ledger.transactions.first?.note, "原始备注")

        repo.shouldFail = false
        XCTAssertNil(store.saveTransaction(add))
        XCTAssertEqual(store.data.transactions.count, 2)
        XCTAssertEqual(repo.ledger.transactions.count, 2, "恢复磁盘后应正常落盘")
    }

    // MARK: 9. 导入写入失败保留原账本

    func testV73ImportFailureKeepsOriginalLedger() throws {
        let dir = tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let seed = makeData(txs: [tx("keep", 66, "2026-12-27", note: "必须保留")])
        let repo = FailingRepositoryV73(seed)
        let store = makeStore(repo: repo, dir: dir)
        let incoming = try BackupCodec.encodeJSON(makeData(txs: [tx("new", 12, "2026-12-27", note: "新账本")]))
        repo.shouldFail = true
        let error = store.importJSON(incoming)
        XCTAssertNotNil(error, "导入失败应返回错误而非成功提示")
        XCTAssertEqual(store.data.transactions.map(\.id), ["keep"], "导入失败必须回滚原账本")
        XCTAssertEqual(repo.ledger.transactions.map(\.id), ["keep"])

        repo.shouldFail = false
        XCTAssertNil(store.importJSON(incoming))
        XCTAssertEqual(store.data.transactions.map(\.id), ["new"])
    }

    // MARK: 10. 超大金额与超长备注

    func testV73ExtremeAmountAndLongNote() throws {
        let huge = 9_876_543_210.12
        let longNote = String(repeating: "长", count: 2600) + "END"
        var data = makeData(txs: [tx("huge", huge, "2026-12-27", note: longNote)])
        let raw = try BackupCodec.encodeJSON(data)
        let decoded = try BackupCodec.decodeJSON(raw)
        XCTAssertEqual(decoded.transactions.first?.amount ?? 0, huge, accuracy: 0.001)
        XCTAssertEqual(decoded.transactions.first?.note.count, 2603)
        XCTAssertTrue(decoded.transactions.first?.note.hasSuffix("END") ?? false)

        let report = DataHealthV73.audit(data, now: fixedNow)
        XCTAssertTrue(report.extra.contains { $0.id == "note.length" })
        XCTAssertTrue(report.fixableCount >= 1)
        let result = DataHealthV73.repair(&data, now: fixedNow)
        XCTAssertGreaterThan(result.fixedCount, 0)
        XCTAssertEqual(data.transactions.first?.amount ?? 0, huge, accuracy: 0.001, "修复备注不得改动金额")
        XCTAssertEqual(data.transactions.first?.note.count, 2000)
        XCTAssertFalse(DataHealthV73.audit(data, now: fixedNow).extra.contains { $0.id == "note.length" })
    }

    // MARK: 11. 日期边界 / 闰年 / 跨年

    func testV73DateBoundariesAndDSTStable() throws {
        XCTAssertFalse(DateKey.isValidKey("2026-02-30"))
        XCTAssertFalse(DateKey.isValidKey("2026-02-29"))
        XCTAssertFalse(DateKey.isValidKey("2026-13-01"))
        XCTAssertFalse(DateKey.isValidKey("2026-00-10"))
        XCTAssertTrue(DateKey.isValidKey("2028-02-29"), "2028 是闰年")
        XCTAssertTrue(DateKey.isValidKey("2026-12-31"))
        XCTAssertEqual(DateKey.date(from: "2026-02-30").timeIntervalSince1970.isNaN, false)

        // 跨年 / 跨月 / 闰日
        let nye = DateKey.date(from: "2026-12-31")
        XCTAssertEqual(DateKey.key(from: DateKey.addDays(1, to: nye)), "2027-01-01")
        let leap = DateKey.date(from: "2028-02-28")
        XCTAssertEqual(DateKey.key(from: DateKey.addDays(1, to: leap)), "2028-02-29")
        XCTAssertEqual(DateKey.key(from: DateKey.addDays(2, to: leap)), "2028-03-01")
        XCTAssertEqual(DateKey.daysInMonth("2028-02"), 29)
        XCTAssertEqual(DateKey.daysInMonth("2026-02"), 28)
        XCTAssertEqual(DateKey.shiftMonth("2026-12", by: 1), "2027-01")
        XCTAssertEqual(DateKey.shiftMonth("2026-01", by: -1), "2025-12")
        // 存进 JSON 的日键原样往返，不受渲染时区影响
        let raw = try BackupCodec.encodeJSON(makeData(txs: [tx("d1", 1, "2026-12-31")]))
        let decoded = try BackupCodec.decodeJSON(raw)
        XCTAssertEqual(decoded.transactions.first?.date, "2026-12-31")
    }

    // MARK: 12. 100,000 笔极限压测与预算

    func testV73Stress100kBenchmarkWithinBudget() {
        let sample = StressDataV73.make(count: 100_000, now: fixedNow)
        XCTAssertEqual(sample.transactions.count, 100_000)
        let bench = LedgerFastAggregate.benchmark(data: sample, label: "100,000 笔聚合", budgetMs: PerformanceBudgetV73.aggregate100kBudgetMs)
        XCTAssertEqual(bench.txCount, 100_000)
        XCTAssertLessThan(bench.elapsedMs, PerformanceBudgetV73.aggregate100kBudgetMs, "10 万笔聚合应低于 12 秒预算，实际 \(bench.elapsedMs) ms")
        let eval = PerformanceBudgetV73.evaluate(label: bench.label, elapsedMs: bench.elapsedMs, budgetMs: bench.budgetMs)
        XCTAssertTrue(eval.passed)
        XCTAssertFalse(DataHealthV73.fingerprint(sample).isEmpty)
        let agg = LedgerFastAggregate.snapshot(data: sample)
        XCTAssertGreaterThan(agg.expense, 0)
        XCTAssertGreaterThan(agg.categoryTotals.count, 1)
    }

    // MARK: 13. 诊断日志脱敏与上限

    func testV73DiagnosticsRedactionAndCap() {
        let raw = "用户 13812345678 邮箱 test.user@example.com 卡号 6222021234567890123 消费 ¥1,234.50 和 $99.9"
        let safe = DiagnosticsRedactorV73.redact(raw)
        XCTAssertFalse(safe.contains("13812345678"))
        XCTAssertFalse(safe.contains("test.user@example.com"))
        XCTAssertFalse(safe.contains("6222021234567890123"))
        XCTAssertFalse(safe.contains("1,234.50"))
        XCTAssertTrue(safe.contains("[手机号已脱敏]"))
        XCTAssertTrue(safe.contains("[邮箱已脱敏]"))
        XCTAssertTrue(safe.contains("[卡号已脱敏]"))
        XCTAssertTrue(safe.contains("[金额已脱敏]"))
        XCTAssertTrue(DiagnosticsRedactorV73.containsSensitiveData(raw))
        XCTAssertEqual(DiagnosticsRedactorV73.redact("10,000 笔聚合：12.3 ms"), "10,000 笔聚合：12.3 ms", "普通性能数字不应被误伤")

        DiagnosticsV5.clear()
        DiagnosticsV5.record(category: "privacy", message: raw, now: fixedNow)
        let exported = DiagnosticsV5.exportText()
        XCTAssertTrue(exported.contains("[金额已脱敏]"))
        XCTAssertFalse(exported.contains("13812345678"))
        XCTAssertFalse(exported.contains("test.user@example.com"))
        XCTAssertTrue(exported.hasPrefix("Ledger 诊断日志（1 条）"))

        for i in 0..<150 { DiagnosticsV5.record(category: "cap", message: "event-\(i)", now: fixedNow.addingTimeInterval(Double(i))) }
        XCTAssertEqual(DiagnosticsV5.events().count, 120)
        DiagnosticsV5.clear()
    }

    // MARK: 14. 性能预算分档

    func testV73PerformanceBudgetGrades() {
        XCTAssertEqual(PerformanceBudgetV73.evaluate(label: "a", elapsedMs: 100, budgetMs: 1000).grade, "优秀")
        XCTAssertEqual(PerformanceBudgetV73.evaluate(label: "b", elapsedMs: 600, budgetMs: 1000).grade, "良好")
        XCTAssertEqual(PerformanceBudgetV73.evaluate(label: "c", elapsedMs: 900, budgetMs: 1000).grade, "达标")
        let fail = PerformanceBudgetV73.evaluate(label: "d", elapsedMs: 1200, budgetMs: 1000)
        XCTAssertEqual(fail.grade, "超标")
        XCTAssertFalse(fail.passed)
        XCTAssertEqual(PerformanceBudgetV73.evaluate(label: "nan", elapsedMs: .nan, budgetMs: 1000).passed, false)
        XCTAssertTrue(PerformanceBudgetV73.evaluate(label: "neg", elapsedMs: -3, budgetMs: 1000).passed)
        XCTAssertTrue(fail.summary.contains("超标"))
    }

    // MARK: 15. v7.3 本地化表与紧凑金额

    func testV73LocalizationTableAndFormats() {
        XCTAssertTrue(L10n.auditV73Localization().isEmpty, "v7.3 新增词条必须全部有英文翻译")
        XCTAssertEqual(L10n.t("数据健康检查", "en"), "Data Health Check")
        XCTAssertEqual(L10n.t("数据健康检查", "zh"), "数据健康检查")
        XCTAssertEqual(L10n.t73("导出脱敏日志", "en"), "Export Redacted Diagnostics")
        XCTAssertEqual(LedgerLocale.formatCompactMoney(123_456, lang: "en"), "12.3K")
        XCTAssertEqual(LedgerLocale.formatCompactMoney(123_456_789, lang: "en"), "1.23B")
        XCTAssertTrue(LedgerLocale.formatCompactMoney(123_456, lang: "zh-Hans").hasSuffix("万"))
        XCTAssertEqual(LedgerLocale.formatMoney(1234.5, code: "CNY", lang: "en"), "¥1,234.50")
        XCTAssertEqual(LedgerLocale.formatDate("2026-12-31", lang: "en"), "Dec 31")
        XCTAssertEqual(LedgerLocale.weekdayName(index: 1, lang: "en"), "Sun")
        XCTAssertEqual(LedgerLocale.weekdayName(index: 1, lang: "zh-Hans"), "周日")
    }

    // MARK: 16. Watch 快照兼容与坏载荷

    func testV73WatchSnapshotLegacyAndCorruptPayload() throws {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let legacy = """
        {"monthTitle":"12月","monthExpense":100,"monthIncome":0,"totalBudget":500,"netWorth":0,"topCategoryName":"餐饮","goalSaved":0,"goalTarget":0,"updatedAt":"2027-01-15T08:00:00Z","isSample":false}
        """
        let old = try dec.decode(WatchSnapshot.self, from: Data(legacy.utf8))
        XCTAssertEqual(old.monthExpense, 100, accuracy: 0.001)
        XCTAssertNil(old.todayExpense)
        XCTAssertNil(old.travelCurrency)
        XCTAssertThrowsError(try dec.decode(WatchSnapshot.self, from: Data("{broken".utf8)))
        let empty = try dec.decode(WatchSnapshot.self, from: Data("{}".utf8))
        XCTAssertEqual(empty.monthExpense, 0, accuracy: 0.001)
        XCTAssertEqual(empty.monthTitle, "12月")
        XCTAssertEqual(empty.updatedAt.timeIntervalSince1970, 0, accuracy: 0.001)
    }

    // MARK: 17. 发布元数据与实际测试数校准

    func testV73ReleaseMetadataCalibrated() {
        XCTAssertEqual(ReleaseQualityV7.version, "8.0.0")
        XCTAssertEqual(ReleaseQualityV7.build, 800)
        XCTAssertEqual(ReleaseQualityV7.testCoverage.reduce(0) { $0 + $1.count }, ReleaseQualityV7.totalAutomationTests)
        XCTAssertEqual(ReleaseQualityV7.totalAutomationTests, 316, "应等于 289 项单元/回归 + 27 条 XCUITest")
        XCTAssertEqual(ReleaseQualityV7.testCoverage.last?.name, "XCUITest 按钮级交互")
        XCTAssertEqual(ReleaseQualityV7.testCoverage.last?.count, 27)
        XCTAssertEqual(ReleaseQualityV7.qaChecklist.count, 21)
        XCTAssertTrue(ReleaseQualityV7.qaChecklist.contains { $0.contains("v7.4.0") })
        XCTAssertTrue(ReleaseQualityV7.changelog.first?.contains("8.0.0") ?? false)
        let data = makeData(txs: [tx("t1", 10, DateKey.key(from: fixedNow))])
        var settings = data.settings
        settings.faceIDLock = true
        let gates = ReleaseQualityV7.gates(data: data, backupsCount: 1, settings: settings, privacyEnabled: true, stabilityPassed: true, now: fixedNow)
        XCTAssertEqual(gates.filter(\.isRequired).count, 5)
        XCTAssertTrue(gates.filter(\.isRequired).allSatisfy(\.passed))
        XCTAssertTrue(ReleaseQualityV7.gateSummary(gates).contains("可以发布"))
        XCTAssertEqual(AppUpdateChecker.compareVersions("7.3.0", "7.2.9"), 1)
    }

    // MARK: 18. 数据健康分数边界

    func testV73DataHealthScoreBounds() {
        var data = makeData(txs: [])
        for i in 0..<30 {
            data.transactions.append(tx("bad-\(i)", 0, "bad", category: "none", account: "none"))
        }
        let report = DataHealthV73.audit(data, now: fixedNow)
        XCTAssertGreaterThanOrEqual(report.score, 0)
        XCTAssertLessThanOrEqual(report.score, 100)
        XCTAssertFalse(report.isHealthy)
        XCTAssertGreaterThan(report.base.issues.count, 0)
        let clean = makeData(txs: [tx("ok", 10, "2026-12-27")])
        let cleanReport = DataHealthV73.audit(clean, now: fixedNow)
        XCTAssertEqual(cleanReport.score, 100)
        XCTAssertTrue(cleanReport.isHealthy)
    }

    // MARK: 19. 归档篡改追加字节也会被拒

    func testV73BackupArchiveChecksumTamper() throws {
        let data = makeData(txs: [tx("a1", 5, "2026-12-27")])
        let bundle = SyncBundle(exportedAt: fixedNow, deviceName: "V73", ledger: data)
        let raw = try BackupArchiveCodec.encode(bundle, deviceName: "V73", appVersion: "7.3.0", now: fixedNow)
        var altered = raw
        altered.append(Data("tamper".utf8))
        XCTAssertThrowsError(try BackupArchiveCodec.decodeAny(altered))
        let info = BackupInspector.inspect(raw)
        XCTAssertEqual(info.kind, .archive)
        XCTAssertEqual(info.checksumOK, true)
    }

    // MARK: 20. SyncBundle 旧版 schema 升级

    func testV73SyncBundleUpgradeSchema() throws {
        let data = makeData(txs: [tx("s1", 77, "2026-12-27")])
        let legacy = DataMigrationV3.legacyBundleJSON(ledger: data)
        let old = try SyncBundleCodec.decode(legacy)
        XCTAssertEqual(old.schemaVersion, 1)
        let upgraded = SyncV3Engine.upgraded(old)
        XCTAssertEqual(upgraded.schemaVersion, SyncBundle.currentSchemaVersion)
        XCTAssertEqual(upgraded.ledger.transactions.first?.amount ?? 0, 77, accuracy: 0.001)
        let raw = try SyncBundleCodec.encode(upgraded)
        let decoded = try SyncBundleCodec.decode(raw)
        XCTAssertEqual(decoded.schemaVersion, SyncBundle.currentSchemaVersion)
    }

    // MARK: 21. 模糊 JSON 不崩溃且坏输入稳定报错

    func testV73FuzzJSONNeverCrashes() throws {
        var state: UInt64 = 0x12345678
        func next() -> UInt64 { state = state &* 6364136223846793005 &+ 1442695040888963407; return state }
        let valid = try BackupCodec.encodeJSON(makeData(txs: [tx("f1", 1, "2026-12-27")]))
        var rejected = 0
        for _ in 0..<80 {
            var bytes = [UInt8](valid)
            let flips = Int(next() % 4) + 1
            for _ in 0..<flips where !bytes.isEmpty {
                let idx = Int(next() % UInt64(bytes.count))
                bytes[idx] ^= UInt8(next() % 255 + 1)
            }
            let mutated = Data(bytes.prefix(Int(next() % UInt64(bytes.count + 1))))
            if (try? BackupCodec.decodeJSON(mutated)) == nil { rejected += 1 }
            _ = try? SyncBundleCodec.decode(mutated)
            _ = try? BackupArchiveCodec.decodeAny(mutated)
        }
        XCTAssertGreaterThan(rejected, 60, "绝大多数随机变异应被安全拒绝")
        for bad in ["", "null", "[]", "{", "{\"transactions\":\"oops\"}", "{\"accounts\":[]}"] {
            XCTAssertThrowsError(try BackupCodec.decodeJSON(Data(bad.utf8)))
        }
    }

    // MARK: 22. 修复后合法流水不丢失 / 去重校验

    func testV73RepairKeepsValidUniqueRows() {
        var data = makeData(txs: [
            tx("ok1", 10, "2026-12-27", note: "保留一"),
            tx("ok2", 20, "2026-12-28", note: "保留二"),
            tx("ok2", 25, "2026-12-28", note: "重复"),
            tx("orphan", 30, "2026-12-28", category: "deleted", account: "deleted")
        ])
        let before = data.transactions.count
        let result = DataHealthV73.repair(&data, now: fixedNow)
        XCTAssertEqual(before, 4)
        XCTAssertEqual(result.fixedCount, 3, "重复 ID 移除 1 + 悬空账户归位 1 + 悬空分类置空 1")
        let ids = data.transactions.map(\.id)
        XCTAssertTrue(ids.contains("ok1") && ids.contains("ok2") && ids.contains("orphan"))
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertEqual(ids.count, 3, "合法的 orphan 流水修复引用后应保留，不应被误删")
        let orphan = data.transactions.first { $0.id == "orphan" }
        XCTAssertEqual(orphan?.accountId, "wx", "悬空账户应归位到默认账户")
        XCTAssertNil(orphan?.categoryId, "悬空分类应归入未分类")
        let ok2Rows = data.transactions.filter { $0.id == "ok2" }
        XCTAssertEqual(ok2Rows.count, 1, "重复 ID 只保留一条")
        XCTAssertTrue(ok2Rows.first?.amount == 20 || ok2Rows.first?.amount == 25, "重复 ID 应保留其中一条合法流水")
    }
}
