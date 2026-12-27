import Foundation

// MARK: - 默认分类 / 账户（iOS 系统色系）

enum Defaults {
    static let expenseCategories: [LedgerCategory] = [
        LedgerCategory(id: "food", name: "餐饮", icon: "🍜", colorHex: "#FF9F0A", type: .expense),
        LedgerCategory(id: "transport", name: "交通", icon: "🚌", colorHex: "#0A7CFF", type: .expense),
        LedgerCategory(id: "shopping", name: "购物", icon: "🛍️", colorHex: "#FF375F", type: .expense),
        LedgerCategory(id: "daily", name: "日用", icon: "🧴", colorHex: "#30B0C7", type: .expense),
        LedgerCategory(id: "fun", name: "娱乐", icon: "🎮", colorHex: "#AF52DE", type: .expense),
        LedgerCategory(id: "study", name: "学习", icon: "📚", colorHex: "#5856D6", type: .expense),
        LedgerCategory(id: "housing", name: "居住", icon: "🏠", colorHex: "#A2845E", type: .expense),
        LedgerCategory(id: "medical", name: "医疗", icon: "💊", colorHex: "#FF453A", type: .expense),
        LedgerCategory(id: "phone", name: "通讯", icon: "📱", colorHex: "#32ADE6", type: .expense),
        LedgerCategory(id: "gift", name: "人情", icon: "🎁", colorHex: "#FF7EB6", type: .expense),
        LedgerCategory(id: "clothes", name: "服饰", icon: "👕", colorHex: "#5E5CE6", type: .expense),
        LedgerCategory(id: "other", name: "其他", icon: "✨", colorHex: "#8E8E93", type: .expense)
    ]

    static let incomeCategories: [LedgerCategory] = [
        LedgerCategory(id: "allowance", name: "生活费", icon: "🧧", colorHex: "#32ADE6", type: .income),
        LedgerCategory(id: "salary", name: "工资", icon: "💰", colorHex: "#30B0C7", type: .income),
        LedgerCategory(id: "parttime", name: "兼职", icon: "💼", colorHex: "#0A7CFF", type: .income),
        LedgerCategory(id: "invest", name: "理财", icon: "📈", colorHex: "#5856D6", type: .income),
        LedgerCategory(id: "redpacket", name: "红包", icon: "🎀", colorHex: "#FF375F", type: .income),
        LedgerCategory(id: "other_in", name: "其他", icon: "✨", colorHex: "#8E8E93", type: .income)
    ]

    static var allCategories: [LedgerCategory] { expenseCategories + incomeCategories }

    /// 新用户账户初始余额为 0；示例数据保留初始余额，便于体验
    static func accounts(sample: Bool) -> [LedgerAccount] {
        [
            LedgerAccount(id: "bank", name: "储蓄卡", type: .debit, icon: "🏦", colorHex: "#5856D6", initial: sample ? 1500 : 0, creditLimit: 0),
            LedgerAccount(id: "wx", name: "微信钱包", type: .virtual, icon: "💬", colorHex: "#30B0C7", initial: sample ? 400 : 0, creditLimit: 0),
            LedgerAccount(id: "alipay", name: "支付宝", type: .virtual, icon: "💠", colorHex: "#0A7CFF", initial: sample ? 600 : 0, creditLimit: 0),
            LedgerAccount(id: "cash", name: "现金", type: .cash, icon: "💵", colorHex: "#FF9F0A", initial: sample ? 500 : 0, creditLimit: 0),
            LedgerAccount(id: "credit", name: "信用卡", type: .credit, icon: "💳", colorHex: "#AF52DE", initial: 0, creditLimit: 5000)
        ]
    }

    /// 给 UI 选色用的 iOS 系统色板
    static let palette: [String] = [
        "#0A7CFF", "#32ADE6", "#5856D6", "#AF52DE", "#FF375F", "#FF453A",
        "#FF9F0A", "#30B0C7", "#A2845E", "#FF7EB6", "#5E5CE6", "#8E8E93"
    ]

    /// 存钱目标可选图标
    static let goalIcons: [String] = ["🎧", "📱", "💻", "✈️", "📷", "🚲", "🎸", "🏀", "👟", "🎮", "📚", "🎁", "🐷", "💍", "⌚️", "🛹"]

    static func emptyState(now: Date = Date()) -> LedgerData {
        LedgerData(
            transactions: [],
            accounts: accounts(sample: false),
            categories: allCategories,
            goals: [],
            recurring: [],
            settings: LedgerSettings(nickname: "Ledger 用户", isSample: false, lastAccountId: "wx", recurringSinceYM: DateKey.currentYM(now: now), totalBudget: 2000, createdAt: now)
        )
    }

    static func sampleState(now: Date = Date()) -> LedgerData {
        var cats = allCategories
        let budgetMap = SampleData.categoryBudgets
        for i in cats.indices { cats[i].budget = budgetMap[cats[i].id] ?? 0 }
        return LedgerData(
            transactions: SampleData.generateTransactions(now: now),
            accounts: accounts(sample: true),
            categories: cats,
            goals: [],
            recurring: SampleData.recurringRules(sinceYM: "2026-07"),
            settings: LedgerSettings(nickname: "Ledger 用户", isSample: true, lastAccountId: "wx", recurringSinceYM: DateKey.currentYM(now: now), totalBudget: SampleData.totalBudget, createdAt: now)
        )
    }
}