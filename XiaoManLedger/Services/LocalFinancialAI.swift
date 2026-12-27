import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// 本地 AI 财务助手 2.0：
/// - iOS 26+ 且设备支持 Apple Intelligence 时，使用系统 Foundation Models 完全离线生成财务点评；
/// - 不支持或调用失败时返回 nil，由现有的规则引擎 / 本地自然语言查账兜底。
@MainActor
enum LocalFinancialAI {
    static var isAvailable: Bool {
        if #available(iOS 26.0, *), AppleFoundationAI.isModelReady { return true }
        return false
    }

    static var badgeText: String {
        isAvailable ? "Apple 端侧模型 · 完全离线" : "规则引擎 · 离线可用"
    }

    static func ask(_ question: String, store: LedgerStore) async -> String? {
        guard isAvailable else { return nil }
        if #available(iOS 26.0, *) {
            return await AppleFoundationAI.respond(question: question, context: financialContext(store: store))
        }
        return nil
    }

    static func monthReview(store: LedgerStore) async -> String? {
        guard isAvailable else { return nil }
        let question = "请点评我这个月的消费情况，指出最值得注意的 1 个问题，并给 1 条具体可执行的省钱建议。"
        return await ask(question, store: store)
    }

    private static func financialContext(store: LedgerStore) -> String {
        let now = Date()
        let ym = DateKey.currentYM(now: now)
        let stats = store.monthStats(ym)
        let budget = store.settings.totalBudget
        let remain = budget - stats.expense
        let expenses = store.data.transactions.filter { $0.ym == ym && $0.type == .expense }
        var byCategory: [String: Double] = [:]
        for tx in expenses {
            let name = store.category(tx.categoryId)?.name ?? "未分类"
            byCategory[name, default: 0] += tx.amount
        }
        let top = byCategory.sorted { $0.value > $1.value }.prefix(5)
            .map { "\($0.key) \(String(format: "%.0f", $0.value))元" }
            .joined(separator: "、")
        let net = store.netWorth().net
        let days = max(1, Calendar.current.component(.day, from: now))
        return """
        当前月份：\(ym)（已过 \(days) 天）
        本月支出：\(String(format: "%.0f", stats.expense)) 元
        本月收入：\(String(format: "%.0f", stats.income)) 元
        本月预算：\(String(format: "%.0f", budget)) 元；预算剩余（负数代表超支）：\(String(format: "%.0f", remain)) 元
        本月记账笔数：\(expenses.count) 笔
        支出最高的分类：\(top.isEmpty ? "暂无支出" : top)
        当前净资产：\(String(format: "%.0f", net)) 元
        账本当前共有 \(store.data.transactions.count) 笔流水、\(store.data.accounts.count) 个账户。
        """
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
@MainActor
private enum AppleFoundationAI {
    static var isModelReady: Bool {
        if case .available = SystemLanguageModel.default.availability { return true }
        return false
    }

    static func respond(question: String, context: String) async -> String? {
        guard isModelReady else { return nil }
        do {
            let session = LanguageModelSession(instructions: """
            你是 Ledger 记账 App 的本地财务助手。只根据用户账本数据回答，用简体中文，先给结论再给 1 条可执行建议；不超过 140 字，不要编造数据，不要使用 Markdown 标题或列表符号。
            """)
            let prompt = """
            【我的账本数据】
            \(context)

            【我的问题】
            \(question)
            """
            let response = try await session.respond(to: prompt)
            let text = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : text
        } catch {
            return nil
        }
    }
}
#endif