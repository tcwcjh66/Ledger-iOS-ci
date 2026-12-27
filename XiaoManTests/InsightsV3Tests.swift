import XCTest
@testable import XiaoManLedger

// MARK: - v3.0 新增能力单测：账单导入 / OCR 文本解析 / 预测 / 年度账单 / 加密备份 / 设置兼容

@MainActor
final class InsightsV3Tests: XCTestCase {

    private func fixedNow() -> Date {
        var comps = DateComponents()
        comps.year = 2026; comps.month = 12; comps.day = 27; comps.hour = 10; comps.minute = 30
        return DateKey.calendar.date(from: comps) ?? Date()
    }

    // MARK: 微信账单 CSV

    func testParseWeChatStatement() throws {
        let csv = """
        微信支付账单明细,,,,,,,,
        微信昵称：[Ledger 用户],,,,,,,,
        起始时间：[2026-12-01 00:00:00] 终止时间：[2026-12-27 23:59:59],,,,,,,,
        ,,,,,,,,
        交易时间,交易类型,交易对方,商品,收/支,金额(元),支付方式,当前状态,交易单号,商户单号,备注
        2026-12-01 08:12:33,商户消费,瑞幸咖啡,生椰拿铁,支出,¥9.90,零钱,支付成功,420001,1001,/
        2026-12-02 12:30:00,商户消费,美团平台商户,午饭,支出,25.00,零钱通,支付成功,420002,1002,/
        2026-12-03 09:00:00,微信红包,张三,/,收入,¥50.00,零钱,已存入零钱,420003,1003,/
        2026-12-04 10:00:00,零钱提现,零钱,/,/,¥100.00,零钱,提现已到账,420004,1004,/
        2026-12-05 11:00:00,商户消费,某商城,运动鞋,支出,¥199.00,招商银行信用卡,已全额退款,420005,1005,/
        2026-12-06 18:20:00,商户消费,滴滴出行,打车,支出,¥18.50,零钱,支付成功,420006,1006,/
        """
        let parsed = try StatementParser.parse(csv)
        XCTAssertEqual(parsed.source, .wechat)
        XCTAssertEqual(parsed.records.count, 4, "退款、不计收支的行应被跳过")
        XCTAssertEqual(parsed.records[0].dateKey, "2026-12-01")
        XCTAssertEqual(parsed.records[0].amount, 9.90, accuracy: 0.0001)
        XCTAssertEqual(parsed.records[0].type, .expense)
        XCTAssertEqual(parsed.records[1].payMethod, "零钱通")
        XCTAssertEqual(parsed.records[1].counterparty, "美团平台商户")
        XCTAssertEqual(parsed.records[2].type, .income)
        XCTAssertEqual(parsed.records[2].amount, 50.0, accuracy: 0.0001)
        XCTAssertEqual(parsed.records[2].note, "微信红包", "商品为 / 时应用交易类型兜底")
        XCTAssertEqual(parsed.records[3].amount, 18.50, accuracy: 0.0001)
    }

    func testParseWeChatQuotedFieldsAndBOM() throws {
        let csv = "\u{FEFF}微信支付账单明细\n交易时间,交易类型,交易对方,商品,收/支,金额(元),支付方式,当前状态\n\"2026-12-07 09:00:00\",商户消费,\"餐厅, 二楼\",套餐,支出,\"¥1,234.50\",零钱,支付成功\n"
        let parsed = try StatementParser.parse(csv)
        XCTAssertEqual(parsed.records.count, 1)
        XCTAssertEqual(parsed.records[0].amount, 1234.50, accuracy: 0.0001)
        XCTAssertEqual(parsed.records[0].counterparty, "餐厅, 二楼")
    }

    // MARK: 支付宝账单 CSV

    func testParseAlipayStatement() throws {
        let csv = """
        支付宝交易记录明细查询
        账号:[xxx] 起始日期:[2026-12-01 00:00:00] 终止日期:[2026-12-27 23:59:59]
        交易号\t商家订单号\t交易创建时间\t付款时间\t最近修改时间\t交易来源地\t类型\t交易对方\t商品名称\t金额（元）\t收/支\t交易状态\t服务费（元）\t成功退款（元）\t备注\t资金状态
        20261201001\tM001\t2026-12-01 07:45:10\t\t\t支付宝网站\t即时到账付款\t学校食堂\t早餐\t6.00\t支出\t交易成功\t0.00\t0.00\t/\t已支出
        20261202002\tM002\t2026-12-02 20:00:00\t\t\t支付宝网站\t即时到账付款\t淘宝某店\t衣服\t128.00\t支出\t交易关闭\t0.00\t0.00\t/\t等待付款
        20261203003\tM003\t2026-12-03 10:10:10\t\t\t支付宝网站\t即时到账收款\t李四\t生活费\t1500.00\t收入\t交易成功\t0.00\t0.00\t/\t已收入
        """
        let parsed = try StatementParser.parse(csv)
        XCTAssertEqual(parsed.source, .alipay)
        XCTAssertEqual(parsed.records.count, 2, "交易关闭的行应被跳过")
        XCTAssertEqual(parsed.records[0].amount, 6.0, accuracy: 0.0001)
        XCTAssertEqual(parsed.records[0].counterparty, "学校食堂")
        XCTAssertEqual(parsed.records[1].type, .income)
        XCTAssertEqual(parsed.records[1].amount, 1500.0, accuracy: 0.0001)
    }

    func testUnrecognizedStatementThrows() {
        XCTAssertThrowsError(try StatementParser.parse("随便一段文字，不是账单"))
    }

    // MARK: 导入草稿映射与去重

    func testDraftMappingAndDedupe() throws {
        let now = fixedNow()
        let data = Defaults.sampleState(now: now)
        let wechat = """
        微信支付账单明细
        交易时间,交易类型,交易对方,商品,收/支,金额(元),支付方式,当前状态,交易单号,商户单号,备注
        2026-12-01 08:12:33,商户消费,瑞幸咖啡,生椰拿铁,支出,¥9.90,零钱,支付成功,420001,1001,/
        2026-12-02 12:30:00,商户消费,美团平台商户,午饭,支出,25.00,零钱通,支付成功,420002,1002,/
        2026-12-03 09:00:00,微信红包,张三,/,收入,¥50.00,零钱,已存入零钱,420003,1003,/
        """
        let parsed = try StatementParser.parse(wechat)
        let drafts = StatementImporter.drafts(for: parsed.records, data: data)
        XCTAssertEqual(drafts.count, 3)
        XCTAssertEqual(drafts[0].categoryId, "food")
        XCTAssertEqual(drafts[0].accountId, "wx")
        XCTAssertEqual(drafts[1].categoryId, "food")
        XCTAssertEqual(drafts[1].accountId, "wx")
        XCTAssertEqual(drafts[2].type, .income)
        XCTAssertEqual(drafts[2].categoryId, "redpacket")

        // 把已导入的流水放回账本，再导一次同一批应全部去重
        var after = data
        for d in drafts {
            after.transactions.append(Tx(
                id: "t" + UUID().uuidString, type: d.type, amount: d.amount,
                categoryId: d.categoryId, accountId: d.accountId, toAccountId: nil,
                date: DateKey.key(from: d.date), note: d.note.trimmingCharacters(in: .whitespacesAndNewlines),
                goalId: nil, recurringId: nil, createdAt: now
            ))
        }
        XCTAssertTrue(StatementImporter.forImport(records: parsed.records, data: after).isEmpty)
    }

    // MARK: 截图 OCR 文本解析

    func testReceiptTextParser() {
        let lines = ["瑞幸咖啡（体育西路店）", "生椰拿铁 x1  ¥9.90", "合计 ¥9.90", "实付金额：¥9.90", "2026-12-27 08:30"]
        let recs = ReceiptTextParser.parse(lines: lines, dateKey: "2026-12-27")
        XCTAssertEqual(recs.count, 1)
        XCTAssertEqual(recs[0].amount, 9.9, accuracy: 0.0001)
        XCTAssertTrue(recs[0].counterparty.contains("瑞幸"))

        let none = ReceiptTextParser.parse(lines: ["这里没有任何金额"], dateKey: "2026-12-27")
        XCTAssertTrue(none.isEmpty)
    }

    // MARK: 支出预测

    func testForecast() {
        let now = fixedNow()
        let data = Defaults.sampleState(now: now)
        let decExpense = LedgerMath.monthStats("2026-12", txs: data.transactions).expense
        let f = LedgerMath.forecast(ym: "2026-12", txs: data.transactions, now: now)
        XCTAssertTrue(f.isProjected)
        XCTAssertEqual(f.elapsedDays, 27)
        XCTAssertEqual(f.totalDays, 31)
        let expected = Money.round2(decExpense / 27.0 * 31.0)
        XCTAssertEqual(f.projectedExpense, expected, accuracy: 0.05)

        // 历史月份：预测值 = 实际值，不标注预测
        let novExpense = LedgerMath.monthStats("2026-11", txs: data.transactions).expense
        let past = LedgerMath.forecast(ym: "2026-11", txs: data.transactions, now: now)
        XCTAssertFalse(past.isProjected)
        XCTAssertEqual(past.projectedExpense, novExpense, accuracy: 0.0001)

        // 未来月份为 0
        let future = LedgerMath.forecast(ym: "2027-01", txs: data.transactions, now: now)
        XCTAssertFalse(future.isProjected)
        XCTAssertEqual(future.projectedExpense, 0)

        let insight = LedgerMath.forecastInsight(ym: "2026-12", data: data, now: now)
        XCTAssertTrue(insight.text.contains("预计本月支出"))
    }

    // MARK: 年度账单

    func testYearStats() {
        let now = fixedNow()
        let data = Defaults.sampleState(now: now)
        let ys = LedgerMath.yearStats(year: 2026, data: data)
        XCTAssertEqual(ys.monthly.count, 12)
        XCTAssertEqual(ys.monthly[11].ym, "2026-12")
        XCTAssertEqual(ys.monthly[11].expense, LedgerMath.monthStats("2026-12", txs: data.transactions).expense, accuracy: 0.0001)
        XCTAssertGreaterThan(ys.count, 500)
        XCTAssertNotNil(ys.topCategory)
        XCTAssertNotNil(ys.maxSingle)
        XCTAssertEqual(ys.expense, Money.round2(ys.slices.reduce(0) { $0 + $1.amount }), accuracy: 0.02)
        XCTAssertEqual(LedgerMath.availableYears(data: data), [2026])

        let empty = LedgerMath.yearStats(year: 2030, data: data)
        XCTAssertEqual(empty.expense, 0)
        XCTAssertTrue(empty.slices.isEmpty)
        XCTAssertNil(empty.maxSingle)
    }

    // MARK: 设置字段向后兼容

    func testLedgerSettingsLegacyDecodeAndRoundtrip() throws {
        let legacy = "{\"nickname\":\"老用户\",\"isSample\":false,\"lastAccountId\":\"bank\",\"recurringSinceYM\":\"2026-12\",\"totalBudget\":1800,\"createdAt\":\"2026-12-01T00:00:00Z\"}"
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        let st = try dec.decode(LedgerSettings.self, from: Data(legacy.utf8))
        XCTAssertEqual(st.nickname, "老用户")
        XCTAssertFalse(st.faceIDLock)
        XCTAssertFalse(st.reminderEnabled)
        XCTAssertEqual(st.reminderHour, 20)
        XCTAssertFalse(st.liveActivityEnabled)
        XCTAssertEqual(st.lastBudgetAlertYM, "")

        var st2 = st
        st2.faceIDLock = true
        st2.reminderEnabled = true
        st2.reminderHour = 8
        st2.liveActivityEnabled = true
        st2.lastBudgetAlertYM = "2026-12"
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        let back = try dec.decode(LedgerSettings.self, from: try enc.encode(st2))
        XCTAssertEqual(back, st2)
    }

    // MARK: 加密备份

    #if canImport(CryptoKit)
    func testEncryptedBackupRoundtrip() throws {
        let plain = Data("{\"hello\":\"ledger\"}".utf8)
        let sealed = try BackupCrypto.encrypt(plain, password: "123456")
        XCTAssertTrue(BackupCrypto.isEncrypted(sealed))
        XCTAssertNotEqual(sealed, plain)
        XCTAssertEqual(try BackupCrypto.decrypt(sealed, password: "123456"), plain)
        XCTAssertThrowsError(try BackupCrypto.decrypt(sealed, password: "wrong-password"))
        XCTAssertFalse(BackupCrypto.isEncrypted(plain))
    }
    #endif

    // MARK: 小组件记一笔桥

    func testQuickAddBridge() {
        QuickAddBridge.request(amount: 15)
        XCTAssertEqual(QuickAddBridge.consumeAmountText(), "15")
        XCTAssertNil(QuickAddBridge.consumeAmountText(), "取走一次后应清空")

        QuickAddBridge.request(amount: 12.5)
        XCTAssertEqual(QuickAddBridge.consumeAmountText(), "12.5")

        QuickAddBridge.request(amount: nil)
        XCTAssertEqual(QuickAddBridge.consumeAmountText(), "", "只要求打开面板，不带金额")
        XCTAssertNil(QuickAddBridge.consumeAmountText())
    }
}