import Foundation

// MARK: - v6.0 资产全景 2.0：账户 / 信用卡 / 花呗类负债 / 投资 / 借出入统一净值、账单提醒、分期真实年化、提前还款模拟

struct CardMetaV6: Codable, Hashable, Sendable {
    var statementDay: Int = 27
    var dueDay: Int = 10
    var aprPercent: Double = 18.25
}

struct AssetAccountLineV6: Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var kindTitle: String
    var icon: String
    var colorHex: String
    var balance: Double
    var isCredit: Bool
    var isHidden: Bool
}

struct AssetAllocationV6: Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var icon: String
    var amount: Double
    var ratio: Double
    var colorHex: String
}

struct InstallmentLineV6: Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var icon: String
    var monthly: Double
    var remainingAmount: Double
    var remainingMonths: Int
    var progress: Double
    var endYM: String
}

struct AssetDeadlineV6: Identifiable, Equatable, Sendable {
    var id: String
    var title: String
    var dateKey: String
    var daysLeft: Int
    var amount: Double
    var icon: String
    var isCard: Bool
    var detail: String
}

struct AssetV6Snapshot: Equatable, Sendable {
    var netWorth: Double
    var assets: Double
    var liabilities: Double
    var cash: Double
    var investments: Double
    var receivables: Double
    var creditDebt: Double
    var payables: Double
    var accountLines: [AssetAccountLineV6]
    var allocations: [AssetAllocationV6]
    var creditCards: [CreditCardStatus]
    var installments: [InstallmentLineV6]
    var deadlines: [AssetDeadlineV6]
    var hiddenCount: Int
    var cardUtilization: Double
}

struct PrepayResultV6: Equatable, Sendable {
    var baselineMonths: Int
    var newMonths: Int
    var monthsSaved: Int
    var baselineInterest: Double
    var newInterest: Double
    var interestSaved: Double
}

enum AssetV6Engine {

    static let hiddenAccountsKey = "xm.assets.hidden.v6"
    static let cardMetaKey = "xm.card.meta.v6"

    static func snapshot(data: LedgerData, investments: [InvestmentHolding], debts: [Debt], debtMeta: [String: DebtMeta],
                         installments: [InstallmentPlan], hiddenAccountIds: Set<String> = [],
                         cardMeta: [String: CardMetaV6] = [:], now: Date = Date()) -> AssetV6Snapshot {
        var lines: [AssetAccountLineV6] = []
        var cash = 0.0
        var creditDebt = 0.0
        var cards: [CreditCardStatus] = []
        var deadlines: [AssetDeadlineV6] = []
        let today = DateKey.calendar.startOfDay(for: now)

        for account in data.accounts {
            let raw = LedgerMath.accountBalance(account, in: data.transactions)
            let hidden = hiddenAccountIds.contains(account.id)
            let line = AssetAccountLineV6(id: account.id, name: account.name, kindTitle: account.type.title,
                                          icon: account.icon, colorHex: account.colorHex, balance: raw,
                                          isCredit: account.isCredit, isHidden: hidden)
            lines.append(line)
            if hidden { continue }
            if raw >= 0 { cash += raw } else { creditDebt += -raw }
            if account.isCredit {
                let meta = cardMeta[account.id] ?? CardMetaV6()
                let st = CreditCardEngine.status(account: account, txs: data.transactions, now: now,
                                                 statementDay: meta.statementDay, dueDay: meta.dueDay,
                                                 aprPercent: meta.aprPercent)
                cards.append(st)
                if st.balance > 0.005 {
                    let dueDate = DateKey.date(from: st.dueDateKey)
                    let days = DateKey.calendar.dateComponents([.day], from: today, to: DateKey.calendar.startOfDay(for: dueDate)).day ?? 0
                    deadlines.append(AssetDeadlineV6(
                        id: "card-\(account.id)", title: "\(account.name) 还款日", dateKey: st.dueDateKey,
                        daysLeft: days, amount: st.balance, icon: "💳", isCard: true,
                        detail: "最低还款 \(Money.symbol(st.minimumPayment)) · 预计月息 \(Money.symbol(st.estimatedMonthlyInterest))"
                    ))
                }
            }
        }
        cash = Money.round2(cash)
        creditDebt = Money.round2(creditDebt)

        let invSummary = InvestmentEngine.summary(investments, now: now)
        let invValue = Money.round2(invSummary.marketValue)
        let recv = DebtEngine.total(debts, direction: .lend)
        let pay = DebtEngine.total(debts, direction: .borrow)
        let assets = Money.round2(cash + invValue + recv)
        let liabilities = Money.round2(creditDebt + pay)
        let net = Money.round2(assets - liabilities)

        var allocations: [AssetAllocationV6] = []
        if cash > 0.005 {
            allocations.append(AssetAllocationV6(id: "cash", name: "现金 / 储蓄账户", icon: "🏦", amount: cash,
                                                 ratio: assets > 0 ? cash / assets : 0, colorHex: "#4FB6FF"))
        }
        let invSlices = InvestmentEngine.allocation(investments, now: now)
        for slice in invSlices where slice.value > 0.005 {
            allocations.append(AssetAllocationV6(id: "inv-\(slice.id)", name: "投资 · \(slice.kind.title)", icon: slice.kind.icon,
                                                 amount: Money.round2(slice.value),
                                                 ratio: assets > 0 ? slice.value / assets : 0, colorHex: slice.colorHex))
        }
        if recv > 0.005 {
            allocations.append(AssetAllocationV6(id: "recv", name: "借出应收", icon: "🤝", amount: recv,
                                                 ratio: assets > 0 ? recv / assets : 0, colorHex: "#56D6B8"))
        }
        allocations.sort { $0.amount > $1.amount }

        let instLines = installments.filter { !$0.isFinished }.map { p in
            InstallmentLineV6(id: p.id, name: p.name, icon: p.icon.isEmpty ? "💳" : p.icon,
                              monthly: p.monthly, remainingAmount: p.remainingAmount,
                              remainingMonths: p.remainingMonths, progress: p.progress, endYM: p.endYM)
        }
        let instEvents = CashflowEngine.events(recurring: data.recurring, installments: installments, now: now, days: 45)
            .filter { !$0.isIncome && $0.kind == .installment }
        for e in instEvents.prefix(6) {
            let days = DateKey.calendar.dateComponents([.day], from: today, to: DateKey.calendar.startOfDay(for: DateKey.date(from: e.date))).day ?? 0
            deadlines.append(AssetDeadlineV6(id: "event-\(e.id)", title: e.title, dateKey: e.date, daysLeft: days,
                                            amount: e.amount, icon: e.icon, isCard: false,
                                            detail: "分期自动扣款 · 剩余 \(max(0, days)) 天"))
        }
        deadlines.sort { ($0.daysLeft, $0.dateKey) < ($1.daysLeft, $1.dateKey) }
        let cardUtil = cards.reduce(0.0) { $0 + $1.utilization } / Double(max(1, cards.count))

        return AssetV6Snapshot(
            netWorth: net, assets: assets, liabilities: liabilities,
            cash: cash, investments: invValue, receivables: recv, creditDebt: creditDebt, payables: pay,
            accountLines: lines, allocations: allocations, creditCards: cards,
            installments: instLines, deadlines: Array(deadlines.prefix(8)),
            hiddenCount: lines.filter(\.isHidden).count, cardUtilization: cardUtil
        )
    }

    /// 提前还款模拟：在现有月供基础上每月多还 extraMonthly，比较还清月数与总利息
    static func prepayPlan(balance: Double, aprPercent: Double, monthlyPayment: Double, extraMonthly: Double) -> PrepayResultV6? {
        guard let base = CreditCardEngine.payoffPlan(balance: balance, aprPercent: aprPercent, monthlyPayment: monthlyPayment) else { return nil }
        let extra = max(0, extraMonthly)
        guard let boosted = CreditCardEngine.payoffPlan(balance: balance, aprPercent: aprPercent, monthlyPayment: monthlyPayment + extra) else { return nil }
        return PrepayResultV6(
            baselineMonths: base.months, newMonths: boosted.months,
            monthsSaved: max(0, base.months - boosted.months),
            baselineInterest: base.totalInterest, newInterest: boosted.totalInterest,
            interestSaved: Money.round2(max(0, base.totalInterest - boosted.totalInterest))
        )
    }

    static func mortgagePlan(principal: Double, aprPercent: Double, years: Int, extraMonthly: Double) -> PrepayResultV6? {
        let months = max(1, years * 12)
        let p = Money.round2(max(0, principal))
        guard p > 0 else { return nil }
        let r = max(0, aprPercent) / 100 / 12
        let monthly: Double
        if r <= 0 {
            monthly = p / Double(months)
        } else {
            monthly = p * r / (1 - pow(1 + r, -Double(months)))
        }
        return prepayPlan(balance: p, aprPercent: aprPercent, monthlyPayment: Money.round2(monthly), extraMonthly: extraMonthly)
    }

    /// 分期真实年化：输入本金、每期还款、期数，返回 IRR 年化结果
    static func installmentQuote(principal: Double, monthlyPayment: Double, months: Int) -> InstallmentCost? {
        FinanceTools.installmentCost(principal: principal, monthlyPayment: monthlyPayment, months: months)
    }

    static func installmentQuoteFromFee(principal: Double, totalFee: Double, months: Int) -> InstallmentCost? {
        FinanceTools.installmentCostFromFee(principal: principal, totalFee: totalFee, months: months)
    }

    static func encodeCardMeta(_ meta: [String: CardMetaV6]) -> Data {
        (try? JSONEncoder().encode(meta)) ?? Data()
    }

    static func decodeCardMeta(_ raw: Data) -> [String: CardMetaV6] {
        (try? JSONDecoder().decode([String: CardMetaV6].self, from: raw)) ?? [:]
    }

    static func encodeHidden(_ ids: Set<String>) -> Data {
        (try? JSONEncoder().encode(Array(ids).sorted())) ?? Data()
    }

    static func decodeHidden(_ raw: Data) -> Set<String> {
        Set((try? JSONDecoder().decode([String].self, from: raw)) ?? [])
    }
}