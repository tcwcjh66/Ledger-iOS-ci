import Foundation

// MARK: - 纯数据领域模型（不依赖 SwiftUI / SwiftData，可在任何平台编译与单测）
//
// 设计原则：
// 1. 持久层（SwiftData）与 UI 层都只和这些值类型打交道；
// 2. 所有金额用 Double 存“元”，计算统一走 Money.round2 收敛到分；
// 3. 存钱目标的钱真实存在「存钱罐」账户里（VAULT_ID），由带 goalId 的转账流水推导已存金额，
//    因此存钱不算支出、净资产不凭空变化。

enum Vault {
    static let id = "vault"
    static let name = "存钱罐"
    static let icon = "🐷"
    static let colorHex = "#FF9F0A"
}

enum TxType: String, Codable, CaseIterable, Sendable {
    case expense, income, transfer

    var title: String {
        switch self {
        case .expense: return "支出"
        case .income: return "收入"
        case .transfer: return "转账"
        }
    }
}

enum AccountKind: String, Codable, CaseIterable, Sendable {
    case debit, virtual, cash, credit

    var title: String {
        switch self {
        case .debit: return "储蓄卡"
        case .virtual: return "电子钱包"
        case .cash: return "现金"
        case .credit: return "信用卡"
        }
    }
}

enum CategoryKind: String, Codable, Sendable {
    case expense, income
}

struct LedgerAccount: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    var type: AccountKind
    var icon: String
    var colorHex: String
    var initial: Double
    var creditLimit: Double

    var isCredit: Bool { type == .credit }
}

struct LedgerCategory: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    var icon: String
    var colorHex: String
    var type: CategoryKind
    /// 分类月预算，0 表示未设置
    var budget: Double = 0
}

struct Tx: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var type: TxType
    var amount: Double
    var categoryId: String?
    var accountId: String
    var toAccountId: String?
    var date: String            // yyyy-MM-dd
    var note: String
    var goalId: String?
    var recurringId: String?
    var createdAt: Date
    // 3.1+ 多币种：amount 永远存折算后的人民币；原币金额与币种单独存，nil 表示人民币
    var currency: String? = nil
    var originalAmount: Double? = nil

    var ym: String { String(date.prefix(7)) }
    var isGoalTransfer: Bool { goalId != nil && type == .transfer }
}

struct Goal: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    var target: Double
    var icon: String
    var colorHex: String
    var deadline: String?       // yyyy-MM-dd，可为空
    var createdAt: Date
}

struct RecurringRule: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var type: TxType            // expense / income
    var amount: Double
    var categoryId: String
    var accountId: String
    var day: Int                // 每月几号（1...31，超出当月天数自动取月末）
    var note: String
    var enabled: Bool
    var sinceYM: String         // 生效起始账期
    var createdAt: Date
}

struct LedgerSettings: Codable, Hashable, Sendable {
    var nickname: String = "Ledger 用户"
    var isSample: Bool = true
    var lastAccountId: String? = "wx"
    var recurringSinceYM: String = ""
    var totalBudget: Double = 2000
    var createdAt: Date = Date()
    // 2.1+ 新增：偏好与安全
    var faceIDLock: Bool = false
    var reminderEnabled: Bool = false
    var reminderHour: Int = 20
    var liveActivityEnabled: Bool = false
    var lastBudgetAlertYM: String = ""
    /// v3.8 自动锁定：进入后台后超过该秒数再回来需要重新验证（0 = 立即锁定，默认 60 秒）
    var autoLockSeconds: Int = 60

    init(nickname: String = "Ledger 用户", isSample: Bool = true, lastAccountId: String? = "wx",
         recurringSinceYM: String = "", totalBudget: Double = 2000, createdAt: Date = Date(),
         faceIDLock: Bool = false, reminderEnabled: Bool = false, reminderHour: Int = 20,
         liveActivityEnabled: Bool = false, lastBudgetAlertYM: String = "", autoLockSeconds: Int = 60) {
        self.nickname = nickname
        self.isSample = isSample
        self.lastAccountId = lastAccountId
        self.recurringSinceYM = recurringSinceYM
        self.totalBudget = totalBudget
        self.createdAt = createdAt
        self.faceIDLock = faceIDLock
        self.reminderEnabled = reminderEnabled
        self.reminderHour = reminderHour
        self.liveActivityEnabled = liveActivityEnabled
        self.lastBudgetAlertYM = lastBudgetAlertYM
        self.autoLockSeconds = autoLockSeconds
    }

    private enum CodingKeys: String, CodingKey {
        case nickname, isSample, lastAccountId, recurringSinceYM, totalBudget, createdAt
        case faceIDLock, reminderEnabled, reminderHour, liveActivityEnabled, lastBudgetAlertYM, autoLockSeconds
    }

    /// 旧版（v2.0 / 网页版）备份里没有新字段，缺失时用默认值补齐
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        nickname = try c.decodeIfPresent(String.self, forKey: .nickname) ?? "Ledger 用户"
        isSample = try c.decodeIfPresent(Bool.self, forKey: .isSample) ?? true
        lastAccountId = try c.decodeIfPresent(String.self, forKey: .lastAccountId) ?? "wx"
        recurringSinceYM = try c.decodeIfPresent(String.self, forKey: .recurringSinceYM) ?? ""
        totalBudget = try c.decodeIfPresent(Double.self, forKey: .totalBudget) ?? 2000
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        faceIDLock = try c.decodeIfPresent(Bool.self, forKey: .faceIDLock) ?? false
        reminderEnabled = try c.decodeIfPresent(Bool.self, forKey: .reminderEnabled) ?? false
        reminderHour = try c.decodeIfPresent(Int.self, forKey: .reminderHour) ?? 20
        liveActivityEnabled = try c.decodeIfPresent(Bool.self, forKey: .liveActivityEnabled) ?? false
        lastBudgetAlertYM = try c.decodeIfPresent(String.self, forKey: .lastBudgetAlertYM) ?? ""
        autoLockSeconds = try c.decodeIfPresent(Int.self, forKey: .autoLockSeconds) ?? 60
    }
}

struct LedgerData: Codable, Hashable, Sendable {
    var schemaVersion: Int = 3
    var transactions: [Tx] = []
    var accounts: [LedgerAccount] = []
    var categories: [LedgerCategory] = []
    var goals: [Goal] = []
    var recurring: [RecurringRule] = []
    var settings: LedgerSettings = LedgerSettings()

    // 便捷查询
    func account(_ id: String?) -> LedgerAccount? {
        guard let id else { return nil }
        return accounts.first { $0.id == id }
    }

    func category(_ id: String?) -> LedgerCategory? {
        guard let id else { return nil }
        return categories.first { $0.id == id }
    }

    func goal(_ id: String) -> Goal? { goals.first { $0.id == id } }

    /// 记账/转账/一句话记账可选账户：排除存钱罐（它只能通过存钱目标进入）
    var spendableAccounts: [LedgerAccount] { accounts.filter { $0.id != Vault.id } }

    func accountName(_ id: String?) -> String {
        guard let id else { return "未分类" }
        if id == Vault.id { return accounts.first { $0.id == Vault.id }?.name ?? Vault.name }
        return accounts.first { $0.id == id }?.name ?? "未知账户"
    }

    func categoryName(_ id: String?) -> String {
        guard let id else { return "未分类" }
        return categories.first { $0.id == id }?.name ?? "未分类"
    }
}

// MARK: - 金额格式

enum Money {
    static func round2(_ v: Double) -> Double {
        guard v.isFinite else { return 0 }
        return (v * 100).rounded() / 100
    }

    private static let grouper: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.numberStyle = .decimal
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        f.usesGroupingSeparator = true
        return f
    }()

    /// 1,827.89
    static func plain(_ v: Double) -> String {
        grouper.string(from: NSNumber(value: round2(v))) ?? String(format: "%.2f", v)
    }

    /// ¥1,827.89 / −¥12.00
    static func symbol(_ v: Double, showsPlus: Bool = false) -> String {
        let r = round2(v)
        if r < 0 { return "−¥" + plain(abs(r)) }
        return (showsPlus ? "+¥" : "¥") + plain(r)
    }

    /// 图表轴用短金额：1.8k / 320
    static func compact(_ v: Double) -> String {
        let a = abs(v)
        if a >= 10000 { return String(format: "%.1fw", v / 10000) }
        if a >= 1000 { return String(format: "%.1fk", v / 1000) }
        return String(format: "%.0f", v)
    }
}

// MARK: - v7.3 旧版数据前向兼容解码
// Swift 自动合成的 Decodable 不会使用属性默认值：v3.8 及更早备份缺少后续新增字段时会直接抛 keyNotFound。
// 这里统一改成 decodeIfPresent，保证 v3.8 → v7.3 覆盖升级、旧备份恢复与同步合并都能读入。

extension LedgerAccount {
    private enum CodingKeys: String, CodingKey { case id, name, type, icon, colorHex, initial, creditLimit }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "账户"
        type = try c.decodeIfPresent(AccountKind.self, forKey: .type) ?? .debit
        icon = try c.decodeIfPresent(String.self, forKey: .icon) ?? "💳"
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? "#5AB8FF"
        initial = try c.decodeIfPresent(Double.self, forKey: .initial) ?? 0
        creditLimit = try c.decodeIfPresent(Double.self, forKey: .creditLimit) ?? 0
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(name, forKey: .name); try c.encode(type, forKey: .type)
        try c.encode(icon, forKey: .icon); try c.encode(colorHex, forKey: .colorHex)
        try c.encode(initial, forKey: .initial); try c.encode(creditLimit, forKey: .creditLimit)
    }
}

extension LedgerCategory {
    private enum CodingKeys: String, CodingKey { case id, name, icon, colorHex, type, budget }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "未分类"
        icon = try c.decodeIfPresent(String.self, forKey: .icon) ?? "✨"
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? "#9AA7BD"
        type = try c.decodeIfPresent(CategoryKind.self, forKey: .type) ?? .expense
        budget = try c.decodeIfPresent(Double.self, forKey: .budget) ?? 0
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(name, forKey: .name); try c.encode(icon, forKey: .icon)
        try c.encode(colorHex, forKey: .colorHex); try c.encode(type, forKey: .type); try c.encode(budget, forKey: .budget)
    }
}

extension Tx {
    private enum CodingKeys: String, CodingKey { case id, type, amount, categoryId, accountId, toAccountId, date, note, goalId, recurringId, createdAt, currency, originalAmount }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        type = try c.decodeIfPresent(TxType.self, forKey: .type) ?? .expense
        amount = try c.decodeIfPresent(Double.self, forKey: .amount) ?? 0
        categoryId = try c.decodeIfPresent(String.self, forKey: .categoryId)
        accountId = try c.decodeIfPresent(String.self, forKey: .accountId) ?? "wx"
        toAccountId = try c.decodeIfPresent(String.self, forKey: .toAccountId)
        date = try c.decodeIfPresent(String.self, forKey: .date) ?? "1970-01-01"
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        goalId = try c.decodeIfPresent(String.self, forKey: .goalId)
        recurringId = try c.decodeIfPresent(String.self, forKey: .recurringId)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date(timeIntervalSince1970: 0)
        currency = try c.decodeIfPresent(String.self, forKey: .currency)
        originalAmount = try c.decodeIfPresent(Double.self, forKey: .originalAmount)
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(type, forKey: .type); try c.encode(amount, forKey: .amount)
        try c.encodeIfPresent(categoryId, forKey: .categoryId); try c.encode(accountId, forKey: .accountId)
        try c.encodeIfPresent(toAccountId, forKey: .toAccountId); try c.encode(date, forKey: .date); try c.encode(note, forKey: .note)
        try c.encodeIfPresent(goalId, forKey: .goalId); try c.encodeIfPresent(recurringId, forKey: .recurringId)
        try c.encode(createdAt, forKey: .createdAt); try c.encodeIfPresent(currency, forKey: .currency)
        try c.encodeIfPresent(originalAmount, forKey: .originalAmount)
    }
}

extension Goal {
    private enum CodingKeys: String, CodingKey { case id, name, target, icon, colorHex, deadline, createdAt }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "存钱目标"
        target = try c.decodeIfPresent(Double.self, forKey: .target) ?? 0
        icon = try c.decodeIfPresent(String.self, forKey: .icon) ?? "🎯"
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? "#5AB8FF"
        deadline = try c.decodeIfPresent(String.self, forKey: .deadline)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date(timeIntervalSince1970: 0)
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(name, forKey: .name); try c.encode(target, forKey: .target)
        try c.encode(icon, forKey: .icon); try c.encode(colorHex, forKey: .colorHex)
        try c.encodeIfPresent(deadline, forKey: .deadline); try c.encode(createdAt, forKey: .createdAt)
    }
}

extension RecurringRule {
    private enum CodingKeys: String, CodingKey { case id, type, amount, categoryId, accountId, day, note, enabled, sinceYM, createdAt }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        type = try c.decodeIfPresent(TxType.self, forKey: .type) ?? .expense
        amount = try c.decodeIfPresent(Double.self, forKey: .amount) ?? 0
        categoryId = try c.decodeIfPresent(String.self, forKey: .categoryId) ?? "other"
        accountId = try c.decodeIfPresent(String.self, forKey: .accountId) ?? "wx"
        day = max(1, min(31, try c.decodeIfPresent(Int.self, forKey: .day) ?? 1))
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        sinceYM = try c.decodeIfPresent(String.self, forKey: .sinceYM) ?? ""
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date(timeIntervalSince1970: 0)
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(type, forKey: .type); try c.encode(amount, forKey: .amount)
        try c.encode(categoryId, forKey: .categoryId); try c.encode(accountId, forKey: .accountId); try c.encode(day, forKey: .day)
        try c.encode(note, forKey: .note); try c.encode(enabled, forKey: .enabled); try c.encode(sinceYM, forKey: .sinceYM)
        try c.encode(createdAt, forKey: .createdAt)
    }
}

extension LedgerData {
    private enum CodingKeys: String, CodingKey { case schemaVersion, transactions, accounts, categories, goals, recurring, settings }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        transactions = try c.decodeIfPresent([Tx].self, forKey: .transactions) ?? []
        accounts = try c.decodeIfPresent([LedgerAccount].self, forKey: .accounts) ?? []
        categories = try c.decodeIfPresent([LedgerCategory].self, forKey: .categories) ?? []
        goals = try c.decodeIfPresent([Goal].self, forKey: .goals) ?? []
        recurring = try c.decodeIfPresent([RecurringRule].self, forKey: .recurring) ?? []
        settings = try c.decodeIfPresent(LedgerSettings.self, forKey: .settings) ?? LedgerSettings()
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(schemaVersion, forKey: .schemaVersion); try c.encode(transactions, forKey: .transactions)
        try c.encode(accounts, forKey: .accounts); try c.encode(categories, forKey: .categories)
        try c.encode(goals, forKey: .goals); try c.encode(recurring, forKey: .recurring); try c.encode(settings, forKey: .settings)
    }
}