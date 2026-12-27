import Foundation

// MARK: - v3.8 多场景账本：日常 / 旅行 / 装修 / 项目 / 报销 模板（纯 Foundation）

enum BookScene: String, Codable, CaseIterable, Identifiable, Sendable {
    case daily, travel, renovation, project, reimbursement

    var id: String { rawValue }

    var title: String {
        switch self {
        case .daily: return "日常账本"
        case .travel: return "旅行账本"
        case .renovation: return "装修账本"
        case .project: return "项目账本"
        case .reimbursement: return "报销账本"
        }
    }

    var enTitle: String {
        switch self {
        case .daily: return "Everyday"
        case .travel: return "Travel"
        case .renovation: return "Renovation"
        case .project: return "Project"
        case .reimbursement: return "Reimbursement"
        }
    }

    func title(_ lang: String) -> String { lang == AppLanguage.en.rawValue ? enTitle : title }

    var emoji: String {
        switch self {
        case .daily: return "🏠"
        case .travel: return "✈️"
        case .renovation: return "🔨"
        case .project: return "💼"
        case .reimbursement: return "🧾"
        }
    }

    var colorHex: String {
        switch self {
        case .daily: return "#5AB8FF"
        case .travel: return "#5FE0C4"
        case .renovation: return "#FFB07C"
        case .project: return "#C79BFF"
        case .reimbursement: return "#FFD45E"
        }
    }

    var defaultName: String { title }

    var defaultMonthlyBudget: Double {
        switch self {
        case .daily: return 2000
        case .travel: return 3000
        case .renovation: return 5000
        case .project: return 4000
        case .reimbursement: return 1500
        }
    }

    var hint: String {
        switch self {
        case .daily: return "吃饭、交通、购物，每天随手记"
        case .travel: return "机票酒店门票单独记，回来一眼看清花了多少"
        case .renovation: return "主材、人工、家电分项记，装修不超支"
        case .project: return "外包、差旅、采购分项管理"
        case .reimbursement: return "垫付先记这里，报销到账再核销"
        }
    }

    var hintEN: String {
        switch self {
        case .daily: return "Food, transport and shopping — your daily log"
        case .travel: return "Flights, hotels and tickets in one trip book"
        case .renovation: return "Materials, labor and appliances by item"
        case .project: return "Outsourcing, travel and purchases by project"
        case .reimbursement: return "Track advances, then settle when reimbursed"
        }
    }

    func hint(_ lang: String) -> String { lang == AppLanguage.en.rawValue ? hintEN : hint }
}

struct SceneBookSuggestion: Identifiable, Equatable, Sendable {
    var id: String { scene.rawValue }
    var scene: BookScene
    var suggestedBudget: Double
    var suggestedCategoryIds: [String]
}

enum SceneBookEngine {

    /// 场景对应的推荐分类 id（全部复用现有分类，不新建重复分类）
    static func suggestedCategoryIds(_ scene: BookScene) -> [String] {
        switch scene {
        case .daily: return ["food", "transport", "daily", "fun"]
        case .travel: return ["transport", "housing", "fun", "food"]
        case .renovation: return ["housing", "shopping", "daily", "transport"]
        case .project: return ["transport", "study", "shopping", "food"]
        case .reimbursement: return ["transport", "housing", "study", "food"]
        }
    }

    static func suggestions(from base: LedgerData) -> [SceneBookSuggestion] {
        BookScene.allCases.map { s in
            let ids = suggestedCategoryIds(s).filter { id in base.categories.contains { $0.id == id } }
            return SceneBookSuggestion(scene: s, suggestedBudget: s.defaultMonthlyBudget, suggestedCategoryIds: ids)
        }
    }

    /// 生成场景账本初始数据：保留基础分类结构，清空流水与个人目标；设置推荐月预算，并把推荐分类预算设为 0（由用户按需设置）
    static func makeData(scene: BookScene, from base: LedgerData, name: String? = nil, now: Date = Date()) -> LedgerData {
        var d = BookFactory.freshData(from: base, name: name ?? scene.defaultName, now: now)
        d.settings.totalBudget = scene.defaultMonthlyBudget
        d.settings.recurringSinceYM = DateKey.currentYM(now: now)
        d.settings.lastBudgetAlertYM = ""
        d.settings.isSample = false
        d.goals = []
        d.recurring = []
        d.transactions = []
        // 保留所有分类（避免旧数据缺失分类导致无法记账），只把预算归零
        d.categories = d.categories.map { c -> LedgerCategory in var x = c; x.budget = 0; return x }
        return d
    }

    /// 场景标签用于账本架展示：“旅行账本 · 月预算 ¥3,000”
    static func summary(scene: BookScene?, lang: String) -> String {
        guard let scene else { return "" }
        return "\(scene.emoji) \(scene.title(lang)) · \(lang == AppLanguage.en.rawValue ? "monthly budget" : "月预算") \(LedgerLocale.formatMoney(scene.defaultMonthlyBudget, lang: lang))"
    }
}

extension LedgerBook {
    var sceneTitle: String? {
        guard let raw = scene, let s = BookScene(rawValue: raw) else { return nil }
        return s.title
    }
}
