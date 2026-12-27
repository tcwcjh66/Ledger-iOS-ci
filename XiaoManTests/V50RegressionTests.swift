import XCTest
@testable import XiaoManLedger

// MARK: - v5.0 回归：AI 管家 4.0 / 账单导入 3.0 / 债务策略 2.0 / 家庭共享 2.0 / 年度故事 5.0 / 报表导出 / 性能与诊断

@MainActor
final class V50RegressionTests: XCTestCase {

    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000) // 2027-01-15 UTC 附近，测试使用相对日期

    // MARK: Fixtures

    private func makeCategories() -> [LedgerCategory] {
        [
            LedgerCategory(id: "food", name: "餐饮", icon: "🍜", colorHex: "#FF9F0A", type: .expense),
            LedgerCategory(id: "transport", name: "交通", icon: "🚌", colorHex: "#5AB8FF", type: .expense),
            LedgerCategory(id: "shopping", name: "购物", icon: "🛍️", colorHex: "#FF7AB6", type: .expense),
            LedgerCategory(id: "fun", name: "娱乐", icon: "🎮", colorHex: "#B58CFF", type: .expense),
            LedgerCategory(id: "other", name: "其他", icon: "✨", colorHex: "#9AA7BD", type: .expense),
            LedgerCategory(id: "salary", name: "工资", icon: "💰", colorHex: "#56D6B8", type: .income)
        ]
    }

    private func makeData(txs: [Tx], budget: Double = 2000) -> LedgerData {
        let account = LedgerAccount(id: "wx", name: "微信钱包", type: .virtual, icon: "💬", colorHex: "#5AB8FF", initial: 2000, creditLimit: 0)
        return LedgerData(transactions: txs, accounts: [account], categories: makeCategories(), goals: [], recurring: [],
                          settings: LedgerSettings(isSample: false, totalBudget: budget))
    }

    private func tx(_ id: String, _ amount: Double, _ date: String, note: String = "", category: String? = "food",
                    type: TxType = .expense, goalId: String? = nil) -> Tx {
        Tx(id: id, type: type, amount: amount, categoryId: category, accountId: "wx", toAccountId: nil,
           date: date, note: note, goalId: goalId, recurringId: nil, createdAt: fixedNow)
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

    private func key(daysAgo: Int) -> String {
        let d = cal().date(byAdding: .day, value: -daysAgo, to: fixedNow) ?? fixedNow
        return DateKey.key(from: d)
    }

    // MARK: 1. AI 管家 4.0

    func testV50ButlerBudgetAdvice() {
        let txs = [
            tx("i1", 6000, key(monthsAgo: 0, day: 5), note: "工资", category: "salary", type: .income),
            tx("e1", 300, key(monthsAgo: 0, day: 6), note: "午饭", category: "food"),
            tx("e2", 100, key(monthsAgo: 0, day: 7), note: "地铁", category: "transport"),
            tx("e3", 200, key(monthsAgo: 0, day: 8), note: "外套", category: "shopping"),
            tx("e4", 900, key(monthsAgo: 1, day: 10), note: "聚餐", category: "food"),
            tx("e5", 300, key(monthsAgo: 1, day: 12), note: "日用品", category: "shopping")
        ]
        let data = makeData(txs: txs)
        let advice = AIFinanceButlerV5.budgetAdvice(data: data, now: fixedNow)
        XCTAssertEqual(advice.monthlyIncome, 6000, accuracy: 0.01)
        XCTAssertEqual(advice.suggestedTotal, 4800, accuracy: 0.01)
        XCTAssertEqual(advice.needsLimit, 3000, accuracy: 0.01)
        XCTAssertEqual(advice.wantsLimit, 1800, accuracy: 0.01)
        XCTAssertEqual(advice.savingsTarget, 1200, accuracy: 0.01)
        let food = advice.categories.first { $0.categoryId == "food" }
        XCTAssertNotNil(food)
        XCTAssertEqual(food?.averageMonthly ?? 0, 600, accuracy: 0.01)
        XCTAssertEqual(food?.suggested ?? 0, 540, accuracy: 0.01)
        XCTAssertTrue(advice.reason.contains("50/30/20"))
    }

    func testV50ButlerForecastAndSavingsSimulation() {
        var txs: [Tx] = [
            tx("e1", 300, key(monthsAgo: 0, day: 2), note: "午饭", category: "food"),
            tx("e2", 300, key(monthsAgo: 0, day: 9), note: "外卖", category: "food"),
            tx("e3", 900, key(monthsAgo: 1, day: 5), note: "餐饮", category: "food"),
            tx("e4", 300, key(monthsAgo: 1, day: 15), note: "购物", category: "shopping")
        ]
        for i in 0..<10 {
            txs.append(tx("m\(i)", 25, key(daysAgo: i + 1), note: "瑞幸咖啡 生椰拿铁", category: "food"))
        }
        let data = makeData(txs: txs, budget: 2000)
        let f = AIFinanceButlerV5.forecast(data: data, now: fixedNow)
        XCTAssertGreaterThan(f.nextMonthExpense, 800)
        XCTAssertLessThan(f.nextMonthExpense, 2500)
        XCTAssertGreaterThan(f.budgetRisk, 0.4)
        XCTAssertFalse(f.advice.isEmpty)

        let sim = AIFinanceButlerV5.simulateCutting(data: data, keywords: ["奶茶"], dailyOverride: 25, now: fixedNow)
        XCTAssertEqual(sim.monthlySave, 750, accuracy: 0.01)
        XCTAssertEqual(sim.yearlySave, 9125, accuracy: 0.01)
        XCTAssertTrue(sim.message.contains("9,125.00"))

        let real = AIFinanceButlerV5.simulateCutting(data: data, keywords: ["瑞幸咖啡"], now: fixedNow)
        XCTAssertEqual(real.yearlySave, 3041.67, accuracy: 0.05)
    }

    func testV50ButlerHabitLearning() {
        let txs = [
            tx("h1", 18, key(daysAgo: 3), note: "瑞幸咖啡 生椰拿铁", category: "food"),
            tx("h2", 20, key(daysAgo: 5), note: "瑞幸咖啡 美式", category: "food"),
            tx("h3", 19, key(daysAgo: 7), note: "瑞幸咖啡 拿铁", category: "food"),
            tx("h4", 20, key(daysAgo: 9), note: "瑞幸咖啡 拿铁", category: "other"),
            tx("h5", 50, key(daysAgo: 10), note: "电影票", category: "fun")
        ]
        let data = makeData(txs: txs)
        let list = AIFinanceButlerV5.habitSuggestions(data: data)
        let hit = list.first { $0.keyword == "瑞幸咖啡" }
        XCTAssertNotNil(hit, "应识别出瑞幸咖啡习惯，实际：\(list.map { $0.keyword })")
        XCTAssertEqual(hit?.categoryId, "food")
        XCTAssertEqual(hit?.count, 4)
        XCTAssertEqual(hit?.confidence ?? 0, 0.75, accuracy: 0.001)
        XCTAssertFalse(list.contains { $0.keyword == "电影票" }, "只出现一次的备注不应生成习惯")
    }

    func testV50ButlerAnswerIntents() {
        let txs = [
            tx("i1", 5000, key(monthsAgo: 0, day: 1), note: "工资", category: "salary", type: .income),
            tx("e1", 500, key(monthsAgo: 0, day: 2), note: "午饭", category: "food"),
            tx("e2", 80, key(daysAgo: 2), note: "奶茶", category: "food")
        ]
        let data = makeData(txs: txs)
        let forecast = AIFinanceButlerV5.answer(question: "预测一下下个月会花多少", data: data, now: fixedNow)
        XCTAssertTrue(forecast.contains("下月支出"), forecast)
        let budget = AIFinanceButlerV5.answer(question: "帮我生成下个月预算", data: data, now: fixedNow)
        XCTAssertTrue(budget.contains("建议下月总预算"), budget)
        let save = AIFinanceButlerV5.answer(question: "如果每天少喝一杯 25 元奶茶，一年能省多少？", data: data, now: fixedNow)
        XCTAssertTrue(save.contains("9,125.00"), save)
        let habit = AIFinanceButlerV5.answer(question: "我有哪些消费习惯可以自动分类？", data: data, now: fixedNow)
        XCTAssertTrue(habit.contains("瑞幸") || habit.contains("消费习惯") || habit.contains("暂时还没有"), habit)
    }

    // MARK: 2. 自动记账 3.0

    func testV50StatementWeChatCSVParse() {
        let csv = """
        微信支付账单明细,,,,,,,,
        微信昵称：[Ledger],,,,,,,,
        起始时间：[2026-09-01 00:00:00] 终止时间：[2026-12-01 00:00:00],,,,,,,,
        交易时间,交易类型,交易对方,商品,收/支,金额(元),支付方式,当前状态,交易单号,商户单号,备注
        2026-11-28 08:12:00,商户消费,瑞幸咖啡,生椰拿铁,支出,¥19.90,零钱,支付成功,4200001,10001,
        2026-11-27 12:30:00,商户消费,美团外卖,午餐,支出,"¥1,032.50",零钱,支付成功,4200002,10002,
        2026-11-26 09:00:00,转账,妈妈,生活费,收入,¥1500.00,零钱,已收钱,4200004,10004,
        2026-11-25 10:00:00,商户消费,瑞幸咖啡,生椰拿铁,支出,¥19.90,零钱,已全额退款,4200006,10006,
        2026-11-28 08:12:00,商户消费,瑞幸咖啡,生椰拿铁,支出,¥19.90,零钱,支付成功,4200001,10001,
        """
        let result = StatementAutoImportV5.parse(text: csv, categories: makeCategories(), defaultDate: fixedNow)
        XCTAssertEqual(result.formatLabel, "微信支付账单")
        XCTAssertEqual(result.rows.count, 3, "退款与重复行应被跳过")
        XCTAssertEqual(result.skipped, 2)
        XCTAssertEqual(result.totalExpense, 1052.40, accuracy: 0.01)
        XCTAssertEqual(result.totalIncome, 1500, accuracy: 0.01)
        let coffee = result.rows.first { $0.merchant.contains("瑞幸") }
        XCTAssertEqual(coffee?.dateKey, "2026-11-28")
        XCTAssertEqual(coffee?.type, .expense)
        XCTAssertFalse(coffee?.categoryId.isEmpty ?? true)
    }

    func testV50StatementAlipaySubscriptionAndBankTSV() {
        let alipay = """
        交易号,商家订单号,交易创建时间,付款时间,最近修改时间,交易来源地,类型,交易对方,商品名称,金额（元）,收/支,交易状态
        20261124001,1001,2026-11-24 20:00:00,2026-11-24 20:00:05,2026-11-24 20:00:05,支付宝,即时到账交易,爱奇艺,黄金会员,25.00,支出,交易成功
        20261024002,1002,2026-10-24 20:00:00,2026-10-24 20:00:05,2026-10-24 20:00:05,支付宝,即时到账交易,爱奇艺,黄金会员,25.00,支出,交易成功
        20260924003,1003,2026-09-24 20:00:00,2026-09-24 20:00:05,2026-09-24 20:00:05,支付宝,即时到账交易,爱奇艺,黄金会员,25.00,支出,交易成功
        20261123004,1004,2026-11-23 10:00:00,2026-11-23 10:00:05,2026-11-23 10:00:05,支付宝,即时到账交易,余额宝,转入,0.00,不计收支,交易成功
        """
        let r1 = StatementAutoImportV5.parse(text: alipay, categories: makeCategories(), defaultDate: fixedNow)
        XCTAssertEqual(r1.formatLabel, "支付宝账单")
        XCTAssertEqual(r1.rows.count, 3)
        XCTAssertEqual(r1.skipped, 1)
        let subs = StatementAutoImportV5.subscriptionCandidates(rows: r1.rows)
        XCTAssertEqual(subs.count, 1)
        XCTAssertEqual(subs.first?.name, "爱奇艺")
        XCTAssertEqual(subs.first?.count, 3)
        XCTAssertEqual(subs.first?.averageAmount ?? 0, 25, accuracy: 0.01)
        XCTAssertEqual(subs.first?.suggestedDay, 24)

        let bank = """
        交易日期\t摘要\t支出\t收入\t账户余额
        2026-11-20 08:00:00\t超市购物\t128.50\t\t5000.00
        2026-11-21 09:00:00\t工资入账\t\t8000.00\t13000.00
        2026-11-22 10:00:00\t滴滴出行\t32.00\t\t12968.00
        """
        let r2 = StatementAutoImportV5.parse(text: bank, categories: makeCategories(), defaultDate: fixedNow)
        XCTAssertEqual(r2.formatLabel, "银行流水")
        XCTAssertEqual(r2.rows.count, 3)
        XCTAssertEqual(r2.totalExpense, 160.50, accuracy: 0.01)
        XCTAssertEqual(r2.totalIncome, 8000, accuracy: 0.01)
        XCTAssertEqual(r2.rows.first { $0.merchant.contains("工资") }?.type, .income)
    }

    func testV50StatementHeaderlessAndDateNormalize() {
        XCTAssertEqual(StatementAutoImportV5.normalizeDate("2026/11/5 13:22", fallback: fixedNow), "2026-11-05")
        XCTAssertEqual(StatementAutoImportV5.normalizeDate("2026年12月1日", fallback: fixedNow), "2026-12-01")
        XCTAssertEqual(StatementAutoImportV5.normalizeDate("20261125", fallback: fixedNow), "2026-11-25")
        let raw = """
        2026-11-01 早餐 豆浆油条 -12.5
        2026-11-02 地铁通勤 -4.00
        2026-11-03 收到红包 88.00
        """
        let r = StatementAutoImportV5.parse(text: raw, categories: makeCategories(), defaultDate: fixedNow)
        XCTAssertEqual(r.formatLabel, "通用文本（无表头）")
        XCTAssertEqual(r.rows.count, 3)
        XCTAssertEqual(r.totalExpense, 16.5, accuracy: 0.01)

        let drafts = StatementAutoImportV5.makeDrafts(rows: Array(r.rows.prefix(2)), accountId: "wx")
        XCTAssertEqual(drafts.count, 2)
        XCTAssertEqual(drafts[0].accountId, "wx")
        XCTAssertEqual(drafts[0].amount, 12.5, accuracy: 0.01)
    }

    // MARK: 3. 债务策略 2.0

    private func makeDebt(_ id: String, _ name: String, _ amount: Double) -> Debt {
        Debt(id: id, counterparty: name, direction: .borrow, amount: amount, paid: 0, dateKey: "2026-10-01", note: "", createdAt: fixedNow)
    }

    func testV50DebtStrategySnowballVsAvalanche() {
        let debts = [makeDebt("A", "信用卡分期", 3000), makeDebt("B", "朋友借款", 1000), makeDebt("C", "已结清", 500).withPaid(500)]
        let meta: [String: DebtMeta] = [
            "A": DebtMeta(aprPercent: 24, minimumPayment: 150),
            "B": DebtMeta(aprPercent: 3, minimumPayment: 100),
            "C": DebtMeta(aprPercent: 10, minimumPayment: 50)
        ]
        let avalanche = DebtStrategyEngine.plan(debts: debts, meta: meta, monthlyBudget: 800, now: fixedNow, method: .avalanche)
        let snowball = DebtStrategyEngine.plan(debts: debts, meta: meta, monthlyBudget: 800, now: fixedNow, method: .snowball)
        XCTAssertTrue(avalanche.feasible)
        XCTAssertTrue(snowball.feasible)
        XCTAssertEqual(avalanche.totalBalance, 4000, accuracy: 0.01)
        XCTAssertEqual(avalanche.items.first?.id, "A", "雪崩法应先还高息债务")
        XCTAssertEqual(snowball.items.first?.id, "B", "雪球法应先还小额债务")
        XCTAssertLessThan(avalanche.totalInterest, snowball.totalInterest)
        XCTAssertEqual(avalanche.totalPaid, avalanche.totalBalance + avalanche.totalInterest, accuracy: 0.05)
        XCTAssertGreaterThan(avalanche.monthsToDebtFree, 0)
        XCTAssertLessThan(avalanche.monthsToDebtFree, 20)
        XCTAssertTrue(avalanche.items.allSatisfy { $0.id != "C" }, "已结清债务不参与计划")
    }

    func testV50DebtStrategyInfeasibleAndPrepay() {
        let debts = [makeDebt("A", "信用卡", 6000)]
        let meta: [String: DebtMeta] = ["A": DebtMeta(aprPercent: 18, minimumPayment: 300)]
        let bad = DebtStrategyEngine.plan(debts: debts, meta: meta, monthlyBudget: 100, now: fixedNow)
        XCTAssertFalse(bad.feasible)
        XCTAssertTrue(bad.note.contains("小于最低还款"))

        let base = DebtStrategyEngine.plan(debts: debts, meta: meta, monthlyBudget: 600, now: fixedNow)
        let prepay = DebtStrategyEngine.simulatePrepay(debts: debts, meta: meta, monthlyBudget: 600, extra: 2000, now: fixedNow)
        XCTAssertGreaterThan(prepay.interestSaved, 0)
        XCTAssertGreaterThanOrEqual(prepay.monthsSaved, 1)
        XCTAssertLessThan(prepay.after.totalInterest, base.totalInterest)

        XCTAssertEqual(DebtStrategyEngine.aprFromMonthlyFee(1.0), 12.68, accuracy: 0.05)
        XCTAssertEqual(DebtStrategyEngine.plan(debts: [], meta: [:], monthlyBudget: 0, now: fixedNow).totalBalance, 0)
    }

    // MARK: 4. 家庭共享 2.0

    func testV50FamilyPlusSnapshot() {
        var state = FamilyLedgerState()
        state.members = [
            FamilyMember(id: "m1", name: "我", role: .owner, emoji: "👑", colorHex: "#5AB8FF", joinedAt: fixedNow),
            FamilyMember(id: "m2", name: "室友A", role: .adult, emoji: "🙋", colorHex: "#FF9F0A", joinedAt: fixedNow),
            FamilyMember(id: "m3", name: "室友B", role: .viewer, emoji: "👀", colorHex: "#B58CFF", joinedAt: fixedNow)
        ]
        state.settlements = [
            FamilySettlement(id: "s1", fromMemberId: "m2", toMemberId: "m1", amount: 120, date: "2026-11-20", note: "火锅", settled: false),
            FamilySettlement(id: "s2", fromMemberId: "m3", toMemberId: "m1", amount: 80, date: "2026-11-10", note: "电影", settled: true),
            FamilySettlement(id: "s3", fromMemberId: "m1", toMemberId: "m2", amount: 40, date: "2026-11-12", note: "奶茶", settled: true)
        ]
        state.sharedGoalName = "旅行基金"
        state.sharedGoalTarget = 400
        state.sharedMonthlyBudget = 3000
        let s = FamilyPlusEngine.snapshot(state: state)
        XCTAssertEqual(s.memberCount, 3)
        XCTAssertEqual(s.pendingCount, 1)
        XCTAssertEqual(s.pendingAmount, 120, accuracy: 0.01)
        XCTAssertEqual(s.settledCount, 2)
        XCTAssertEqual(s.settledAmount, 120, accuracy: 0.01)
        XCTAssertEqual(s.goalProgress, 0.3, accuracy: 0.001)
        XCTAssertEqual(s.budgetPerMember, 1000, accuracy: 0.01)
        let me = s.contributions.first { $0.memberId == "m1" }
        XCTAssertEqual(me?.fronted ?? 0, 200, accuracy: 0.01)
        XCTAssertEqual(me?.owed ?? 0, 40, accuracy: 0.01)
        XCTAssertEqual(s.contributions.first?.memberId, "m1", "垫付最多的成员排第一")
        XCTAssertEqual(s.permissions.count, 4)
        XCTAssertTrue(s.permissions.first { $0.role == .owner }?.canManageMembers ?? false)
        XCTAssertFalse(s.permissions.first { $0.role == .viewer }?.canEdit ?? true)
        XCTAssertEqual(s.suggestions.first?.amount ?? 0, 120, accuracy: 0.01)
        XCTAssertFalse(s.insights.isEmpty)
    }

    // MARK: 5. 年度故事 5.0

    func testV50AnnualStoryDirector() {
        let txs = [
            tx("a1", 35, "2026-01-15", note: "火锅", category: "food"),
            tx("a2", 12, "2026-02-10", note: "奶茶", category: "food"),
            tx("a3", 260, "2026-03-08", note: "球鞋", category: "shopping"),
            tx("a4", 2800, "2026-06-18", note: "618 买手机", category: "shopping"),
            tx("a5", 5000, "2026-07-01", note: "工资", category: "salary", type: .income),
            tx("t1", 300, "2026-08-01", note: "存钱", category: "other", type: .transfer, goalId: "g1")
        ]
        let story = AnnualStoryEngine.make(data: makeData(txs: txs), year: 2026, netWorthPoints: [])
        let chapters = AnnualStoryDirectorV5.chapters(story: story, nickname: "小陈")
        XCTAssertEqual(chapters.count, 7)
        XCTAssertEqual(chapters.map { $0.index }, Array(1...7))
        XCTAssertTrue(chapters[0].title.contains("2026"))
        XCTAssertTrue(chapters[0].narration.contains("小陈"))
        XCTAssertTrue(chapters.allSatisfy { !$0.narration.isEmpty && !$0.title.isEmpty && !$0.metric.isEmpty })
        XCTAssertTrue(chapters[1].metric.contains("支出"))
        XCTAssertTrue(chapters[3].narration.contains("购物"), chapters[3].narration)

        XCTAssertEqual(AnnualStoryTheme.allCases.count, 5)
        XCTAssertEqual(AnnualStoryTheme.aurora.hexColors.count, 3)
        let share = AnnualStoryDirectorV5.shareText(story: story, nickname: "小陈", theme: .ocean)
        XCTAssertTrue(share.contains("年度账本故事"))
        XCTAssertTrue(share.contains("小陈"))
        XCTAssertTrue(share.contains("CHAPTER") == false)
        XCTAssertNotNil(AnnualStoryDirectorV5.chapter(chapters, at: 0))
        XCTAssertNil(AnnualStoryDirectorV5.chapter(chapters, at: 99))
    }

    // MARK: 6. 报表与导出中心

    func testV50ReportPackAllFormats() {
        let txs = [
            tx("r1", 120.5, "2026-11-03", note: "超市采购", category: "shopping"),
            tx("r2", 45, "2026-11-08", note: "午餐, \"特价\"", category: "food"),
            tx("r3", 3000, "2026-11-01", note: "工资", category: "salary", type: .income),
            tx("r4", 88, "2026-10-20", note: "上月电影", category: "fun")
        ]
        let data = makeData(txs: txs)
        let s = ReportPackService.summary(data: data, kind: .month, ym: "2026-11", year: 2026, now: fixedNow)
        XCTAssertEqual(s.income, 3000, accuracy: 0.01)
        XCTAssertEqual(s.expense, 165.5, accuracy: 0.01)
        XCTAssertEqual(s.net, 2834.5, accuracy: 0.01)
        XCTAssertEqual(s.txCount, 3)
        XCTAssertEqual(s.topCategoryName, "购物")
        XCTAssertEqual(s.categories.first?.amount ?? 0, 120.5, accuracy: 0.01)

        let annual = ReportPackService.summary(data: data, kind: .year, ym: "2026-11", year: 2026, now: fixedNow)
        XCTAssertEqual(annual.txCount, 4)
        XCTAssertEqual(annual.expense, 253.5, accuracy: 0.01)

        let csv = ReportPackService.csv(summary: s)
        XCTAssertTrue(csv.contains("交易明细"))
        XCTAssertTrue(csv.contains("超市采购"))
        XCTAssertTrue(csv.contains("\"午餐, \"\"特价\"\"\""), "CSV 应正确转义引号与逗号")

        let html = ReportPackService.html(summary: s, nickname: "小陈")
        XCTAssertTrue(html.contains("<!DOCTYPE html>"))
        XCTAssertTrue(html.contains("2026 年 11 月财务报表"))
        XCTAssertTrue(html.contains("linear-gradient"))
        XCTAssertTrue(html.contains("<table>"))

        let json = ReportPackService.json(summary: s)
        XCTAssertNotNil(json)
        if let json, let decoded = try? JSONDecoder().decode(ReportPackSummary.self, from: json) {
            XCTAssertEqual(decoded, s)
        } else {
            XCTFail("JSON 应可往返解码")
        }

        let pdf = ReportPackService.pdf(summary: s)
        XCTAssertGreaterThan(pdf.count, 1500)
        XCTAssertEqual(String(data: pdf.prefix(4), encoding: .ascii), "%PDF")
    }

    // MARK: 7. 性能与诊断

    func testV50PerformanceBenchmark10000() {
        let data = LedgerFastAggregate.makeStressData(count: 10_000, now: fixedNow)
        XCTAssertEqual(data.transactions.count, 10_000)
        let agg = LedgerFastAggregate.snapshot(data: data)
        XCTAssertEqual(agg.txCount, 10_000)
        XCTAssertGreaterThan(agg.expense, 0)
        XCTAssertGreaterThan(agg.income, 0)
        XCTAssertEqual(agg.net, Money.round2(agg.income - agg.expense), accuracy: 0.02)
        XCTAssertFalse(agg.categoryTotals.isEmpty)
        XCTAssertLessThanOrEqual(agg.activeDays, 365)
        let bench = LedgerFastAggregate.benchmark(data: data, label: "测试", budgetMs: 800)
        XCTAssertTrue(bench.passed, "1 万笔单遍聚合应小于 800ms，实际 \(bench.elapsedMs)ms")
        XCTAssertEqual(bench.txCount, 10_000)
    }

    func testV50DiagnosticsLog() {
        DiagnosticsV5.clear()
        XCTAssertTrue(DiagnosticsV5.events().isEmpty)
        DiagnosticsV5.record(category: "selfcheck", message: "第一条自检", now: fixedNow)
        DiagnosticsV5.record(category: "bench", message: "第二条压测", now: fixedNow.addingTimeInterval(5))
        let list = DiagnosticsV5.events()
        XCTAssertEqual(list.count, 2)
        XCTAssertEqual(list.first?.message, "第二条压测", "最新记录应排在最前")
        XCTAssertEqual(list.last?.category, "selfcheck")
        let text = DiagnosticsV5.exportText()
        XCTAssertTrue(text.contains("Ledger 诊断日志（2 条）"))
        XCTAssertTrue(text.contains("第一条自检"))
        DiagnosticsV5.clear()
        XCTAssertTrue(DiagnosticsV5.events().isEmpty)
    }
}

// MARK: - 测试辅助

private extension Debt {
    func withPaid(_ amount: Double) -> Debt {
        var d = self
        d.paid = amount
        return d
    }
}