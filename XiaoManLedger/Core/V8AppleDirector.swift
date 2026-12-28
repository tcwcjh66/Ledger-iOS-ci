import Foundation

#if canImport(FoundationModels)
import FoundationModels

// MARK: - v8.0 工程 3：Apple Foundation Models 端侧财务总监（iOS 26+）
// 通过 Tool Calling 让端侧模型先查询本地账本统计与流水证据，再生成建议；
// 老系统 / 非 Apple Intelligence 设备自动回退到 LocalDirectorEngineV8。

@available(iOS 26.0, *)
struct LedgerQueryToolV8: Tool {
    let name = "queryLedger"
    let description = "Read-only query over the user's local Ledger finance data. Always call this tool to get exact totals, budgets, categories, recent transactions and planning facts before answering. Never invent numbers."
    let data: LedgerData
    let now: Date

    @Generable
    struct Arguments {
        @Guide(description: "The user's finance topic or keywords, for example: 本月支出、餐饮、预算、最大分类、储蓄率、FIRE、最近流水")
        var query: String
    }

    func call(arguments: Arguments) async throws -> String {
        LocalDirectorEngineV8.contextSummary(for: arguments.query, data: data, now: now)
    }
}

@available(iOS 26.0, *)
enum AppleFoundationDirectorV8 {
    static func generate(question: String, data: LedgerData, now: Date) async throws -> String {
        let tool = LedgerQueryToolV8(data: data, now: now)
        let instructions = """
        You are Ledger's on-device personal finance director. You must call the queryLedger tool first to read exact local facts. \
        Never fabricate numbers, transactions, dates or categories. Answer in concise, friendly Simplified Chinese. \
        Mention concrete amounts in CNY and explain one or two actionable suggestions. Keep the answer under 180 Chinese characters.
        """
        let session = LanguageModelSession(tools: [tool], instructions: instructions)
        let prompt = "当前日期：\(DateKey.key(from: now))\n用户问题：\(question)"
        let response = try await session.respond(to: prompt)
        return response.content
    }
}
#endif