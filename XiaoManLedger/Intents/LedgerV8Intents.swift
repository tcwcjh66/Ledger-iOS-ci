import AppIntents
import Foundation
import UIKit

// MARK: - v8.0 App Intents（不占用 App Shortcuts 10 条配额，可在快捷指令 App 中搜索使用）

struct IngestBillTextV8Intent: AppIntent {
    static var title: LocalizedStringResource = "账单文本自动入账 v8"
    static var description: IntentDescription = IntentDescription("把支付截图文本、通知或账单明细交给 Ledger v8 全渠道流水线解析，并写入本机账本。")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "账单文本", description: "粘贴微信/支付宝付款文本或账单明细")
    var text: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let reply: String = await MainActor.run {
            let store = LedgerStore(repository: JSONFileLedgerRepository())
            let account = IngestPipelineV8.resolvedAccount(store.settings.lastAccountId ?? "", accounts: store.data.accounts)
            let outcome = IngestPipelineV8.ingest(
                IngestInputV8(channel: .share, text: text, defaultAccountId: account),
                existing: store.data.transactions, categories: store.data.categories,
                accounts: store.data.accounts, templates: MerchantTemplateStoreV8.load()
            )
            guard !outcome.drafts.isEmpty else {
                return outcome.warnings.first ?? "没有识别到账单"
            }
            let result = store.importTransactions(outcome.drafts)
            return "识别 \(outcome.drafts.count) 笔，已导入 \(result.added) 笔，跳过 \(result.skipped) 笔"
        }
        return .result(dialog: "\(reply)")
    }
}

struct AskFinanceDirectorV8Intent: AppIntent {
    static var title: LocalizedStringResource = "问 Ledger 财务总监 v8"
    static var description: IntentDescription = IntentDescription("离线读取本机 Ledger 账本，由本地财务规则引擎回答支出、预算、储蓄与长期规划问题；支持的设备会升级为 Apple 端侧模型。")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "问题", description: "比如：本月预算还剩多少、我的储蓄率健康吗")
    var question: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let reply: String = await MainActor.run {
            let store = LedgerStore(repository: JSONFileLedgerRepository())
            return LocalDirectorEngineV8.analyze(question: question, data: store.data, now: Date()).answer
        }
        return .result(dialog: "\(reply)")
    }
}

struct OpenV8StudioIntent: AppIntent {
    static var title: LocalizedStringResource = "打开 Ledger v8 工程中心"
    static var description: IntentDescription = IntentDescription("直达 Ledger v8.0 七大工程中心。")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "入口", description: "accounting / pipeline / director / sync / planning / system / engineering")
    var focus: String?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let target = (focus ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        await MainActor.run {
            let url = URL(string: "\(LedgerShared.deepLinkScheme)://v8" + (target.isEmpty ? "" : "?focus=\(target)"))
            if let url { UIApplication.shared.open(url) }
        }
        return .result(dialog: "正在打开 Ledger v8 工程中心")
    }
}