import XCTest
@testable import XiaoManLedger

// MARK: - v8.0 七大工程回归测试
// 复式与多币种 / 全渠道流水线 / 本地 AI 财务总监 / 同步 4.0 / 长期规划仿真 / 系统融合 / 工程现代化

final class V80RegressionTests: XCTestCase {

    private func day(_ y: Int, _ m: Int, _ d: Int, hour: Int = 12) -> Date {
        var comps = DateComponents()
        comps.year = y; comps.month = m; comps.day = d; comps.hour = hour; comps.minute = 0; comps.second = 0
        return DateKey.calendar.date(from: comps) ?? Date(timeIntervalSince1970: 1_800_000_000)
    }

    private func makeData(txs: [Tx] = [], budget: Double = 2000) -> LedgerData {
        let accounts = [
            LedgerAccount(id: "cash", name: "现金", type: .cash, icon: "💵", colorHex: "#5AB8FF", initial: 1000, creditLimit: 0),
            LedgerAccount(id: "wx", name: "微信钱包", type: .virtual, icon: "💬", colorHex: "#5AB8FF", initial: 2000, creditLimit: 0),
            LedgerAccount(id: "credit", name: "信用卡", type: .credit, icon: "💳", colorHex: "#FF9F0A", initial: 0, creditLimit: 20000)
        ]
        let cats = [
            LedgerCategory(id: "food", name: "餐饮", icon: "🍜", colorHex: "#FF9F0A", type: .expense, budget: 800),
            LedgerCategory(id: "transport", name: "交通", icon: "🚌", colorHex: "#5AB8FF", type: .expense, budget: 200),
            LedgerCategory(id: "shopping", name: "购物", icon: "🛍️", colorHex: "#AF52DE", type: .expense),
            LedgerCategory(id: "salary", name: "工资", icon: "💰", colorHex: "#56D6B8", type: .income)
        ]
        return LedgerData(transactions: txs, accounts: accounts, categories: cats, goals: [], recurring: [],
                          settings: LedgerSettings(isSample: false, lastAccountId: "wx", totalBudget: budget))
    }

    private func tx(_ id: String, _ amount: Double, _ date: String, type: TxType = .expense,
                    cat: String? = "food", account: String = "wx", to: String? = nil,
                    note: String = "", currency: String? = nil, original: Double? = nil,
                    createdAt: Date = Date(timeIntervalSince1970: 1_800_000_000)) -> Tx {
        Tx(id: id, type: type, amount: amount, categoryId: cat, accountId: account, toAccountId: to, date: date,
           note: note, goalId: nil, recurringId: nil, createdAt: createdAt, currency: currency, originalAmount: original)
    }

    // MARK: 1 复式内核与多币种

    func testV8DoubleEntryJournalAlwaysBalanced() {
        let data = makeData(txs: [
            tx("t1", 100, "2027-01-05", account: "cash", note: "午饭"),
            tx("t2", 50, "2027-01-06", cat: "transport", account: "credit", note: "打车"),
            tx("t3", 500, "2027-01-07", type: .income, cat: "salary", account: "cash", note: "工资"),
            tx("t4", 200, "2027-01-08", type: .transfer, cat: nil, account: "cash", to: "credit", note: "还信用卡"),
            tx("t5", 50, "2027-01-09", type: .transfer, cat: nil, account: "cash", to: Vault.id, note: "存钱")
        ])
        let report = DoubleEntryV8.report(data: data)
        XCTAssertTrue(report.isBalanced)
        XCTAssertEqual(report.totalDebit, report.totalCredit, accuracy: 0.01)
        XCTAssertEqual(report.accountingEquationGap, 0, accuracy: 0.01)
        XCTAssertEqual(report.entryCount, 7) // 2 个非零期初 + 5 笔流水
        XCTAssertGreaterThan(report.totalAssets, 0)
        XCTAssertTrue(report.entries.allSatisfy { $0.isBalanced })
    }

    func testV8DoubleEntryCreditCardExpenseCreatesLiability() {
        let data = makeData(txs: [tx("c1", 120, "2027-01-03", account: "credit")])
        let report = DoubleEntryV8.report(data: data)
        let liability = report.trialBalance.first { $0.accountCode == "2001-credit" }
        XCTAssertNotNil(liability)
        XCTAssertEqual(liability?.normalBalance ?? 0, 120, accuracy: 0.01)
        XCTAssertEqual(report.accountingEquationGap, 0, accuracy: 0.01)
    }

    func testV8AccountingReconciliationMatchAndGap() {
        let data = makeData(txs: [tx("t1", 100, "2027-01-05", account: "cash")])
        let acc = data.accounts.first { $0.id == "cash" }!
        let matched = AccountReconciliationV8.reconcile(account: acc, statementBalance: 900, data: data)
        XCTAssertTrue(matched.isMatched)
        XCTAssertEqual(matched.difference, 0, accuracy: 0.01)
        let gap = AccountReconciliationV8.reconcile(account: acc, statementBalance: 880, data: data)
        XCTAssertFalse(gap.isMatched)
        XCTAssertEqual(gap.difference, -20, accuracy: 0.01)
    }

    func testV8MultiCurrencyExposureAndRevaluation() {
        let data = makeData(txs: [
            tx("usd1", 720, "2027-01-05", type: .income, cat: "salary", currency: "USD", original: 100),
            tx("usd2", 360, "2027-01-06", type: .expense, account: "cash", currency: "USD", original: 50)
        ])
        let report = MultiCurrencyV8.report(data: data, rates: ["USD": 7.3])
        XCTAssertEqual(report.foreignTxCount, 2)
        let usd = report.positions.first { $0.currency == "USD" }
        XCTAssertNotNil(usd)
        XCTAssertEqual(usd?.originalNet ?? 0, 50, accuracy: 0.01)
        XCTAssertEqual(usd?.convertedNet ?? 0, 360, accuracy: 0.01)
        XCTAssertEqual(usd?.weightedRate ?? 0, 7.2, accuracy: 0.0001)
        XCTAssertEqual(report.totalRevaluationDifference, 5, accuracy: 0.01)
    }

    func testV8PeriodCloseBookPersists() {
        let defaults = UserDefaults(suiteName: "V8Period-\(UUID().uuidString)")!
        let data = makeData(txs: [
            tx("i1", 1000, "2027-02-01", type: .income, cat: "salary"),
            tx("e1", 300, "2027-02-02", type: .expense)
        ])
        let item = PeriodCloseBookV8.close(ym: "2027-02", data: data, now: day(2027, 3, 1), defaults: defaults)
        XCTAssertEqual(item.income, 1000, accuracy: 0.01)
        XCTAssertEqual(item.expense, 300, accuracy: 0.01)
        XCTAssertEqual(item.netProfit, 700, accuracy: 0.01)
        XCTAssertTrue(PeriodCloseBookV8.isClosed("2027-02", defaults: defaults))
        XCTAssertFalse(PeriodCloseBookV8.isClosed("2027-03", defaults: defaults))
    }

    func testV8AuditTrailIncludesDeletedEvents() {
        let data = makeData(txs: [tx("t1", 20, "2027-01-05", note: "咖啡")])
        let events = LedgerAuditLogV8.events(data: data, deletedAt: ["gone": day(2027, 1, 6)])
        XCTAssertEqual(events.count, 2)
        XCTAssertTrue(events.contains { $0.deleted && $0.memo == "gone" })
        XCTAssertTrue(LedgerAuditLogV8.summary(events: events).contains("删除 1"))
    }

    func testV8MigrationInspectHealthyAndInvalid() {
        let data = makeData(txs: [tx("t1", 20, "2027-01-05")])
        let raw = try! JSONEncoder().encode(data)
        let report = LedgerMigrationV8.inspect(raw: raw)
        XCTAssertTrue(report.decoded)
        XCTAssertTrue(report.isHealthy)
        XCTAssertEqual(report.transactionCount, 1)
        let bad = LedgerMigrationV8.inspect(raw: Data("not-json".utf8))
        XCTAssertFalse(bad.decoded)
        XCTAssertFalse(bad.isHealthy)
    }

    // MARK: 2 全渠道流水线

    func testV8PipelinePaymentTextParsesAndNormalizes() {
        let data = makeData()
        let text = "微信支付\n付款金额 ¥32.50\n商户: 瑞幸咖啡\n支付时间: 2027-01-05 09:30"
        let outcome = IngestPipelineV8.ingest(IngestInputV8(channel: .clipboard, text: text, defaultAccountId: "wx"),
                                              existing: [], categories: data.categories, accounts: data.accounts, templates: [])
        XCTAssertEqual(outcome.parserLabel, "支付凭证")
        XCTAssertEqual(outcome.drafts.count, 1)
        XCTAssertEqual(outcome.drafts.first?.amount ?? 0, 32.5, accuracy: 0.01)
        XCTAssertFalse(outcome.drafts.first?.note.isEmpty ?? true)
    }

    func testV8PipelineDeduplicatesExistingAndBatch() {
        let data = makeData(txs: [tx("old", 32.5, "2027-01-05", note: "瑞幸咖啡")])
        let text = "微信支付\n付款金额 ¥32.50\n商户: 瑞幸咖啡\n支付时间: 2027-01-05 09:30"
        let outcome = IngestPipelineV8.ingest(IngestInputV8(channel: .clipboard, text: text, defaultAccountId: "wx"),
                                              existing: data.transactions, categories: data.categories,
                                              accounts: data.accounts, templates: [])
        XCTAssertTrue(outcome.drafts.isEmpty)
        XCTAssertGreaterThanOrEqual(outcome.duplicates + outcome.skipped, 1)
    }

    func testV8PipelineTemplateOverridesCategoryAccountAndAlias() {
        let data = makeData()
        let tpl = MerchantTemplateV8(keyword: "瑞幸", categoryId: "transport", accountId: "cash", merchantAlias: "瑞幸大师咖啡")
        let text = "微信支付\n付款金额 ¥18.00\n商户: 瑞幸咖啡\n支付时间: 2027-01-06 08:30"
        let outcome = IngestPipelineV8.ingest(IngestInputV8(channel: .notification, text: text, defaultAccountId: "wx"),
                                              existing: [], categories: data.categories, accounts: data.accounts, templates: [tpl])
        XCTAssertEqual(outcome.templateMatches, 1)
        XCTAssertEqual(outcome.drafts.first?.categoryId, "transport")
        XCTAssertEqual(outcome.drafts.first?.accountId, "cash")
        XCTAssertEqual(outcome.drafts.first?.note, "瑞幸大师咖啡")
    }

    func testV8PipelineEmptyInputIsFriendly() {
        let data = makeData()
        let outcome = IngestPipelineV8.ingest(IngestInputV8(channel: .clipboard, text: " "),
                                              existing: [], categories: data.categories, accounts: data.accounts, templates: [])
        XCTAssertTrue(outcome.drafts.isEmpty)
        XCTAssertFalse(outcome.warnings.isEmpty)
        XCTAssertEqual(outcome.parserLabel, "空输入")
    }

    func testV8MerchantAliasNormalizesSuffixAndNoise() {
        XCTAssertEqual(MerchantAliasV8.normalize("微信支付·瑞幸咖啡消费"), "瑞幸咖啡")
        XCTAssertTrue(MerchantAliasV8.normalize("美团外卖付款成功").contains("美团外卖"))
    }

    // MARK: 3 本地 AI 财务总监

    func testV8LocalDirectorBudgetIntentHasEvidence() {
        let data = makeData(txs: [
            tx("t1", 900, "2027-01-05", note: "大餐"),
            tx("t2", 100, "2027-01-06", cat: "transport", note: "地铁")
        ])
        let answer = LocalDirectorEngineV8.analyze(question: "本月预算还剩多少？", data: data, now: day(2027, 1, 15))
        XCTAssertEqual(answer.engine, .localRules)
        XCTAssertTrue(answer.answer.contains("预算"))
        XCTAssertTrue(answer.answer.contains("还剩"))
        XCTAssertFalse(answer.evidence.isEmpty)
        XCTAssertGreaterThan(answer.confidence, 0.7)
    }

    func testV8LocalDirectorTopCategoryAndPlanning() {
        let data = makeData(txs: [
            tx("t1", 400, "2027-01-05", note: "火锅"),
            tx("t2", 50, "2027-01-06", cat: "transport", note: "地铁"),
            tx("t3", 8000, "2027-01-01", type: .income, cat: "salary", note: "工资")
        ])
        let top = LocalDirectorEngineV8.analyze(question: "本月最大分类是什么？", data: data, now: day(2027, 1, 20))
        XCTAssertTrue(top.answer.contains("餐饮"))
        let plan = LocalDirectorEngineV8.analyze(question: "帮我做长期规划", data: data, now: day(2027, 1, 20))
        XCTAssertTrue(plan.answer.contains("FIRE"))
        let context = LocalDirectorEngineV8.contextSummary(for: "预算", data: data, now: day(2027, 1, 20))
        XCTAssertTrue(context.contains("净资产"))
        XCTAssertTrue(context.contains("本月支出"))
    }

    func testV8DirectorAsyncFallbackReturnsAnswer() async {
        let data = makeData(txs: [tx("t1", 100, "2027-01-05", note: "午饭")])
        let answer = await AIFinanceDirectorV8.ask(question: "本月钱花在哪了？", data: data, now: day(2027, 1, 20))
        XCTAssertFalse(answer.answer.isEmpty)
        XCTAssertFalse(answer.evidence.isEmpty)
        XCTAssertFalse(AIFinanceDirectorV8.shareText(answer).isEmpty)
        _ = AIFinanceDirectorV8.availability().title
    }

    // MARK: 4 同步 4.0

    func testV8VectorClockMergeDominanceAndConcurrency() {
        var a = VectorClockV8()
        _ = a.increment("A")
        var b = VectorClockV8()
        _ = b.increment("B")
        XCTAssertTrue(a.concurrent(with: b))
        let merged = VectorClockV8.merge(a, b)
        XCTAssertTrue(merged.dominates(a))
        XCTAssertTrue(merged.dominates(b))
        var c = a
        _ = c.increment("A")
        XCTAssertTrue(c.dominates(a))
    }

    func testV8DeltaSyncExportApplyIdempotent() {
        let data = makeData(txs: [tx("t1", 25, "2027-01-05", note: "早餐")])
        let stateA = SyncStateV4(deviceId: "device-A")
        let exported = DeltaSyncV8.exportDelta(data: data, state: stateA, now: day(2027, 1, 10))
        XCTAssertFalse(exported.envelope.operations.isEmpty)
        XCTAssertEqual(exported.envelope.schemaVersion, 4)
        let empty = LedgerData(schemaVersion: 3)
        let stateB = SyncStateV4(deviceId: "device-B")
        let first = DeltaSyncV8.apply(exported.envelope, to: empty, state: stateB, localDeviceId: "device-B", now: day(2027, 1, 10))
        XCTAssertEqual(first.data.transactions.count, 1)
        XCTAssertGreaterThan(first.report.applied, 0)
        let second = DeltaSyncV8.apply(exported.envelope, to: first.data, state: first.state, localDeviceId: "device-B", now: day(2027, 1, 10))
        XCTAssertEqual(second.data.transactions.count, 1)
        XCTAssertGreaterThan(second.report.duplicates, 0)
    }

    func testV8DeltaSyncDeleteTombstonePropagates() {
        let data = makeData(txs: [tx("t1", 25, "2027-01-05", note: "早餐")])
        let now = day(2027, 1, 10)
        let first = DeltaSyncV8.exportDelta(data: data, state: SyncStateV4(deviceId: "A"), now: now)
        var stateA = first.state
        let target = DeltaSyncV8.apply(first.envelope, to: LedgerData(), state: SyncStateV4(deviceId: "B"),
                                       localDeviceId: "B", now: now)
        XCTAssertEqual(target.data.transactions.count, 1)
        var changed = data
        changed.transactions.removeAll { $0.id == "t1" }
        stateA.tombstones["transaction|t1"] = now
        let second = DeltaSyncV8.exportDelta(data: changed, state: stateA, now: now)
        XCTAssertTrue(second.envelope.operations.contains { $0.entity == .transaction && $0.entityId == "t1" && $0.kind == .delete })
        let afterDelete = DeltaSyncV8.apply(second.envelope, to: target.data, state: target.state,
                                            localDeviceId: "B", now: now)
        XCTAssertTrue(afterDelete.data.transactions.isEmpty)
        XCTAssertEqual(afterDelete.report.tombstonesApplied, 1)
    }

    func testV8DeltaSyncConflictKeepsLocalNewer() {
        let localTx = tx("t1", 25, "2027-01-05", note: "本机较新", createdAt: day(2027, 1, 10))
        let data = makeData(txs: [localTx])
        let remoteTx = tx("t1", 25, "2027-01-05", note: "远端较旧", createdAt: day(2027, 1, 5))
        let payload = SyncEntitySnapshotV4.encode(remoteTx)
        let op = SyncOperationV8(entity: .transaction, entityId: "t1", kind: .upsert,
                                 updatedAt: day(2027, 1, 5), deviceId: "remote", lamport: 1,
                                 vector: VectorClockV8(counters: ["remote": 1]), payload: payload)
        let envelope = SyncDeltaEnvelopeV8(deviceId: "remote", sentAt: day(2027, 1, 6), operations: [op])
        let result = DeltaSyncV8.apply(envelope, to: data, state: SyncStateV4(deviceId: "local"),
                                       localDeviceId: "local", now: day(2027, 1, 11))
        XCTAssertEqual(result.data.transactions.first?.note, "本机较新")
        XCTAssertEqual(result.report.conflicts, 1)
    }

    func testV8SyncSchedulerAndEnvelopeRoundTrip() {
        let now = day(2027, 1, 10)
        XCTAssertTrue(SyncSchedulerV4.shouldRun(lastSync: nil, now: now))
        XCTAssertFalse(SyncSchedulerV4.shouldRun(lastSync: now.addingTimeInterval(-60), now: now))
        XCTAssertEqual(SyncSchedulerV4.nextSyncDate(lastSync: now, now: now).timeIntervalSince1970,
                       now.addingTimeInterval(SyncSchedulerV4.interval).timeIntervalSince1970, accuracy: 0.1)
        let env = SyncDeltaEnvelopeV8(deviceId: "A", sentAt: now, operations: [])
        let text = DeltaSyncV8.encodeEnvelope(env)
        XCTAssertNotNil(DeltaSyncV8.decodeEnvelope(text))
        XCTAssertNil(DeltaSyncV8.decodeEnvelope("not-json"))
    }

    // MARK: 5 长期规划与仿真

    private func planningInput() -> PlanningInputV8 {
        PlanningInputV8(liquidAssets: 100_000, liabilities: 0, monthlyIncome: 10_000, monthlyExpense: 6_000,
                        monthlyDebtPayment: 0, currentAge: 28, retirementAge: 60, existingInsurance: 100_000,
                        dependents: 0, expectedReturn: 0.06, inflation: 0.025, salaryGrowth: 0.03,
                        debtAnnualRate: 0.12, safeWithdrawalRate: 0.04)
    }

    func testV8SimulationBaselineAndScenarioComparison() {
        let input = planningInput()
        let base = SimulationEngineV8.simulate(input: input, scenario: .baseline, months: 60, startYear: 2027)
        XCTAssertEqual(base.projections.count, 6)
        XCTAssertGreaterThan(base.finalNetWorth, input.liquidAssets)
        XCTAssertEqual(base.fireNumber, 1_800_000, accuracy: 0.01)
        let raise = SimulationEngineV8.simulate(input: input, scenario: .raise20, months: 60, startYear: 2027)
        let expenseUp = SimulationEngineV8.simulate(input: input, scenario: .expenseUp15, months: 60, startYear: 2027)
        let gap = SimulationEngineV8.simulate(input: input, scenario: .jobGap3, months: 60, startYear: 2027)
        let house = SimulationEngineV8.simulate(input: input, scenario: .houseDown, months: 60, startYear: 2027)
        XCTAssertGreaterThan(raise.finalNetWorth, base.finalNetWorth)
        XCTAssertLessThan(expenseUp.finalNetWorth, base.finalNetWorth)
        XCTAssertLessThan(gap.finalNetWorth, base.finalNetWorth)
        XCTAssertLessThan(house.finalNetWorth, base.finalNetWorth)
    }

    func testV8SimulationFIREAchievement() {
        let input = PlanningInputV8(liquidAssets: 1_600_000, liabilities: 0, monthlyIncome: 8_000,
                                    monthlyExpense: 5_000, monthlyDebtPayment: 0, currentAge: 30,
                                    retirementAge: 60, existingInsurance: 0, dependents: 0)
        let sim = SimulationEngineV8.simulate(input: input, scenario: .baseline, months: 12, startYear: 2027)
        XCTAssertEqual(sim.fireNumber, 1_500_000, accuracy: 0.01)
        XCTAssertNotNil(sim.fireMonth)
        XCTAssertEqual(sim.fireYear, 2027)
    }

    func testV8DebtOptimizerOrderAndFeasibility() {
        let debts = [
            DebtItemV8(id: "small", name: "小额卡", balance: 1_000, annualRate: 0.05, minimumPayment: 100),
            DebtItemV8(id: "big", name: "高息卡", balance: 5_000, annualRate: 0.20, minimumPayment: 150)
        ]
        let avalanche = DebtOptimizerV8.plan(debts: debts, monthlyBudget: 600, strategy: .avalanche)
        let snowball = DebtOptimizerV8.plan(debts: debts, monthlyBudget: 600, strategy: .snowball)
        XCTAssertTrue(avalanche.feasible)
        XCTAssertTrue(snowball.feasible)
        XCTAssertEqual(avalanche.order.first?.debtId, "big")
        XCTAssertEqual(snowball.order.first?.debtId, "small")
        XCTAssertGreaterThan(avalanche.totalInterest, 0)
        XCTAssertLessThanOrEqual(avalanche.totalInterest, snowball.totalInterest + 0.01)
        let impossible = DebtOptimizerV8.plan(debts: [], monthlyBudget: 0, strategy: .avalanche)
        XCTAssertTrue(impossible.feasible)
    }

    func testV8InsuranceGapAndEmergencyFund() {
        let input = planningInput()
        let gap = InsuranceGapEngineV8.analyze(input: input)
        XCTAssertEqual(gap.emergencyFundGap, 0, accuracy: 0.01)
        let noCash = PlanningInputV8(liquidAssets: 0, liabilities: 0, monthlyIncome: 10_000, monthlyExpense: 5_000)
        let gap2 = InsuranceGapEngineV8.analyze(input: noCash)
        XCTAssertEqual(gap2.recommendedEmergencyFund, 30_000, accuracy: 0.01)
        XCTAssertEqual(gap2.emergencyFundGap, 30_000, accuracy: 0.01)
        XCTAssertGreaterThan(gap2.recommendedLifeCover, 0)
    }

    func testV8MonteCarloDeterministicAndOrdered() {
        let input = planningInput()
        let a = MonteCarloV8.simulate(input: input, scenario: .baseline, months: 60, paths: 120, target: 500_000, seed: 42)
        let b = MonteCarloV8.simulate(input: input, scenario: .baseline, months: 60, paths: 120, target: 500_000, seed: 42)
        XCTAssertEqual(a, b)
        XCTAssertEqual(a.paths, 120)
        XCTAssertGreaterThanOrEqual(a.successProbability, 0)
        XCTAssertLessThanOrEqual(a.successProbability, 1)
        XCTAssertLessThanOrEqual(a.p10, a.p50)
        XCTAssertLessThanOrEqual(a.p50, a.p90)
    }

    func testV8PlanningInputFromLedgerData() {
        let data = makeData(txs: [
            tx("t1", 300, "2027-01-05", account: "cash"),
            tx("t2", 5000, "2027-01-01", type: .income, cat: "salary", account: "wx")
        ])
        let input = PlanningInputV8.from(data: data, now: day(2027, 1, 20))
        XCTAssertGreaterThan(input.liquidAssets, 0)
        XCTAssertGreaterThanOrEqual(input.liabilities, 0)
        XCTAssertGreaterThan(input.monthlyIncome, 0)
    }

    // MARK: 6 系统融合 3.0

    func testV8SpotlightEntriesIncludeAllEntityKindsAndCap() {
        var data = makeData(txs: (0..<260).map { i in
            tx("t\(i)", 10, "2027-01-05", note: "账单\(i)")
        })
        data.goals = [Goal(id: "g1", name: "旅行基金", target: 5000, icon: "✈️", colorHex: "#5AB8FF", deadline: nil, createdAt: day(2027, 1, 1))]
        let entries = SystemFusionV8.spotlightEntries(data: data)
        XCTAssertLessThanOrEqual(entries.count, 300)
        XCTAssertEqual(entries.filter { $0.id.hasPrefix("v8:planning:") }.count, 1)
        XCTAssertGreaterThanOrEqual(entries.filter { $0.id.hasPrefix("v8:accounting:") }.count, 6)
        XCTAssertEqual(entries.filter { $0.id.hasPrefix("t") }.count, 240)
    }

    func testV8SystemFusionItemsAndDeepLinks() {
        let items = SystemFusionV8.items(spotlightCount: 12, liveSupported: true, liveEnabled: true,
                                         watchPaired: true, cloudAvailable: false)
        XCTAssertEqual(items.count, 6)
        XCTAssertTrue(items.first { $0.id == "spotlight" }?.active ?? false)
        XCTAssertTrue(items.allSatisfy { !$0.detail.isEmpty })
        XCTAssertTrue(SystemFusionV8.deepLinks.allSatisfy { $0.url.hasPrefix("xiaoman://v8") })
    }

    // MARK: 7 工程现代化

    func testV8PerformanceProbeReturnsAllSamples() {
        let data = makeData(txs: [tx("t1", 20, "2027-01-05")])
        let samples = PerformanceProbeV8.run(data: data, now: day(2027, 1, 20))
        XCTAssertEqual(samples.count, 5)
        XCTAssertTrue(samples.allSatisfy { $0.milliseconds >= 0 && $0.budgetMilliseconds > 0 })
    }

    func testV8StressTest2000TransactionsPasses() {
        let report = StressTestV8.run(count: 2000, now: day(2027, 1, 20))
        XCTAssertTrue(report.passed)
        XCTAssertTrue(report.journalBalanced)
        XCTAssertEqual(report.txCount, 2000)
        XCTAssertEqual(report.pipelineDetected, 1)
        XCTAssertGreaterThan(report.journalEntries, 2000)
        XCTAssertFalse(report.summary.isEmpty)
    }

    func testV8EngineeringHealthSummary() {
        let checks = EngineeringHealthV8.checks()
        XCTAssertEqual(checks.count, 7)
        XCTAssertTrue(checks.contains { $0.id == "modules" && $0.status == .pass })
        XCTAssertTrue(checks.contains { $0.id == "swift6" })
        XCTAssertTrue(EngineeringHealthV8.summary().contains("v8.0"))
    }

    // MARK: 版本与回归

    func testV8ReleaseVersionAndChangelog() {
        XCTAssertEqual(ReleaseQualityV7.version, "8.0.0")
        XCTAssertEqual(ReleaseQualityV7.build, 800)
        XCTAssertTrue(ReleaseQualityV7.changelog.first?.contains("8.0.0") ?? false)
    }
}