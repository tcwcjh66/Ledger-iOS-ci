import XCTest
import UIKit
@testable import XiaoManLedger

// MARK: - v7.0 回归：对账 2.0 / 本地 AI 4.0 / 票据报销 2.0 / 预测 2.0 / 订阅雷达 2.0 / 场景账本 2.0 / 数据自由 2.0 / 隐私 2.0 / 年度故事 2.0 / 小课堂 2.0 / 零闪退 2.0 / 发布门禁

@MainActor
final class V70RegressionTests: XCTestCase {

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

    private func defaultAccount() -> LedgerAccount {
        LedgerAccount(id: "wx", name: "微信钱包", type: .virtual, icon: "💬", colorHex: "#5AB8FF", initial: 2000, creditLimit: 0)
    }

    private func makeData(txs: [Tx] = [], budget: Double = 2000, categories: [LedgerCategory]? = nil,
                          accounts: [LedgerAccount]? = nil, recurring: [RecurringRule] = []) -> LedgerData {
        LedgerData(transactions: txs, accounts: accounts ?? [defaultAccount()], categories: categories ?? makeCategories(),
                   goals: [], recurring: recurring, settings: LedgerSettings(isSample: false, totalBudget: budget))
    }

    private func tx(_ id: String, _ amount: Double, _ date: String, note: String = "", category: String? = "food",
                    type: TxType = .expense, account: String = "wx", recurringId: String? = nil) -> Tx {
        Tx(id: id, type: type, amount: amount, categoryId: category, accountId: account, toAccountId: nil,
           date: date, note: note, goalId: nil, recurringId: recurringId, createdAt: fixedNow)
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

    private func suite() -> UserDefaults {
        UserDefaults(suiteName: "LedgerV70Tests-\(UUID().uuidString)")!
    }

    private func tempDir() -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("LedgerV70Tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: 1. 对账中心 2.0

    func testV70ReconcileSampleAnalyze() {
        let data = makeData(txs: [
            tx("t1", 18.00, "2026-12-20", note: "瑞幸咖啡 生椰拿铁", category: "food"),
            tx("t2", 6.00, "2026-12-21", note: "广州地铁 地铁票", category: "transport")
        ])
        let report = ReconcileV7.analyze(text: ReconcileV7.sampleCSV, data: data, accountId: "wx", now: fixedNow)
        XCTAssertFalse(report.isEmpty)
        XCTAssertGreaterThanOrEqual(report.summary.matchedCount, 2)
        XCTAssertGreaterThanOrEqual(report.summary.missingCount, 1)
        XCTAssertTrue(report.items.contains { $0.status == .missing })
        XCTAssertFalse(report.summary.summaryText.isEmpty)
        XCTAssertGreaterThan(report.summary.rowCount, 0)
    }

    func testV70ReconcileDraftsForMissing() {
        let data = makeData(txs: [
            tx("t1", 18.00, "2026-12-20", note: "瑞幸咖啡 生椰拿铁", category: "food")
        ])
        let report = ReconcileV7.analyze(text: ReconcileV7.sampleCSV, data: data, accountId: "wx", now: fixedNow)
        let drafts = ReconcileV7.draftsForMissing(report, data: data, accountId: "wx")
        XCTAssertEqual(drafts.count, report.missingItems.count)
        XCTAssertGreaterThanOrEqual(drafts.count, 1)
        XCTAssertTrue(drafts.allSatisfy { $0.amount > 0 && !$0.categoryId.isEmpty && !$0.accountId.isEmpty })
    }

    // MARK: 2. 本地 AI 财务助手 4.0

    func testV70LocalAIBrief() {
        let data = makeData(txs: [
            tx("t1", 900, key(monthsAgo: 1), note: "上月餐饮", category: "food"),
            tx("t2", 1200, DateKey.todayKey(now: fixedNow), note: "本月餐饮", category: "food"),
            tx("t3", 25, DateKey.todayKey(now: fixedNow), note: "奶茶", category: "food"),
            tx("t4", 3000, DateKey.todayKey(now: fixedNow), note: "兼职工资", category: "salary", type: .income)
        ])
        let brief = LocalAIV7.brief(data: data, now: fixedNow)
        XCTAssertFalse(brief.headline.isEmpty)
        XCTAssertFalse(brief.paragraphs.isEmpty)
        XCTAssertFalse(brief.suggestions.isEmpty)
        XCTAssertFalse(brief.mood.isEmpty)
        XCTAssertTrue((0...100).contains(brief.score))
        XCTAssertTrue(brief.plainText.contains("财务速读"))
    }

    func testV70LocalAIAnswerAndVoice() {
        let data = makeData()
        let answer = LocalAIV7.answer("我这个月还能花多少", data: data, now: fixedNow)
        XCTAssertFalse(answer.title.isEmpty)
        XCTAssertFalse(answer.text.isEmpty)
        XCTAssertFalse(answer.source.isEmpty)
        XCTAssertFalse(answer.followUps.isEmpty)

        let segments = LocalAIV7.splitVoiceSegments("25元午饭 12元奶茶；18元打车")
        XCTAssertGreaterThanOrEqual(segments.count, 2)
        let voice = LocalAIV7.voiceResult("25元午饭 12元奶茶", data: data, now: fixedNow)
        XCTAssertEqual(voice.raw, "25元午饭 12元奶茶")
        XCTAssertEqual(voice.count, voice.drafts.count)
        XCTAssertFalse(voice.summary.isEmpty)
    }

    // MARK: 3. 报销与票据档案 2.0

    private var invoiceText: String {
        """
        增值税电子普通发票
        发票号码：12345678
        销售方：广州云杉科技有限公司
        纳税人识别号：91440101MA59ABCD1X
        日期：2026-12-20
        价税合计：¥128.00
        税额：¥14.72
        """
    }

    func testV70InvoiceParseAndDuplicateGuard() {
        let data = makeData()
        let parsed = InvoiceV7.parse(text: invoiceText, data: data, existing: [], now: fixedNow)
        XCTAssertEqual(parsed.invoiceNumber, "12345678")
        XCTAssertEqual(parsed.merchantTaxId, "91440101MA59ABCD1X")
        XCTAssertEqual(parsed.amount, 128.00, accuracy: 0.01)
        XCTAssertTrue(parsed.duplicateOf == nil)
        guard let archive = InvoiceV7.makeArchive(from: parsed, fileName: "inv.png", now: fixedNow) else {
            return XCTFail("应能生成票据档案")
        }
        XCTAssertEqual(archive.status, .draft)
        let again = InvoiceV7.parse(text: invoiceText, data: data, existing: [archive], now: fixedNow)
        XCTAssertEqual(again.duplicateOf, archive.id)
        XCTAssertNil(InvoiceV7.makeArchive(from: again, now: fixedNow))
    }

    func testV70InvoiceBatchSummaryAndAdvance() {
        let data = makeData()
        let parsed = InvoiceV7.parse(text: invoiceText, data: data, existing: [], now: fixedNow)
        var inv = InvoiceV7.makeArchive(from: parsed, now: fixedNow)!
        inv.status = .draft
        let batch = InvoiceV7.makeBatch(title: "12 月差旅报销", owner: "陈俊宏", project: "广州展会", invoices: [inv], now: fixedNow)
        XCTAssertNotNil(batch)
        XCTAssertEqual(batch?.amount ?? 0, 128.00, accuracy: 0.01)
        let step1 = InvoiceV7.advance(status: .draft, now: fixedNow)
        XCTAssertEqual(step1.status, .submitted)
        let step2 = InvoiceV7.advance(status: .submitted, now: fixedNow)
        XCTAssertEqual(step2.status, .approved)
        let step3 = InvoiceV7.advance(status: .approved, now: fixedNow)
        XCTAssertEqual(step3.status, .reimbursed)
        XCTAssertNotNil(step3.paidAt)

        inv.status = .reimbursed
        let summary = InvoiceV7.summary(invoices: [inv], batches: batch.map { [$0] } ?? [])
        XCTAssertEqual(summary.totalCount, 1)
        XCTAssertEqual(summary.reimbursedAmount, 128.00, accuracy: 0.01)
        XCTAssertEqual(summary.pendingCount, 0)
        XCTAssertFalse(summary.summaryText.isEmpty)
    }

    func testV70InvoicePDFAndImageArchive() {
        let data = makeData()
        let parsed = InvoiceV7.parse(text: invoiceText, data: data, existing: [], now: fixedNow)
        let inv = InvoiceV7.makeArchive(from: parsed, now: fixedNow)!
        let batch = InvoiceV7.makeBatch(title: "报销单", owner: "我", project: "项目 A", invoices: [inv], now: fixedNow)!
        let report = InvoiceV7.report(for: batch, invoices: [inv], dateText: "2026-12-27")
        XCTAssertFalse(report.lines.isEmpty)
        let pdf = InvoiceV7.renderPDF(report)
        XCTAssertGreaterThan(pdf.count, 200)
        XCTAssertEqual(String(data: pdf.prefix(4), encoding: .ascii), "%PDF")

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40))
        let png = renderer.image { ctx in
            UIColor.systemBlue.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }.pngData()!
        let dir = tempDir()
        let saved = InvoiceV7.saveImage(png, fileName: "invoice-test.png", directory: dir)
        XCTAssertEqual(saved, "invoice-test.png")
        XCTAssertTrue(FileManager.default.fileExists(atPath: InvoiceV7.imageURL(fileName: "invoice-test.png", directory: dir).path))
    }

    // MARK: 4. 12 个月预测与压力测试 2.0

    func testV70ForecastTwelveMonthsAndScenarios() {
        let data = makeData(txs: [
            tx("h1", 1000, key(monthsAgo: 1, day: 10)),
            tx("h2", 1000, key(monthsAgo: 2, day: 10)),
            tx("h3", 1000, key(monthsAgo: 3, day: 10)),
            tx("i1", 3000, key(monthsAgo: 1, day: 5), category: "salary", type: .income),
            tx("i2", 3000, key(monthsAgo: 2, day: 5), category: "salary", type: .income)
        ])
        let months = ForecastV7.forecast(data: data, startingBalance: 5000, months: 12, now: fixedNow)
        XCTAssertEqual(months.count, 12)
        XCTAssertEqual(months.first?.ym, "2027-02")
        XCTAssertEqual(months.first?.income ?? 0, 3000, accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(months.first?.expense ?? 0, 1000)
        XCTAssertEqual(months.last?.endingBalance ?? 0, 29000, accuracy: 200)

        let report = ForecastV7.makeReport(data: data, investmentsValue: 5000, debtsRemaining: 0, now: fixedNow)
        XCTAssertEqual(report.scenarios.count, 4)
        XCTAssertEqual(report.scenarios.first?.id, "base")
        XCTAssertFalse(report.summary.isEmpty)
        let jobless = report.scenarios.first { $0.id == "jobless" }
        XCTAssertNotNil(jobless)
        XCTAssertLessThan(jobless?.minBalance ?? 0, report.scenarios[0].minBalance)
    }

    func testV70ForecastHealthAndFIRE() {
        let data = makeData(txs: [
            tx("t1", 800, DateKey.todayKey(now: fixedNow), note: "本月花销"),
            tx("t2", 3200, DateKey.todayKey(now: fixedNow), note: "工资", category: "salary", type: .income)
        ])
        let base = ForecastV7.forecast(data: data, now: fixedNow)
        let health = ForecastV7.healthCheckup(data: data, investmentsValue: 3000, debtsRemaining: 0, forecast: base, now: fixedNow)
        XCTAssertEqual(health.items.count, 5)
        XCTAssertTrue((0...100).contains(health.score))
        XCTAssertEqual(health.score, health.items.reduce(0) { $0 + $1.score })
        XCTAssertFalse(health.grade.isEmpty)

        let fire = ForecastV7.fireProgress(data: data, investmentsValue: 10000, annualExpense: 12000, monthlySurplus: 1000, now: fixedNow)
        XCTAssertEqual(fire.fireNumber, 300000, accuracy: 0.01)
        XCTAssertNotNil(fire.yearsToFi)
        XCTAssertGreaterThanOrEqual(fire.progress, 0)
        XCTAssertLessThanOrEqual(fire.progress, 1)
        XCTAssertTrue(fire.title.contains("FIRE"))
    }

    // MARK: 5. 订阅与固定支出雷达 2.0

    func testV70SubscriptionRadar() {
        let rules = [
            RecurringRule(id: "r1", type: .expense, amount: 25, categoryId: "fun", accountId: "wx", day: 20,
                          note: "网易云音乐", enabled: true, sinceYM: "2026-01", createdAt: fixedNow),
            RecurringRule(id: "r2", type: .expense, amount: 68, categoryId: "fun", accountId: "wx", day: 16,
                          note: "视频会员", enabled: true, sinceYM: "2026-01", createdAt: fixedNow)
        ]
        let data = makeData(txs: [], recurring: rules)
        let report = SubscriptionRadarV7.analyze(data: data, now: fixedNow, reminderDays: 3)
        XCTAssertGreaterThanOrEqual(report.items.count, 2)
        XCTAssertGreaterThanOrEqual(report.monthlyTotal, 90)
        XCTAssertGreaterThanOrEqual(report.annualTotal, 1080)
        XCTAssertFalse(report.summary.isEmpty)
        XCTAssertFalse(report.cancelChecklist.isEmpty)
        XCTAssertTrue((0...100).contains(report.healthScore))
        XCTAssertTrue(report.items.contains { $0.risk == .dueSoon || $0.daysUntilCharge <= 3 })
    }

    // MARK: 6. 场景账本模板 2.0

    func testV70SceneTemplatesAndProjects() {
        XCTAssertEqual(SceneBooksV7.templates().count, 6)
        let defaults = suite()
        let project = SceneBooksV7.createProject(name: "广州周末游", kind: .travel, budget: 800, members: ["A", "B"], now: fixedNow)
        XCTAssertEqual(project.members.count, 2)
        XCTAssertEqual(project.budget, 800, accuracy: 0.01)
        SceneBooksV7.saveProjects([project], defaults: defaults)
        let loaded = SceneBooksV7.loadProjects(defaults: defaults)
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded.first?.name, "广州周末游")
    }

    func testV70SceneMembersAndReport() {
        let data = makeData(txs: [
            tx("s1", 300, "2026-12-26", note: "A垫付 酒店", category: "transport"),
            tx("s2", 100, "2026-12-26", note: "B垫付 门票", category: "fun")
        ])
        let project = SceneBooksV7.createProject(name: "广州周末游", kind: .travel, budget: 500, members: ["A", "B"], now: fixedNow)
        let report = SceneBooksV7.report(project: project, data: data)
        XCTAssertEqual(report.spent, 400, accuracy: 0.01)
        XCTAssertEqual(report.remaining, 100, accuracy: 0.01)
        XCTAssertEqual(report.memberShares.count, 2)
        XCTAssertEqual(report.memberShares.reduce(0) { $0 + $1.share }, 400, accuracy: 0.02)
        XCTAssertEqual(report.memberShares.first { $0.name == "A" }?.paid ?? 0, 300, accuracy: 0.01)
        XCTAssertEqual(report.memberShares.first { $0.name == "A" }?.balance ?? 0, 100, accuracy: 0.01)
        XCTAssertFalse(report.isOverBudget)
        XCTAssertFalse(report.shareText.isEmpty)
    }

    // MARK: 7. 数据自由 2.0

    func testV70DataFreedomLedgerRoundtrip() {
        let data = makeData(txs: [
            tx("t1", 18, "2026-12-20", note: "咖啡"),
            tx("t2", 100, "2026-12-21", note: "工资", category: "salary", type: .income)
        ])
        guard let raw = DataFreedomV7.exportLedger(data: data, now: fixedNow) else {
            return XCTFail("导出标准账本失败")
        }
        let imported = DataFreedomV7.importLedger(raw)
        XCTAssertNotNil(imported)
        XCTAssertEqual(imported?.transactions.count, data.transactions.count)
        XCTAssertEqual(imported?.categories.count, data.categories.count)
        XCTAssertEqual(imported?.accounts.count, data.accounts.count)
        XCTAssertEqual(imported?.transactions.first?.amount ?? 0, 18, accuracy: 0.01)
        XCTAssertNil(DataFreedomV7.importLedger(Data("not a ledger".utf8)))
    }

    func testV70DataFreedomExcelCSV() {
        let data = makeData(txs: [tx("t1", 18, "2026-12-20", note: "咖啡")])
        let sheets = DataFreedomV7.exportExcelCSV(data: data, now: fixedNow)
        for key in ["transactions.csv", "accounts.csv", "categories.csv", "goals.csv", "recurring.csv", "summary.csv"] {
            XCTAssertNotNil(sheets[key], "缺少工作表 \(key)")
        }
        XCTAssertTrue(sheets["transactions.csv"]?.contains("咖啡") ?? false)
        XCTAssertNotNil(DataFreedomV7.exportExcelCSVData(data: data, now: fixedNow))
    }

    func testV70DataFreedomSnapshotsDiffAndCap() {
        let defaults = suite()
        let base = makeData(txs: [tx("t1", 18, "2026-12-20", note: "咖啡")])
        let old = DataFreedomV7.makeSnapshot(label: "记账前", data: base, now: fixedNow, defaults: defaults)
        XCTAssertNotNil(old)
        var changed = base
        changed.transactions.append(tx("t2", 50, "2026-12-21", note: "打车", category: "transport"))
        let new = DataFreedomV7.makeSnapshot(label: "记账后", data: changed, now: fixedNow.addingTimeInterval(60), defaults: defaults)!
        XCTAssertNotNil(DataFreedomV7.data(from: new))
        let diff = DataFreedomV7.diff(old: old!, new: new)
        XCTAssertEqual(diff.added, 1)
        XCTAssertEqual(diff.removed, 0)
        XCTAssertTrue(diff.hasChange)
        XCTAssertTrue(diff.summary.contains("新增 1 笔"))

        for i in 0..<14 {
            _ = DataFreedomV7.makeSnapshot(label: "快照 \(i)", data: base, now: fixedNow.addingTimeInterval(Double(120 + i * 60)), defaults: defaults)
        }
        XCTAssertEqual(DataFreedomV7.loadSnapshots(defaults: defaults).count, DataFreedomV7.maxSnapshots)
    }

    // MARK: 8. 隐私保险箱 2.0

    func testV70PrivacyDecoyAndAudit() {
        var cfg = PrivacyVaultConfigV7()
        cfg.enabled = true
        cfg.hiddenBookId = "b2"
        PrivacyVaultV7.setDecoyCode("2468", config: &cfg)
        XCTAssertTrue(cfg.decoyEnabled)
        XCTAssertNotEqual(cfg.decoyCodeHash, "2468")
        XCTAssertTrue(PrivacyVaultV7.verifyDecoy("2468", config: cfg))
        XCTAssertFalse(PrivacyVaultV7.verifyDecoy("0000", config: cfg))
        XCTAssertFalse(PrivacyVaultV7.verifyDecoy("   ", config: cfg))

        let data = makeData(txs: [tx("t1", 18, "2026-12-20", note: "咖啡")])
        let books = [
            LedgerBook(id: "b1", name: "日常", icon: "🏠", colorHex: "#5AB8FF", createdAt: fixedNow),
            LedgerBook(id: "b2", name: "秘密账本", icon: "🔒", colorHex: "#5AB8FF", createdAt: fixedNow)
        ]
        let audit = PrivacyVaultV7.audit(data: data, books: books, config: cfg)
        XCTAssertEqual(audit.checks.count, 6)
        XCTAssertGreaterThanOrEqual(audit.score, 80)
        XCTAssertFalse(audit.summary.isEmpty)
        XCTAssertTrue(audit.checks.first { $0.id == "lock" }?.passed ?? false)
    }

    func testV70PrivacyRedactAndHiddenBooks() {
        var cfg = PrivacyVaultConfigV7()
        cfg.enabled = true
        cfg.hiddenBookId = "b2"
        cfg.sensitiveCategoryIds = ["fun", "shopping"]
        let data = makeData(txs: [
            tx("t1", 99, "2026-12-20", note: "密室逃脱", category: "fun"),
            tx("t2", 18, "2026-12-20", note: "咖啡", category: "food")
        ])
        let redacted = PrivacyVaultV7.redactedForExport(data: data, config: cfg)
        XCTAssertEqual(redacted.transactions.first { $0.id == "t1" }?.note, "敏感记录")
        XCTAssertEqual(redacted.transactions.first { $0.id == "t2" }?.note, "咖啡")
        let books = [
            LedgerBook(id: "b1", name: "日常", icon: "🏠", colorHex: "#5AB8FF", createdAt: fixedNow),
            LedgerBook(id: "b2", name: "秘密账本", icon: "🔒", colorHex: "#5AB8FF", createdAt: fixedNow)
        ]
        let visible = PrivacyVaultV7.visibleBooks(books, config: cfg)
        XCTAssertEqual(visible.map(\.id), ["b1"])
        let line = PrivacyVaultV7.watermarkLine(nickname: "陈俊宏", now: fixedNow)
        XCTAssertTrue(line.contains("陈俊宏"))
        XCTAssertTrue(line.contains("Ledger"))
    }

    func testV70PrivacyWatermark() {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 120, height: 80))
        let png = renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 120, height: 80))
        }.pngData()!
        let marked = PrivacyVaultV7.addWatermark(to: png, text: "Ledger 仅限本人")
        XCTAssertNotNil(marked)
        XCTAssertNotNil(UIImage(data: marked!))
        XCTAssertGreaterThan(marked?.count ?? 0, 100)
        XCTAssertNil(PrivacyVaultV7.addWatermark(to: Data("bad".utf8), text: "x"))
    }

    // MARK: 9. 年度消费故事 2.0

    func testV70AnnualStoryPlus() {
        let data = makeData(txs: [
            tx("a1", 1200, "2026-03-10", note: "火锅", category: "food"),
            tx("a2", 800, "2026-07-15", note: "短途旅行", category: "transport"),
            tx("a3", 600, "2026-12-20", note: "买衣服", category: "shopping"),
            tx("i1", 5000, "2026-12-01", note: "工资", category: "salary", type: .income)
        ])
        let plus = AnnualStoryV7Engine.make(data: data, year: 2026, now: fixedNow)
        XCTAssertEqual(plus.year, 2026)
        XCTAssertFalse(plus.persona.title.isEmpty)
        XCTAssertFalse(plus.persona.tagline.isEmpty)
        XCTAssertGreaterThanOrEqual(plus.badges.count, 6)
        XCTAssertEqual(plus.unlockedBadgeCount, plus.badges.filter(\.unlocked).count)
        XCTAssertGreaterThanOrEqual(plus.cards.count, 4)
        XCTAssertFalse(plus.shareText.isEmpty)
        XCTAssertFalse(plus.highlights.isEmpty)
    }

    // MARK: 10. 财务小课堂 2.0

    func testV70FinanceClassReadStreak() {
        XCTAssertGreaterThanOrEqual(FinanceClassV7Engine.lessons.count, 8)
        let defaults = suite()
        var progress = FinanceClassV7Engine.loadProgress(defaults: defaults)
        let day1 = fixedNow
        let day2 = Date(timeIntervalSince1970: fixedNow.timeIntervalSince1970 + 86_400)
        progress = FinanceClassV7Engine.recordRead(id: 1, progress: progress, now: day1)
        XCTAssertEqual(progress.completedCount, 1)
        XCTAssertEqual(progress.streak, 1)
        progress = FinanceClassV7Engine.recordRead(id: 1, progress: progress, now: day1)
        XCTAssertEqual(progress.completedCount, 1)
        XCTAssertEqual(progress.streak, 1)
        progress = FinanceClassV7Engine.recordRead(id: 2, progress: progress, now: day2)
        XCTAssertEqual(progress.completedCount, 2)
        XCTAssertEqual(progress.streak, 2)
        FinanceClassV7Engine.saveProgress(progress, defaults: defaults)
        XCTAssertEqual(FinanceClassV7Engine.loadProgress(defaults: defaults).completedCount, 2)
        XCTAssertGreaterThanOrEqual(FinanceClassV7Engine.dailyPick(now: fixedNow).id, 1)
        XCTAssertTrue(FinanceClassV7Engine.summary(progress).contains("连续打卡"))
    }

    func testV70FinanceClassQuiz() {
        let lesson = FinanceClassV7Engine.lessons.first { $0.id == 1 }!
        let quiz = lesson.quiz!
        let empty = FinanceClassProgressV7()
        let right = FinanceClassV7Engine.answer(lessonID: 1, choice: quiz.answerIndex, progress: empty, now: fixedNow)
        XCTAssertTrue(right.correct)
        XCTAssertEqual(right.progress.totalCorrect, 1)
        XCTAssertEqual(right.progress.totalAnswered, 1)
        XCTAssertEqual(right.progress.quizAccuracy, 100)
        XCTAssertTrue(right.progress.correctIDs.contains(1))
        let wrong = FinanceClassV7Engine.answer(lessonID: 1, choice: (quiz.answerIndex + 1) % quiz.options.count, progress: right.progress, now: fixedNow)
        XCTAssertFalse(wrong.correct)
        XCTAssertEqual(wrong.progress.totalAnswered, 2)
        XCTAssertEqual(wrong.progress.quizAccuracy, 50)
        let missing = FinanceClassV7Engine.answer(lessonID: 999, choice: 0, progress: wrong.progress, now: fixedNow)
        XCTAssertFalse(missing.correct)
        XCTAssertEqual(missing.progress.totalAnswered, 2)
    }

    // MARK: 11. 稳定性与性能「零闪退」2.0

    func testV70QualitySessionAndReport() {
        let defaults = suite()
        let s1 = QualityV7Engine.beginSession(version: "7.0.0", now: fixedNow, defaults: defaults)
        XCTAssertEqual(s1.launchCount, 1)
        XCTAssertFalse(s1.uncleanLastLaunch)
        QualityV7Engine.endSession(now: fixedNow.addingTimeInterval(30), defaults: defaults)
        let s2 = QualityV7Engine.beginSession(version: "7.0.0", now: fixedNow.addingTimeInterval(600), defaults: defaults)
        XCTAssertEqual(s2.launchCount, 2)
        XCTAssertFalse(s2.uncleanLastLaunch)
        let s3 = QualityV7Engine.beginSession(version: "7.0.0", now: fixedNow.addingTimeInterval(1200), defaults: defaults)
        XCTAssertEqual(s3.launchCount, 3)
        XCTAssertTrue(s3.uncleanLastLaunch)

        let data = makeData(txs: [tx("t1", 18, DateKey.todayKey(now: fixedNow), note: "咖啡")])
        let report = QualityV7Engine.report(data: data, session: s3, backupsCount: 1, now: fixedNow)
        XCTAssertEqual(report.checks.count, 8)
        XCTAssertTrue((0...100).contains(report.score))
        XCTAssertFalse(report.summary.isEmpty)
        XCTAssertFalse(report.repairGuides.isEmpty)
        XCTAssertEqual(report.uncleanCount, 1)
        XCTAssertFalse(report.launchGatePassed)
    }

    func testV70QualitySmokeAndMetric() {
        XCTAssertEqual(QualityV7Engine.smokeSteps.count, 12)
        let defaults = suite()
        QualityV7Engine.saveSmokeDone([0, 2, 5], defaults: defaults)
        XCTAssertEqual(QualityV7Engine.loadSmokeDone(defaults: defaults), [0, 2, 5])
        QualityV7Engine.recordMetric(name: "launch_to_root_ms", milliseconds: 100, now: fixedNow, defaults: defaults)
        XCTAssertEqual(QualityV7Engine.metric(name: "launch_to_root_ms", defaults: defaults) ?? 0, 100, accuracy: 0.01)
        QualityV7Engine.recordMetric(name: "launch_to_root_ms", milliseconds: 200, now: fixedNow, defaults: defaults)
        XCTAssertEqual(QualityV7Engine.metric(name: "launch_to_root_ms", defaults: defaults) ?? 0, 130, accuracy: 0.01)
        XCTAssertNil(QualityV7Engine.metric(name: "unknown", defaults: defaults))
    }

    // MARK: 12. 发布与质量 7.0 门禁

    func testV70ReleaseGateAndCoverage() {
        XCTAssertEqual(ReleaseQualityV7.version, "8.0.0")
        XCTAssertEqual(ReleaseQualityV7.build, 800)
        XCTAssertEqual(ReleaseQualityV7.features.count, 12)
        XCTAssertEqual(ReleaseQualityV7.testCoverage.reduce(0) { $0 + $1.count }, 316)
        XCTAssertEqual(ReleaseQualityV7.testCoverage.last?.name, "XCUITest 按钮级交互")
        XCTAssertEqual(ReleaseQualityV7.testCoverage.last?.count, 27)
        XCTAssertEqual(ReleaseQualityV7.qaChecklist.count, 21)
        XCTAssertTrue(ReleaseQualityV7.changelog.first?.contains("8.0.0") ?? false)

        let data = makeData(txs: [tx("t1", 18, DateKey.todayKey(now: fixedNow), note: "咖啡")])
        let gates = ReleaseQualityV7.gates(data: data, backupsCount: 1, settings: data.settings, privacyEnabled: true, stabilityPassed: true, now: fixedNow)
        XCTAssertEqual(gates.count, 7)
        XCTAssertTrue(gates.allSatisfy(\.passed))
        XCTAssertTrue(ReleaseQualityV7.gateSummary(gates).contains("可以发布"))
    }
}
