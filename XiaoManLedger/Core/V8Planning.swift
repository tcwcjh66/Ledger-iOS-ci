import Foundation

// MARK: - v8.0 工程 5：长期财务规划与仿真引擎
// 12–60 个月推演、可配置情景、FIRE 目标、债务雪球/雪崩、保险缺口、Monte Carlo 随机仿真。
// 全部为纯值类型与确定性算法（Monte Carlo 自带 seeded LCG），方便 XCTest 与离线复现。

struct PlanningInputV8: Sendable, Equatable {
    var liquidAssets: Double = 0
    var liabilities: Double = 0
    var monthlyIncome: Double = 0
    var monthlyExpense: Double = 0
    var monthlyDebtPayment: Double = 0
    var currentAge: Int = 25
    var retirementAge: Int = 60
    var existingInsurance: Double = 0
    var dependents: Int = 0
    var expectedReturn: Double = 0.06
    var inflation: Double = 0.025
    var salaryGrowth: Double = 0.03
    var debtAnnualRate: Double = 0.12
    var safeWithdrawalRate: Double = 0.04

    var annualIncome: Double { monthlyIncome * 12 }
    var annualExpense: Double { monthlyExpense * 12 }
    var monthlySurplus: Double { Money.round2(monthlyIncome - monthlyExpense) }
    var savingsRate: Double {
        guard monthlyIncome > 0.0001 else { return 0 }
        return max(-1, min(1, (monthlyIncome - monthlyExpense) / monthlyIncome))
    }
    var fireNumber: Double { Money.round2(annualExpense / max(0.01, safeWithdrawalRate)) }

    static func from(data: LedgerData, now: Date = Date()) -> PlanningInputV8 {
        var assets = 0.0
        var debts = 0.0
        for account in data.accounts {
            let balance = LedgerMath.accountBalance(account, in: data.transactions)
            if balance >= 0 { assets += balance } else { debts += -balance }
        }
        let cal = DateKey.calendar
        var months: [String] = []
        for offset in 0..<6 {
            if let d = cal.date(byAdding: .month, value: -offset, to: now) {
                months.append(DateKey.ym(from: d))
            }
        }
        let monthSet = Set(months)
        let scoped = data.transactions.filter { monthSet.contains($0.ym) }
        let income = scoped.filter { $0.type == .income }.reduce(0) { $0 + $1.amount } / 6
        let expense = scoped.filter { $0.type == .expense }.reduce(0) { $0 + $1.amount } / 6
        let budgets = data.categories.reduce(0) { $0 + $1.budget }
        let budget = budgets > 0 ? budgets : data.settings.totalBudget
        return PlanningInputV8(
            liquidAssets: Money.round2(assets),
            liabilities: Money.round2(debts),
            monthlyIncome: Money.round2(income),
            monthlyExpense: Money.round2(max(expense, 0)),
            monthlyDebtPayment: Money.round2(max(0, debts > 0 ? debts * 0.05 : 0)),
            currentAge: 25,
            retirementAge: 60,
            existingInsurance: 0,
            dependents: 0,
            expectedReturn: 0.06,
            inflation: 0.025,
            salaryGrowth: 0.03,
            debtAnnualRate: 0.12,
            safeWithdrawalRate: 0.04
        ).withBudgetHint(budget: budget)
    }

    private func withBudgetHint(budget: Double) -> PlanningInputV8 {
        var copy = self
        if copy.monthlyExpense <= 0.0001 { copy.monthlyExpense = Money.round2(max(0, budget)) }
        return copy
    }
}

struct ScenarioV8: Identifiable, Codable, Hashable, Sendable {
    var id: String
    var name: String
    var icon: String
    var incomeMultiplier: Double = 1
    var expenseMultiplier: Double = 1
    var oneTimeExpense: Double = 0
    var oneTimeIncome: Double = 0
    var oneTimeMonth: Int = 1
    var incomeGapMonths: Int = 0
    var expectedReturnDelta: Double = 0
    var inflationDelta: Double = 0

    static let baseline = ScenarioV8(id: "baseline", name: "基准线", icon: "📈")
    static let raise20 = ScenarioV8(id: "raise20", name: "加薪 20%", icon: "🚀", incomeMultiplier: 1.2)
    static let expenseUp15 = ScenarioV8(id: "expenseUp15", name: "支出上涨 15%", icon: "📈", expenseMultiplier: 1.15)
    static let jobGap3 = ScenarioV8(id: "jobGap3", name: "换工作空窗 3 个月", icon: "🪂", incomeGapMonths: 3)
    static let houseDown = ScenarioV8(id: "houseDown", name: "买房首付 30 万", icon: "🏠", oneTimeExpense: 300_000, oneTimeMonth: 12)
    static let inflationHot = ScenarioV8(id: "inflationHot", name: "通胀升温 +2%", icon: "🔥", inflationDelta: 0.02)

    static let presets: [ScenarioV8] = [.baseline, .raise20, .expenseUp15, .jobGap3, .houseDown, .inflationHot]
}

struct YearProjectionV8: Identifiable, Codable, Hashable, Sendable {
    var id: Int { year }
    var year: Int
    var age: Int
    var income: Double
    var expense: Double
    var assets: Double
    var debt: Double
    var netWorth: Double
    var netWorthAt: Double
}

struct PlanningSimulationV8: Sendable, Equatable {
    var scenario: ScenarioV8
    var months: Int
    var projections: [YearProjectionV8]
    var finalAssets: Double
    var finalDebt: Double
    var finalNetWorth: Double
    var fireNumber: Double
    var fireMonth: Int?
    var fireYear: Int?
    var monthlySurplus: Double
    var savingsRate: Double
    var totalIncome: Double
    var totalExpense: Double
}

enum SimulationEngineV8 {
    static func simulate(input: PlanningInputV8, scenario: ScenarioV8 = .baseline,
                         months: Int = 60, startYear: Int = 2027) -> PlanningSimulationV8 {
        let totalMonths = max(1, min(720, months))
        var assets = max(0, input.liquidAssets)
        var debt = max(0, input.liabilities)
        let monthlyReturn = pow(1 + input.expectedReturn + scenario.expectedReturnDelta, 1.0 / 12.0) - 1
        let monthlyDebtRate = pow(1 + input.debtAnnualRate, 1.0 / 12.0) - 1
        let annualInflation = max(-0.5, input.inflation + scenario.inflationDelta)
        let monthlyInflation = pow(1 + annualInflation, 1.0 / 12.0) - 1
        let monthlySalaryGrowth = pow(1 + input.salaryGrowth, 1.0 / 12.0) - 1

        let baseIncome = max(0, input.monthlyIncome * scenario.incomeMultiplier)
        let baseExpense = max(0, input.monthlyExpense * scenario.expenseMultiplier)
        let fire = input.fireNumber
        var fireMonth: Int?
        var totalIncome = 0.0
        var totalExpense = 0.0
        var projections: [YearProjectionV8] = []
        let startAge = input.currentAge

        func double(month: Int) -> Double { Money.round2(assets - debt) }

        func snapshot(month: Int) {
            let yearIndex = month / 12
            let gross = assets - debt
            projections.append(YearProjectionV8(
                year: startYear + yearIndex, age: startAge + yearIndex,
                income: Money.round2(baseIncome * pow(1 + monthlySalaryGrowth, Double(month)) * 12),
                expense: Money.round2(baseExpense * pow(1 + monthlyInflation, Double(month)) * 12),
                assets: Money.round2(assets), debt: Money.round2(debt),
                netWorth: Money.round2(gross), netWorthAt: double(month: month)
            ))
        }

        snapshot(month: 0)
        for month in 1...totalMonths {
            var income = baseIncome * pow(1 + monthlySalaryGrowth, Double(month - 1))
            var expense = baseExpense * pow(1 + monthlyInflation, Double(month - 1))
            if month <= scenario.incomeGapMonths { income = 0 }
            if month == max(1, scenario.oneTimeMonth) {
                expense += scenario.oneTimeExpense
                income += scenario.oneTimeIncome
            }
            totalIncome += income
            totalExpense += expense

            assets = assets * (1 + monthlyReturn)
            debt = debt * (1 + monthlyDebtRate)
            let surplus = income - expense
            if surplus >= 0 {
                let afterMin = max(0, surplus - input.monthlyDebtPayment)
                let payment = min(debt, input.monthlyDebtPayment + afterMin)
                debt = max(0, debt - payment)
                assets += max(0, surplus - payment)
            } else {
                let deficit = -surplus
                if assets >= deficit {
                    assets -= deficit
                } else {
                    debt += deficit - assets
                    assets = 0
                }
            }
            if fireMonth == nil, assets - debt >= fire, fire > 0 { fireMonth = month }
            if month % 12 == 0 { snapshot(month: month) }
        }
        let finalNet = Money.round2(assets - debt)
        return PlanningSimulationV8(
            scenario: scenario, months: totalMonths, projections: projections,
            finalAssets: Money.round2(assets), finalDebt: Money.round2(debt), finalNetWorth: finalNet,
            fireNumber: fire, fireMonth: fireMonth,
            fireYear: fireMonth.map { startYear + $0 / 12 },
            monthlySurplus: Money.round2(baseIncome - baseExpense),
            savingsRate: baseIncome > 0 ? max(-1, min(1, (baseIncome - baseExpense) / baseIncome)) : 0,
            totalIncome: Money.round2(totalIncome), totalExpense: Money.round2(totalExpense)
        )
    }
}

// MARK: - 债务优化：雪崩 vs 雪球

struct DebtItemV8: Identifiable, Codable, Hashable, Sendable {
    var id: String
    var name: String
    var balance: Double
    var annualRate: Double
    var minimumPayment: Double

    init(id: String = UUID().uuidString, name: String, balance: Double, annualRate: Double, minimumPayment: Double) {
        self.id = id; self.name = name; self.balance = max(0, balance)
        self.annualRate = max(0, annualRate); self.minimumPayment = max(0, minimumPayment)
    }
}

struct DebtOrderStepV8: Identifiable, Codable, Hashable, Sendable {
    var id: String { debtId }
    var debtId: String
    var name: String
    var startingBalance: Double
    var annualRate: Double
    var clearedMonth: Int
    var interestPaid: Double
}

struct DebtPayoffPlanV8: Sendable, Equatable {
    var strategyName: String
    var order: [DebtOrderStepV8]
    var totalInterest: Double
    var totalMonths: Int
    var feasible: Bool
    var message: String
}

enum DebtStrategyV8: String, Codable, CaseIterable, Identifiable, Sendable {
    case avalanche = "雪崩法（高利率优先）"
    case snowball = "雪球法（小额优先）"
    var id: String { rawValue }
}

enum DebtOptimizerV8 {
    static func plan(debts: [DebtItemV8], monthlyBudget: Double, strategy: DebtStrategyV8) -> DebtPayoffPlanV8 {
        let active = debts.filter { $0.balance > 0.009 }
        guard !active.isEmpty else {
            return DebtPayoffPlanV8(strategyName: strategy.rawValue, order: [], totalInterest: 0,
                                    totalMonths: 0, feasible: true, message: "无负债，保持即可")
        }
        let minimumTotal = active.reduce(0) { $0 + $1.minimumPayment }
        let budget = max(monthlyBudget, minimumTotal)
        guard budget > 0 else {
            return DebtPayoffPlanV8(strategyName: strategy.rawValue, order: [], totalInterest: 0,
                                    totalMonths: 0, feasible: false, message: "月还款预算必须大于 0")
        }
        let ranked: [DebtItemV8] = {
            switch strategy {
            case .avalanche:
                return active.sorted { lhs, rhs in
                    if lhs.annualRate != rhs.annualRate { return lhs.annualRate > rhs.annualRate }
                    return lhs.balance < rhs.balance
                }
            case .snowball:
                return active.sorted { lhs, rhs in
                    if lhs.balance != rhs.balance { return lhs.balance < rhs.balance }
                    return lhs.annualRate > rhs.annualRate
                }
            }
        }()
        var balances = ranked.map(\.balance)
        var interestPaid = [Double](repeating: 0, count: ranked.count)
        var cleared = [Int?](repeating: nil, count: ranked.count)
        var month = 0
        let maxMonths = 600
        while balances.contains(where: { $0 > 0.009 }) && month < maxMonths {
            month += 1
            for i in balances.indices where balances[i] > 0.009 {
                let interest = balances[i] * (pow(1 + ranked[i].annualRate, 1.0 / 12.0) - 1)
                balances[i] += interest
                interestPaid[i] += interest
            }
            var pool = budget
            // 1) 所有未清债务先还最低还款
            for i in balances.indices where balances[i] > 0.009 {
                let pay = min(balances[i], min(ranked[i].minimumPayment, pool))
                balances[i] -= pay
                pool -= pay
                if balances[i] <= 0.009 {
                    balances[i] = 0
                    if cleared[i] == nil { cleared[i] = month }
                }
            }
            // 2) 剩余预算按优先级依次砸向未清债务（可跨多笔连续分配）
            if pool > 0.009 {
                for i in balances.indices where pool > 0.009 && balances[i] > 0.009 {
                    let pay = min(balances[i], pool)
                    balances[i] -= pay
                    pool -= pay
                    if balances[i] <= 0.009 {
                        balances[i] = 0
                        if cleared[i] == nil { cleared[i] = month }
                    }
                }
            }
        }
        let feasible = !balances.contains(where: { $0 > 0.009 })
        let steps = ranked.indices.map { i in
            DebtOrderStepV8(debtId: ranked[i].id, name: ranked[i].name,
                            startingBalance: Money.round2(ranked[i].balance),
                            annualRate: ranked[i].annualRate,
                            clearedMonth: cleared[i] ?? month,
                            interestPaid: Money.round2(interestPaid[i]))
        }
        let totalInterest = Money.round2(interestPaid.reduce(0, +))
        return DebtPayoffPlanV8(
            strategyName: strategy.rawValue, order: steps, totalInterest: totalInterest,
            totalMonths: month, feasible: feasible,
            message: feasible ? "预计 \(month) 个月还清，总利息 ¥\(Money.plain(totalInterest))" : "当前预算无法在 50 年内还清，请提高月预算或降低利率"
        )
    }
}

// MARK: - 保险缺口

struct InsuranceGapV8: Sendable, Equatable {
    var recommendedLifeCover: Double
    var existingCover: Double
    var gap: Double
    var recommendedEmergencyFund: Double
    var emergencyFundGap: Double
    var note: String
}

enum InsuranceGapEngineV8 {
    static func analyze(input: PlanningInputV8) -> InsuranceGapV8 {
        let base = max(input.annualIncome, input.annualExpense) * 10
        let dependentNeed = Double(max(0, input.dependents)) * 50_000
        let recommended = Money.round2(max(0, base + dependentNeed - max(0, input.existingInsurance)))
        let emergency = Money.round2(max(0, input.monthlyExpense) * 6)
        let emergencyGap = Money.round2(max(0, emergency - max(0, input.liquidAssets)))
        let note = recommended <= 0 ? "现有保障已覆盖测算缺口" : "建议补充寿险/重疾保障约 ¥\(Money.plain(recommended))，并预留 6 个月应急金"
        return InsuranceGapV8(recommendedLifeCover: recommended, existingCover: max(0, input.existingInsurance),
                              gap: recommended, recommendedEmergencyFund: emergency,
                              emergencyFundGap: emergencyGap, note: note)
    }
}

// MARK: - Monte Carlo 随机仿真

struct MonteCarloResultV8: Sendable, Equatable {
    var paths: Int
    var months: Int
    var target: Double
    var successCount: Int
    var successProbability: Double
    var p10: Double
    var p50: Double
    var p90: Double
    var mean: Double
}

enum MonteCarloV8 {
    struct SeededRNG {
        private var state: UInt64
        init(seed: UInt64) { state = seed == 0 ? 0x9E3779B97F4A7C15 : seed }
        mutating func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return state
        }
        mutating func unit() -> Double {
            let v = next() >> 11
            return Double(v) * (1.0 / 9007199254740992.0)
        }
        mutating func normal() -> Double {
            let u1 = max(1e-12, unit())
            let u2 = unit()
            return sqrt(-2.0 * log(u1)) * cos(2.0 * Double.pi * u2)
        }
    }

    static func simulate(input: PlanningInputV8, scenario: ScenarioV8 = .baseline,
                         months: Int = 60, paths: Int = 500, volatility: Double = 0.12,
                         target: Double? = nil, seed: UInt64 = 0x4C65646765725638) -> MonteCarloResultV8 {
        let n = max(1, min(5000, paths))
        let m = max(1, min(720, months))
        let goal = target ?? max(0, input.fireNumber)
        let monthlyBase = pow(1 + input.expectedReturn + scenario.expectedReturnDelta, 1.0 / 12.0) - 1
        let monthlyVol = max(0, volatility) / sqrt(12.0)
        let monthlyDebtRate = pow(1 + input.debtAnnualRate, 1.0 / 12.0) - 1
        let monthlyInflation = pow(1 + max(-0.5, input.inflation + scenario.inflationDelta), 1.0 / 12.0) - 1
        let monthlySalary = pow(1 + input.salaryGrowth, 1.0 / 12.0) - 1
        let baseIncome = max(0, input.monthlyIncome * scenario.incomeMultiplier)
        let baseExpense = max(0, input.monthlyExpense * scenario.expenseMultiplier)
        var rng = SeededRNG(seed: seed)
        var finals: [Double] = []
        finals.reserveCapacity(n)

        for _ in 0..<n {
            var assets = max(0, input.liquidAssets)
            var debt = max(0, input.liabilities)
            for month in 1...m {
                let shock = monthlyVol > 0 ? monthlyVol * rng.normal() : 0
                let ret = monthlyBase + shock
                var income = baseIncome * pow(1 + monthlySalary, Double(month - 1))
                var expense = baseExpense * pow(1 + monthlyInflation, Double(month - 1))
                if month <= scenario.incomeGapMonths { income = 0 }
                if month == max(1, scenario.oneTimeMonth) {
                    expense += scenario.oneTimeExpense
                    income += scenario.oneTimeIncome
                }
                assets = assets * (1 + max(-0.95, ret))
                debt = debt * (1 + monthlyDebtRate)
                let surplus = income - expense
                if surplus >= 0 {
                    let payment = min(debt, input.monthlyDebtPayment + max(0, surplus - input.monthlyDebtPayment))
                    debt = max(0, debt - payment)
                    assets += max(0, surplus - payment)
                } else {
                    let deficit = -surplus
                    if assets >= deficit {
                        assets -= deficit
                    } else {
                        debt += deficit - assets
                        assets = 0
                    }
                }
            }
            finals.append(Money.round2(assets - debt))
        }
        finals.sort()
        let success = finals.filter { $0 >= goal }.count
        return MonteCarloResultV8(
            paths: n, months: m, target: goal, successCount: success,
            successProbability: Double(success) / Double(n),
            p10: percentile(finals, 0.10), p50: percentile(finals, 0.50),
            p90: percentile(finals, 0.90),
            mean: Money.round2(finals.reduce(0, +) / Double(max(1, finals.count)))
        )
    }

    static func percentile(_ sorted: [Double], _ p: Double) -> Double {
        guard !sorted.isEmpty else { return 0 }
        let clamped = max(0, min(1, p))
        let pos = clamped * Double(sorted.count - 1)
        let lower = Int(pos.rounded(.down))
        let upper = min(sorted.count - 1, lower + 1)
        let frac = pos - Double(lower)
        return Money.round2(sorted[lower] + (sorted[upper] - sorted[lower]) * frac)
    }
}