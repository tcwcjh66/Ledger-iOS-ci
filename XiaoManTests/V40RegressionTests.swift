import XCTest
@testable import XiaoManLedger

// MARK: - v4.0 回归：自动记账 2.0 / 加密 WebDAV / 本地 AI 3.0 / 数据安全 3.0 / 离线家庭共享 / 旅行模式 / 年度大片

@MainActor
final class V40RegressionTests: XCTestCase {

    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000) // 2027-01-15 左右，测试仅用相对日期

    private func makeCategories() -> [LedgerCategory] {
        [
            LedgerCategory(id: "food", name: "餐饮", icon: "🍜", colorHex: "#FF9F0A", type: .expense),
            LedgerCategory(id: "transport", name: "交通", icon: "🚌", colorHex: "#5AB8FF", type: .expense),
            LedgerCategory(id: "shopping", name: "购物", icon: "🛍️", colorHex: "#FF7AB6", type: .expense),
            LedgerCategory(id: "other", name: "其他", icon: "✨", colorHex: "#9AA7BD", type: .expense),
            LedgerCategory(id: "salary", name: "工资", icon: "💰", colorHex: "#56D6B8", type: .income)
        ]
    }

    private func makeData(now: Date, txs: [Tx]) -> LedgerData {
        let account = LedgerAccount(id: "wx", name: "微信钱包", type: .virtual, icon: "💬", colorHex: "#5AB8FF", initial: 2000, creditLimit: 0)
        return LedgerData(transactions: txs, accounts: [account], categories: makeCategories(), goals: [], recurring: [],
                          settings: LedgerSettings(isSample: false, totalBudget: 2000))
    }

    private func tx(_ id: String, _ amount: Double, _ date: String, note: String = "", category: String? = "food",
                    type: TxType = .expense, currency: String? = nil, original: Double? = nil, createdAt: Date? = nil) -> Tx {
        Tx(id: id, type: type, amount: amount, categoryId: category, accountId: "wx", toAccountId: nil,
           date: date, note: note, goalId: nil, recurringId: nil, createdAt: createdAt ?? fixedNow,
           currency: currency, originalAmount: original)
    }

    // MARK: 自动记账 2.0

    func testPaymentSlipParserSingleWeChat() {
        let text = """
        微信支付
        支付成功
        付款金额
        ¥28.50
        收款方
        瑞幸咖啡
        支付时间
        2026-12-27 09:15
        """
        let slips = PaymentSlipParser.parse(text: text, defaultDate: fixedNow)
        XCTAssertEqual(slips.count, 1)
        let slip = slips[0]
        XCTAssertEqual(slip.amount, 28.5, accuracy: 0.001)
        XCTAssertEqual(slip.source, .wechat)
        XCTAssertEqual(slip.kind, .expense)
        XCTAssertEqual(slip.dateKey, "2026-12-27")
        XCTAssertTrue(slip.merchant.contains("瑞幸"), "商户应识别为瑞幸咖啡，实际：\(slip.merchant)")
        XCTAssertGreaterThan(slip.confidence, 0.5)
    }

    func testPaymentSlipParserMultiBlocksAndDedupe() {
        let text = """
        支付宝
        付款成功
        付款金额 ¥12.00
        美团骑行
        2026-12-26 18:20
        ---
        微信支付
        支付成功
        付款金额 ¥45.80
        海底捞火锅
        2026-12-27 20:10
        """
        let slips = PaymentSlipParser.parse(text: text, defaultDate: fixedNow)
        XCTAssertEqual(slips.count, 2)
        XCTAssertEqual(Set(slips.map { Int($0.amount.rounded()) }), Set([12, 46]))
        XCTAssertTrue(slips.contains { $0.source == .alipay })
        XCTAssertTrue(slips.contains { $0.source == .wechat })

        let existing = [tx("old-1", 45.8, "2026-12-27", note: "海底捞火锅")]
        let result = AutoBookkeeper.screen(slips: slips, existing: existing, categories: makeCategories())
        XCTAssertEqual(result.duplicates.count, 1)
        XCTAssertEqual(result.fresh.count, 1)

        let drafts = AutoBookkeeper.makeDrafts(slips: result.fresh, categories: makeCategories(), accountId: "wx")
        XCTAssertEqual(drafts.count, 1)
        XCTAssertEqual(drafts[0].accountId, "wx")
        XCTAssertNotNil(drafts[0].categoryId)
    }

    // MARK: 加密 WebDAV 与信封

    func testWebDAVRequestFactory() {
        let config = WebDAVConfig(serverURL: "https://dav.example.com:8443/remote.php/dav/files/me/",
                                  username: "me", remotePath: "Ledger/Backups/ledger.enc")
        let fileURL = WebDAVRequestFactory.fileURL(config: config)
        XCTAssertNotNil(fileURL)
        XCTAssertEqual(fileURL?.host, "dav.example.com")
        XCTAssertEqual(fileURL?.port, 8443)
        XCTAssertTrue(fileURL?.path.hasSuffix("/remote.php/dav/files/me/Ledger/Backups/ledger.enc") == true)
        XCTAssertEqual(WebDAVRequestFactory.collectionURLs(config: config).count, 2)

        let req = WebDAVRequestFactory.request(method: .put, url: fileURL!, config: config, password: "secret", body: Data([1, 2, 3]), contentType: "application/octet-stream")
        XCTAssertEqual(req.httpMethod, "PUT")
        XCTAssertEqual(req.value(forHTTPHeaderField: "Authorization"), "Basic " + Data("me:secret".utf8).base64EncodedString())
        XCTAssertFalse(WebDAVRequestFactory.authHeader(username: "u", password: "p").isEmpty)

        let bad = WebDAVConfig(serverURL: "ftp://bad.example.com", username: "x")
        XCTAssertNil(WebDAVRequestFactory.fileURL(config: bad))
        XCTAssertFalse(bad.isConfigured)
    }

    func testSyncBundleCodecAndVaultCipherRoundTrip() throws {
        let data = makeData(now: fixedNow, txs: [tx("t1", 25, "2026-12-27", note: "午饭")])
        let bundle = SyncBundle(exportedAt: fixedNow, deviceName: "TestPhone", ledger: data)
        let encoded = try SyncBundleCodec.encode(bundle)
        let decoded = try SyncBundleCodec.decode(encoded)
        XCTAssertEqual(decoded.ledger.transactions.first?.amount ?? 0, 25, accuracy: 0.001)

        let password = "Ledger#2026"
        let sealed = try VaultCipher.seal(encoded, password: password, label: "单元测试", now: fixedNow)
        XCTAssertTrue(VaultCipher.isSealed(sealed))
        XCTAssertEqual(VaultCipher.metadata(of: sealed)?.label, "单元测试")
        let opened = try VaultCipher.open(sealed, password: password)
        XCTAssertEqual(opened.plain, encoded)
        XCTAssertEqual(opened.metadata.label, "单元测试")
        XCTAssertThrowsError(try VaultCipher.open(sealed, password: "wrong-password"))
    }

    // MARK: 数据安全 3.0

    func testDataSafetyAuditAndRepair() {
        let now = fixedNow
        let today = DateKey.todayKey(now: now)
        var data = makeData(now: now, txs: [
            tx("dup", 30, today, note: "正常", category: "food", createdAt: now.addingTimeInterval(-100)),
            tx("dup", 30, today, note: "重复ID", category: "food", createdAt: now),
            tx("orphan", 15, today, note: "悬空", category: "ghost", createdAt: now)
        ])
        data.transactions[2].accountId = "missing-account"
        let before = DataSafetyGuard.audit(data, now: now)
        XCTAssertFalse(before.isHealthy)
        XCTAssertGreaterThanOrEqual(before.fixableCount, 3)
        XCTAssertLessThan(before.score, 100)

        let fixed = DataSafetyGuard.repair(&data, now: now)
        XCTAssertGreaterThanOrEqual(fixed, 3)
        XCTAssertEqual(data.transactions.count, 2)
        XCTAssertEqual(Set(data.transactions.map { $0.id }).count, 2)
        let after = DataSafetyGuard.audit(data, now: now)
        XCTAssertTrue(after.isHealthy)
        XCTAssertEqual(after.fixableCount, 0)
    }

    func testVaultCipherTamperDetected() throws {
        let plain = Data("hello ledger vault".utf8)
        let sealed = try VaultCipher.seal(plain, password: "p@ssw0rd", label: "tamper", now: fixedNow)
        var tampered = sealed
        tampered[tampered.count - 1] ^= 0xFF
        XCTAssertThrowsError(try VaultCipher.open(tampered, password: "p@ssw0rd"))
        XCTAssertNil(VaultCipher.metadata(of: Data([1, 2, 3])))
    }

    // MARK: 离线家庭共享账本

    func testOfflineFamilyShareCodecRoundTrip() throws {
        let data = makeData(now: fixedNow, txs: [tx("share-1", 18.8, "2026-12-27", note: "家庭奶茶")])
        let bundle = SyncBundle(exportedAt: fixedNow, deviceName: "FamilyPhone", ledger: data)
        let file = try OfflineFamilyShareCodec.encodeFile(bundle)
        let fromFile = try OfflineFamilyShareCodec.decodeFile(file)
        XCTAssertEqual(fromFile.ledger.transactions.count, 1)
        XCTAssertEqual(fromFile.ledger.transactions.first?.amount ?? 0, 18.8, accuracy: 0.001)

        if let qr = OfflineFamilyShareCodec.encodeQRString(bundle, maxLength: 6000) {
            XCTAssertTrue(qr.hasPrefix("LEDGERFAMILY4:"))
            let decoded = try OfflineFamilyShareCodec.decodeQRString(qr)
            XCTAssertEqual(decoded.ledger.transactions.first?.note, "家庭奶茶")
        } else {
            XCTFail("小型账本应能编码为二维码字符串")
        }
        XCTAssertFalse(OfflineFamilyShareCodec.summary(of: bundle).isEmpty)
        XCTAssertThrowsError(try OfflineFamilyShareCodec.decodeQRString("LEDGERFAMILY4:bad.payload"))
        XCTAssertThrowsError(try OfflineFamilyShareCodec.decodeFile(Data("garbage".utf8)))
    }

    // MARK: 旅行 / 外币模式

    func testTravelModeStats() {
        let start = DateKey.date(from: "2026-12-20")
        let end = DateKey.date(from: "2026-12-30")
        let trip = TravelTrip(destination: "东京", currencyCode: "JPY", budgetCNY: 3000, startDate: start, endDate: end)
        let now = DateKey.date(from: "2026-12-27")
        let txs = [
            tx("j1", 120, "2026-12-22", note: "#旅行·东京 拉面", currency: "JPY", original: 2500),
            tx("j2", 50, "2026-12-24", note: "地铁", currency: "JPY", original: 1000),
            tx("c1", 60, "2026-12-25", note: "日常午饭"),
            tx("c2", 20, "2026-12-25", note: "已归类的同币种")
        ]
        let stats = TravelMath.stats(trip: trip, all: txs, now: now)
        XCTAssertEqual(stats.txCount, 2)
        XCTAssertEqual(stats.spentCNY, 170, accuracy: 0.01)
        XCTAssertEqual(stats.foreignSpent, 3500, accuracy: 0.01)
        XCTAssertEqual(stats.remainingCNY, 2830, accuracy: 0.01)
        XCTAssertEqual(stats.currencyCode, "JPY")
        XCTAssertGreaterThan(stats.progress, 0)
        XCTAssertGreaterThan(stats.daysElapsed, 0)
        XCTAssertEqual(stats.recent.count, 2)
    }

    // MARK: 年度可视化大片

    func testAnnualStoryEngine() {
        let now = DateKey.date(from: "2026-12-27")
        let txs = [
            tx("a1", 100, "2026-03-05", note: "早饭", category: "food"),
            tx("a2", 200, "2026-12-01", note: "火锅", category: "food"),
            tx("a3", 1000, "2026-12-10", note: "工资", category: "salary", type: .income)
        ]
        let data = makeData(now: now, txs: txs)
        let story = AnnualStoryEngine.make(data: data, year: 2026, now: now)
        XCTAssertEqual(story.year, 2026)
        XCTAssertEqual(story.totalExpense, 300, accuracy: 0.01)
        XCTAssertEqual(story.totalIncome, 1000, accuracy: 0.01)
        XCTAssertEqual(story.txCount, 3)
        XCTAssertEqual(story.monthlyExpense.count, 12)
        XCTAssertEqual(story.monthlyExpense[2], 100, accuracy: 0.01)
        XCTAssertEqual(story.monthlyExpense[11], 200, accuracy: 0.01)
        XCTAssertEqual(story.topCategory?.name, "餐饮")
        XCTAssertFalse(story.badges.isEmpty)
        XCTAssertFalse(AnnualStoryEngine.shareCaption(story).isEmpty)
    }

    // MARK: 本地 AI 3.0

    func testAIFinanceCopilotReview() {
        let now = DateKey.date(from: "2026-12-27")
        let ym = DateKey.currentYM(now: now)
        let txs = [
            tx("ai1", 320, "\(ym)-05", note: "外卖", category: "food"),
            tx("ai2", 180, "\(ym)-12", note: "超市", category: "shopping"),
            tx("ai3", 3000, "\(ym)-10", note: "工资", category: "salary", type: .income)
        ]
        let data = makeData(now: now, txs: txs)
        let review = AIFinanceCopilot.makeReview(data: data, now: now)
        XCTAssertGreaterThanOrEqual(review.score, 0)
        XCTAssertLessThanOrEqual(review.score, 100)
        XCTAssertFalse(review.headline.isEmpty)
        XCTAssertFalse(review.summary.isEmpty)
        XCTAssertEqual(review.monthSpend, 500, accuracy: 0.01)
        XCTAssertEqual(review.monthIncome, 3000, accuracy: 0.01)
        XCTAssertEqual(review.monthBudget, 2000, accuracy: 0.01)
        XCTAssertEqual(review.transactionCount, 3)
        XCTAssertFalse(review.isSample)
        XCTAssertFalse(AIFinanceCopilot.plainText(review).isEmpty)
    }

    // MARK: Apple Watch 2.0 快照

    func testWatchSnapshotMirrorDecodesWithoutNewFields() throws {
        let legacy = """
        {"monthTitle":"12月","monthExpense":1827.89,"monthIncome":2000,"totalBudget":2200,"netWorth":4274.29,"topCategoryName":"餐饮","goalSaved":0,"goalTarget":0,"updatedAt":"2026-12-27T09:00:00Z","isSample":true}
        """
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        let snap = try dec.decode(WatchSnapshot.self, from: Data(legacy.utf8))
        XCTAssertEqual(snap.monthExpense, 1827.89, accuracy: 0.01)
        XCTAssertNil(snap.todayExpense)
        XCTAssertNil(snap.recent7Days)
        XCTAssertNil(snap.travelCurrency)
    }
}