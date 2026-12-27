import XCTest
@testable import XiaoManLedger

// MARK: - v3.3 单测：存钱挑战 / 真实利率 IRR / 汇率目标 / 隐私脱敏 / 报销与退款状态

@MainActor
final class InsightsV33Tests: XCTestCase {

    private func fixedNow(_ y: Int = 2026, _ m: Int = 12, _ d: Int = 27) -> Date {
        var comps = DateComponents()
        comps.year = y; comps.month = m; comps.day = d; comps.hour = 10; comps.minute = 30
        return DateKey.calendar.date(from: comps) ?? Date()
    }

    // MARK: 存钱挑战

    func testChallengePeriodsAndSuggestions() {
        XCTAssertEqual(SavingsChallengeEngine.dayOfYear(for: "2026-01-01"), 1)
        XCTAssertEqual(SavingsChallengeEngine.dayOfYear(for: "2026-12-31"), 365)
        XCTAssertEqual(SavingsChallengeEngine.totalPeriods(.daily365), 365)
        XCTAssertEqual(SavingsChallengeEngine.totalPeriods(.weekly52), 52)
        XCTAssertEqual(SavingsChallengeEngine.periodIndex(kind: .daily365, dayKey: "2026-01-01"), 1)
        XCTAssertEqual(SavingsChallengeEngine.periodIndex(kind: .weekly52, dayKey: "2026-01-01"), 1)

        for offset in 0..<365 {
            let key = DateKey.key(from: DateKey.addDays(offset, to: DateKey.date(from: "2026-01-01")))
            let v = SavingsChallengeEngine.suggestedAmount(kind: .daily365, dayKey: key)
            XCTAssertGreaterThanOrEqual(v, 1)
            XCTAssertLessThanOrEqual(v, 365)
        }
        let week = SavingsChallengeEngine.weekNumber(for: "2026-06-15")
        XCTAssertEqual(SavingsChallengeEngine.suggestedAmount(kind: .weekly52, dayKey: "2026-06-15"), Double(week) * 10)
    }

    func testBlindBoxDeterministicAndBounded() {
        for day in 1...28 {
            let key = String(format: "2026-02-%02d", day)
            let v = SavingsChallengeEngine.blindBoxAmount(seed: key)
            XCTAssertGreaterThanOrEqual(v, 5)
            XCTAssertLessThanOrEqual(v, 88)
            XCTAssertEqual(v, SavingsChallengeEngine.blindBoxAmount(seed: key))
            // 0.5 步长
            XCTAssertEqual((v * 2).rounded(), v * 2, accuracy: 0.0001)
        }
        XCTAssertNotEqual(SavingsChallengeEngine.blindBoxAmount(seed: "2026-02-01"),
                          SavingsChallengeEngine.blindBoxAmount(seed: "2026-02-02"))
    }

    func testStampsStreakAndWishes() {
        var state = SavingsChallengeState()
        XCTAssertFalse(SavingsChallengeEngine.addStamp(&state, kind: .daily365, dayKey: "2026-12-27", amount: 0))
        XCTAssertTrue(SavingsChallengeEngine.addStamp(&state, kind: .daily365, dayKey: "2026-12-26", amount: 20, note: "奶茶钱"))
        XCTAssertTrue(SavingsChallengeEngine.addStamp(&state, kind: .daily365, dayKey: "2026-12-27", amount: 30, note: "外卖钱"))
        // 同日同挑战不可重复盖章
        XCTAssertFalse(SavingsChallengeEngine.addStamp(&state, kind: .daily365, dayKey: "2026-12-27", amount: 30))
        // 同一天不同挑战互不影响
        XCTAssertTrue(SavingsChallengeEngine.addStamp(&state, kind: .blindBox, dayKey: "2026-12-27", amount: 8))

        XCTAssertEqual(SavingsChallengeEngine.stamps(state, kind: .daily365).count, 2)
        XCTAssertEqual(SavingsChallengeEngine.totalSaved(state, kind: .daily365), 50)
        XCTAssertEqual(SavingsChallengeEngine.totalSaved(state), 58)
        XCTAssertEqual(SavingsChallengeEngine.currentStreak(state, today: "2026-12-27"), 2)
        XCTAssertEqual(SavingsChallengeEngine.currentStreak(state, today: "2026-12-28"), 2)
        XCTAssertEqual(SavingsChallengeEngine.currentStreak(state, today: "2026-12-30"), 0)

        XCTAssertNil(SavingsChallengeEngine.addWish(&state, name: "  ", emoji: "🎧", target: 100))
        XCTAssertNil(SavingsChallengeEngine.addWish(&state, name: "耳机", emoji: "🎧", target: 0))
        let wish = SavingsChallengeEngine.addWish(&state, name: "AirPods", emoji: "🎧", target: 1000, now: fixedNow())
        XCTAssertNotNil(wish)
        XCTAssertTrue(SavingsChallengeEngine.saveToWish(&state, id: wish!.id, amount: 300))
        XCTAssertFalse(SavingsChallengeEngine.saveToWish(&state, id: "missing", amount: 10))
        XCTAssertFalse(SavingsChallengeEngine.saveToWish(&state, id: wish!.id, amount: -5))
        let saved = state.wishes.first { $0.id == wish!.id }
        XCTAssertEqual(saved?.saved, 300)
        XCTAssertEqual(saved?.remaining, 700)
        XCTAssertEqual(saved?.progress ?? 0, 0.3, accuracy: 0.0001)
        XCTAssertEqual(saved?.isDone, false)

        XCTAssertTrue(SavingsChallengeEngine.saveToWish(&state, id: wish!.id, amount: 800))
        XCTAssertEqual(state.wishes.first { $0.id == wish!.id }?.isDone, true)

        let encoded = SavingsChallengeEngine.encode(state)
        let decoded = SavingsChallengeEngine.decode(encoded)
        XCTAssertEqual(decoded.stamps.count, state.stamps.count)
        XCTAssertEqual(decoded.wishes.first?.name, "AirPods")
        XCTAssertEqual(decoded.wishes.first?.saved, 1100)
        XCTAssertTrue(SavingsChallengeEngine.decode(Data("not-json".utf8)).stamps.isEmpty)

        SavingsChallengeEngine.deleteWish(&state, id: wish!.id)
        XCTAssertTrue(state.wishes.isEmpty)
    }

    // MARK: 真实利率 IRR 计算器

    func testIRRBasicAndGuards() {
        let r = FinanceTools.irr(cashflows: [-1000, 300, 400, 500])
        XCTAssertNotNil(r)
        XCTAssertEqual(r ?? 0, 0.0880, accuracy: 0.002)

        let flat = FinanceTools.irr(cashflows: [-1000, 500, 500, 500])
        XCTAssertNotNil(flat)
        XCTAssertEqual(flat ?? 0, 0.2337, accuracy: 0.002)

        XCTAssertNil(FinanceTools.irr(cashflows: [100, 200]))
        XCTAssertNil(FinanceTools.irr(cashflows: [-100, -200]))
        XCTAssertNil(FinanceTools.irr(cashflows: [-1000]))
    }

    func testInstallmentCostFromPayment() {
        let c = FinanceTools.installmentCost(principal: 5000, monthlyPayment: 450, months: 12)
        XCTAssertNotNil(c)
        XCTAssertEqual(c?.totalRepay, 5400)
        XCTAssertEqual(c?.totalFee, 400)
        XCTAssertEqual(c?.nominalAPR ?? 0, 8.0, accuracy: 0.01)
        // 真实年化显著高于名义年化
        XCTAssertGreaterThan(c?.effectiveAPR ?? 0, 14.0)
        XCTAssertLessThan(c?.effectiveAPR ?? 0, 17.0)
        XCTAssertEqual(c?.isHighCost, false)
        XCTAssertEqual(c?.monthlyIRR ?? 0, (pow(1 + (c?.effectiveAPR ?? 0) / 100, 1.0 / 12) - 1), accuracy: 0.0001)
    }

    func testInstallmentCostFromFeeAndHighCost() {
        let c = FinanceTools.installmentCostFromFee(principal: 6000, totalFee: 360, months: 12)
        XCTAssertNotNil(c)
        XCTAssertEqual(c?.monthlyPayment ?? 0, 530, accuracy: 0.01)
        XCTAssertEqual(c?.totalRepay, 6360)
        XCTAssertGreaterThan(c?.effectiveAPR ?? 0, c?.nominalAPR ?? 0)

        let high = FinanceTools.installmentCostFromFee(principal: 1000, totalFee: 300, months: 12)
        XCTAssertEqual(high?.isHighCost, true)
        XCTAssertGreaterThanOrEqual(high?.effectiveAPR ?? 0, 24)

        XCTAssertNil(FinanceTools.installmentCost(principal: 0, monthlyPayment: 10, months: 3))
        XCTAssertNil(FinanceTools.installmentCost(principal: 100, monthlyPayment: 0, months: 3))
        XCTAssertNil(FinanceTools.installmentCost(principal: 100, monthlyPayment: 10, months: 0))
        XCTAssertNil(FinanceTools.installmentCostFromFee(principal: -1, totalFee: 0, months: 3))
    }

    func testPlanFromMonthlyRate() {
        // 常见套路：月费率 0.6%，12 期，名义年化 7.2%，真实年化应明显更高
        let p = FinanceTools.planFromMonthlyRate(principal: 10000, monthlyRatePercent: 0.6, months: 12)
        XCTAssertNotNil(p)
        // totalRepay 按月供 893.33 × 12 记账，与理论手续费 720 相差 4 分钱（分位取整）
        XCTAssertEqual(p?.totalFee ?? 0, 720, accuracy: 0.05)
        XCTAssertEqual(p?.monthlyPayment ?? 0, 893.33, accuracy: 0.02)
        XCTAssertEqual(p?.nominalAPR ?? 0, 7.2, accuracy: 0.01)
        XCTAssertGreaterThan(p?.effectiveAPR ?? 0, 12.5)
        XCTAssertNil(FinanceTools.planFromMonthlyRate(principal: 0, monthlyRatePercent: 0.5, months: 12))
        XCTAssertNil(FinanceTools.planFromMonthlyRate(principal: 1000, monthlyRatePercent: -1, months: 12))
        XCTAssertTrue(FinanceTools.formatPercent(12.344).contains("12.34"))
    }

    // MARK: 汇率目标

    func testFxTargetStatusAndCollection() {
        let hit = FxTargetEngine.status(code: "usd", target: 7.30, overrides: ["USD": 7.10])
        XCTAssertEqual(hit?.code, "USD")
        XCTAssertEqual(hit?.hit, true)
        XCTAssertLessThan(hit?.gapPercent ?? 0, 0)

        let miss = FxTargetEngine.status(code: "USD", target: 6.90, overrides: ["USD": 7.10])
        XCTAssertEqual(miss?.hit, false)
        XCTAssertGreaterThan(miss?.gapPercent ?? 0, 0)
        XCTAssertEqual(miss?.current ?? 0, 7.10, accuracy: 0.0001)

        // 刚好等于目标也算达标
        XCTAssertEqual(FxTargetEngine.status(code: "USD", target: 7.10, overrides: ["USD": 7.10])?.hit, true)

        XCTAssertNil(FxTargetEngine.status(code: "CNY", target: 1, overrides: [:]))
        XCTAssertNil(FxTargetEngine.status(code: "USD", target: 0, overrides: [:]))

        let all = FxTargetEngine.allStatuses(targets: ["USD": 7.3, "JPY": 0.045, "EUR": 7.5],
                                             overrides: ["USD": 7.1, "JPY": 0.048, "EUR": 7.4])
        XCTAssertEqual(all.map(\.code), ["EUR", "JPY", "USD"])
        XCTAssertEqual(all.first { $0.code == "USD" }?.hit, true)
        XCTAssertEqual(all.first { $0.code == "JPY" }?.hit, false)
        XCTAssertEqual(all.first { $0.code == "EUR" }?.hit, true)
    }

    // MARK: 隐私

    func testPrivacyMaskAndRedactedSummary() {
        XCTAssertEqual(PrivacyTools.maskedSymbol(123.45), "¥••••")
        XCTAssertEqual(PrivacyTools.maskedSymbol(-1), "−¥••••")
        XCTAssertEqual(PrivacyTools.maskedSymbol(0), "¥••••")
        XCTAssertEqual(PrivacyTools.maskKey, "xm.privacy.mask")

        let now = fixedNow()
        let day = DateKey.key(from: now)
        let ym = DateKey.currentYM(now: now)
        let cats = [
            LedgerCategory(id: "food", name: "餐饮", icon: "🍜", colorHex: "#FF9F0A", type: .expense, budget: 1000),
            LedgerCategory(id: "drink", name: "饮品", icon: "🧋", colorHex: "#FF8FBF", type: .expense, budget: 0)
        ]
        let txs = [
            Tx(id: "a", type: .expense, amount: 123.45, categoryId: "food", accountId: "wx", toAccountId: nil, date: day, note: "秘密备注火锅", goalId: nil, recurringId: nil, createdAt: now),
            Tx(id: "b", type: .expense, amount: 18.5, categoryId: "drink", accountId: "wx", toAccountId: nil, date: day, note: "奶茶", goalId: nil, recurringId: nil, createdAt: now),
            Tx(id: "c", type: .income, amount: 3000, categoryId: "salary", accountId: "bank", toAccountId: nil, date: day, note: "工资", goalId: nil, recurringId: nil, createdAt: now)
        ]
        let data = LedgerData(transactions: txs, accounts: [], categories: cats)
        let summary = PrivacyTools.redactedSummary(data: data, now: now)
        XCTAssertTrue(summary.contains("脱敏月报"))
        XCTAssertTrue(summary.contains("••••"))
        XCTAssertTrue(summary.contains(ym) || summary.contains("12"))
        XCTAssertFalse(summary.contains("123.45"))
        XCTAssertFalse(summary.contains("18.5"))
        XCTAssertFalse(summary.contains("3000"))
        XCTAssertFalse(summary.contains("秘密备注"))
        XCTAssertFalse(summary.contains("火锅"))
    }

    // MARK: 报销 / 退款

    func testReimburseStatusesAndFile() {
        XCTAssertEqual(ReimburseStatus.allCases.count, 4)
        XCTAssertEqual(ReimburseStatus.pending.isSettled, false)
        XCTAssertEqual(ReimburseStatus.done.isSettled, true)
        XCTAssertEqual(ReimburseStatus.refunding.isSettled, false)
        XCTAssertEqual(ReimburseStatus.refunded.isSettled, true)
        XCTAssertEqual(ReimburseStatus.pending.emoji, "🧾")
        XCTAssertEqual(ReimburseStatus.refunded.emoji, "💰")
        XCTAssertEqual(ReimburseEngine.parse("refunding"), .refunding)
        XCTAssertNil(ReimburseEngine.parse("unknown"))
        XCTAssertNil(ReimburseEngine.parse(""))

        let now = fixedNow()
        let day = DateKey.key(from: now)
        let txs = [
            Tx(id: "t1", type: .expense, amount: 200, categoryId: "food", accountId: "wx", toAccountId: nil, date: day, note: "差旅", goalId: nil, recurringId: nil, createdAt: now),
            Tx(id: "t2", type: .expense, amount: 80, categoryId: "food", accountId: "wx", toAccountId: nil, date: day, note: "退款", goalId: nil, recurringId: nil, createdAt: now),
            Tx(id: "t3", type: .expense, amount: 50, categoryId: "food", accountId: "wx", toAccountId: nil, date: day, note: "已报", goalId: nil, recurringId: nil, createdAt: now)
        ]
        let map: [String: ReimburseStatus] = ["t1": .pending, "t2": .refunding, "t3": .done]
        XCTAssertEqual(ReimburseEngine.total(map, statuses: [.pending], txs: txs), 200)
        XCTAssertEqual(ReimburseEngine.total(map, statuses: [.refunding], txs: txs), 80)
        XCTAssertEqual(ReimburseEngine.total(map, statuses: [.done], txs: txs), 50)
        XCTAssertEqual(ReimburseEngine.count(map, status: .pending), 1)
        XCTAssertEqual(ReimburseEngine.count(map, status: .refunded), 0)

        let raw: [String: String] = ["t1": "pending", "t2": "refunding"]
        let decoded = ReimburseFile.decode(ReimburseFile.encode(raw))
        XCTAssertEqual(decoded, raw)
        XCTAssertTrue(ReimburseFile.decode(Data("oops".utf8)).isEmpty)
    }
}