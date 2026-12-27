import Foundation

// MARK: - v7.0 场景账本模板 2.0：旅行 / 装修 / 婚礼 / 社团活动 / 副业 / 班级活动

enum SceneKindV7: String, CaseIterable, Codable, Identifiable, Sendable {
    case travel, renovation, wedding, club, sidejob, classActivity

    var id: String { rawValue }

    var title: String {
        switch self {
        case .travel: return "旅行账本"
        case .renovation: return "装修账本"
        case .wedding: return "婚礼账本"
        case .club: return "社团活动"
        case .sidejob: return "副业账本"
        case .classActivity: return "班级活动"
        }
    }

    var emoji: String {
        switch self {
        case .travel: return "✈️"
        case .renovation: return "🔨"
        case .wedding: return "💍"
        case .club: return "🎪"
        case .sidejob: return "💼"
        case .classActivity: return "🎓"
        }
    }

    var colorHex: String {
        switch self {
        case .travel: return "#5AB8FF"
        case .renovation: return "#FFB07C"
        case .wedding: return "#FF9CC8"
        case .club: return "#C79BFF"
        case .sidejob: return "#5FE0C4"
        case .classActivity: return "#FFD45E"
        }
    }

    var tagline: String {
        switch self {
        case .travel: return "机票、酒店、门票和美食分开记，回来一眼看清花了多少"
        case .renovation: return "主材、人工、家电分项盯预算，装修不超支"
        case .wedding: return "婚宴、婚纱、摄影、喜糖分项管理，礼金也能记"
        case .club: return "活动预算、采购、场地费，成员分摊清清楚楚"
        case .sidejob: return "收入与成本分开记，真正的副业利润一目了然"
        case .classActivity: return "班费收支公开透明，每次活动都能出结项报告"
        }
    }

    var suggestedCategories: [String] {
        switch self {
        case .travel: return ["transport", "housing", "fun", "food", "shopping"]
        case .renovation: return ["housing", "shopping", "daily", "transport"]
        case .wedding: return ["shopping", "housing", "food", "fun"]
        case .club: return ["fun", "food", "transport", "shopping"]
        case .sidejob: return ["study", "transport", "shopping", "daily"]
        case .classActivity: return ["fun", "food", "transport", "shopping"]
        }
    }

    var defaultBudget: Double {
        switch self {
        case .travel: return 3000
        case .renovation: return 50000
        case .wedding: return 30000
        case .club: return 2000
        case .sidejob: return 1000
        case .classActivity: return 1500
        }
    }

    var supportsMembers: Bool {
        self != .sidejob && self != .travel
    }

    var reportTitle: String { "\(title)结项报告" }
}

struct SceneProjectV7: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var name: String
    var kind: SceneKindV7
    var budget: Double
    var bookId: String?
    var members: [String]
    var createdAt: Date
    var closedAt: Date?
    var note: String
}

struct SceneMemberShareV7: Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var paid: Double
    var share: Double
    var balance: Double
    var statusText: String
}

struct SceneCategoryLineV7: Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var amount: Double
    var ratio: Double
}

struct SceneReportV7: Equatable, Sendable {
    var projectId: String
    var title: String
    var budget: Double
    var spent: Double
    var remaining: Double
    var txCount: Int
    var topCategory: String
    var memberShares: [SceneMemberShareV7]
    var categoryLines: [SceneCategoryLineV7]
    var summary: String
    var shareText: String
    var isOverBudget: Bool
    var progress: Double
}

enum SceneBooksV7 {
    static let storageKey = "xm.scene.projects.v7"

    static func templates() -> [SceneKindV7] { SceneKindV7.allCases }

    static func loadProjects(defaults: UserDefaults = .standard) -> [SceneProjectV7] {
        guard let data = defaults.data(forKey: storageKey),
              let list = try? JSONDecoder().decode([SceneProjectV7].self, from: data) else { return [] }
        return list
    }

    static func saveProjects(_ projects: [SceneProjectV7], defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(projects) {
            defaults.set(data, forKey: storageKey)
        }
    }

    static func createProject(name: String, kind: SceneKindV7, budget: Double, bookId: String? = nil,
                              members: [String] = [], note: String = "", now: Date = Date()) -> SceneProjectV7 {
        let cleanMembers = Array(Set(members.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty })).sorted()
        return SceneProjectV7(id: "scene-\(Int(now.timeIntervalSince1970))-\(Int.random(in: 1000...9999))",
                              name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? kind.title : name.trimmingCharacters(in: .whitespacesAndNewlines),
                              kind: kind, budget: max(0, Money.round2(budget)), bookId: bookId,
                              members: cleanMembers, createdAt: now, closedAt: nil, note: note)
    }

    static func memberShares(expenses: [Tx], members rawMembers: [String]) -> [SceneMemberShareV7] {
        let members = rawMembers.filter { !$0.isEmpty }
        guard !members.isEmpty else { return [] }
        let total = expenses.reduce(0) { $0 + $1.amount }
        let equalShare = total / Double(members.count)
        var paidByName: [String: Double] = [:]
        for tx in expenses {
            if let owner = members.first(where: { tx.note.contains($0) }) {
                paidByName[owner, default: 0] += tx.amount
            }
        }
        return members.map { name in
            let paid = Money.round2(paidByName[name, default: 0])
            let share = Money.round2(equalShare)
            let balance = Money.round2(paid - share)
            let status: String
            if abs(balance) < 0.01 { status = "已结清" }
            else if balance > 0 { status = "应收 \(Money.symbol(balance))" }
            else { status = "应付 \(Money.symbol(-balance))" }
            return SceneMemberShareV7(id: name, name: name, paid: paid, share: share, balance: balance, statusText: status)
        }
    }

    static func report(project: SceneProjectV7, data: LedgerData) -> SceneReportV7 {
        let expenses = data.transactions.filter { $0.type == .expense && $0.goalId == nil }
        let spent = Money.round2(expenses.reduce(0) { $0 + $1.amount })
        let remaining = Money.round2(project.budget - spent)
        let byCat = Dictionary(grouping: expenses, by: { $0.categoryId ?? "" }).mapValues { $0.reduce(0) { $0 + $1.amount } }
        let lines = byCat.map { id, amount -> SceneCategoryLineV7 in
            SceneCategoryLineV7(id: id, name: id.isEmpty ? "未分类" : data.categoryName(id), amount: Money.round2(amount),
                                ratio: spent > 0 ? amount / spent : 0)
        }.sorted { $0.amount > $1.amount }
        let top = lines.first?.name ?? "暂无支出"
        let shares = memberShares(expenses: expenses, members: project.members)
        let progress = project.budget > 0 ? spent / project.budget : 0
        let over = spent > project.budget + 0.005
        let summary: String
        if expenses.isEmpty {
            summary = "还没有支出记录。切换到「\(project.name)」账本记第一笔，结项报告会自动汇总。"
        } else if over {
            summary = "已花 \(Money.symbol(spent))，超出预算 \(Money.symbol(-remaining))。最大头是「\(top)」，建议检查还能压缩的分项。"
        } else {
            summary = "已花 \(Money.symbol(spent))，预算剩余 \(Money.symbol(remaining))，最大头是「\(top)」。"
        }
        var shareLines = ["\(project.kind.emoji) \(project.name) · \(project.kind.reportTitle)",
                          "预算 \(Money.symbol(project.budget)) ｜ 已花 \(Money.symbol(spent)) ｜ 结余 \(Money.symbol(remaining))",
                          "共 \(expenses.count) 笔支出，最大类是「\(top)」"]
        if !shares.isEmpty {
            shareLines.append("成员分摊：")
            for s in shares { shareLines.append("· \(s.name)：垫付 \(Money.symbol(s.paid))，应承担 \(Money.symbol(s.share))，\(s.statusText)") }
        }
        shareLines.append(over ? "⚠️ 已超预算，下一阶段要收紧" : "✅ 预算控制良好")
        shareLines.append("— 由 Ledger 本地生成，数据未上传")
        return SceneReportV7(projectId: project.id, title: project.kind.reportTitle, budget: project.budget,
                             spent: spent, remaining: remaining, txCount: expenses.count, topCategory: top,
                             memberShares: shares, categoryLines: lines, summary: summary,
                             shareText: shareLines.joined(separator: "\n"), isOverBudget: over, progress: progress)
    }
}