import XCTest
@testable import XiaoManLedger

// MARK: - v7.5 工程收官回归：iOS 27 验收 / 本地 AI 周报月报 / 异常消费 / 备份轮换 / 同步自检 / 系统生态 / 无障碍

final class V75RegressionTests: XCTestCase {

    private func day(_ y: Int, _ m: Int, _ d: Int, hour: Int = 12) -> Date {
        var comps = DateComponents()
        comps.year = y; comps.month = m; comps.day = d; comps.hour = hour; comps.minute = 0; comps.second = 0
        return DateKey.calendar.date(from: comps) ?? Date(timeIntervalSince1970: 1_800_000_000)
    }

    private func makeData(txs: [Tx] = [], budget: Double = 2000) -> LedgerData {
        let cats = [
            LedgerCategory(id: "food", name: "餐饮", icon: "🍜", colorHex: "#FF9F0A", type: .expense, budget: 800),
            LedgerCategory(id: "transport", name: "交通", icon: "🚌", colorHex: "#5AB8FF", type: .expense),
            LedgerCategory(id: "shopping", name: "购物", icon: "🛍️", colorHex: "#AF52DE", type: .expense),
            LedgerCategory(id: "salary", name: "工资", icon: "💰", colorHex: "#56D6B8", type: .income)
        ]
        let accounts = [
            LedgerAccount(id: "wx", name: "微信钱包", type: .virtual, icon: "💬", colorHex: "#5AB8FF", initial: 2000, creditLimit: 0)
        ]
        return LedgerData(transactions: txs, accounts: accounts, categories: cats, goals: [], recurring: [],
                          settings: LedgerSettings(isSample: false, lastAccountId: "wx", totalBudget: budget))
    }

    private func tx(_ id: String, _ amount: Double, _ date: String, note: String = "", cat: String? = "food",
                    type: TxType = .expense) -> Tx {
        Tx(id: id, type: type, amount: amount, categoryId: cat, accountId: "wx", toAccountId: nil, date: date,
           note: note, goalId: nil, recurringId: nil, createdAt: Date(timeIntervalSince1970: 1_800_000_000),
           currency: nil, originalAmount: nil)
    }

    // MARK: 1-5 iOS 27 兼容与验收 2.0

    func testV75CompatibilityIOS27AllAutomaticPass() {
        let data = makeData(txs: [tx("a", 20, "2027-01-15")])
        let report = CompatibilityAuditV75.report(data: data, backupsCount: 2, appVersion: "7.5.0",
                                                   os: OperatingSystemVersion(majorVersion: 27, minorVersion: 2, patchVersion: 0),
                                                   sdkName: "iphoneos27.3", liquidGlassAvailable: true)
        XCTAssertEqual(report.requiredPassed, report.requiredTotal)
        XCTAssertEqual(report.score, 100)
        XCTAssertTrue(report.shareText.contains("Ledger v7.5.0"))
        XCTAssertEqual(report.checks.filter { $0.status == .manual }.count, 3)
    }

    func testV75CompatibilityLegacyIOS18StillPasses() {
        let data = makeData()
        let report = CompatibilityAuditV75.report(data: data, backupsCount: 1, os: OperatingSystemVersion(majorVersion: 18, minorVersion: 6, patchVersion: 0),
                                                   sdkName: "iphoneos27.3", liquidGlassAvailable: false)
        let os = report.checks.first { $0.id == "os" }
        XCTAssertEqual(os?.status, .pass)
        XCTAssertTrue(os?.detail.contains("兼容模式") ?? false)
        XCTAssertEqual(report.requiredPassed, report.requiredTotal)
    }

    func testV75CompatibilityOldSDKWarns() {
        let report = CompatibilityAuditV75.report(data: makeData(), backupsCount: 1,
                                                   os: OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 0),
                                                   sdkName: "iphoneos26.3", liquidGlassAvailable: true)
        let sdk = report.checks.first { $0.id == "sdk" }
        XCTAssertEqual(sdk?.status, .warn)
        XCTAssertTrue(sdk?.detail.contains("Xcode 27") ?? false)
    }

    func testV75CompatibilitySchemasAndManualToggle() {
        var data = makeData()
        data.schemaVersion = 2
        let report = CompatibilityAuditV75.report(data: data, backupsCount: 0,
                                                   os: OperatingSystemVersion(majorVersion: 27, minorVersion: 1, patchVersion: 0),
                                                   sdkName: "iphoneos27.1", liquidGlassAvailable: true)
        XCTAssertEqual(report.checks.first { $0.id == "schema" }?.status, .warn)
        let confirmed = CompatibilityAuditV75.report(data: makeData(), backupsCount: 1,
                                                      os: OperatingSystemVersion(majorVersion: 27, minorVersion: 1, patchVersion: 0),
                                                      sdkName: "iphoneos27.1", liquidGlassAvailable: true,
                                                      extraManualDone: ["manual_p0", "manual_glass"])
        XCTAssertTrue(confirmed.shareText.contains("✅ iOS 27 真机冷启动与记账"))
        XCTAssertEqual(confirmed.checks.filter { $0.status == .manual }.count, 1)
    }

    func testV75CompatibilityPre18Fails() {
        let report = CompatibilityAuditV75.report(data: makeData(), backupsCount: 1,
                                                   os: OperatingSystemVersion(majorVersion: 17, minorVersion: 5, patchVersion: 0),
                                                   sdkName: "iphoneos27.3", liquidGlassAvailable: false)
        XCTAssertEqual(report.checks.first { $0.id == "os" }?.status, .fail)
        XCTAssertLessThan(report.requiredPassed, report.requiredTotal)
    }

    // MARK: 6-10 本地 AI 周报 / 月报

    func testV75WeeklyReportTotalsAndTopCategory() {
        let now = day(2027, 1, 15)
        let data = makeData(txs: [
            tx("f1", 120, "2027-01-10", cat: "food"),
            tx("f2", 80, "2027-01-12", cat: "food"),
            tx("t1", 30, "2027-01-13", cat: "transport"),
            tx("s1", 1000, "2027-01-14", cat: "salary", type: .income)
        ])
        let report = LocalAICoachV75.weeklyReport(data: data, now: now)
        XCTAssertEqual(report.expense, 230, accuracy: 0.001)
        XCTAssertEqual(report.income, 1000, accuracy: 0.001)
        XCTAssertEqual(report.net, 770, accuracy: 0.001)
        XCTAssertEqual(report.savingsRate, 0.77, accuracy: 0.001)
        XCTAssertEqual(report.transactionCount, 4)
        XCTAssertEqual(report.topCategoryName, "餐饮")
        XCTAssertEqual(report.topCategoryAmount, 200, accuracy: 0.001)
        XCTAssertEqual(report.startKey, "2027-01-09")
        XCTAssertEqual(report.endKey, "2027-01-15")
    }

    func testV75WeeklyReportComparison() {
        let now = day(2027, 1, 15)
        let data = makeData(txs: [
            tx("old", 200, "2027-01-05", cat: "food"),
            tx("new", 300, "2027-01-12", cat: "food")
        ])
        let report = LocalAICoachV75.weeklyReport(data: data, now: now)
        XCTAssertEqual(report.previousExpense, 200, accuracy: 0.001)
        XCTAssertEqual(report.expenseChangePct ?? 0, 0.5, accuracy: 0.001)
        XCTAssertTrue(report.narrative.contains("支出比上期多了 50%"))
        XCTAssertTrue(report.highlights.contains { $0.contains("多") })
    }

    func testV75WeeklyReportEmptyIsFriendly() {
        let report = LocalAICoachV75.weeklyReport(data: makeData(), now: day(2027, 1, 15))
        XCTAssertEqual(report.expense, 0)
        XCTAssertEqual(report.transactionCount, 0)
        XCTAssertTrue(report.narrative.contains("还没有流水"))
        XCTAssertFalse(report.suggestions.isEmpty)
        XCTAssertTrue(report.shareText.contains("全部在设备本地计算，未上传任何数据"))
    }

    func testV75MonthlyReportTitleAndTotals() {
        let data = makeData(txs: [
            tx("m1", 500, "2027-01-03", cat: "food"),
            tx("m2", 200, "2027-01-20", cat: "shopping"),
            tx("m3", 3000, "2027-01-02", cat: "salary", type: .income)
        ])
        let report = LocalAICoachV75.monthlyReport(data: data, ym: "2027-01", now: day(2027, 2, 1))
        XCTAssertEqual(report.period, .month)
        XCTAssertTrue(report.title.contains("2027年1月"))
        XCTAssertEqual(report.expense, 700, accuracy: 0.001)
        XCTAssertEqual(report.income, 3000, accuracy: 0.001)
        XCTAssertEqual(report.topCategoryName, "餐饮")
        XCTAssertEqual(report.topCategoryAmount, 500, accuracy: 0.001)
    }

    func testV75CoachShareTextContainsAnomaliesAndAdvice() {
        let data = makeData(txs: [
            tx("d1", 50, "2027-01-12", note: "奶茶"),
            tx("d2", 50, "2027-01-12", note: "奶茶")
        ])
        let report = LocalAICoachV75.weeklyReport(data: data, now: day(2027, 1, 15))
        XCTAssertTrue(report.shareText.contains("重点观察"))
        XCTAssertTrue(report.shareText.contains("疑似重复记账"))
        XCTAssertTrue(report.shareText.contains("下一步建议"))
    }

    // MARK: 11-17 异常消费检测 2.0

    func testV75AnomalyLargeSingleTransaction() {
        let data = makeData(txs: [tx("big", 400, "2027-01-12", note: "耳机")])
        let list = LocalAICoachV75.anomalies(transactions: data.transactions, from: "2027-01-09", to: "2027-01-15", data: data)
        XCTAssertTrue(list.contains { $0.id.hasPrefix("big-") && $0.title.contains("大额") })
        XCTAssertEqual(list.first?.severity, 2)
    }

    func testV75AnomalyDuplicateRecords() {
        let data = makeData(txs: [
            tx("d1", 35.5, "2027-01-12", note: "午饭"),
            tx("d2", 35.5, "2027-01-12", note: "午饭")
        ])
        let list = LocalAICoachV75.anomalies(transactions: data.transactions, from: "2027-01-09", to: "2027-01-15", data: data)
        let dup = list.first { $0.id.hasPrefix("dup-") }
        XCTAssertNotNil(dup)
        XCTAssertEqual(dup?.amount ?? 0, 71, accuracy: 0.001)
        XCTAssertTrue(dup?.detail.contains("2 笔") ?? false)
    }

    func testV75AnomalyCategorySpike() {
        let data = makeData(txs: [
            tx("p1", 100, "2027-01-04", cat: "food"),
            tx("c1", 300, "2027-01-12", cat: "food")
        ])
        let list = LocalAICoachV75.anomalies(transactions: data.transactions, from: "2027-01-09", to: "2027-01-15",
                                             data: data, previousFrom: "2027-01-02", previousTo: "2027-01-08")
        let spike = list.first { $0.id == "spike-food" }
        XCTAssertNotNil(spike)
        XCTAssertTrue(spike?.detail.contains("+200%") ?? false)
        XCTAssertEqual(spike?.amount ?? 0, 200, accuracy: 0.001)
    }

    func testV75AnomalyNewCategorySpend() {
        let data = makeData(txs: [
            tx("p1", 40, "2027-01-04", cat: "food"),
            tx("n1", 180, "2027-01-12", cat: "transport")
        ])
        let list = LocalAICoachV75.anomalies(transactions: data.transactions, from: "2027-01-09", to: "2027-01-15",
                                             data: data, previousFrom: "2027-01-02", previousTo: "2027-01-08")
        XCTAssertTrue(list.contains { $0.id == "new-transport" })
    }

    func testV75AnomalySmallFrequentSpending() {
        var txs: [Tx] = []
        for i in 0..<12 { txs.append(tx("tiny\(i)", 20, "2027-01-12", note: "零食\(i)", cat: "food")) }
        let data = makeData(txs: txs)
        let list = LocalAICoachV75.anomalies(transactions: data.transactions, from: "2027-01-09", to: "2027-01-15", data: data)
        let tiny = list.first { $0.id == "tiny" }
        XCTAssertNotNil(tiny)
        XCTAssertEqual(tiny?.amount ?? 0, 240, accuracy: 0.001)
    }

    func testV75AnomalyBudgetBurnRate() {
        let data = makeData(txs: [tx("b1", 1000, "2027-01-05", cat: "food")], budget: 2000)
        let list = LocalAICoachV75.anomalies(transactions: data.transactions, from: "2027-01-01", to: "2027-01-31",
                                             data: data, budget: 2000, daysElapsed: 10, daysInMonth: 31)
        let burn = list.first { $0.id == "burn" }
        XCTAssertNotNil(burn)
        XCTAssertTrue(burn?.detail.contains("已花 50%") ?? false)
        XCTAssertGreaterThan(burn?.amount ?? 0, 0)
    }

    func testV75AnomalyNoFalsePositivesOnCalmData() {
        let data = makeData(txs: [
            tx("c1", 25, "2027-01-12", note: "早餐"),
            tx("c2", 32, "2027-01-13", note: "午餐"),
            tx("c3", 15, "2027-01-14", note: "地铁", cat: "transport")
        ])
        let list = LocalAICoachV75.anomalies(transactions: data.transactions, from: "2027-01-09", to: "2027-01-15",
                                             data: data, budget: 2000, daysElapsed: 15, daysInMonth: 31)
        XCTAssertTrue(list.isEmpty)
    }

    // MARK: 18-23 备份加密轮换 2.0

    private func backupFiles(_ count: Int, now: Date) -> [BackupFileV75] {
        (0..<count).map { i in
            BackupFileV75(url: URL(fileURLWithPath: "/tmp/ledger-auto-\(i).json"),
                          bytes: Int64(1000 + i * 100),
                          modifiedAt: now.addingTimeInterval(-Double(i) * 86400))
        }
    }

    func testV75BackupPlanKeepsNewestEvenIfExpired() {
        let now = day(2027, 1, 15)
        let files = [
            BackupFileV75(url: URL(fileURLWithPath: "/tmp/new.json"), bytes: 100, modifiedAt: now.addingTimeInterval(-60 * 86400)),
            BackupFileV75(url: URL(fileURLWithPath: "/tmp/old.json"), bytes: 200, modifiedAt: now.addingTimeInterval(-90 * 86400))
        ]
        let plan = BackupRotationV75.plan(files: files, now: now)
        XCTAssertEqual(plan.keep.map(\.url.lastPathComponent), ["new.json"])
        XCTAssertEqual(plan.delete.map(\.url.lastPathComponent), ["old.json"])
        XCTAssertEqual(plan.deleteBytes, 200)
    }

    func testV75BackupPlanMaxCountFourteen() {
        let now = day(2027, 1, 15)
        let plan = BackupRotationV75.plan(files: backupFiles(18, now: now), now: now)
        XCTAssertEqual(plan.keep.count, 14)
        XCTAssertEqual(plan.delete.count, 4)
        XCTAssertTrue(plan.summary.contains("保留 14 份"))
    }

    func testV75BackupPlanMaxAgeThirtyDays() {
        let now = day(2027, 1, 15)
        let allExpired = [
            BackupFileV75(url: URL(fileURLWithPath: "/tmp/newest-expired.json"), bytes: 100, modifiedAt: now.addingTimeInterval(-40 * 86400)),
            BackupFileV75(url: URL(fileURLWithPath: "/tmp/older-expired.json"), bytes: 200, modifiedAt: now.addingTimeInterval(-50 * 86400))
        ]
        let expiredPlan = BackupRotationV75.plan(files: allExpired, maxAgeDays: 30, now: now)
        XCTAssertEqual(expiredPlan.keep.map(\.url.lastPathComponent), ["newest-expired.json"])
        XCTAssertEqual(expiredPlan.delete.map(\.url.lastPathComponent), ["older-expired.json"])
        let mixed = [
            BackupFileV75(url: URL(fileURLWithPath: "/tmp/fresh29.json"), bytes: 100, modifiedAt: now.addingTimeInterval(-29 * 86400)),
            BackupFileV75(url: URL(fileURLWithPath: "/tmp/expired31.json"), bytes: 100, modifiedAt: now.addingTimeInterval(-31 * 86400))
        ]
        let plan = BackupRotationV75.plan(files: mixed, maxAgeDays: 30, now: now)
        XCTAssertEqual(plan.keep.map(\.url.lastPathComponent), ["fresh29.json"])
        XCTAssertEqual(plan.delete.map(\.url.lastPathComponent), ["expired31.json"])
    }

    func testV75BackupPlanEmptyAndStableOrder() {
        let empty = BackupRotationV75.plan(files: [], now: day(2027, 1, 15))
        XCTAssertTrue(empty.keep.isEmpty)
        XCTAssertTrue(empty.delete.isEmpty)
        XCTAssertTrue(empty.summary.contains("共 0 份"))
        let now = day(2027, 1, 15)
        let plan = BackupRotationV75.plan(files: backupFiles(3, now: now), now: now)
        XCTAssertEqual(plan.keep.first?.url.lastPathComponent, "ledger-auto-0.json")
        XCTAssertEqual(plan.keepBytes + plan.deleteBytes, plan.totalBytes)
    }

    func testV75BackupApplyDeletesOnlyPlannedFiles() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("LedgerV75Backup-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        var urls: [URL] = []
        for i in 0..<4 {
            let url = dir.appendingPathComponent("auto-\(i).json")
            try Data(repeating: UInt8(i + 1), count: 32).write(to: url)
            urls.append(url)
        }
        let files = BackupRotationV75.inspect(urls: urls)
        let plan = BackupRotationV75.plan(files: files, maxCount: 2, maxAgeDays: 3650)
        XCTAssertTrue(plan.delete.count >= 1)
        let removed = BackupRotationV75.apply(plan: plan)
        XCTAssertEqual(removed, plan.delete.count)
        let remain = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        XCTAssertEqual(remain.count, 4 - removed)
    }

    func testV75BackupPasswordRotationPolicy() {
        let defaults = UserDefaults(suiteName: "LedgerV75BackupPwd-\(UUID().uuidString)")!
        XCTAssertNil(BackupRotationV75.daysSincePasswordRotation(now: day(2027, 1, 15), defaults: defaults))
        XCTAssertTrue(BackupRotationV75.passwordDue(days: nil))
        let now = day(2027, 1, 15)
        BackupRotationV75.markPasswordRotated(at: now, defaults: defaults)
        XCTAssertEqual(BackupRotationV75.daysSincePasswordRotation(now: day(2027, 2, 14), defaults: defaults), 30)
        XCTAssertFalse(BackupRotationV75.passwordDue(days: 89))
        XCTAssertTrue(BackupRotationV75.passwordDue(days: 90))
    }

    // MARK: 24-27 同步自检与系统生态

    func testV75SyncRoundTripSelfTest() {
        let data = makeData(txs: [tx("s1", 12.5, "2027-01-12"), tx("s2", 30, "2027-01-13")])
        XCTAssertTrue(SyncVerifierV75.roundTripSelfTest(data: data, now: day(2027, 1, 15)))
    }

    func testV75SyncMergeSelfTestIsIdempotent() {
        let data = makeData(txs: [tx("s1", 12.5, "2027-01-12"), tx("s2", 30, "2027-01-13")])
        XCTAssertTrue(SyncVerifierV75.mergeSelfTest(data: data, now: day(2027, 1, 15)))
    }

    func testV75SyncAuditHTTPSAndHTTPConfig() {
        let now = day(2027, 1, 15)
        let data = makeData(txs: [tx("s1", 12, "2027-01-12")])
        let https = WebDAVConfig(serverURL: "https://dav.example.com/dav", username: "user", remotePath: "Ledger/ledger.enc", autoSync: true)
        let good = SyncVerifierV75.audit(data: data, webdav: https, cloudSignedIn: true, lastSync: now.addingTimeInterval(-3600), now: now)
        XCTAssertEqual(good.filter { !$0.isManual && $0.passed }.count, 5)
        XCTAssertEqual(good.filter(\.isManual).count, 1)
        XCTAssertTrue(good.first { $0.id == "webdav" }?.detail.contains("HTTPS") ?? false)
        let http = WebDAVConfig(serverURL: "http://192.168.1.2/dav", username: "user", remotePath: "Ledger/ledger.enc", autoSync: false)
        let bad = SyncVerifierV75.audit(data: data, webdav: http, cloudSignedIn: false, lastSync: nil, now: now)
        XCTAssertEqual(bad.first { $0.id == "webdav" }?.passed, false)
        XCTAssertEqual(bad.first { $0.id == "cloud" }?.passed, false)
        XCTAssertEqual(bad.first { $0.id == "fresh" }?.passed, false)
    }

    func testV75SystemEcoActionsAndURLs() {
        let actions = SystemEcoV75.actions()
        XCTAssertEqual(actions.count, 4)
        XCTAssertTrue(actions.allSatisfy { SystemEcoV75.actionURL($0)?.scheme == LedgerShared.deepLinkScheme })
        XCTAssertTrue(actions.contains { $0.url.contains("focus=coach") })
        XCTAssertTrue(actions.contains { $0.phrase.contains("本周花了多少") })
    }

    // MARK: 28-30 无障碍、工程体检与分享

    func testV75A11yAuditReflectsSystemSettings() {
        let items = A11yAuditV75.items(isAccessibilitySize: true, voiceOverEnabled: true, reduceTransparency: true, reduceMotion: true)
        XCTAssertEqual(items.count, 6)
        XCTAssertEqual(items.filter(\.isManual).count, 1)
        XCTAssertTrue(items.first { $0.id == "dynamic" }?.detail.contains("辅助功能超大字号") ?? false)
        XCTAssertTrue(items.first { $0.id == "glass" }?.detail.contains("已开启降低透明度") ?? false)
        XCTAssertTrue(items.first { $0.id == "motion" }?.detail.contains("已开启减弱动效") ?? false)
        let off = A11yAuditV75.items(isAccessibilitySize: false, voiceOverEnabled: false, reduceTransparency: false, reduceMotion: false)
        XCTAssertTrue(off.allSatisfy { $0.passed || $0.isManual })
    }

    func testV75EngineeringSummaryContainsAllSections() {
        let data = makeData(txs: [tx("s1", 12, "2027-01-12")])
        let cfg = WebDAVConfig(serverURL: "https://dav.example.com/dav", username: "user", remotePath: "Ledger/ledger.enc", autoSync: true)
        let summary = EngineeringReportV75.summary(data: data, backups: 3, webdav: cfg, cloudSignedIn: true,
                                                    lastSync: day(2027, 1, 15), now: day(2027, 1, 15))
        XCTAssertTrue(summary.contains("Ledger v8.0.0 工程体检"))
        XCTAssertTrue(summary.contains("iOS 27 兼容分"))
        XCTAssertTrue(summary.contains("自动化测试"))
        XCTAssertTrue(summary.contains("同步自检"))
        XCTAssertTrue(summary.contains("本地自动备份：3 份"))
    }

    func testV75CoachWeekRangeAndHealthScoreShare() {
        let now = day(2027, 1, 15)
        let range = LocalAICoachV75.weekRange(now: now)
        XCTAssertEqual(range.0, "2027-01-09")
        XCTAssertEqual(range.1, "2027-01-15")
        let data = makeData(txs: [tx("s1", 100, "2027-01-15", cat: "food")])
        let report = LocalAICoachV75.monthlyReport(data: data, ym: "2027-01", now: now)
        XCTAssertEqual(report.period, .month)
        XCTAssertTrue(report.shareText.contains("月报"))
        XCTAssertTrue(report.shareText.contains("未上传任何数据"))
    }
}