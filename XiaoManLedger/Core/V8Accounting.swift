import Foundation

// MARK: - v8.0 工程 1：复式记账与多币种财务内核
// 设计原则：不修改 LedgerData 持久化结构（保持 iOS 18–27 与旧备份 100% 兼容），
// 从现有单式流水实时派生「有借必有贷、借贷必相等」的复式日记账，并提供试算平衡、
// 资产负债表、损益表、账户对账、多币种敞口、操作审计日志与旧数据迁移体检。

enum JournalSideV8: String, Codable, Hashable, Sendable {
    case debit = "借"
    case credit = "贷"
}

enum JournalAccountTypeV8: String, Codable, CaseIterable, Hashable, Sendable {
    case asset = "资产"
    case liability = "负债"
    case equity = "权益"
    case income = "收入"
    case expense = "费用"
}

struct JournalLineV8: Identifiable, Codable, Hashable, Sendable {
    var id: String
    var accountCode: String
    var accountName: String
    var accountType: JournalAccountTypeV8
    var side: JournalSideV8
    var amount: Double
}

struct JournalEntryV8: Identifiable, Codable, Hashable, Sendable {
    var id: String
    var date: String
    var memo: String
    var sourceKind: String
    var sourceId: String?
    var lines: [JournalLineV8]
    var debitTotal: Double
    var creditTotal: Double

    var isBalanced: Bool { abs(debitTotal - creditTotal) < 0.005 }
}

struct TrialBalanceRowV8: Identifiable, Codable, Hashable, Sendable {
    var id: String { accountCode }
    var accountCode: String
    var accountName: String
    var accountType: JournalAccountTypeV8
    var debit: Double
    var credit: Double
    /// 借方为正、贷方为负的账面差额
    var signedBalance: Double { Money.round2(debit - credit) }
    /// 按账户正常余额方向展示的正数余额
    var normalBalance: Double {
        switch accountType {
        case .asset, .expense: return Money.round2(debit - credit)
        case .liability, .equity, .income: return Money.round2(credit - debit)
        }
    }
}

struct AccountingReportV8: Sendable, Equatable {
    var entries: [JournalEntryV8]
    var trialBalance: [TrialBalanceRowV8]
    var totalDebit: Double
    var totalCredit: Double
    var isBalanced: Bool
    var totalAssets: Double
    var totalLiabilities: Double
    var totalEquity: Double
    var totalIncome: Double
    var totalExpenses: Double
    var netProfit: Double
    /// 资产 −（负债 + 权益 + 本期净利润），恒等应为 0
    var accountingEquationGap: Double
    var entryCount: Int { entries.count }
}

enum DoubleEntryV8 {
    static let openingEquityCode = "3001-opening"
    static let openingEquityName = "期初权益"

    static func assetCode(accountId: String, type: AccountKind) -> String {
        if accountId == Vault.id { return "1100-\(accountId)" }
        switch type {
        case .cash: return "1001-\(accountId)"
        case .debit: return "1002-\(accountId)"
        case .virtual: return "1003-\(accountId)"
        case .credit: return "2001-\(accountId)"
        }
    }

    static func accountType(for accountId: String, in data: LedgerData) -> JournalAccountTypeV8 {
        if let acc = data.account(accountId), acc.isCredit { return .liability }
        return .asset
    }

    static func accountName(for accountId: String, in data: LedgerData) -> String {
        if accountId == Vault.id { return data.account(Vault.id)?.name ?? Vault.name }
        return data.account(accountId)?.name ?? "账户 \(accountId)"
    }

    private static func categoryCode(_ categoryId: String?, type: TxType, in data: LedgerData) -> String {
        let isIncome = (type == .income) || (data.category(categoryId)?.type == .income)
        let prefix = isIncome ? "4100" : "5100"
        return "\(prefix)-\(categoryId ?? "uncategorized")"
    }

    private static func categoryName(_ categoryId: String?, type: TxType, in data: LedgerData) -> String {
        let isIncome = (type == .income) || (data.category(categoryId)?.type == .income)
        let raw = data.category(categoryId)?.name ?? "未分类"
        return "\(isIncome ? "收入" : "费用")·\(raw)"
    }

    private static func inflowLine(txId: String, accountId: String, amount: Double, in data: LedgerData) -> JournalLineV8 {
        let isLiability = accountType(for: accountId, in: data) == .liability
        let type: AccountKind = data.account(accountId)?.type ?? (accountId == Vault.id ? .debit : .virtual)
        return JournalLineV8(
            id: "\(txId)-in", accountCode: assetCode(accountId: accountId, type: type),
            accountName: accountName(for: accountId, in: data),
            accountType: isLiability ? .liability : .asset,
            side: .debit, amount: Money.round2(amount)
        )
    }

    private static func outflowLine(txId: String, accountId: String, amount: Double, in data: LedgerData) -> JournalLineV8 {
        let isLiability = accountType(for: accountId, in: data) == .liability
        let type: AccountKind = data.account(accountId)?.type ?? (accountId == Vault.id ? .debit : .virtual)
        return JournalLineV8(
            id: "\(txId)-out", accountCode: assetCode(accountId: accountId, type: type),
            accountName: accountName(for: accountId, in: data),
            accountType: isLiability ? .liability : .asset,
            side: .credit, amount: Money.round2(amount)
        )
    }

    private static func categoryLine(txId: String, categoryId: String?, type: TxType, amount: Double, in data: LedgerData) -> JournalLineV8 {
        let isIncome = (type == .income) || (data.category(categoryId)?.type == .income)
        return JournalLineV8(
            id: "\(txId)-cat", accountCode: categoryCode(categoryId, type: type, in: data),
            accountName: categoryName(categoryId, type: type, in: data),
            accountType: isIncome ? .income : .expense,
            side: isIncome ? .credit : .debit, amount: Money.round2(amount)
        )
    }

    private static func makeEntry(id: String, date: String, memo: String, kind: String, sourceId: String?, lines rawLines: [JournalLineV8]) -> JournalEntryV8 {
        let lines = rawLines.filter { $0.amount > 0.0001 }
        let debit = Money.round2(lines.filter { $0.side == .debit }.reduce(0) { $0 + $1.amount })
        let credit = Money.round2(lines.filter { $0.side == .credit }.reduce(0) { $0 + $1.amount })
        return JournalEntryV8(id: id, date: date, memo: memo, sourceKind: kind, sourceId: sourceId,
                              lines: lines, debitTotal: debit, creditTotal: credit)
    }

    static func journal(data: LedgerData) -> [JournalEntryV8] {
        var entries: [JournalEntryV8] = []

        // 1) 期初余额 → 期初权益
        for account in data.accounts where abs(account.initial) > 0.0001 {
            let initial = Money.round2(account.initial)
            let code = assetCode(accountId: account.id, type: account.type)
            let name = accountName(for: account.id, in: data)
            if initial > 0 {
                let lines = [
                    JournalLineV8(id: "open-\(account.id)-d", accountCode: code, accountName: name,
                                  accountType: account.isCredit ? .liability : .asset, side: .debit, amount: initial),
                    JournalLineV8(id: "open-\(account.id)-c", accountCode: openingEquityCode, accountName: openingEquityName,
                                  accountType: .equity, side: .credit, amount: initial)
                ]
                entries.append(makeEntry(id: "open-\(account.id)", date: "1970-01-01",
                                         memo: "期初余额 · \(name)", kind: "opening", sourceId: account.id, lines: lines))
            } else {
                let absValue = Money.round2(-initial)
                let lines = [
                    JournalLineV8(id: "open-\(account.id)-d", accountCode: openingEquityCode, accountName: openingEquityName,
                                  accountType: .equity, side: .debit, amount: absValue),
                    JournalLineV8(id: "open-\(account.id)-c", accountCode: code, accountName: name,
                                  accountType: .liability, side: .credit, amount: absValue)
                ]
                entries.append(makeEntry(id: "open-\(account.id)", date: "1970-01-01",
                                         memo: "期初余额 · \(name)", kind: "opening", sourceId: account.id, lines: lines))
            }
        }

        // 2) 每笔流水 → 标准复式分录
        let ordered = data.transactions.sorted { lhs, rhs in
            if lhs.date != rhs.date { return lhs.date < rhs.date }
            if lhs.createdAt != rhs.createdAt { return lhs.createdAt < rhs.createdAt }
            return lhs.id < rhs.id
        }
        for tx in ordered {
            let amount = Money.round2(abs(tx.amount))
            guard amount > 0.0001 else { continue }
            var lines: [JournalLineV8] = []
            switch tx.type {
            case .expense:
                lines.append(categoryLine(txId: tx.id, categoryId: tx.categoryId, type: .expense, amount: amount, in: data))
                lines.append(outflowLine(txId: tx.id, accountId: tx.accountId, amount: amount, in: data))
            case .income:
                lines.append(inflowLine(txId: tx.id, accountId: tx.accountId, amount: amount, in: data))
                lines.append(categoryLine(txId: tx.id, categoryId: tx.categoryId, type: .income, amount: amount, in: data))
            case .transfer:
                lines.append(outflowLine(txId: tx.id, accountId: tx.accountId, amount: amount, in: data))
                let destination = tx.toAccountId ?? ""
                lines.append(inflowLine(txId: tx.id, accountId: destination, amount: amount, in: data))
            }
            entries.append(makeEntry(id: "tx-\(tx.id)", date: tx.date,
                                     memo: tx.note.isEmpty ? TxTypeTitleV8.title(tx.type) : tx.note,
                                     kind: "transaction", sourceId: tx.id, lines: lines))
        }
        return entries
    }

    static func trialBalance(entries: [JournalEntryV8]) -> [TrialBalanceRowV8] {
        struct Bucket {
            var code: String
            var name: String
            var type: JournalAccountTypeV8
            var debit = 0.0
            var credit = 0.0
        }
        var map: [String: Bucket] = [:]
        var order: [String] = []
        for entry in entries {
            for line in entry.lines {
                if map[line.accountCode] == nil {
                    map[line.accountCode] = Bucket(code: line.accountCode, name: line.accountName, type: line.accountType)
                    order.append(line.accountCode)
                }
                if line.side == .debit { map[line.accountCode]!.debit += line.amount }
                else { map[line.accountCode]!.credit += line.amount }
            }
        }
        return order.compactMap { code in
            guard let b = map[code] else { return nil }
            return TrialBalanceRowV8(accountCode: b.code, accountName: b.name, accountType: b.type,
                                     debit: Money.round2(b.debit), credit: Money.round2(b.credit))
        }
    }

    static func report(data: LedgerData) -> AccountingReportV8 {
        let entries = journal(data: data)
        let trial = trialBalance(entries: entries)
        let totalDebit = Money.round2(trial.reduce(0) { $0 + $1.debit })
        let totalCredit = Money.round2(trial.reduce(0) { $0 + $1.credit })
        func sum(_ type: JournalAccountTypeV8) -> Double {
            Money.round2(trial.filter { $0.accountType == type }.reduce(0) { $0 + $1.normalBalance })
        }
        let assets = sum(.asset)
        let liabilities = sum(.liability)
        let equity = sum(.equity)
        let income = sum(.income)
        let expenses = sum(.expense)
        let netProfit = Money.round2(income - expenses)
        let gap = Money.round2(assets - (liabilities + equity + netProfit))
        return AccountingReportV8(
            entries: entries, trialBalance: trial,
            totalDebit: totalDebit, totalCredit: totalCredit,
            isBalanced: abs(totalDebit - totalCredit) < 0.005,
            totalAssets: assets, totalLiabilities: liabilities, totalEquity: equity,
            totalIncome: income, totalExpenses: expenses, netProfit: netProfit,
            accountingEquationGap: gap
        )
    }
}

private enum TxTypeTitleV8 {
    static func title(_ type: TxType) -> String {
        switch type {
        case .expense: return "支出"
        case .income: return "收入"
        case .transfer: return "转账"
        }
    }
}

// MARK: - 账户对账

struct ReconciliationV8: Identifiable, Codable, Hashable, Sendable {
    var id: String { accountId }
    var accountId: String
    var accountName: String
    var bookBalance: Double
    var statementBalance: Double
    var difference: Double
    var isMatched: Bool { abs(difference) < 0.005 }
    var checkedAt: Date
}

enum AccountReconciliationV8 {
    static func reconcile(account: LedgerAccount, statementBalance: Double, data: LedgerData, now: Date = Date()) -> ReconciliationV8 {
        let book = LedgerMath.accountBalance(account, in: data.transactions)
        let statement = Money.round2(statementBalance)
        return ReconciliationV8(accountId: account.id, accountName: account.name,
                                bookBalance: book, statementBalance: statement,
                                difference: Money.round2(statement - book), checkedAt: now)
    }

    static func reconcileAll(data: LedgerData, statementBalances: [String: Double], now: Date = Date()) -> [ReconciliationV8] {
        let accounts = data.accounts.isEmpty ? [] : data.accounts
        return accounts.compactMap { acc in
            guard let statement = statementBalances[acc.id] else { return nil }
            return reconcile(account: acc, statementBalance: statement, data: data, now: now)
        }
    }
}

// MARK: - 多币种敞口与汇兑损益

struct CurrencyPositionV8: Identifiable, Codable, Hashable, Sendable {
    var id: String { currency }
    var currency: String
    var txCount: Int
    var originalNet: Double
    var convertedNet: Double
    var weightedRate: Double
    var latestRate: Double
    var revaluationDifference: Double
}

struct MultiCurrencyReportV8: Sendable, Equatable {
    var baseCurrency: String = "CNY"
    var positions: [CurrencyPositionV8]
    var totalConvertedNet: Double
    var totalRevaluedNet: Double
    var totalRevaluationDifference: Double
    var foreignTxCount: Int
}

enum MultiCurrencyV8 {
    static func report(data: LedgerData, rates: [String: Double] = [:]) -> MultiCurrencyReportV8 {
        struct Bucket {
            var currency: String
            var count = 0
            var originalNet = 0.0
            var convertedNet = 0.0
            var originalAbs = 0.0
            var convertedAbs = 0.0
        }
        var buckets: [String: Bucket] = [:]
        for tx in data.transactions {
            guard let rawCurrency = tx.currency?.uppercased(), !rawCurrency.isEmpty, rawCurrency != "CNY",
                  let original = tx.originalAmount, original > 0.0001, tx.amount > 0.0001, tx.type != .transfer else { continue }
            let sign = tx.type == .income ? 1.0 : -1.0
            var b = buckets[rawCurrency] ?? Bucket(currency: rawCurrency)
            b.count += 1
            b.originalNet += sign * original
            b.convertedNet += sign * tx.amount
            b.originalAbs += original
            b.convertedAbs += tx.amount
            buckets[rawCurrency] = b
        }
        var positions: [CurrencyPositionV8] = []
        for currency in buckets.keys.sorted() {
            let b = buckets[currency]!
            let weighted = b.originalAbs > 0 ? b.convertedAbs / b.originalAbs : 0
            let latest = (rates[currency] ?? weighted)
            let revalued = b.originalNet * latest
            positions.append(CurrencyPositionV8(
                currency: currency, txCount: b.count,
                originalNet: Money.round2(b.originalNet),
                convertedNet: Money.round2(b.convertedNet),
                weightedRate: (weighted * 10000).rounded() / 10000,
                latestRate: latest,
                revaluationDifference: Money.round2(revalued - b.convertedNet)
            ))
        }
        let converted = Money.round2(positions.reduce(0) { $0 + $1.convertedNet })
        let diff = Money.round2(positions.reduce(0) { $0 + $1.revaluationDifference })
        return MultiCurrencyReportV8(
            positions: positions,
            totalConvertedNet: converted,
            totalRevaluedNet: Money.round2(converted + diff),
            totalRevaluationDifference: diff,
            foreignTxCount: positions.reduce(0) { $0 + $1.txCount }
        )
    }
}

// MARK: - 操作审计日志（可追溯 + 回收站删除事件）

struct AuditEventV8: Identifiable, Codable, Hashable, Sendable {
    var id: String
    var occurredAt: Date
    var date: String
    var kind: String
    var amount: Double
    var accountName: String
    var memo: String
    var deleted: Bool
}

enum LedgerAuditLogV8 {
    static func events(data: LedgerData, deletedAt: [String: Date] = [:]) -> [AuditEventV8] {
        var out: [AuditEventV8] = []
        for tx in data.transactions {
            out.append(AuditEventV8(
                id: tx.id, occurredAt: tx.createdAt, date: tx.date,
                kind: "新增 · \(TxTypeTitleV8.title(tx.type))", amount: tx.amount,
                accountName: data.accountName(tx.accountId), memo: tx.note, deleted: false
            ))
        }
        for (id, when) in deletedAt {
            out.append(AuditEventV8(
                id: "deleted-\(id)", occurredAt: when, date: DateKey.key(from: when),
                kind: "删除（已进回收站）", amount: 0, accountName: "回收站", memo: id, deleted: true
            ))
        }
        return out.sorted { $0.occurredAt > $1.occurredAt }
    }

    static func summary(events: [AuditEventV8]) -> String {
        let adds = events.filter { !$0.deleted }.count
        let deletes = events.filter(\.deleted).count
        return "共 \(events.count) 条操作记录 · 新增 \(adds) · 删除 \(deletes)"
    }
}

// MARK: - 月结账本

struct PeriodCloseV8: Codable, Hashable, Identifiable, Sendable {
    var id: String { ym }
    var ym: String
    var closedAt: Date
    var income: Double
    var expense: Double
    var netProfit: Double
    var txCount: Int
}

enum PeriodCloseBookV8 {
    static let defaultsKey = "xm.v8.closedPeriods"

    static func summary(for ym: String, data: LedgerData) -> PeriodCloseV8 {
        let txs = data.transactions.filter { $0.ym == ym }
        let income = Money.round2(txs.filter { $0.type == .income }.reduce(0) { $0 + $1.amount })
        let expense = Money.round2(txs.filter { $0.type == .expense }.reduce(0) { $0 + $1.amount })
        return PeriodCloseV8(ym: ym, closedAt: Date(), income: income, expense: expense,
                             netProfit: Money.round2(income - expense), txCount: txs.count)
    }

    static func load(defaults: UserDefaults = .standard) -> [PeriodCloseV8] {
        guard let raw = defaults.data(forKey: defaultsKey),
              let list = try? JSONDecoder().decode([PeriodCloseV8].self, from: raw) else { return [] }
        return list.sorted { $0.ym > $1.ym }
    }

    @discardableResult
    static func close(ym: String, data: LedgerData, now: Date = Date(), defaults: UserDefaults = .standard) -> PeriodCloseV8 {
        var item = summary(for: ym, data: data)
        item.closedAt = now
        var list = load(defaults: defaults).filter { $0.ym != ym }
        list.append(item)
        list.sort { $0.ym > $1.ym }
        if let raw = try? JSONEncoder().encode(list) { defaults.set(raw, forKey: defaultsKey) }
        return item
    }

    static func isClosed(_ ym: String, defaults: UserDefaults = .standard) -> Bool {
        load(defaults: defaults).contains { $0.ym == ym }
    }
}

// MARK: - 旧数据迁移体检

struct MigrationReportV8: Sendable, Equatable {
    var sourceSchema: Int
    var targetSchema: Int
    var decoded: Bool
    var transactionCount: Int
    var accountCount: Int
    var legacyWithoutCurrency: Int
    var foreignCurrencyCount: Int
    var warnings: [String]
    var isHealthy: Bool { decoded && warnings.isEmpty }
}

enum LedgerMigrationV8 {
    static func inspect(raw: Data) -> MigrationReportV8 {
        do {
            let data = try JSONDecoder().decode(LedgerData.self, from: raw)
            let foreign = data.transactions.filter { ($0.currency ?? "CNY").uppercased() != "CNY" }
            let legacy = data.transactions.filter { $0.currency == nil || $0.originalAmount == nil }.count
            var warnings: [String] = []
            if data.transactions.isEmpty { warnings.append("账本暂无流水") }
            if data.schemaVersion > SyncBundle.currentSchemaVersion { warnings.append("未知结构版本") }
            return MigrationReportV8(
                sourceSchema: data.schemaVersion, targetSchema: data.schemaVersion,
                decoded: true, transactionCount: data.transactions.count,
                accountCount: data.accounts.count, legacyWithoutCurrency: legacy,
                foreignCurrencyCount: foreign.count, warnings: warnings
            )
        } catch {
            return MigrationReportV8(
                sourceSchema: 0, targetSchema: 0, decoded: false,
                transactionCount: 0, accountCount: 0, legacyWithoutCurrency: 0,
                foreignCurrencyCount: 0, warnings: ["解码失败：\(error.localizedDescription)"]
            )
        }
    }
}