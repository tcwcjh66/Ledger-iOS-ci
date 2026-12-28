import Foundation
import Observation
#if canImport(WidgetKit)
import WidgetKit
#endif

struct ToastMessage: Identifiable, Equatable {
    enum Style { case info, success, warning }
    let id = UUID()
    var text: String
    var style: Style = .info
}

enum GoalMoveResult: Equatable {
    case ok(completed: Bool)
    case insufficient(message: String)
    case failure(message: String)
}

/// 应用唯一状态仓库（@Observable）：
/// - 内存里持有不可变语义的 LedgerData 值类型，所有修改先改值、再整体提交；
/// - 通过 LedgerRepository 持久化，通过 SnapshotStore 向小组件广播快照；
/// - 所有业务规则都在 Core 的纯函数或本类的方法里，UI 只负责展示与调用。
@MainActor
@Observable
final class LedgerStore {

    private(set) var data: LedgerData
    var toast: ToastMessage? = nil

    private let repository: LedgerRepository
    private var toastTask: Task<Void, Never>? = nil
    private let nowProvider: () -> Date

    // MARK: v3.1 账本架（多账本 / 借还款 / 分期 / 汇率覆盖）
    private let bookFileURL: URL?
    private let autoBackupDir: URL?
    private(set) var books: [LedgerBook] = []
    private(set) var activeBookId: String = BookFactory.defaultId
    private(set) var debts: [Debt] = []
    private(set) var installments: [InstallmentPlan] = []
    private(set) var fxOverrides: [String: Double] = [:]
    private var payloads: [String: LedgerData] = [:]
    // MARK: v3.2 账单贴纸 / 心情
    private(set) var decorations: [String: TxDecoration] = [:]
    private let decorationURL: URL?
    // MARK: v3.3 存钱挑战 / 报销退款 / 汇率目标
    private(set) var challenges: SavingsChallengeState = SavingsChallengeState()
    private let challengeURL: URL?
    private(set) var reimbursements: [String: ReimburseStatus] = [:]
    private let reimburseURL: URL?
    private(set) var fxTargets: [String: Double] = [:]
    static let fxTargetsKey = "xm.fx.targets"
    // MARK: v3.4 信封预算滚动 / 商户纠错记忆
    private(set) var envelopeCarry: [String: Double] = [:]
    private var envelopeLastYM: String = ""
    private let envelopeURL: URL?
    private(set) var merchantRules: [MerchantRule] = []
    private(set) var lastMergeReport: MergeReport?
    // MARK: v3.5 投资资产 / 云同步版本号
    private(set) var investments: [InvestmentHolding] = []
    private let investmentURL: URL?
    /// 任何会落盘的改动（流水 / 投资）都会 +1，供根视图触发自动云同步
    private(set) var revision: Int = 0
    // MARK: v3.6 投资交易 / 家庭 2.0 / 自动规则 / 预算 3.0 / 数据搬家
    private(set) var investmentTrades: [InvestmentTrade] = []
    private let investmentTradeURL: URL?
    private(set) var familyState: FamilyLedgerState = FamilyLedgerState()
    private let familyURL: URL?
    private(set) var automationRules: [AutomationRule] = []
    private let rulesURL: URL?
    private(set) var budgetPlan: BudgetPlan = BudgetPlan(year: Int(DateKey.currentYM().prefix(4)) ?? 2026)
    private let budgetPlanURL: URL?
    private(set) var lastMigrationIDs: [String] = []
    // MARK: v3.7 汇率历史 / 债务规划元数据
    private(set) var fxHistory: [FXRateSnapshot] = []
    private let fxHistoryURL: URL?
    private(set) var debtMeta: [String: DebtMeta] = [:]
    private let debtMetaURL: URL?
    // MARK: v3.9 账单回收站
    private(set) var recycled: [DeletedTx] = []
    private let trashURL: URL?
    // MARK: v3.8 智能记账撤销 / 规则沙盒撤销
    private(set) var lastSmartEntryIDs: [String] = []
    private(set) var ruleUndoTransactions: [Tx]? = nil
    // MARK: v7.4 规则 2.0 撤销 / CSV 导入批次撤销
    private var smartRuleUndoV74: [String: String?]? = nil
    private(set) var lastCSVImportIDsV74: [String] = []
    static let keepSampleKey = "xm.keepSampleOnLaunch"
    @ObservationIgnored private var suppressNextFunCelebration = false

    /// 重置示例 / 清空全部会一次性生成或移除几百笔流水，不应触发成就解锁弹层挡住页面
    func consumeFunCelebrationSuppression() -> Bool {
        let value = suppressNextFunCelebration
        suppressNextFunCelebration = false
        return value
    }

    init(repository: LedgerRepository, now: @escaping () -> Date = { Date() }, bookFileURL: URL? = nil, autoBackupDir: URL? = nil) {
        self.repository = repository
        self.nowProvider = now
        self.bookFileURL = bookFileURL
        self.autoBackupDir = autoBackupDir ?? bookFileURL?.deletingLastPathComponent().appendingPathComponent("AutoBackups", isDirectory: true)
        self.decorationURL = bookFileURL?.deletingLastPathComponent().appendingPathComponent("Decorations.json")
        self.challengeURL = bookFileURL?.deletingLastPathComponent().appendingPathComponent("Challenges.json")
        self.reimburseURL = bookFileURL?.deletingLastPathComponent().appendingPathComponent("Reimbursements.json")
        self.envelopeURL = bookFileURL?.deletingLastPathComponent().appendingPathComponent("Envelopes.json")
        self.investmentURL = bookFileURL?.deletingLastPathComponent().appendingPathComponent("Investments.json")
        self.investmentTradeURL = bookFileURL?.deletingLastPathComponent().appendingPathComponent("InvestmentTrades.json")
        self.familyURL = bookFileURL?.deletingLastPathComponent().appendingPathComponent("Family.json")
        self.rulesURL = bookFileURL?.deletingLastPathComponent().appendingPathComponent("AutomationRules.json")
        self.budgetPlanURL = bookFileURL?.deletingLastPathComponent().appendingPathComponent("BudgetPlan.json")
        self.fxHistoryURL = bookFileURL?.deletingLastPathComponent().appendingPathComponent("FXHistory.json")
        self.debtMetaURL = bookFileURL?.deletingLastPathComponent().appendingPathComponent("DebtMeta.json")
        self.trashURL = bookFileURL?.deletingLastPathComponent().appendingPathComponent("Trash.json")
        let now = now()
        let blank = Defaults.emptyState(now: now)
        if let loaded = try? repository.load(), !loaded.accounts.isEmpty {
            self.data = loaded
            // 老版本留下的示例账本：升级后首次启动自动转成空白账本，不再依赖用户点按钮
            if loaded.settings.isSample && !UserDefaults.standard.bool(forKey: LedgerStore.keepSampleKey) {
                var fresh = blank
                fresh.settings.nickname = loaded.settings.nickname
                self.data = fresh
            }
        } else {
            // 新用户默认从空白账本开始；想体验示例可在「我的 → 重置示例数据」手动载入
            self.data = blank
        }
        if let url = decorationURL, let raw = try? Data(contentsOf: url) {
            self.decorations = DecorationFile.decode(raw)
        }
        if let url = challengeURL, let raw = try? Data(contentsOf: url) {
            self.challenges = SavingsChallengeEngine.decode(raw)
        }
        if let url = reimburseURL, let raw = try? Data(contentsOf: url) {
            self.reimbursements = ReimburseFile.decode(raw).compactMapValues { ReimburseEngine.parse($0) }
        }
        if let raw = UserDefaults.standard.data(forKey: LedgerStore.fxTargetsKey),
           let dict = try? JSONDecoder().decode([String: Double].self, from: raw) {
            self.fxTargets = dict
        }
        if let url = envelopeURL, let raw = try? Data(contentsOf: url),
           let file = try? JSONDecoder().decode(EnvelopeCarryFile.self, from: raw) {
            self.envelopeCarry = file.carry
            self.envelopeLastYM = file.lastYM
        }
        if let raw = UserDefaults.standard.data(forKey: MerchantRuleBook.storageKey) {
            self.merchantRules = MerchantRuleBook.decode(raw)
        }
        if let url = investmentURL, let raw = try? Data(contentsOf: url) {
            self.investments = InvestmentFileCodec.decode(raw)
        }
        if let url = investmentTradeURL, let raw = try? Data(contentsOf: url) {
            self.investmentTrades = PortfolioFileCodec.decode(raw)
        }
        if let url = familyURL, let raw = try? Data(contentsOf: url) {
            self.familyState = FamilyFileCodec.decode(raw)
        }
        if let url = rulesURL, let raw = try? Data(contentsOf: url) {
            self.automationRules = AutomationRuleFileCodec.decode(raw)
        }
        if let url = fxHistoryURL, let raw = try? Data(contentsOf: url),
           let saved = try? JSONDecoder().decode([FXRateSnapshot].self, from: raw) {
            self.fxHistory = saved
        }
        if let url = debtMetaURL, let raw = try? Data(contentsOf: url),
           let saved = try? JSONDecoder().decode([String: DebtMeta].self, from: raw) {
            self.debtMeta = saved
        }
        if let url = trashURL, let raw = try? Data(contentsOf: url) {
            let cutoff = now.addingTimeInterval(-30 * 86400)
            self.recycled = RecycleBinCodec.decode(raw).filter { $0.deletedAt >= cutoff }
        }
        let currentYear = DateKey.year(of: DateKey.currentYM(now: now))
        if let url = budgetPlanURL, let raw = try? Data(contentsOf: url), let saved = BudgetPlanFileCodec.decode(raw) {
            self.budgetPlan = saved
        } else {
            self.budgetPlan = BudgetPlan(year: currentYear, annualTotal: Money.round2(max(0, self.data.settings.totalBudget * 12)))
        }
        bootstrapBooks(now: now)
        refreshRecurring(now: now, silent: true)
        rolloverEnvelopesIfNeeded(now: now)
        persist()
    }

    // MARK: 只读视图

    var accounts: [LedgerAccount] { data.accounts }
    var spendableAccounts: [LedgerAccount] { data.spendableAccounts }
    var categories: [LedgerCategory] { data.categories }
    var goals: [Goal] { data.goals }
    var recurring: [RecurringRule] { data.recurring }
    var settings: LedgerSettings { data.settings }

    var expenseCategories: [LedgerCategory] { data.categories.filter { $0.type == .expense } }
    var incomeCategories: [LedgerCategory] { data.categories.filter { $0.type == .income } }

    /// 按日期、时间倒序（账单页 / 首页最近账单）
    var sortedTransactions: [Tx] {
        data.transactions.sorted { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }
    }

    var vaultAccount: LedgerAccount? { data.accounts.first { $0.id == Vault.id } }

    func account(_ id: String) -> LedgerAccount? { data.accounts.first { $0.id == id } }
    func category(_ id: String?) -> LedgerCategory? { data.category(id) }
    func goal(_ id: String) -> Goal? { data.goal(id) }

    // MARK: 计算代理

    func balance(_ account: LedgerAccount) -> Double {
        LedgerMath.accountBalance(account, in: data.transactions)
    }

    func balance(accountId: String) -> Double {
        guard let a = account(accountId) else { return 0 }
        return balance(a)
    }

    func netWorth() -> NetWorth {
        LedgerMath.netWorth(accounts: data.accounts, txs: data.transactions)
    }

    func monthStats(_ ym: String) -> MonthStats {
        LedgerMath.monthStats(ym, txs: data.transactions)
    }

    func insights(_ ym: String) -> [Insight] {
        LedgerMath.insights(ym: ym, data: data, now: nowProvider())
    }

    func homeInsight(_ ym: String) -> Insight {
        LedgerMath.homeInsight(ym: ym, data: data, now: nowProvider())
    }

    func goalSaved(_ goalId: String) -> Double {
        LedgerMath.goalSaved(goalId: goalId, txs: data.transactions)
    }

    func goalsSummary() -> GoalsSummary {
        LedgerMath.goalsSummary(goals: data.goals, txs: data.transactions)
    }

    func monthlyTrend(endYM: String, months: Int = 6) -> [(ym: String, expense: Double, income: Double)] {
        LedgerMath.monthlyTrend(endYM: endYM, months: months, txs: data.transactions)
    }

    // MARK: 流水

    /// 新建或编辑一笔流水。成功返回 nil，失败返回给用户看的原因。
    @discardableResult
    func saveTransaction(_ draft: TxDraft) -> String? {
        let amount = Money.round2(draft.amount)
        guard amount > 0 else { return "请输入正确的金额" }
        let dateKey = DateKey.key(from: draft.date)
        let note = draft.note.trimmingCharacters(in: .whitespacesAndNewlines)
        let snapshot = data
        let rollbackMessage = "保存失败：存储空间不足或账本文件不可写，本次操作未生效"

        if let editId = draft.id, let idx = data.transactions.firstIndex(where: { $0.id == editId }) {
            let old = data.transactions[idx]
            if old.goalId != nil {
                return "这是存钱目标的存取记录，请到「存钱目标」里操作"
            }
            switch draft.type {
            case .expense, .income:
                guard let acc = spendableAccounts.first(where: { $0.id == draft.accountId }) else { return "请选择账户" }
                guard data.categories.contains(where: { $0.id == draft.categoryId }) else { return "请选择分类" }
                data.transactions[idx].type = draft.type
                data.transactions[idx].amount = amount
                data.transactions[idx].categoryId = draft.categoryId
                data.transactions[idx].accountId = acc.id
                data.transactions[idx].toAccountId = nil
                data.transactions[idx].date = dateKey
                data.transactions[idx].note = note
            case .transfer:
                guard let from = spendableAccounts.first(where: { $0.id == draft.accountId }),
                      let to = spendableAccounts.first(where: { $0.id == draft.toAccountId }) else { return "请选择转出和转入账户" }
                guard from.id != to.id else { return "转出和转入账户不能相同" }
                data.transactions[idx].type = .transfer
                data.transactions[idx].amount = amount
                data.transactions[idx].categoryId = nil
                data.transactions[idx].accountId = from.id
                data.transactions[idx].toAccountId = to.id
                data.transactions[idx].date = dateKey
                data.transactions[idx].note = note
            }
            data.transactions[idx].createdAt = old.createdAt
            data.settings.lastAccountId = draft.accountId
            if draft.type == .expense {
                if old.categoryId != draft.categoryId || !note.isEmpty {
                    learnMerchantRule(note: note.isEmpty ? old.note : note, categoryId: draft.categoryId)
                }
            }
            guard commit() else {
                data = snapshot
                return rollbackMessage
            }
            showToast("已保存修改", style: .success)
            return nil
        }

        var tx = Tx(id: Self.newID("t_"), type: draft.type, amount: amount, categoryId: nil, accountId: draft.accountId,
                    toAccountId: nil, date: dateKey, note: note, goalId: nil, recurringId: nil, createdAt: nowProvider())
        switch draft.type {
        case .expense, .income:
            guard let acc = spendableAccounts.first(where: { $0.id == draft.accountId }) else { return "请选择账户" }
            guard let cat = data.categories.first(where: { $0.id == draft.categoryId }) else { return "请选择分类" }
            tx.accountId = acc.id
            tx.categoryId = cat.id
            if draft.type == .expense {
                let applied = AutomationRuleEngine.apply(rules: automationRules, type: .expense, amount: amount,
                                                          note: note, categoryId: cat.id, accountId: acc.id)
                if let cid = applied.categoryId, data.categories.contains(where: { $0.id == cid && $0.type == .expense }) {
                    tx.categoryId = cid
                }
                if let aid = applied.accountId, spendableAccounts.contains(where: { $0.id == aid }) {
                    tx.accountId = aid
                }
                tx.note = applied.note
                data.settings.lastAccountId = tx.accountId
                if !tx.note.isEmpty { learnMerchantRule(note: tx.note, categoryId: tx.categoryId ?? cat.id) }
            }
            data.transactions.append(tx)
            data.settings.lastAccountId = tx.accountId
            let finalCatName = data.category(tx.categoryId)?.name ?? cat.name
            guard commit() else {
                data = snapshot
                return rollbackMessage
            }
            showToast(tx.note != note ? "已记一笔 · \(finalCatName) \(Money.symbol(amount)) · 自动规则生效" : "已记一笔 · \(finalCatName) \(Money.symbol(amount))", style: .success)
        case .transfer:
            guard let from = spendableAccounts.first(where: { $0.id == draft.accountId }),
                  let to = spendableAccounts.first(where: { $0.id == draft.toAccountId }) else { return "请选择转出和转入账户" }
            guard from.id != to.id else { return "转出和转入账户不能相同" }
            tx.accountId = from.id
            tx.toAccountId = to.id
            data.transactions.append(tx)
            guard commit() else {
                data = snapshot
                return rollbackMessage
            }
            showToast("已转账 \(Money.symbol(amount))", style: .success)
        }
        return nil
    }

    @discardableResult
    func deleteTransaction(id: String) -> String? {
        guard let tx = data.transactions.first(where: { $0.id == id }) else { return "这笔账单不存在" }
        if tx.goalId != nil { return "存钱目标的存取记录，请到「存钱目标」里取回或删除目标" }
        data.transactions.removeAll { $0.id == id }
        recycled.removeAll { $0.tx.id == id }
        recycled.insert(DeletedTx(tx: tx, deletedAt: nowProvider()), at: 0)
        if recycled.count > 300 { recycled = Array(recycled.prefix(300)) }
        saveRecycleBin()
        SyncStateStoreV4.recordTombstone(entity: .transaction, entityId: id, at: nowProvider())
        commit()
        showToast("已移入回收站 · 我的 → 账单回收站可恢复", style: .info)
        return nil
    }

    // MARK: 回收站

    func restoreRecycled(id: String) -> String? {
        guard let idx = recycled.firstIndex(where: { $0.tx.id == id }) else { return "回收站里没有这笔账单" }
        let tx = recycled[idx].tx
        if !data.transactions.contains(where: { $0.id == tx.id }) {
            if tx.type == .transfer {
                guard let to = tx.toAccountId, account(tx.accountId) != nil, account(to) != nil else {
                    return "原转出或转入账户已不存在，无法恢复"
                }
            } else {
                guard account(tx.accountId) != nil else { return "原账户已不存在，无法恢复" }
                if let cat = tx.categoryId, category(cat) == nil { return "原分类已不存在，无法恢复" }
            }
            data.transactions.append(tx)
        }
        recycled.remove(at: idx)
        saveRecycleBin()
        SyncStateStoreV4.clearTombstone(entity: .transaction, entityId: tx.id)
        commit()
        showToast("已恢复这笔账单", style: .success)
        return nil
    }

    func permanentlyDeleteRecycled(id: String) {
        recycled.removeAll { $0.tx.id == id }
        saveRecycleBin()
        showToast("已彻底删除", style: .info)
    }

    func emptyRecycleBin() {
        recycled.removeAll()
        saveRecycleBin()
        showToast("回收站已清空", style: .info)
    }

    private func saveRecycleBin() {
        guard let url = trashURL else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? RecycleBinCodec.encode(recycled).write(to: url, options: .atomic)
    }

    // MARK: 存钱目标

    @discardableResult
    func saveGoal(id: String?, name: String, target: Double, icon: String, colorHex: String, deadline: Date?) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "给目标起个名字吧" }
        guard target > 0 else { return "目标金额要大于 0" }
        let deadlineKey = deadline.map { DateKey.key(from: $0) }
        if var existing = data.goals.first(where: { $0.id == id }) {
            existing.name = trimmed
            existing.target = Money.round2(target)
            existing.icon = icon
            existing.colorHex = colorHex
            existing.deadline = deadlineKey
            data.goals = data.goals.map { $0.id == existing.id ? existing : $0 }
            commit()
            showToast("目标已更新", style: .success)
        } else {
            let goal = Goal(id: Self.newID("g_"), name: trimmed, target: Money.round2(target), icon: icon,
                            colorHex: colorHex, deadline: deadlineKey, createdAt: nowProvider())
            data.goals.append(goal)
            commit()
            showToast("新目标已创建，开始存钱吧", style: .success)
        }
        return nil
    }

    func deleteGoal(id: String) {
        guard let goal = data.goals.first(where: { $0.id == id }) else { return }
        let refund = goalSaved(id)
        data.goals.removeAll { $0.id == id }
        if refund > 0 {
            let dest = spendableAccounts.first(where: { !$0.isCredit }) ?? spendableAccounts.first
            if let dest {
                ensureVault()
                data.transactions.append(Tx(
                    id: Self.newID("t_"), type: .transfer, amount: refund, categoryId: nil,
                    accountId: Vault.id, toAccountId: dest.id, date: DateKey.key(from: nowProvider()),
                    note: "目标取消退回 · \(goal.name)", goalId: nil, recurringId: nil, createdAt: nowProvider()
                ))
            }
        }
        cleanupVaultIfEmpty()
        commit()
        showToast(refund > 0 ? "目标已删除，已存金额已退回账户" : "目标已删除", style: .info)
    }

    func saveToGoal(goalId: String, amount: Double, fromAccountId: String) -> GoalMoveResult {
        let value = Money.round2(amount)
        guard value > 0 else { return .failure(message: "请输入要存入的金额") }
        guard let goal = data.goals.first(where: { $0.id == goalId }) else { return .failure(message: "目标不存在") }
        guard let from = spendableAccounts.first(where: { $0.id == fromAccountId }) else { return .failure(message: "请选择扣款账户") }
        let bal = balance(from)
        guard bal + 0.0001 >= value else {
            return .insufficient(message: "「\(from.name)」余额不足，只有 \(Money.symbol(max(0, bal)))")
        }
        let before = goalSaved(goalId)
        ensureVault()
        data.transactions.append(Tx(
            id: Self.newID("t_"), type: .transfer, amount: value, categoryId: nil,
            accountId: from.id, toAccountId: Vault.id, date: DateKey.key(from: nowProvider()),
            note: "存钱到「\(goal.name)」", goalId: goalId, recurringId: nil, createdAt: nowProvider()
        ))
        let after = goalSaved(goalId)
        let completed = before < goal.target && after >= goal.target
        commit()
        showToast(completed ? "目标达成啦 🎉" : "已存入 \(Money.symbol(value)) 到「\(goal.name)」", style: completed ? .success : .info)
        return .ok(completed: completed)
    }

    func withdrawFromGoal(goalId: String, amount: Double, toAccountId: String) -> GoalMoveResult {
        let value = Money.round2(amount)
        guard value > 0 else { return .failure(message: "请输入要取回的金额") }
        guard let goal = data.goals.first(where: { $0.id == goalId }) else { return .failure(message: "目标不存在") }
        guard let to = spendableAccounts.first(where: { $0.id == toAccountId }) else { return .failure(message: "请选择收款账户") }
        let saved = goalSaved(goalId)
        guard value <= saved + 0.0001 else { return .failure(message: "取回金额不能超过已存的 \(Money.symbol(saved))") }
        ensureVault()
        data.transactions.append(Tx(
            id: Self.newID("t_"), type: .transfer, amount: value, categoryId: nil,
            accountId: Vault.id, toAccountId: to.id, date: DateKey.key(from: nowProvider()),
            note: "从「\(goal.name)」取回", goalId: goalId, recurringId: nil, createdAt: nowProvider()
        ))
        commit()
        showToast("已取回 \(Money.symbol(value)) 到「\(to.name)」", style: .info)
        return .ok(completed: false)
    }

    // MARK: 账户

    private func ensureVault() {
        guard !data.accounts.contains(where: { $0.id == Vault.id }) else { return }
        data.accounts.append(LedgerAccount(id: Vault.id, name: Vault.name, type: .debit, icon: Vault.icon,
                                           colorHex: Vault.colorHex, initial: 0, creditLimit: 0))
    }

    private func cleanupVaultIfEmpty() {
        guard let vault = vaultAccount else { return }
        let savedTotal = data.goals.reduce(0.0) { $0 + goalSaved($1.id) }
        if savedTotal <= 0.0001, balance(vault) <= 0.0001, balance(vault) >= -0.0001 {
            data.accounts.removeAll { $0.id == Vault.id }
        }
    }

    @discardableResult
    func saveAccount(id: String?, name: String, type: AccountKind, icon: String, colorHex: String, initial: Double, creditLimit: Double) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "给账户起个名字吧" }
        if let existing = data.accounts.first(where: { $0.id == id }) {
            guard existing.id != Vault.id else { return "存钱罐由存钱目标自动管理，不需要编辑" }
            let updated = LedgerAccount(id: existing.id, name: trimmed, type: type, icon: icon, colorHex: colorHex,
                                        initial: Money.round2(initial), creditLimit: type == .credit ? max(0, Money.round2(creditLimit)) : 0)
            data.accounts = data.accounts.map { $0.id == existing.id ? updated : $0 }
            commit()
            showToast("账户已更新", style: .success)
        } else {
            let acc = LedgerAccount(id: Self.newID("a_"), name: trimmed, type: type, icon: icon, colorHex: colorHex,
                                    initial: Money.round2(initial), creditLimit: type == .credit ? max(0, Money.round2(creditLimit)) : 0)
            data.accounts.append(acc)
            commit()
            showToast("新账户已添加", style: .success)
        }
        return nil
    }

    @discardableResult
    func deleteAccount(id: String) -> String? {
        guard let acc = data.accounts.first(where: { $0.id == id }) else { return "账户不存在" }
        if acc.id == Vault.id {
            let savedTotal = data.goals.reduce(0.0) { $0 + goalSaved($1.id) }
            if savedTotal > 0.0001 {
                return "存钱罐里还有存钱目标的钱，请先到「存钱目标」取回或删除目标"
            }
        }
        let used = data.transactions.filter { $0.accountId == id || $0.toAccountId == id }.count
        if used > 0 { return "「\(acc.name)」还有 \(used) 笔相关账单，暂不能删除" }
        let remaining = spendableAccounts.filter { $0.id != id }
        if acc.id != Vault.id && remaining.isEmpty { return "至少保留一个资金账户" }
        data.accounts.removeAll { $0.id == id }
        if data.settings.lastAccountId == id { data.settings.lastAccountId = spendingFallbackAccountId() }
        commit()
        showToast("账户已删除", style: .info)
        return nil
    }

    private func spendingFallbackAccountId() -> String? {
        spendableAccounts.first?.id
    }

    // MARK: 分类

    @discardableResult
    func saveCategory(id: String?, name: String, icon: String, colorHex: String, type: CategoryKind, budget: Double) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "给分类起个名字吧" }
        if let existing = data.categories.first(where: { $0.id == id }) {
            let updated = LedgerCategory(id: existing.id, name: trimmed, icon: icon, colorHex: colorHex,
                                         type: existing.type, budget: existing.type == .expense ? max(0, Money.round2(budget)) : 0)
            data.categories = data.categories.map { $0.id == existing.id ? updated : $0 }
            commit()
            showToast("分类已更新", style: .success)
        } else {
            let cat = LedgerCategory(id: Self.newID("c_"), name: trimmed, icon: icon, colorHex: colorHex,
                                     type: type, budget: type == .expense ? max(0, Money.round2(budget)) : 0)
            data.categories.append(cat)
            commit()
            showToast("新分类已添加", style: .success)
        }
        return nil
    }

    @discardableResult
    func deleteCategory(id: String) -> String? {
        guard let cat = data.categories.first(where: { $0.id == id }) else { return "分类不存在" }
        let fallback = cat.type == .income ? "other_in" : "other"
        let target: String? = (fallback != id && data.categories.contains { $0.id == fallback }) ? fallback : nil
        for i in data.transactions.indices where data.transactions[i].categoryId == id {
            data.transactions[i].categoryId = target
        }
        data.categories.removeAll { $0.id == id }
        commit()
        showToast("分类已删除，相关账单归入「\(target != nil ? "其他" : "未分类")」", style: .info)
        return nil
    }

    // MARK: 预算

    func setTotalBudget(_ amount: Double) {
        data.settings.totalBudget = max(0, Money.round2(amount))
        commit()
        showToast("月度总预算已更新", style: .success)
    }

    func setCategoryBudget(categoryId: String, amount: Double) {
        guard let idx = data.categories.firstIndex(where: { $0.id == categoryId }) else { return }
        data.categories[idx].budget = max(0, Money.round2(amount))
        commit()
        showToast("「\(data.categories[idx].name)」预算已更新", style: .success)
    }

    func removeCategoryBudget(categoryId: String) {
        setCategoryBudget(categoryId: categoryId, amount: 0)
    }

    // MARK: 周期记账

    @discardableResult
    func saveRecurring(id: String?, type: TxType, amount: Double, categoryId: String, accountId: String, day: Int, note: String, enabled: Bool) -> String? {
        let value = Money.round2(amount)
        guard value > 0 else { return "请输入正确的金额" }
        guard type != .transfer else { return "周期记账仅支持支出或收入" }
        guard data.categories.contains(where: { $0.id == categoryId && $0.type.rawValue == type.rawValue }) else { return "请选择分类" }
        guard spendableAccounts.contains(where: { $0.id == accountId }) else { return "请选择账户" }
        let safeDay = min(max(1, day), 31)
        if let existing = data.recurring.first(where: { $0.id == id }) {
            let updated = RecurringRule(id: existing.id, type: type, amount: value, categoryId: categoryId, accountId: accountId,
                                        day: safeDay, note: note, enabled: enabled, sinceYM: existing.sinceYM, createdAt: existing.createdAt)
            data.recurring = data.recurring.map { $0.id == existing.id ? updated : $0 }
        } else {
            let rule = RecurringRule(id: Self.newID("r_"), type: type, amount: value, categoryId: categoryId, accountId: accountId,
                                     day: safeDay, note: note, enabled: enabled, sinceYM: DateKey.currentYM(now: nowProvider()), createdAt: nowProvider())
            data.recurring.append(rule)
        }
        refreshRecurring(now: nowProvider(), silent: true)
        commit()
        showToast("周期规则已保存", style: .success)
        return nil
    }

    func toggleRecurring(id: String, enabled: Bool) {
        guard let idx = data.recurring.firstIndex(where: { $0.id == id }) else { return }
        data.recurring[idx].enabled = enabled
        if enabled { refreshRecurring(now: nowProvider(), silent: true) }
        commit()
        showToast(enabled ? "已开启周期记账" : "已暂停周期记账", style: .info)
    }

    func deleteRecurring(id: String) {
        data.recurring.removeAll { $0.id == id }
        commit()
        showToast("周期规则已删除，已生成的账单会保留", style: .info)
    }

    /// 幂等地补生周期流水
    func refreshRecurring(now: Date = Date(), silent: Bool = false) {
        let added = RecurringEngine.materialize(
            rules: data.recurring,
            txs: data.transactions,
            sinceYM: data.settings.recurringSinceYM,
            todayKey: DateKey.key(from: now),
            currentYM: DateKey.currentYM(now: now)
        )
        if !added.isEmpty {
            data.transactions.append(contentsOf: added)
            if !silent { persist() }
        }
    }

    // MARK: 设置 / 示例数据

    func setNickname(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        data.settings.nickname = String(trimmed.prefix(12))
        commit()
    }

    // MARK: 偏好设置（安全 / 提醒 / 灵动岛）

    func setFaceIDLock(_ on: Bool) {
        data.settings.faceIDLock = on
        commit()
    }

    func setReminder(enabled: Bool, hour: Int) {
        data.settings.reminderEnabled = enabled
        data.settings.reminderHour = min(max(hour, 0), 23)
        commit()
    }

    func setLiveActivityEnabled(_ on: Bool) {
        data.settings.liveActivityEnabled = on
        commit()
    }

    func markBudgetAlert(_ ym: String) {
        data.settings.lastBudgetAlertYM = ym
        commit()
    }

    // MARK: 批量导入（账单 CSV / 截图 OCR）

    /// 批量入账：逐条校验金额、账户与分类，跳过无效项；最后只提交一次、只发一条 Toast。
    @discardableResult
    func importTransactions(_ drafts: [TxDraft]) -> (added: Int, skipped: Int) {
        var added = 0, skipped = 0
        let now = nowProvider()
        for draft in drafts {
            let amount = Money.round2(draft.amount)
            guard amount > 0 else { skipped += 1; continue }
            guard draft.type == .expense || draft.type == .income else { skipped += 1; continue }
            guard let acc = spendableAccounts.first(where: { $0.id == draft.accountId }) else { skipped += 1; continue }
            guard let cat = data.categories.first(where: { $0.id == draft.categoryId && $0.type == (draft.type == .income ? .income : .expense) }) else { skipped += 1; continue }
            var note = draft.note.trimmingCharacters(in: .whitespacesAndNewlines)
            var finalAcc = acc
            var finalCat = cat
            if draft.type == .expense {
                let applied = AutomationRuleEngine.apply(rules: automationRules, type: .expense, amount: amount,
                                                          note: note, categoryId: cat.id, accountId: acc.id)
                if let cid = applied.categoryId, let c = data.categories.first(where: { $0.id == cid && $0.type == .expense }) { finalCat = c }
                if let aid = applied.accountId, let a = spendableAccounts.first(where: { $0.id == aid }) { finalAcc = a }
                note = applied.note
            }
            let tx = Tx(id: Self.newID("t_"), type: draft.type, amount: amount, categoryId: finalCat.id, accountId: finalAcc.id,
                        toAccountId: nil, date: DateKey.key(from: draft.date), note: note, goalId: nil, recurringId: nil, createdAt: now)
            data.transactions.append(tx)
            added += 1
        }
        if added > 0 {
            commit()
            showToast("已导入 \(added) 笔账单\(skipped > 0 ? "，跳过 \(skipped) 笔" : "")", style: .success)
        } else if skipped > 0 {
            showToast("没有可导入的账单（\(skipped) 笔无效）", style: .warning)
        }
        return (added, skipped)
    }

    func clearSample() {
        suppressNextFunCelebration = true
        let nickname = data.settings.nickname
        let now = nowProvider()
        UserDefaults.standard.set(false, forKey: Self.keepSampleKey)
        data = Defaults.emptyState(now: now)
        data.settings.nickname = nickname
        // 清空全部可能与示例账本绑定的附加数据，避免只清首页流水、其他页面还残留示例
        decorations = [:]
        challenges = SavingsChallengeState()
        reimbursements = [:]
        fxTargets = [:]
        envelopeCarry = [:]
        envelopeLastYM = ""
        merchantRules = []
        investments = []
        investmentTrades = []
        familyState = FamilyLedgerState()
        automationRules = []
        fxHistory = []
        debtMeta = [:]
        debts = []
        installments = []
        fxOverrides = [:]
        recycled = []
        let year = Int(DateKey.currentYM(now: now).prefix(4)) ?? 2026
        budgetPlan = BudgetPlan(year: year, annualTotal: 24_000)
        UserDefaults.standard.removeObject(forKey: Self.fxTargetsKey)
        UserDefaults.standard.removeObject(forKey: MerchantRuleBook.storageKey)
        let urls: [URL?] = [decorationURL, challengeURL, reimburseURL, envelopeURL, investmentURL,
                            investmentTradeURL, familyURL, rulesURL, budgetPlanURL, fxHistoryURL, debtMetaURL, trashURL]
        for url in urls.compactMap({ $0 }) {
            try? FileManager.default.removeItem(at: url)
        }
        let saved = commit()
        showToast(saved ? "示例数据已清空，开始记你自己的账吧" : "示例数据已清空，但写入本地失败，请检查存储空间", style: saved ? .success : .warning)
    }

    func resetSample() {
        suppressNextFunCelebration = true
        let nickname = data.settings.nickname
        let now = nowProvider()
        UserDefaults.standard.set(true, forKey: Self.keepSampleKey)
        data = Defaults.sampleState(now: now)
        data.settings.nickname = nickname
        refreshRecurring(now: now, silent: true)
        commit()
        showToast("示例数据已重置", style: .success)
    }

    // MARK: - v4.0 数据安全 3.0：账本体检 + 一键修复（在类内调用私有 commit）

    @discardableResult
    func runDataSafetyRepair(now: Date = Date()) -> (before: DataAuditReport, fixed: Int) {
        let before = DataSafetyGuard.audit(data, now: now)
        var copy = data
        let fixed = DataSafetyGuard.repair(&copy, now: now)
        if fixed > 0 {
            data = copy
            let ok = commit()
            showToast(ok ? "已修复 \(fixed) 处账本异常" : "已修复但写入本地失败，请检查存储空间", style: ok ? .success : .warning)
        } else {
            showToast("账本很健康，没有需要修复的问题", style: .info)
        }
        return (before, fixed)
    }

    // MARK: 备份

    func exportJSON() -> Data? {
        try? BackupCodec.encodeJSON(data, pretty: true)
    }

    func exportJSONString() -> String {
        BackupCodec.encodeJSONString(data)
    }

    func exportCSV() -> String {
        BackupCodec.encodeCSV(data)
    }

    @discardableResult
    func importJSON(_ raw: Data) -> String? {
        do {
            let decoded = try BackupCodec.decodeJSON(raw)
            var restored = decoded
            if restored.settings.recurringSinceYM.isEmpty { restored.settings.recurringSinceYM = DateKey.currentYM(now: nowProvider()) }
            restored.schemaVersion = SyncBundle.currentSchemaVersion
            let snapshot = data
            data = restored
            refreshRecurring(now: nowProvider(), silent: true)
            guard commit() else {
                data = snapshot
                return "导入失败：存储空间不足或账本文件不可写，原账本已保留"
            }
            showToast("导入成功，共 \(data.transactions.count) 笔账单", style: .success)
            return nil
        } catch {
            return (error as? LocalizedError)?.errorDescription ?? "导入失败，请检查备份内容"
        }
    }

    // MARK: Toast

    func showToast(_ text: String, style: ToastMessage.Style = .info) {
        let message = ToastMessage(text: text, style: style)
        toast = message
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_300_000_000)
            guard !Task.isCancelled else { return }
            if self?.toast?.id == message.id { self?.toast = nil }
        }
    }

    // MARK: 持久化 & 小组件快照

    @discardableResult
    private func commit() -> Bool {
        persist()
    }

    @discardableResult
    private func persist() -> Bool {
        var ok = true
        do {
            try repository.save(data)
        } catch {
            ok = false
            showToast("保存失败：\(error.localizedDescription)", style: .warning)
        }
        payloads[activeBookId] = data
        saveShelfFile()
        writeAutoBackupIfNeeded()
        publishSnapshot()
        revision += 1
        return ok
    }

    func publishSnapshot(now: Date = Date()) {
        let snapshot = LedgerSnapshot.make(from: self, now: now)
        #if canImport(WidgetKit)
        if SnapshotStore.save(snapshot) {
            WidgetCenter.shared.reloadTimelines(ofKind: LedgerShared.widgetKind)
        }
        #endif
    }

    static func newID(_ prefix: String) -> String {
        prefix + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(10).lowercased()
    }
}

// MARK: - v3.1 多账本 / 借还款 / 分期订阅 / 多币种 / 自动备份

extension LedgerStore {

    // MARK: 账本架

    private func bootstrapBooks(now: Date) {
        if let url = bookFileURL, let shelf = BookShelfCodec.read(from: url), !shelf.books.isEmpty {
            books = shelf.books
            payloads = shelf.payloads
            debts = shelf.debts
            installments = shelf.installments
            fxOverrides = shelf.fxOverrides
            // 以 Ledger.json 为主库：主库里的当前账本永远优先于账本架里的旧快照，
            // 避免清空示例后账本架旧 payload 又把 606 笔示例数据“复活”。
            if shelf.books.contains(where: { $0.id == shelf.activeId }) {
                activeBookId = shelf.activeId
            } else if let first = shelf.books.first {
                activeBookId = first.id
                if let p = shelf.payloads[first.id], !p.accounts.isEmpty { data = p }
            }
            payloads[activeBookId] = data
        } else {
            let book = LedgerBook(id: BookFactory.defaultId, name: "日常账本", icon: "🏠", colorHex: "#5AB8FF", createdAt: now, archived: false)
            books = [book]
            activeBookId = book.id
            payloads = [book.id: data]
            saveShelfFile()
        }
    }

    private func saveShelfFile() {
        guard let url = bookFileURL else { return }
        let shelf = BookShelfFile(books: books, activeId: activeBookId, payloads: payloads,
                                  debts: debts, installments: installments, fxOverrides: fxOverrides)
        _ = BookShelfCodec.write(shelf, to: url)
    }

    var activeBook: LedgerBook? { books.first { $0.id == activeBookId } }

    /// 某个账本的一行摘要（用于账本架列表）
    func bookSummary(id: String) -> String {
        let d = id == activeBookId ? data : (payloads[id] ?? LedgerData())
        let income = d.transactions.filter { $0.type == .income }.count
        let expense = d.transactions.filter { $0.type == .expense }.count
        return "\(d.transactions.count) 笔流水（支出 \(expense) · 收入 \(income)）· 预算 \(Money.symbol(d.settings.totalBudget))"
    }
    var liveBooks: [LedgerBook] { books.filter { !$0.archived } }
    var archivedBooks: [LedgerBook] { books.filter { $0.archived } }

    /// 切换账本：保存当前账本快照 → 载入目标账本 → 整体写入 SwiftData
    @discardableResult
    func switchBook(id: String) -> String? {
        guard id != activeBookId else { return nil }
        guard let target = books.first(where: { $0.id == id }) else { return "账本不存在" }
        guard !target.archived else { return "这本账已经归档了，先取消归档再切换" }
        guard let next = payloads[id] else { return "账本数据缺失" }
        payloads[activeBookId] = data
        activeBookId = id
        data = next
        refreshRecurring(now: nowProvider(), silent: true)
        persist()
        showToast("已切换到「\(target.name)」", style: .success)
        return nil
    }

    @discardableResult
    func addBook(name: String, icon: String, colorHex: String, scene: BookScene? = nil) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "给账本起个名字吧" }
        guard books.count < 12 else { return "最多 12 本账本，够用啦" }
        let now = nowProvider()
        var id = BookFactory.newId()
        while books.contains(where: { $0.id == id }) { id = BookFactory.newId() }
        let book = LedgerBook(id: id, name: trimmed, icon: icon, colorHex: colorHex, createdAt: now, archived: false, scene: scene?.rawValue)
        if let scene {
            payloads[id] = SceneBookEngine.makeData(scene: scene, from: data, name: trimmed, now: now)
        } else {
            payloads[id] = BookFactory.freshData(from: data, name: trimmed, now: now)
        }
        books.append(book)
        saveShelfFile()
        _ = switchBook(id: id)
        return nil
    }

    @discardableResult
    func renameBook(id: String, name: String, icon: String, colorHex: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "给账本起个名字吧" }
        guard let idx = books.firstIndex(where: { $0.id == id }) else { return "账本不存在" }
        books[idx].name = trimmed; books[idx].icon = icon; books[idx].colorHex = colorHex
        saveShelfFile()
        return nil
    }

    @discardableResult
    func setBookArchived(id: String, archived: Bool) -> String? {
        guard let idx = books.firstIndex(where: { $0.id == id }) else { return "账本不存在" }
        if archived, id == activeBookId {
            guard let fallback = books.first(where: { $0.id != id && !$0.archived }) else { return "至少保留一本可用账本" }
            books[idx].archived = true
            _ = switchBook(id: fallback.id)
            saveShelfFile()
            return nil
        }
        books[idx].archived = archived
        saveShelfFile()
        return nil
    }

    @discardableResult
    func deleteBook(id: String) -> String? {
        guard books.count > 1 else { return "至少保留一本账本" }
        guard let idx = books.firstIndex(where: { $0.id == id }) else { return "账本不存在" }
        if id == activeBookId {
            guard let fallback = books.first(where: { $0.id != id && !$0.archived }) ?? books.first(where: { $0.id != id }) else { return "至少保留一本账本" }
            payloads[activeBookId] = data
            activeBookId = fallback.id
            data = payloads[fallback.id] ?? BookFactory.freshData(from: data, name: fallback.name, now: nowProvider())
            _ = try? repository.save(data)
        }
        books.remove(at: idx)
        payloads.removeValue(forKey: id)
        persist()
        showToast("已删除账本", style: .info)
        return nil
    }

    // MARK: 借还款 / AA

    @discardableResult
    func addDebt(counterparty: String, direction: DebtDirection, amount: Double, note: String = "", dueDateKey: String? = nil) -> String? {
        let name = counterparty.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return "写一下对方是谁" }
        let amt = Money.round2(amount)
        guard amt > 0 else { return "金额要大于 0" }
        let now = nowProvider()
        let due = (dueDateKey?.isEmpty == false) ? dueDateKey : nil
        debts.insert(Debt(id: Self.newID("debt_"), counterparty: name, direction: direction, amount: amt, paid: 0,
                          dateKey: DateKey.key(from: now), note: note, createdAt: now, dueDateKey: due), at: 0)
        saveShelfFile()
        showToast(direction == .lend ? "已记下借出 \(Money.symbol(amt))" : "已记下借入 \(Money.symbol(amt))", style: .success)
        return nil
    }

    @discardableResult
    func repayDebt(id: String, amount: Double) -> String? {
        guard let idx = debts.firstIndex(where: { $0.id == id }) else { return "记录不存在" }
        guard amount > 0 else { return "还款金额要大于 0" }
        debts[idx] = DebtEngine.repay(debts[idx], amount: amount)
        saveShelfFile()
        showToast(debts[idx].settled ? "已结清 ✓" : "已还 \(Money.symbol(amount))，还剩 \(Money.symbol(debts[idx].remaining))", style: .success)
        return nil
    }

    func deleteDebt(id: String) {
        debts.removeAll { $0.id == id }
        saveShelfFile()
    }

    /// AA 分账：把别人该还我的一笔记为借出
    @discardableResult
    func addAADebt(total: Double, people: Int, tipRate: Double, iPaid: Bool, note: String) -> String? {
        guard let debt = AACalculator.makeDebt(total: total, people: people, tipRate: tipRate, iPaid: iPaid, note: note, now: nowProvider()) else {
            return iPaid ? "没有需要别人分摊的金额" : "只有你垫付时才需要记应收"
        }
        debts.insert(debt, at: 0)
        saveShelfFile()
        showToast("已记下 AA 应收 \(Money.symbol(debt.amount))", style: .success)
        return nil
    }

    // MARK: 分期计划（可自动生成当期流水）

    @discardableResult
    func addInstallment(name: String, total: Double, months: Int, startYM: String, accountId: String, categoryId: String, icon: String = "💳") -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "给分期起个名字" }
        guard total > 0, months >= 1, months <= 60 else { return "金额或期数不太对" }
        guard spendableAccounts.contains(where: { $0.id == accountId }) else { return "请选择扣款账户" }
        let plan = InstallmentPlan(id: Self.newID("inst_"), name: trimmed, total: Money.round2(total), months: months, paidMonths: 0,
                                   startYM: startYM, accountId: accountId, categoryId: categoryId, icon: icon, createdAt: nowProvider())
        installments.insert(plan, at: 0)
        saveShelfFile()
        showToast("已添加分期「\(trimmed)」，每月 \(Money.symbol(plan.monthly))", style: .success)
        return nil
    }

    /// 还一期：已还期数 +1，并自动记一笔当期支出
    @discardableResult
    func payInstallment(id: String) -> String? {
        guard let idx = installments.firstIndex(where: { $0.id == id }) else { return "分期不存在" }
        let plan = installments[idx]
        guard !plan.isFinished else { return "这笔分期已经还完啦" }
        guard let acc = spendableAccounts.first(where: { $0.id == plan.accountId }) else { return "扣款账户不存在" }
        let catId: String
        if data.categories.contains(where: { $0.id == plan.categoryId }) { catId = plan.categoryId } else { catId = "other" }
        let period = plan.paidMonths + 1
        let now = nowProvider()
        let tx = Tx(id: Self.newID("t_"), type: .expense, amount: plan.monthly, categoryId: catId, accountId: acc.id,
                    toAccountId: nil, date: DateKey.key(from: now), note: "分期 · \(plan.name) 第 \(period)/\(plan.months) 期",
                    goalId: nil, recurringId: nil, createdAt: now)
        data.transactions.append(tx)
        installments[idx].paidMonths = period
        commit()
        saveShelfFile()
        showToast(installments[idx].isFinished ? "「\(plan.name)」已还清 🎉" : "已还第 \(period) 期 · \(Money.symbol(plan.monthly))", style: .success)
        return nil
    }

    func deleteInstallment(id: String) {
        installments.removeAll { $0.id == id }
        saveShelfFile()
    }

    // MARK: 多币种

    func setFxOverrides(_ overrides: [String: Double]) {
        fxOverrides = overrides
        saveShelfFile()
    }

    func rateToCNY(_ code: String) -> Double { CurrencyBook.rate(for: code, overrides: fxOverrides) }

    /// 记一笔外币支出：amount 为原币金额，自动折算人民币入账
    @discardableResult
    func saveForeignExpense(originalAmount: Double, currencyCode: String, categoryId: String, accountId: String, date: Date, note: String) -> String? {
        guard originalAmount > 0 else { return "请输入大于 0 的金额" }
        let code = currencyCode.uppercased()
        guard CurrencyBook.all.contains(where: { $0.code == code }) else { return "不支持的币种" }
        guard let acc = spendableAccounts.first(where: { $0.id == accountId }) else { return "请选择账户" }
        guard let cat = data.categories.first(where: { $0.id == categoryId }) else { return "请选择分类" }
        let cny = CurrencyBook.toCNY(originalAmount, code: code, overrides: fxOverrides)
        guard cny > 0 else { return "折算金额无效" }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalNote = code == "CNY" ? trimmed : "[\(code)] " + (trimmed.isEmpty ? "外币消费" : trimmed)
        let now = nowProvider()
        let tx = Tx(id: Self.newID("t_"), type: .expense, amount: cny, categoryId: cat.id, accountId: acc.id, toAccountId: nil,
                    date: DateKey.key(from: date), note: finalNote, goalId: nil, recurringId: nil, createdAt: now,
                    currency: code == "CNY" ? nil : code, originalAmount: code == "CNY" ? nil : originalAmount)
        data.transactions.append(tx)
        data.settings.lastAccountId = acc.id
        commit()
        showToast(code == "CNY" ? "已记一笔 \(Money.symbol(cny))" : "已记一笔 \(CurrencyBook.format(originalAmount, code: code)) ≈ \(Money.symbol(cny))", style: .success)
        return nil
    }

    /// 外币消费按人民币统计的提示（用于外币页脚）
    func foreignSpendSummary(now: Date = Date()) -> (count: Int, cny: Double, byCurrency: [(code: String, original: Double, cny: Double)]) {
        let ym = DateKey.currentYM(now: now)
        let foreign = data.transactions.filter { $0.ym == ym && $0.isForeignCurrency }
        var grouped: [String: (Double, Double)] = [:]
        for t in foreign {
            let c = (t.currency ?? "").uppercased()
            var g = grouped[c] ?? (0, 0)
            g.0 += t.originalAmount ?? 0; g.1 += t.amount
            grouped[c] = g
        }
        let list = grouped.map { (code: $0.key, original: Money.round2($0.value.0), cny: Money.round2($0.value.1)) }.sorted { $0.cny > $1.cny }
        return (foreign.count, Money.round2(foreign.reduce(0) { $0 + $1.amount }), list)
    }

    // MARK: 自动本地备份（滚动保留最近 7 天）

    private func writeAutoBackupIfNeeded() {
        guard let dir = autoBackupDir else { return }
        // 同一天内每次改动覆盖当天那一份快照；超过 7 天的旧快照自动清理
        _ = AutoBackup.write(data, to: dir, now: nowProvider())
    }

    @discardableResult
    func backupNow() -> Bool {
        guard let dir = autoBackupDir else { return false }
        return AutoBackup.write(data, to: dir, now: nowProvider()) != nil
    }

    func autoBackups() -> [URL] {
        guard let dir = autoBackupDir else { return [] }
        return AutoBackup.list(in: dir)
    }

    @discardableResult
    func restoreAutoBackup(_ url: URL) -> String? {
        guard let raw = try? Data(contentsOf: url) else { return "无法读取备份文件" }
        return importJSON(raw)
    }

    // MARK: 全局搜索（带标签 / 金额区间 / 日期 / 类型）

    func searchTransactions(_ filter: SearchFilter) -> [Tx] {
        LedgerSearch.filter(data.transactions, filter: filter, data: data)
    }

    var allTags: [(tag: String, count: Int)] { TagEngine.allTags(in: data.transactions) }

    // MARK: 贴纸与心情

    func decoration(_ txId: String) -> TxDecoration? { decorations[txId] }

    func setDecoration(txId: String, sticker: String, mood: String) {
        let d = TxDecoration(sticker: sticker, mood: mood, updatedAt: nowProvider())
        if d.isEmpty { decorations.removeValue(forKey: txId) } else { decorations[txId] = d }
        saveDecorations()
    }

    private func saveDecorations() {
        guard let url = decorationURL else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? DecorationFile.encode(decorations).write(to: url, options: .atomic)
    }

    // MARK: v3.3 存钱挑战

    @discardableResult
    func addChallengeStamp(kind: ChallengeKind, dayKey: String = DateKey.todayKey(), amount: Double, note: String = "") -> Bool {
        var st = challenges
        let ok = SavingsChallengeEngine.addStamp(&st, kind: kind, dayKey: dayKey, amount: amount, note: note, now: nowProvider())
        if ok { challenges = st; saveChallenges() }
        return ok
    }

    @discardableResult
    func addWish(name: String, emoji: String, target: Double) -> WishItem? {
        var st = challenges
        guard let item = SavingsChallengeEngine.addWish(&st, name: name, emoji: emoji, target: target, now: nowProvider()) else { return nil }
        challenges = st; saveChallenges()
        return item
    }

    @discardableResult
    func saveToWish(id: String, amount: Double) -> Bool {
        var st = challenges
        let ok = SavingsChallengeEngine.saveToWish(&st, id: id, amount: amount)
        if ok { challenges = st; saveChallenges() }
        return ok
    }

    func deleteWish(id: String) {
        var st = challenges
        SavingsChallengeEngine.deleteWish(&st, id: id)
        challenges = st; saveChallenges()
    }

    private func saveChallenges() {
        guard let url = challengeURL else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? SavingsChallengeEngine.encode(challenges).write(to: url, options: .atomic)
    }

    // MARK: v3.3 报销 / 退款

    func reimburseStatus(txId: String) -> ReimburseStatus? { reimbursements[txId] }

    func setReimburse(txId: String, status: ReimburseStatus?) {
        if let status { reimbursements[txId] = status } else { reimbursements.removeValue(forKey: txId) }
        guard let url = reimburseURL else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let raw = Dictionary(uniqueKeysWithValues: reimbursements.map { ($0.key, $0.value.rawValue) })
        try? ReimburseFile.encode(raw).write(to: url, options: .atomic)
    }

    // MARK: v3.3 汇率目标

    func setFxTarget(code: String, target: Double) {
        let c = code.uppercased()
        guard c != "CNY", target > 0 else { return }
        fxTargets[c] = (target * 10000).rounded() / 10000
        saveFxTargets()
    }

    func removeFxTarget(code: String) {
        fxTargets.removeValue(forKey: code.uppercased())
        saveFxTargets()
    }

    func fxTargetStatuses() -> [FxTargetStatus] {
        FxTargetEngine.allStatuses(targets: fxTargets, overrides: fxOverrides)
    }

    private func saveFxTargets() {
        if let raw = try? JSONEncoder().encode(fxTargets) {
            UserDefaults.standard.set(raw, forKey: LedgerStore.fxTargetsKey)
        }
    }

    // MARK: v3.4 预算 2.0（信封结余滚动 / 调拨建议）

    func envelopes(ym: String = DateKey.currentYM()) -> [BudgetEnvelope] {
        EnvelopeBudgetEngine.envelopes(categories: data.categories, carry: envelopeCarry, txs: data.transactions, ym: ym)
    }

    func rolloverEnvelopesIfNeeded(now: Date = Date()) {
        let currentYM = DateKey.currentYM(now: now)
        if envelopeLastYM.isEmpty {
            envelopeLastYM = currentYM
            saveEnvelopeFile()
            return
        }
        guard envelopeLastYM != currentYM else { return }
        let prevYM = DateKey.shiftMonth(currentYM, by: -1)
        envelopeCarry = EnvelopeBudgetEngine.rolloverCarry(categories: data.categories, previousCarry: envelopeCarry, txs: data.transactions, prevYM: prevYM)
        envelopeLastYM = currentYM
        saveEnvelopeFile()
    }

    func resetEnvelopeCarry() {
        envelopeCarry = [:]
        envelopeLastYM = DateKey.currentYM(now: nowProvider())
        saveEnvelopeFile()
    }

    private func saveEnvelopeFile() {
        guard let url = envelopeURL else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let file = EnvelopeCarryFile(carry: envelopeCarry, lastYM: envelopeLastYM)
        if let raw = try? JSONEncoder().encode(file) { try? raw.write(to: url, options: .atomic) }
    }

    // MARK: v3.4 商户纠错记忆

    func learnMerchantRule(note: String, categoryId: String) {
        let updated = MerchantRuleBook.learn(merchantRules, note: note, categoryId: categoryId)
        guard updated != merchantRules else { return }
        merchantRules = updated
        UserDefaults.standard.set(MerchantRuleBook.encode(updated), forKey: MerchantRuleBook.storageKey)
    }

    func merchantCategoryId(for note: String) -> String? {
        MerchantRuleBook.match(merchantRules, note: note)
    }

    // MARK: v3.4 本地多设备合并

    /// 把另一台 iPhone 传来的账本合并进当前账本（按流水 id 去重，同 id 冲突取较新）
    @discardableResult
    func mergeIncoming(_ incoming: LedgerData) -> MergeReport? {
        guard !LedgerMergeEngine.isIdentical(data, incoming) else { return nil }
        let (merged, report) = LedgerMergeEngine.merge(local: data, incoming: incoming)
        data = merged
        refreshRecurring(now: nowProvider(), silent: true)
        commit()
        return report
    }

    /// v8.0 同步 4.0：把向量时钟 + 墓碑合并后的账本落盘（仅替换账本域，不动投资/家庭等其他域）
    @discardableResult
    func applyMergedLedgerV8(_ merged: LedgerData) -> Bool {
        guard !LedgerMergeEngine.isIdentical(data, merged) else { return false }
        data = merged
        refreshRecurring(now: nowProvider(), silent: true)
        commit()
        return true
    }

    @discardableResult
    func mergeIncomingJSON(_ raw: Data) -> String? {
        do {
            let incoming = try LedgerMergeEngine.decodeIncoming(raw)
            guard let report = mergeIncoming(incoming) else { return "两台设备的账本已经完全一样啦" }
            lastMergeReport = report
            showToast("合并完成：\(report.summary)", style: .success)
            return nil
        } catch {
            return (error as? LocalizedError)?.errorDescription ?? "合并失败，请检查文件"
        }
    }

    // MARK: v3.5 投资资产

    func investmentSummary(now: Date = Date()) -> InvestmentSummary {
        InvestmentEngine.summary(investments, now: now, rateOverrides: fxOverrides)
    }

    @discardableResult
    func saveInvestment(_ raw: InvestmentHolding) -> String? {
        var holding = InvestmentEngine.normalized(raw)
        if let err = InvestmentEngine.validate(holding) { return err }
        if holding.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            holding.id = LedgerStore.newID("inv")
        }
        if let idx = investments.firstIndex(where: { $0.id == holding.id }) {
            investments[idx] = holding
        } else {
            investments.append(holding)
        }
        saveInvestments()
        showToast("投资持仓已保存", style: .success)
        return nil
    }

    func deleteInvestment(id: String) {
        let before = investments.count
        investments.removeAll { $0.id == id }
        guard investments.count != before else { return }
        saveInvestments()
        showToast("已删除这笔投资", style: .success)
    }

    private func saveInvestments() {
        if let url = investmentURL {
            do {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try InvestmentFileCodec.encode(investments).write(to: url, options: .atomic)
            } catch {
                showToast("投资数据保存失败：\(error.localizedDescription)", style: .warning)
            }
        }
        revision += 1
    }

    // MARK: v3.5 云同步 / 家庭共享账本

    func makeSyncBundle(deviceName: String = "iPhone", now: Date = Date()) -> SyncBundle {
        SyncBundle(exportedAt: now, deviceName: deviceName, ledger: data, investments: investments,
                   investmentTrades: investmentTrades, family: familyState,
                   debts: debts, installments: installments, fxOverrides: fxOverrides,
                   fxHistory: fxHistory, debtMeta: debtMeta)
    }

    /// 把远端信封（CloudKit 私有库 / 家庭共享码 / 文件）合并进本机；返回是否有变化与合并报告
    @discardableResult
    func mergeRemoteBundle(_ remote: SyncBundle) -> (changed: Bool, report: MergeReport) {
        let remote = SyncV3Engine.upgraded(remote)
        let result = SyncEngine.merge(localLedger: data, localInvestments: investments,
                                      localTrades: investmentTrades, localFamily: familyState,
                                      localDebts: debts, localInstallments: installments,
                                      localFXOverrides: fxOverrides, localFXHistory: fxHistory,
                                      localDebtMeta: debtMeta, remote: remote)
        let ledgerChanged = result.ledger != data
        let investmentsChanged = result.investments != investments
        let tradesChanged = result.investmentTrades != investmentTrades
        let familyChanged = result.family != familyState
        let debtsChanged = result.debts != debts
        let installmentsChanged = result.installments != installments
        let fxChanged = result.fxOverrides != fxOverrides || result.fxHistory != fxHistory
        let debtMetaChanged = result.debtMeta != debtMeta
        guard ledgerChanged || investmentsChanged || tradesChanged || familyChanged || debtsChanged || installmentsChanged || fxChanged || debtMetaChanged else { return (false, result.report) }
        data = result.ledger
        investments = result.investments
        investmentTrades = result.investmentTrades
        familyState = result.family
        debts = result.debts
        installments = result.installments
        fxOverrides = result.fxOverrides
        fxHistory = result.fxHistory
        debtMeta = result.debtMeta
        lastMergeReport = result.report
        saveInvestments()
        writeInvestmentTradesFile()
        writeFamilyFile()
        saveShelfFile()
        writeDebtMetaFile()
        writeFXHistoryFile()
        refreshRecurring(now: nowProvider(), silent: true)
        commit()
        return (true, result.report)
    }

    // MARK: - v3.6 投资交易 / 信用卡 / 净资产趋势

    func portfolioSummary(now: Date = Date()) -> PortfolioSummary {
        PortfolioEngine.summary(trades: investmentTrades, holdings: investments, now: now)
    }

    func trades(for holdingId: String) -> [InvestmentTrade] {
        investmentTrades.filter { $0.holdingId == holdingId }.sorted { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }
    }

    @discardableResult
    func saveInvestmentTrade(_ raw: InvestmentTrade) -> String? {
        var trade = PortfolioEngine.normalized(raw)
        let exists: (String) -> Bool = { id in self.investments.contains { $0.id == id } }
        if let err = PortfolioEngine.validate(trade, holdingExists: exists) { return err }
        if trade.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            trade.id = LedgerStore.newID("trd")
        }
        if let idx = investmentTrades.firstIndex(where: { $0.id == trade.id }) {
            investmentTrades[idx] = trade
        } else {
            investmentTrades.append(trade)
        }
        investmentTrades.sort { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }
        writeInvestmentTradesFile()
        revision += 1
        showToast("交易记录已保存", style: .success)
        return nil
    }

    func deleteInvestmentTrade(id: String) {
        let before = investmentTrades.count
        investmentTrades.removeAll { $0.id == id }
        guard investmentTrades.count != before else { return }
        writeInvestmentTradesFile()
        revision += 1
        showToast("已删除这笔交易记录", style: .info)
    }

    private func writeInvestmentTradesFile() {
        guard let url = investmentTradeURL else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? PortfolioFileCodec.encode(investmentTrades).write(to: url, options: .atomic)
    }

    func creditCardStatuses(now: Date = Date()) -> [CreditCardStatus] {
        data.accounts.filter { $0.isCredit }.map {
            CreditCardEngine.status(account: $0, txs: data.transactions, now: now)
        }
    }

    func netWorthBreakdown(now: Date = Date()) -> NetWorthBreakdown {
        NetWorthEngine.breakdown(data: data, investments: investments, debts: debts, now: now)
    }

    func netWorthTrend(months: Int = 6, now: Date = Date()) -> [NetWorthPoint] {
        NetWorthEngine.trend(data: data, investments: investments, debts: debts, months: months, now: now)
    }

    // MARK: - v3.6 自动规则 / 退款配对 / 涨价提醒

    @discardableResult
    func saveAutomationRule(_ raw: AutomationRule) -> String? {
        var rule = AutomationRuleEngine.normalized(raw)
        if let err = AutomationRuleEngine.validate(rule) { return err }
        if rule.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            rule.id = LedgerStore.newID("rule")
        }
        if let idx = automationRules.firstIndex(where: { $0.id == rule.id }) {
            automationRules[idx] = rule
        } else {
            automationRules.append(rule)
        }
        writeAutomationRulesFile()
        showToast("自动规则已保存", style: .success)
        return nil
    }

    func deleteAutomationRule(id: String) {
        automationRules.removeAll { $0.id == id }
        writeAutomationRulesFile()
    }

    func toggleAutomationRule(id: String, enabled: Bool) {
        guard let idx = automationRules.firstIndex(where: { $0.id == id }) else { return }
        automationRules[idx].enabled = enabled
        writeAutomationRulesFile()
    }

    private func writeAutomationRulesFile() {
        guard let url = rulesURL else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? AutomationRuleFileCodec.encode(automationRules).write(to: url, options: .atomic)
    }

    func refundMatches() -> [RefundMatch] {
        RefundMatcher.find(txs: data.transactions)
    }

    @discardableResult
    func applyRefundMatch(expenseId: String, refundId: String) -> String? {
        guard let ei = data.transactions.firstIndex(where: { $0.id == expenseId }),
              data.transactions.contains(where: { $0.id == refundId }) else { return "退款配对记录不存在" }
        guard !data.transactions[ei].note.contains("#已退款") else { return "这笔支出已经标记过退款了" }
        data.transactions[ei].note = data.transactions[ei].note.isEmpty ? "#已退款" : data.transactions[ei].note + " #已退款"
        commit()
        showToast("已标记退款，这笔支出不再重复计入", style: .success)
        return nil
    }

    func priceWatchAlerts() -> [PriceWatchAlert] {
        SubscriptionPriceWatch.alerts(txs: data.transactions)
    }

    // MARK: - v3.6 家庭账本 2.0

    var familyBalances: [FamilyBalance] { FamilyEngine.balances(familyState) }
    var familySuggestions: [FamilySettlement] { FamilyEngine.suggestedTransfers(familyState) }

    func ensureFamilyOwner() {
        guard familyState.members.isEmpty else { return }
        familyState = FamilyEngine.ensureOwner(familyState, name: data.settings.nickname == "Ledger 用户" ? "我" : data.settings.nickname, now: nowProvider())
        writeFamilyFile()
    }

    @discardableResult
    func addFamilyMember(name: String, role: FamilyRole, emoji: String, colorHex: String) -> String? {
        let result = FamilyEngine.addMember(familyState, name: name, role: role, emoji: emoji, colorHex: colorHex, now: nowProvider())
        guard result.error == nil, result.member != nil else { return result.error ?? "添加失败" }
        familyState = result.state
        writeFamilyFile()
        revision += 1
        showToast("家庭成员已添加", style: .success)
        return nil
    }

    @discardableResult
    func updateFamilyMember(id: String, name: String, role: FamilyRole, emoji: String) -> String? {
        let result = FamilyEngine.updateMember(familyState, id: id, name: name, role: role, emoji: emoji, now: nowProvider())
        if let err = result.error { return err }
        familyState = result.state
        writeFamilyFile()
        revision += 1
        showToast("成员信息已更新", style: .success)
        return nil
    }

    @discardableResult
    func removeFamilyMember(id: String) -> String? {
        let result = FamilyEngine.removeMember(familyState, id: id, now: nowProvider())
        if let err = result.error { return err }
        familyState = result.state
        writeFamilyFile()
        revision += 1
        showToast("已移除家庭成员", style: .info)
        return nil
    }

    @discardableResult
    func addFamilySettlement(from: String, to: String, amount: Double, note: String, dateKey: String? = nil) -> String? {
        let result = FamilyEngine.addSettlement(familyState, from: from, to: to, amount: amount, note: note, dateKey: dateKey, now: nowProvider())
        guard result.error == nil, result.settlement != nil else { return result.error ?? "添加失败" }
        familyState = result.state
        writeFamilyFile()
        revision += 1
        showToast("AA 记录已添加", style: .success)
        return nil
    }

    func markFamilySettlementSettled(id: String) {
        familyState = FamilyEngine.markSettled(familyState, settlementId: id, now: nowProvider())
        writeFamilyFile()
        revision += 1
        showToast("已结清这笔 AA", style: .success)
    }

    func deleteFamilySettlement(id: String) {
        familyState = FamilyEngine.deleteSettlement(familyState, settlementId: id, now: nowProvider())
        writeFamilyFile()
        revision += 1
    }

    func setFamilySharedGoal(name: String, target: Double) {
        familyState = FamilyEngine.setSharedGoal(familyState, name: name, target: target, now: nowProvider())
        writeFamilyFile()
        revision += 1
        showToast("家庭共同目标已更新", style: .success)
    }

    func setFamilySharedBudget(monthly: Double) {
        familyState = FamilyEngine.setSharedBudget(familyState, monthly: monthly, now: nowProvider())
        writeFamilyFile()
        revision += 1
        showToast("家庭共同月预算已更新", style: .success)
    }

    private func writeFamilyFile() {
        guard let url = familyURL else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FamilyFileCodec.encode(familyState).write(to: url, options: .atomic)
    }

    // MARK: - v3.6 预算 3.0（年度 / 季度 / 共同月预算）

    @discardableResult
    func saveBudgetPlan(_ raw: BudgetPlan) -> String? {
        guard (2000...2200).contains(raw.year) else { return "预算年份不太对" }
        guard raw.annualTotal.isFinite, raw.annualTotal >= 0, raw.commonMonthly.isFinite, raw.commonMonthly >= 0 else { return "预算金额不能为负数" }
        budgetPlan = BudgetPlanEngine.normalize(raw)
        budgetPlan.updatedAt = nowProvider()
        guard let url = budgetPlanURL else { return nil }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? BudgetPlanFileCodec.encode(budgetPlan).write(to: url, options: .atomic)
        revision += 1
        showToast("年度预算方案已保存", style: .success)
        return nil
    }

    func setCategoryAnnualBudget(categoryId: String, amount: Double) {
        if amount <= 0 { budgetPlan.categoryAnnual.removeValue(forKey: categoryId) }
        else { budgetPlan.categoryAnnual[categoryId] = Money.round2(amount) }
        budgetPlan.updatedAt = nowProvider()
        if let url = budgetPlanURL {
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? BudgetPlanFileCodec.encode(budgetPlan).write(to: url, options: .atomic)
        }
        revision += 1
    }

    // MARK: - v3.6 数据搬家（预检 → 导入 → 撤销）

    func migrationPreview(text: String, source: MigrationSource, mapping: MigrationMapping? = nil) -> MigrationPreview {
        let acc = spendableAccounts.first(where: { $0.id == data.settings.lastAccountId })?.id ?? spendableAccounts.first?.id ?? ""
        let expCat = expenseCategories.first(where: { $0.id == "other" })?.id ?? expenseCategories.first?.id ?? ""
        let incCat = incomeCategories.first(where: { $0.id == "other_in" })?.id ?? incomeCategories.first?.id ?? ""
        return MigrationEngine.buildPreview(text: text, source: source, mapping: mapping,
                                            defaultAccountId: acc, defaultExpenseCategoryId: expCat, defaultIncomeCategoryId: incCat,
                                            categories: data.categories, accounts: data.accounts, now: nowProvider())
    }

    /// 把预检通过的草稿真正写入：跳过与现有流水重复的条目，记录 ID 供一键撤销
    @discardableResult
    func importMigration(_ preview: MigrationPreview) -> (added: Int, skipped: Int, error: String?) {
        let unique = MigrationEngine.filterDuplicates(preview.drafts, existing: data.transactions)
        let duplicates = preview.drafts.count - unique.count
        var addedIDs: [String] = []
        let now = nowProvider()
        for raw in unique {
            var draft = raw
            let amount = Money.round2(draft.amount)
            guard amount > 0 else { continue }
            guard let acc = spendableAccounts.first(where: { $0.id == draft.accountId }) else { continue }
            guard var cat = data.categories.first(where: { $0.id == draft.categoryId && $0.type == (draft.type == .income ? .income : .expense) }) else { continue }
            var note = draft.note.trimmingCharacters(in: .whitespacesAndNewlines)
            var finalAcc = acc
            if draft.type == .expense {
                let applied = AutomationRuleEngine.apply(rules: automationRules, type: .expense, amount: amount, note: note,
                                                          categoryId: cat.id, accountId: acc.id)
                if let cid = applied.categoryId, let c = data.categories.first(where: { $0.id == cid && $0.type == .expense }) { cat = c }
                if let aid = applied.accountId, let a = spendableAccounts.first(where: { $0.id == aid }) { finalAcc = a }
                note = applied.note
            }
            let tx = Tx(id: Self.newID("t_"), type: draft.type, amount: amount, categoryId: cat.id, accountId: finalAcc.id,
                        toAccountId: nil, date: DateKey.key(from: draft.date), note: note, goalId: nil, recurringId: nil, createdAt: now)
            data.transactions.append(tx)
            addedIDs.append(tx.id)
        }
        let skipped = preview.skippedRows + duplicates + (unique.count - addedIDs.count)
        if addedIDs.isEmpty {
            let msg = duplicates > 0 ? "这些账单都已经导入过啦，没有新增" : "没有可导入的有效行"
            showToast(msg, style: .info)
            return (0, skipped, addedIDs.isEmpty && preview.drafts.isEmpty ? preview.errors.first : nil)
        }
        lastMigrationIDs = addedIDs
        commit()
        showToast("搬家导入 \(addedIDs.count) 笔\(skipped > 0 ? "，跳过 \(skipped) 笔" : "")", style: .success)
        return (addedIDs.count, skipped, nil)
    }

    // MARK: - v3.7 债务规划 / 汇率历史 / 行情批量更新 / 家庭榜单 / 自然语言查账

    func debtMeta(for id: String) -> DebtMeta { debtMeta[id] ?? DebtMeta() }

    func setDebtMeta(id: String, aprPercent: Double, minimumPayment: Double?) {
        guard debts.contains(where: { $0.id == id }) else { return }
        let apr = min(100, max(0, aprPercent.isFinite ? aprPercent : 0))
        let minPay = minimumPayment.map { max(0, Money.round2($0)) }
        debtMeta[id] = DebtMeta(aprPercent: apr, minimumPayment: minPay)
        writeDebtMetaFile()
    }

    func setDebtDueDate(id: String, dueDateKey: String?) {
        guard let idx = debts.firstIndex(where: { $0.id == id }) else { return }
        debts[idx].dueDateKey = (dueDateKey?.isEmpty == false) ? dueDateKey : nil
        saveShelfFile()
    }

    func debtPlan(strategy: DebtStrategy, monthlyBudget: Double) -> DebtPayoffPlan {
        let aprs = debtMeta.mapValues(\.aprPercent)
        let mins = debtMeta.compactMapValues(\.minimumPayment)
        return DebtPlanner.plan(debts: DebtPlanner.inputs(from: debts, aprs: aprs, minimums: mins),
                                monthlyBudget: monthlyBudget, strategy: strategy)
    }

    func debtDueSoon(within days: Int = 7) -> [Debt] {
        DebtEngine.dueSoon(debts, within: days, now: nowProvider())
    }

    private func writeDebtMetaFile() {
        guard let url = debtMetaURL else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let raw = try? JSONEncoder().encode(debtMeta) { try? raw.write(to: url, options: .atomic) }
    }

    @discardableResult
    func applyQuoteImport(_ raw: String) -> QuoteImportResult {
        let result = QuoteCenterEngine.apply(raw, to: investments, now: nowProvider())
        if !result.updated.isEmpty {
            investments = result.holdings
            saveInvestments()
            revision += 1
        }
        showToast(result.report, style: result.updated.isEmpty ? .warning : .success)
        return result
    }

    func recordFXSnapshot(code: String, rate: Double, dateKey: String? = nil) -> Int {
        let key = dateKey ?? DateKey.todayKey(now: nowProvider())
        fxHistory = FXHistoryEngine.record(code: code, rate: rate, dateKey: key, into: fxHistory)
        writeFXHistoryFile()
        return FXHistoryEngine.series(code: code, in: fxHistory).count
    }

    private func writeFXHistoryFile() {
        guard let url = fxHistoryURL else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let raw = try? JSONEncoder().encode(fxHistory) { try? raw.write(to: url, options: .atomic) }
    }

    func fxSnapshots(for code: String) -> [FXRateSnapshot] { FXHistoryEngine.series(code: code, in: fxHistory) }

    func familyLeaderboard() -> [FamilyLeaderboardEntry] { FamilyEngine.leaderboard(familyState) }

    func familyMonthlyReport(ym: String? = nil) -> FamilyMonthlyReport {
        FamilyEngine.monthlyReport(familyState, ym: ym ?? DateKey.currentYM(now: nowProvider()))
    }

    func naturalQuery(_ text: String) -> QueryAnswer {
        NaturalQueryEngine.answer(text, data: data, investments: investments, debts: debts, now: nowProvider())
    }

    @discardableResult
    func undoLastMigration() -> String? {
        guard !lastMigrationIDs.isEmpty else { return "没有可撤销的搬家导入" }
        let ids = Set(lastMigrationIDs)
        let before = data.transactions.count
        data.transactions.removeAll { ids.contains($0.id) }
        let removed = before - data.transactions.count
        lastMigrationIDs = []
        commit()
        showToast("已撤销上次搬家导入，移除 \(removed) 笔", style: .info)
        return nil
    }
}

extension LedgerSnapshot {
    /// 从当前账本生成小组件 / 实时活动共用的快照
    @MainActor
    static func make(from store: LedgerStore, now: Date = Date()) -> LedgerSnapshot {
        let data = store.data
        let ym = DateKey.currentYM(now: now)
        let stats = LedgerMath.monthStats(ym, txs: data.transactions)
        let nw = LedgerMath.netWorth(accounts: data.accounts, txs: data.transactions)
        let gs = LedgerMath.goalsSummary(goals: data.goals, txs: data.transactions)
        let top = LedgerMath.expenseSlices(stats, categories: data.categories).first
        return LedgerSnapshot(
            monthTitle: "\(DateKey.month(of: ym))月",
            monthExpense: stats.expense,
            monthIncome: stats.income,
            monthCount: stats.count,
            totalBudget: data.settings.totalBudget,
            netWorth: nw.net,
            goalSaved: gs.saved,
            goalTarget: gs.target,
            goalCount: gs.count,
            goalDoneCount: gs.doneCount,
            topCategoryName: top?.name ?? "还没有支出",
            topCategoryIcon: top?.icon ?? "✨",
            topCategoryAmount: top?.amount ?? 0,
            isSample: data.settings.isSample,
            updatedAt: now,
            streakDays: FunStore.shared.mascot.streakDays,
            mascotFish: FunStore.shared.mascot.fish,
            mascotLevel: FunStore.shared.level,
            mascotTitle: FunStore.shared.titleInfo.title,
            mascotAccessory: FunStore.shared.currentAccessory?.emoji,
            mascotMotto: FunContent.dailyFact(dayKey: DateKey.key(from: now)).text,
            fedToday: FunStore.shared.fedToday,
            themeID: ThemeManager.shared.currentID
        )
    }
}


// MARK: - v3.8 生态工程：同步 3 / 备份体检 / 自然语言记账 / 提醒中心 / 预算 4.0 / 规则 3.0 / 报告 3.0 / 自动锁定

extension LedgerStore {

    // 1. 同步 Schema 3.0

    /// 当前账本是否可安全同步（schema 3）：返回信封 schema 版本与包含的数据块数量，供同步页展示
    func syncCoverageSummary() -> String {
        let b = makeSyncBundle()
        var parts = ["流水 \(b.ledger.transactions.count)"]
        if !b.debts.isEmpty { parts.append("借还款 \(b.debts.count)") }
        if !b.installments.isEmpty { parts.append("分期 \(b.installments.count)") }
        if !b.investments.isEmpty { parts.append("投资 \(b.investments.count)") }
        if !b.family.members.isEmpty { parts.append("家庭 \(b.family.members.count) 人") }
        if !b.fxOverrides.isEmpty { parts.append("汇率覆盖 \(b.fxOverrides.count)") }
        if !b.fxHistory.isEmpty { parts.append("汇率历史 \(b.fxHistory.count)") }
        if !b.debtMeta.isEmpty { parts.append("债务规划 \(b.debtMeta.count)") }
        return "Schema \(b.schemaVersion) · " + parts.joined(separator: " · ")
    }

    // 2 / 4 / 11. 安全备份 2.0 + 数据迁移与恢复演练

    /// 完整归档（含校验和）：password 为空输出明文 JSON，否则 AES-256-GCM 加密 .lgb
    func dataHealthReportV73() -> DataHealthReportV73 {
        DataHealthV73.audit(data, now: nowProvider())
    }

    /// 一键体检并修复当前账本；写入失败时回滚，不破坏原数据。
    @discardableResult
    func repairDataHealthV73() -> String {
        let snapshot = data
        let result = DataHealthV73.repair(&data, now: nowProvider())
        guard result.fixedCount > 0 else {
            let msg = "没有可修复的问题"
            showToast(msg, style: .info)
            return msg
        }
        guard commit() else {
            data = snapshot
            return "修复失败：存储空间不足或账本文件不可写，原账本已保留"
        }
        let msg = "修复完成：处理 \(result.fixedCount) 处，健康分 \(result.beforeScore) → \(result.afterScore)"
        DiagnosticsV5.record(category: "health", message: msg)
        showToast(msg, style: .success)
        return msg
    }

    /// 100,000 笔极限压测（仅内存样本，不写入真实账本）。
    @discardableResult
    func runStress100kV73() -> PerformanceBudgetResultV73 {
        let sample = StressDataV73.make(count: 100_000, now: nowProvider())
        let bench = LedgerFastAggregate.benchmark(data: sample, label: "100,000 笔聚合", budgetMs: PerformanceBudgetV73.aggregate100kBudgetMs)
        let eval = PerformanceBudgetV73.evaluate(label: "100,000 笔聚合", elapsedMs: bench.elapsedMs, budgetMs: PerformanceBudgetV73.aggregate100kBudgetMs)
        DiagnosticsV5.record(category: "stress", message: "\(eval.summary) · 指纹 \(DataHealthV73.fingerprint(sample))")
        showToast(eval.summary, style: eval.passed ? .success : .warning)
        return eval
    }

    func exportFullBackup(password: String? = nil) -> Data? {
        do {
            return try BackupArchiveCodec.encodeAdaptive(makeSyncBundle(deviceName: "iPhone"), password: password, appVersion: ReleaseQualityV7.version, now: nowProvider())
        } catch {
            showToast((error as? LocalizedError)?.errorDescription ?? "备份失败", style: .warning)
            return nil
        }
    }

    func inspectBackup(_ raw: Data, password: String? = nil) -> BackupInspection {
        BackupInspector.inspect(raw, password: password)
    }

    /// 恢复完整归档 / 旧版 JSON / 加密 .lgb 到当前状态（覆盖式恢复，调用前请先导出一次备份）
    @discardableResult
    func restoreFullBackup(_ raw: Data, password: String? = nil) -> String? {
        do {
            let decoded = try BackupArchiveCodec.decodeAdaptive(raw, password: password)
            applySyncBundle(decoded.bundle)
            showToast("恢复成功：\(data.transactions.count) 笔流水 · 校验通过", style: .success)
            return nil
        } catch {
            let msg = (error as? LocalizedError)?.errorDescription ?? "备份无法恢复"
            return msg
        }
    }

    /// 把一份 SyncBundle 覆盖式应用到本机（统一恢复入口）
    func applySyncBundle(_ bundle: SyncBundle) {
        let b = SyncV3Engine.upgraded(bundle)
        data = b.ledger
        investments = b.investments
        investmentTrades = b.investmentTrades
        familyState = b.family
        debts = b.debts
        installments = b.installments
        fxOverrides = b.fxOverrides
        fxHistory = b.fxHistory
        debtMeta = b.debtMeta
        saveShelfFile()
        saveInvestments()
        writeInvestmentTradesFile()
        writeFamilyFile()
        writeDebtMetaFile()
        writeFXHistoryFile()
        data.settings.recurringSinceYM = data.settings.recurringSinceYM.isEmpty ? DateKey.currentYM(now: nowProvider()) : data.settings.recurringSinceYM
        refreshRecurring(now: nowProvider(), silent: true)
        commit()
    }

    func backupAudit() -> DataAudit {
        DataMigrationV3.audit(data, debts: debts, installments: installments, fxHistory: fxHistory)
    }

    /// 自动修复当前数据中可修复的问题并返回结果文案
    @discardableResult
    func repairCurrentData() -> String {
        let before = backupAudit()
        guard !before.isHealthy else { return "数据体检通过，没有发现问题" }
        let result = DataMigrationV3.repair(data)
        data = result.data
        commit()
        let after = backupAudit()
        let msg = "已修复 \(result.repaired) 项，移除 \(result.removed) 笔损坏流水；剩余问题 \(after.issues.count) 项"
        showToast(msg, style: after.isHealthy ? .success : .warning)
        return msg
    }

    /// 恢复演练：自动备份从新到旧逐个体检，跳过损坏文件，恢复第一份健康备份
    @discardableResult
    func restoreLatestValidAutoBackup() -> String? {
        let files = autoBackups()
        guard !files.isEmpty else { return "还没有自动备份" }
        var skipped: [String] = []
        for url in files {
            guard let raw = try? Data(contentsOf: url) else { skipped.append(url.lastPathComponent); continue }
            let info = inspectBackup(raw)
            guard info.kind != .unknown, info.issueCount == 0 || info.kind == .legacyLedger else { skipped.append(url.lastPathComponent); continue }
            if let err = importJSON(raw) {
                // 自动备份是 LedgerData JSON；若失败尝试按完整信封恢复
                if restoreFullBackup(raw) == nil { return "已从 \(url.lastPathComponent) 恢复（跳过损坏 \(skipped.count) 份）" }
                _ = err
                skipped.append(url.lastPathComponent)
            } else {
                return "已从 \(url.lastPathComponent) 恢复（跳过损坏 \(skipped.count) 份）"
            }
        }
        return "最近 \(files.count) 份自动备份都无法通过体检，已取消恢复"
    }

    func exportCSV2() -> String { BackupCodec.encodeCSV2(data) }

    /// 迁移演练：构造 schema 1 的最小信封并验证可升级到 schema 3（可在 CoreSmoke / UI 里运行）
    func runMigrationDrill() -> Bool {
        let legacy = DataMigrationV3.legacyBundleJSON(ledger: data)
        guard let bundle = try? SyncBundleCodec.decode(legacy) else { return false }
        let upgraded = SyncV3Engine.upgraded(bundle)
        return upgraded.schemaVersion == SyncBundle.currentSchemaVersion
    }

    // 5. 自然语言记账 2.0

    func smartEntryPreview(_ text: String) -> [SmartEntryDraft] {
        SmartEntryEngine.parseBatch(text, categories: data.categories, accounts: data.accounts, lastAccountId: data.settings.lastAccountId, now: nowProvider())
    }

    /// 确认入账一批智能解析结果；返回新增条数，并记住 ids 以支持「撤销上一笔 / 上一批」
    @discardableResult
    func commitSmartEntries(_ entries: [SmartEntryDraft]) -> Int {
        let valid = entries.filter(\.isValid)
        guard !valid.isEmpty else { showToast("没有可入账的句子，先补个金额试试", style: .warning); return 0 }
        let before = Set(data.transactions.map(\.id))
        let drafts = valid.map { SmartEntryEngine.txDraft(from: $0) }
        let result = importTransactions(drafts)
        lastSmartEntryIDs = data.transactions.filter { !before.contains($0.id) }.map(\.id)
        return result.added
    }

    @discardableResult
    func undoLastSmartEntry() -> String? {
        guard !lastSmartEntryIDs.isEmpty else { return "没有可撤销的智能记账" }
        let ids = Set(lastSmartEntryIDs)
        let before = data.transactions.count
        data.transactions.removeAll { ids.contains($0.id) }
        let removed = before - data.transactions.count
        lastSmartEntryIDs = []
        commit()
        showToast("已撤销 \(removed) 笔智能记账", style: .info)
        return nil
    }

    var canUndoSmartEntry: Bool { !lastSmartEntryIDs.isEmpty }

    // 6. 周期账单与提醒中心

    func reminderItems(now: Date? = nil) -> [ReminderItem] {
        let n = now ?? nowProvider()
        return BillRadarEngine.reminders(data: data, debts: debts, debtMeta: debtMeta, budgetPlan: budgetPlan, now: n)
    }

    func detectedBills(now: Date? = nil) -> [DetectedBill] {
        let n = now ?? nowProvider()
        return BillRadarEngine.detectBills(txs: data.transactions, categories: data.categories, existing: data.recurring, now: n)
    }

    /// 把雷达发现的周期账单变成正式周期规则（每月 / 每周按检测到的间隔近似为每月；双周/每年暂不自动创建）
    @discardableResult
    func adoptDetectedBill(_ bill: DetectedBill) -> String? {
        guard bill.cadenceTitle == "Monthly" || bill.cadenceTitle == "Weekly" else {
            return "目前只支持把「每月 / 每周」账单转成周期规则"
        }
        let day = bill.cadenceTitle == "Weekly" ? min(28, max(1, DateKey.dayOfMonth(bill.nextDateKey))) : min(31, max(1, DateKey.dayOfMonth(bill.lastDateKey)))
        let categoryId = data.categories.contains(where: { $0.id == bill.categoryId && $0.type == .expense }) ? bill.categoryId : (data.categories.first(where: { $0.id == "other" })?.id ?? data.categories.first?.id ?? "")
        guard !categoryId.isEmpty else { return "找不到可用分类" }
        return saveRecurring(id: nil, type: .expense, amount: bill.averageAmount, categoryId: categoryId, accountId: bill.accountId, day: day, note: bill.name, enabled: true)
    }

    // 7. 预算 4.0

    func budgetReportV4(ym: String? = nil, now: Date? = nil) -> BudgetV4Report {
        let n = now ?? nowProvider()
        let month = ym ?? DateKey.currentYM(now: n)
        return BudgetForecastEngine.report(ym: month, data: data, debts: debts, debtMeta: debtMeta, budgetPlan: budgetPlan, now: n)
    }

    // 8. 自动规则 3.0

    func ruleSandbox() -> RuleSandboxReport {
        RuleSandboxEngine.preview(rules: automationRules, data: data)
    }

    @discardableResult
    func applyRuleSandboxToHistory() -> Int {
        let result = RuleSandboxEngine.applyToHistory(rules: automationRules, data: data)
        guard result.result.applied, result.result.changedCount > 0 else {
            showToast("试运行没有发现需要改动的流水", style: .info)
            return 0
        }
        ruleUndoTransactions = result.result.before
        data = result.data
        commit()
        showToast("已按规则更新 \(result.result.changedCount) 笔历史流水（可撤销）", style: .success)
        return result.result.changedCount
    }

    var canUndoRuleApply: Bool { ruleUndoTransactions != nil }

    @discardableResult
    func undoRuleApply() -> Bool {
        guard let before = ruleUndoTransactions else { return false }
        data = RuleSandboxEngine.undo(data: data, before: before)
        ruleUndoTransactions = nil
        commit()
        showToast("已撤销本次规则批量应用", style: .info)
        return true
    }

    func moveAutomationRule(id: String, direction: Int) {
        let moved = RulePriorityEngine.move(rules: automationRules, id: id, direction: direction)
        guard moved != automationRules else { return }
        automationRules = moved
        writeAutomationRulesFile()
        showToast("规则优先级已调整", style: .info)
    }

    func setAutomationRulePriority(id: String, to index: Int) {
        let moved = RulePriorityEngine.setPriority(rules: automationRules, id: id, to: index)
        guard moved != automationRules else { return }
        automationRules = moved
        writeAutomationRulesFile()
    }

    // 9/10. 报告 3.0

    func merchantRanking(ym: String? = nil) -> [MerchantStat] {
        ReportV3Engine.merchants(txs: data.transactions, data: data, ym: ym, limit: 10)
    }

    func monthComparisonV3(ym: String? = nil) -> MonthComparisonV3 {
        ReportV3Engine.monthComparison(txs: data.transactions, data: data, ym: ym ?? DateKey.currentYM(now: nowProvider()))
    }

    func yearOverYearV3(ym: String? = nil) -> YearOverYearV3 {
        ReportV3Engine.yearOverYear(txs: data.transactions, ym: ym ?? DateKey.currentYM(now: nowProvider()))
    }

    func annualHighlights(year: Int? = nil) -> AnnualHighlights {
        let y = year ?? DateKey.year(of: DateKey.currentYM(now: nowProvider()))
        return ReportV3Engine.annualHighlights(txs: data.transactions, data: data, year: y)
    }

    func annualShareText(year: Int? = nil) -> String {
        let y = year ?? DateKey.year(of: DateKey.currentYM(now: nowProvider()))
        return ReportV3Engine.shareText(year: y, txs: data.transactions, data: data, lang: AppLanguage.zh.rawValue)
    }

    // 12. 安全 2.0：自动锁定

    func setAutoLockSeconds(_ seconds: Int) {
        let allowed = AutoLockPolicy.options.contains(seconds) ? seconds : 60
        data.settings.autoLockSeconds = allowed
        commit()
    }

    // MARK: - v7.4 规则引擎 2.0 与 CSV 导入批次撤销

    @discardableResult
    func applySmartRulesV74(_ rules: [SmartRuleV74]) -> Int {
        let before = Dictionary(uniqueKeysWithValues: data.transactions.map { ($0.id, $0.categoryId) })
        var copy = data
        let apps = SmartRuleEngineV74.apply(rules: rules, to: &copy)
        guard !apps.isEmpty else { return 0 }
        smartRuleUndoV74 = before
        data = copy
        commit()
        return apps.count
    }

    var canUndoSmartRulesV74: Bool { smartRuleUndoV74 != nil }

    @discardableResult
    func undoSmartRulesV74() -> Bool {
        guard let before = smartRuleUndoV74 else { return false }
        for idx in data.transactions.indices {
            if let old = before[data.transactions[idx].id] {
                data.transactions[idx].categoryId = old
            }
        }
        smartRuleUndoV74 = nil
        commit()
        return true
    }

    @discardableResult
    func importCSVDraftsV74(_ drafts: [TxDraft]) -> (added: Int, skipped: Int) {
        let before = Set(data.transactions.map(\.id))
        let result = importTransactions(drafts)
        let newIDs = data.transactions.map(\.id).filter { !before.contains($0) }
        lastCSVImportIDsV74 = newIDs
        return result
    }

    var canUndoCSVImportV74: Bool { !lastCSVImportIDsV74.isEmpty }

    /// 把上一次 CSV 导入的流水整批移入回收站（可再恢复），返回移走的笔数
    @discardableResult
    func undoLastCSVImportV74() -> Int {
        let ids = Set(lastCSVImportIDsV74)
        guard !ids.isEmpty else { return 0 }
        var moved = 0
        for tx in data.transactions where ids.contains(tx.id) {
            if let err = deleteTransaction(id: tx.id) {
                _ = err
            } else {
                moved += 1
            }
        }
        lastCSVImportIDsV74 = []
        return moved
    }
}
