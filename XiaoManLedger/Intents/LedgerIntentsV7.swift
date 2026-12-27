import AppIntents
import UIKit

// MARK: - v7.0 AI 原生：Siri / 快捷指令直达新中心与离线预测

private enum V7DeepLinkIntent {
    static func open(_ host: String) async {
        await MainActor.run {
            if let url = URL(string: "\(LedgerShared.deepLinkScheme)://\(host)") {
                UIApplication.shared.open(url)
            }
        }
    }
}

struct OpenForecastV7Intent: AppIntent {
    static var title: LocalizedStringResource = "打开 12 个月预测"
    static var description: IntentDescription = IntentDescription("打开 Ledger 的 12 个月现金流预测与压力测试中心。")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await V7DeepLinkIntent.open("forecast7")
        return .result(dialog: "12 个月预测与压力测试已打开 🔮")
    }
}

struct ForecastSummaryV7Intent: AppIntent {
    static var title: LocalizedStringResource = "未来一年现金流预测"
    static var description: IntentDescription = IntentDescription("离线读取本机账本，快速播报未来 12 个月现金流、财务健康分与 FIRE 进度。")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let reply: String = await MainActor.run {
            let repository = JSONFileLedgerRepository()
            let store = LedgerStore(repository: repository)
            let investments = store.investments.reduce(0) { $0 + InvestmentEngine.marketValue($1) }
            let debts = store.debts.filter { $0.direction == .borrow && !$0.settled }.reduce(0) { $0 + $1.remaining }
            let report = ForecastV7.makeReport(data: store.data, investmentsValue: investments, debtsRemaining: debts)
            return "未来 12 个月预计年末余额 \(Money.symbol(report.months.last?.endingBalance ?? 0))，最低 \(Money.symbol(report.months.map { $0.endingBalance }.min() ?? 0))。财务健康 \(report.health.score) 分（\(report.health.grade) 级），\(report.fire.title)。"
        }
        return .result(dialog: IntentDialog(stringLiteral: reply))
    }
}

struct OpenReconcileV7Intent: AppIntent {
    static var title: LocalizedStringResource = "打开对账中心"
    static var description: IntentDescription = IntentDescription("打开 Ledger 对账中心 2.0，导入并核对微信 / 支付宝 / 银行账单。")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await V7DeepLinkIntent.open("reconcile7")
        return .result(dialog: "对账中心 2.0 已打开 🔍")
    }
}

struct OpenLocalAIV7Intent: AppIntent {
    static var title: LocalizedStringResource = "打开本地 AI 财务助手"
    static var description: IntentDescription = IntentDescription("打开 Ledger 本地 AI 4.0：月报解读、自然语言查账与语音多笔记账。")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await V7DeepLinkIntent.open("ai4")
        return .result(dialog: "本地 AI 财务助手 4.0 已打开 🧠")
    }
}

struct OpenInvoiceVaultV7Intent: AppIntent {
    static var title: LocalizedStringResource = "打开票据档案"
    static var description: IntentDescription = IntentDescription("打开 Ledger 报销与票据档案 2.0。")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await V7DeepLinkIntent.open("invoice7")
        return .result(dialog: "票据档案 2.0 已打开 🧾")
    }
}

struct OpenPrivacyVaultV7Intent: AppIntent {
    static var title: LocalizedStringResource = "打开隐私保险箱"
    static var description: IntentDescription = IntentDescription("打开 Ledger 隐私保险箱 2.0。")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await V7DeepLinkIntent.open("vault7")
        return .result(dialog: "隐私保险箱 2.0 已打开 🔐")
    }
}

struct OpenAnnualStoryV7Intent: AppIntent {
    static var title: LocalizedStringResource = "打开年度消费故事 2.0"
    static var description: IntentDescription = IntentDescription("打开 Ledger 年度消费故事 2.0，查看消费人格与徽章。")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await V7DeepLinkIntent.open("story7")
        return .result(dialog: "年度消费故事 2.0 已打开 🎬")
    }
}

struct OpenFinanceClassV7Intent: AppIntent {
    static var title: LocalizedStringResource = "打开财务小课堂"
    static var description: IntentDescription = IntentDescription("打开 Ledger 财务小课堂 2.0，学习今日 30 秒理财知识。")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await V7DeepLinkIntent.open("class7")
        return .result(dialog: "财务小课堂 2.0 已打开 🎓")
    }
}

struct OpenDataFreedomV7Intent: AppIntent {
    static var title: LocalizedStringResource = "打开数据自由中心"
    static var description: IntentDescription = IntentDescription("打开 Ledger 数据自由 2.0：多平台导入、标准导出与版本快照。")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await V7DeepLinkIntent.open("freedom7")
        return .result(dialog: "数据自由 2.0 已打开 🕊️")
    }
}