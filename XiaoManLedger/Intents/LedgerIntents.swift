import AppIntents
import SwiftData
import Foundation
import UIKit

// MARK: - Siri / 快捷指令 / 聚焦：一句话记一笔
//
// 例：「嘿 Siri，用 Ledger 记一笔 25 元午饭」
// 走与 App 内完全相同的 QuickParser 与 LedgerStore 校验，不绕过任何业务规则。

struct AddExpenseIntent: AppIntent {
    static var title: LocalizedStringResource = "记一笔"
    static var description: IntentDescription = IntentDescription("用 Ledger 快速记一笔支出，自动识别分类与账户，并写入 iCloud 以外的本机账本。")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "金额", description: "花了多少钱（元）")
    var amount: Double

    @Parameter(title: "备注", description: "比如：午饭、奶茶、打车")
    var note: String?

    @Parameter(title: "账户", description: "比如：微信钱包、支付宝、现金；不填则用上次的账户")
    var account: String?

    static var parameterSummary: some ParameterSummary {
        Summary("记一笔 \(\.$amount) 元") {
            \.$note
            \.$account
        }
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let saved: Bool = await MainActor.run {
            let repository = JSONFileLedgerRepository()
            let store = LedgerStore(repository: repository)

            let text = [note ?? "", TxDraft.text(from: amount), account ?? ""].joined(separator: " ")
            var parsed = QuickParser.parse(
                text,
                categories: store.categories,
                accounts: store.accounts,
                lastAccountId: store.settings.lastAccountId
            )
            // 这是「记支出」意图：即便备注里带了“工资”之类词，也按支出处理
            parsed.type = .expense
            parsed.amount = Money.round2(amount)
            if let cat = store.category(parsed.categoryId), cat.type == .income {
                parsed.categoryId = store.expenseCategories.first(where: { $0.id == "other" })?.id ?? store.expenseCategories.first?.id ?? ""
            }
            if parsed.accountId == Vault.id || store.spendableAccounts.first(where: { $0.id == parsed.accountId }) == nil {
                parsed.accountId = store.spendableAccounts.first?.id ?? ""
            }

            let draft = TxDraft(
                id: nil, type: .expense, amountText: TxDraft.text(from: amount),
                categoryId: parsed.categoryId, accountId: parsed.accountId, toAccountId: "",
                date: Date(), note: parsed.note
            )
            return store.saveTransaction(draft) == nil
        }
        if saved {
            return .result(dialog: "已记好，Ledger 帮你记下了")
        }
        return .result(dialog: "没能记上，请打开 Ledger 检查金额与账户")
    }
}

// MARK: - 今天花了多少（只读查询）

struct TodaySpentIntent: AppIntent {
    static var title: LocalizedStringResource = "今天花了多少"
    static var description: IntentDescription = IntentDescription("查询 Ledger 里今天已经记录的支出合计与笔数，不修改任何数据。")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let reply: String = await MainActor.run {
            let repository = JSONFileLedgerRepository()
            let store = LedgerStore(repository: repository)
            let today = DateKey.todayKey()
            let txs = store.data.transactions.filter { $0.date == today && $0.type == .expense && $0.goalId == nil }
            let total = txs.reduce(0.0) { $0 + $1.amount }
            if txs.isEmpty { return "今天还没有记支出，点开 Ledger 记一笔吧" }
            return "今天在 Ledger 记了 \(txs.count) 笔支出，共 \(Money.symbol(Money.round2(total)))"
        }
        return .result(dialog: IntentDialog(stringLiteral: reply))
    }
}

// MARK: - 打开小鲸鱼（深链进入养成页）

struct OpenMascotIntent: AppIntent {
    static var title: LocalizedStringResource = "打开小鲸鱼"
    static var description: IntentDescription = IntentDescription("打开 Ledger 的小鲸鱼养成页，查看等级、鱼干与连续记账天数。")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run {
            if let url = URL(string: "\(LedgerShared.deepLinkScheme)://mascot") {
                UIApplication.shared.open(url)
            }
        }
        return .result(dialog: "小鲸鱼来啦 🐳")
    }
}

// MARK: - 本月还剩多少预算（只读查询）

struct BudgetRemainingIntent: AppIntent {
    static var title: LocalizedStringResource = "本月还剩多少预算"
    static var description: IntentDescription = IntentDescription("查询 Ledger 本月预算剩余、已花金额与今天起日均可用，不修改任何数据。")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let reply: String = await MainActor.run {
            let repository = JSONFileLedgerRepository()
            let store = LedgerStore(repository: repository)
            let budget = store.settings.totalBudget
            let ym = DateKey.currentYM()
            let st = store.monthStats(ym)
            guard budget > 0 else { return "还没有设置本月预算，点开 Ledger 设一个吧" }
            let remaining = Money.round2(budget - st.expense)
            if remaining < 0 {
                return "本月已花 \(Money.symbol(st.expense))，超出预算 \(Money.symbol(-remaining))，后面几天稍微收着点"
            }
            let perDay = Money.round2(remaining / Double(max(1, DateKey.daysLeft(in: ym))))
            return "本月预算 \(Money.symbol(budget))，已花 \(Money.symbol(st.expense))，还剩 \(Money.symbol(remaining))，今天起日均可用 \(Money.symbol(perDay))"
        }
        return .result(dialog: IntentDialog(stringLiteral: reply))
    }
}

// MARK: - 打开现金流日历

struct OpenCashflowIntent: AppIntent {
    static var title: LocalizedStringResource = "打开现金流日历"
    static var description: IntentDescription = IntentDescription("打开 Ledger 的现金流日历，查看未来 30 天账单和今天可以放心花多少。")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run {
            if let url = URL(string: "\(LedgerShared.deepLinkScheme)://cashflow") {
                UIApplication.shared.open(url)
            }
        }
        return .result(dialog: "现金流日历来啦 💰")
    }
}

// MARK: - 打开截图记账（快捷指令：截屏 → 拷贝到剪贴板 → 打开 Ledger 识别）

struct OpenScanImportIntent: AppIntent {
    static var title: LocalizedStringResource = "截图记账"
    static var description: IntentDescription = IntentDescription("在快捷指令里先截屏并拷贝到剪贴板，再运行本动作，打开 Ledger 的截图识别页自动 OCR 出待确认账单。")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run {
            if let url = URL(string: "\(LedgerShared.deepLinkScheme)://scan?clipboard=1") {
                UIApplication.shared.open(url)
            }
        }
        return .result(dialog: "打开截图记账，正在读取剪贴板里的支付截图 📸")
    }
}


// MARK: - v3.6 打开报告工作室 / 自动规则 / 净资产 / 年度预算

struct OpenReportStudioIntent: AppIntent {
    static var title: LocalizedStringResource = "打开报告工作室"
    static var description: IntentDescription = IntentDescription("打开 Ledger 报告工作室，生成 PDF 月报与每周摘要长图。")
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run {
            if let url = URL(string: "\(LedgerShared.deepLinkScheme)://report") { UIApplication.shared.open(url) }
        }
        return .result(dialog: "报告工作室已打开 📑")
    }
}

struct OpenRulesCenterIntent: AppIntent {
    static var title: LocalizedStringResource = "打开自动规则"
    static var description: IntentDescription = IntentDescription("打开 Ledger 自动规则中心，管理自动分类规则、退款配对与涨价提醒。")
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run {
            if let url = URL(string: "\(LedgerShared.deepLinkScheme)://rules") { UIApplication.shared.open(url) }
        }
        return .result(dialog: "自动规则已打开 🧠")
    }
}

struct OpenNetWorthIntent: AppIntent {
    static var title: LocalizedStringResource = "打开净资产"
    static var description: IntentDescription = IntentDescription("打开 Ledger 资产与负债 2.0，查看净资产走势和信用卡体检。")
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run {
            if let url = URL(string: "\(LedgerShared.deepLinkScheme)://networth") { UIApplication.shared.open(url) }
        }
        return .result(dialog: "资产与负债已打开 🧮")
    }
}

struct OpenBudgetPlanIntent: AppIntent {
    static var title: LocalizedStringResource = "打开年度预算"
    static var description: IntentDescription = IntentDescription("打开 Ledger 预算 3.0，查看年度、季度和家庭共同月预算。")
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run {
            if let url = URL(string: "\(LedgerShared.deepLinkScheme)://budgetplan") { UIApplication.shared.open(url) }
        }
        return .result(dialog: "预算 3.0 已打开 📅")
    }
}

// MARK: - v3.7 新增独立 AppIntent（不占用 10 个 AppShortcut 名额）

struct AddIncomeIntent: AppIntent {
    static var title: LocalizedStringResource = "记一笔收入"
    static var description: IntentDescription = IntentDescription("用 Ledger 记一笔收入（工资、兼职、红包等），自动识别分类与账户。")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "金额", description: "收入多少钱（元）")
    var amount: Double

    @Parameter(title: "备注", description: "比如：兼职工资、报销到账、红包")
    var note: String?

    @Parameter(title: "账户", description: "比如：银行卡、微信钱包；不填则用上次的账户")
    var account: String?

    static var parameterSummary: some ParameterSummary {
        Summary("记一笔收入 \(\.$amount) 元") {
            \.$note
            \.$account
        }
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let result: String = await MainActor.run {
            let repository = JSONFileLedgerRepository()
            let store = LedgerStore(repository: repository)
            let text = [note ?? "", TxDraft.text(from: amount), account ?? ""].joined(separator: " ")
            var parsed = QuickParser.parse(text, categories: store.categories, accounts: store.accounts, lastAccountId: store.settings.lastAccountId)
            parsed.type = .income
            parsed.amount = Money.round2(amount)
            if let cat = store.category(parsed.categoryId), cat.type != .income {
                parsed.categoryId = store.incomeCategories.first(where: { $0.id == "salary" })?.id ?? store.incomeCategories.first?.id ?? ""
            }
            if parsed.accountId == Vault.id || store.spendableAccounts.first(where: { $0.id == parsed.accountId }) == nil {
                parsed.accountId = store.spendableAccounts.first?.id ?? ""
            }
            let draft = TxDraft(id: nil, type: .income, amountText: TxDraft.text(from: amount),
                                categoryId: parsed.categoryId, accountId: parsed.accountId, toAccountId: "",
                                date: Date(), note: parsed.note)
            if store.saveTransaction(draft) == nil { return "已记好收入 \(Money.symbol(Money.round2(amount)))" }
            return "没能记上，请打开 Ledger 检查金额与账户"
        }
        return .result(dialog: IntentDialog(stringLiteral: result))
    }
}

struct AskLedgerIntent: AppIntent {
    static var title: LocalizedStringResource = "问问小账"
    static var description: IntentDescription = IntentDescription("用自然语言问 Ledger：本月餐饮花了多少、预算还剩多少、今年花得最多的分类。完全离线解析。")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "问题", description: "比如：本月餐饮花了多少")
    var question: String

    static var parameterSummary: some ParameterSummary {
        Summary("问 Ledger \(\.$question)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let reply: String = await MainActor.run {
            let repository = JSONFileLedgerRepository()
            let store = LedgerStore(repository: repository)
            return store.naturalQuery(question).text
        }
        return .result(dialog: IntentDialog(stringLiteral: reply))
    }
}

struct DebtDueIntent: AppIntent {
    static var title: LocalizedStringResource = "最近要还谁钱"
    static var description: IntentDescription = IntentDescription("查询 Ledger 里 7 天内到期或已逾期的借入债务，以及未还本金合计。")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let reply: String = await MainActor.run {
            let repository = JSONFileLedgerRepository()
            let store = LedgerStore(repository: repository)
            let due = store.debtDueSoon(within: 7)
            let borrow = DebtEngine.total(store.debts, direction: .borrow)
            guard !due.isEmpty else {
                return borrow > 0 ? "最近 7 天没有到期债务，我总共还欠 \(Money.symbol(borrow))。" : "最近没有要还的钱，轻松！"
            }
            let items = due.prefix(4).map { d -> String in
                let days = DebtEngine.daysUntilDue(d, now: Date()) ?? 0
                let when = days < 0 ? "已逾期 \(-days) 天" : (days == 0 ? "今天到期" : "\(days) 天后到期")
                return "\(d.counterparty) \(Money.symbol(d.remaining))（\(when)）"
            }.joined(separator: "、")
            return "最近要留意 \(due.count) 笔：\(items)。未还合计 \(Money.symbol(borrow))。"
        }
        return .result(dialog: IntentDialog(stringLiteral: reply))
    }
}

struct OpenAskCenterIntent: AppIntent {
    static var title: LocalizedStringResource = "打开问问小账"
    static var description: IntentDescription = IntentDescription("打开 Ledger 的自然语言查账页面。")
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run {
            if let url = URL(string: "\(LedgerShared.deepLinkScheme)://ask") { UIApplication.shared.open(url) }
        }
        return .result(dialog: "问问小账已打开 💬")
    }
}

// MARK: - v4.0 系统级快捷闭环（独立 AppIntent，不占用 AppShortcuts 10 个名额）

struct AddTravelExpenseIntent: AppIntent {
    static var title: LocalizedStringResource = "记一笔旅行账"
    static var description: IntentDescription = IntentDescription("按当前旅行模式的目的地货币记一笔账，自动折算人民币并打上旅行标签。")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "当地货币金额", description: "比如：1200 日元")
    var amount: Double

    @Parameter(title: "备注", description: "比如：拉面、药妆")
    var note: String?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let reply: String = await MainActor.run {
            guard amount > 0 else { return "金额要大于 0" }
            let repository = JSONFileLedgerRepository()
            let store = LedgerStore(repository: repository)
            let text = note ?? "旅行消费"
            guard let raw = UserDefaults.standard.data(forKey: TravelModeStoreKeys.active),
                  let trip = try? JSONDecoder().decode(TravelTrip.self, from: raw), trip.isActive else {
                // 没开旅行模式时降级为普通支出，不让用户卡住
                let cat = QuickParser.guessCategoryId(text, type: .expense, categories: store.categories)
                let acc = store.spendableAccounts.first(where: { $0.id == store.settings.lastAccountId }) ?? store.spendableAccounts.first
                let draft = TxDraft(id: nil, type: .expense, amountText: TxDraft.text(from: amount),
                                    categoryId: cat, accountId: acc?.id ?? "", toAccountId: "", date: Date(), note: text)
                if store.saveTransaction(draft) == nil { return "未开启旅行模式，已按普通支出记下 \(Money.symbol(Money.round2(amount)))" }
                return "记账失败，请打开 Ledger 检查账户"
            }
            let cat = QuickParser.guessCategoryId(text, type: .expense, categories: store.categories)
            let acc = store.spendableAccounts.first(where: { $0.id == store.settings.lastAccountId }) ?? store.spendableAccounts.first
            guard let acc else { return "请先在 Ledger 添加可用账户" }
            if let err = store.saveForeignExpense(
                originalAmount: amount, currencyCode: trip.currencyCode, categoryId: cat,
                accountId: acc.id, date: Date(), note: "\(text) \(trip.tag)"
            ) { return "记账失败：\(err)" }
            let cny = CurrencyBook.toCNY(amount, code: trip.currencyCode, overrides: store.fxOverrides)
            return "已记 \(trip.destination) 旅行账：\(CurrencyBook.format(amount, code: trip.currencyCode)) ≈ \(Money.symbol(cny))"
        }
        return .result(dialog: IntentDialog(stringLiteral: reply))
    }
}

struct TravelBudgetIntent: AppIntent {
    static var title: LocalizedStringResource = "旅行预算还剩多少"
    static var description: IntentDescription = IntentDescription("查询当前旅行模式的目的地、已花金额、预算剩余与剩余日均可用。")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let reply: String = await MainActor.run {
            guard let raw = UserDefaults.standard.data(forKey: TravelModeStoreKeys.active),
                  let trip = try? JSONDecoder().decode(TravelTrip.self, from: raw), trip.isActive else {
                return "当前没有开启旅行模式。打开 Ledger「旅行 · 外币模式」开启一趟吧。"
            }
            let repository = JSONFileLedgerRepository()
            let store = LedgerStore(repository: repository)
            let st = TravelMath.stats(trip: trip, all: store.data.transactions, overrides: store.fxOverrides)
            if st.remainingCNY < 0 {
                return "\(trip.destination) 之旅预算已超 \(Money.symbol(-st.remainingCNY))，已花 \(Money.symbol(st.spentCNY))。"
            }
            let daily = st.daysLeft > 0 ? "，剩余日均可用 \(Money.symbol(st.dailyAllowanceCNY))" : ""
            return "\(trip.destination) 之旅已花 \(Money.symbol(st.spentCNY))，预算 \(Money.symbol(st.budgetCNY))，还剩 \(Money.symbol(st.remainingCNY))\(daily)。"
        }
        return .result(dialog: IntentDialog(stringLiteral: reply))
    }
}

struct AIReviewIntent: AppIntent {
    static var title: LocalizedStringResource = "AI 财务复盘"
    static var description: IntentDescription = IntentDescription("在本机生成本月 AI 财务复盘：评分、预算体检、异常分类增长与省钱建议，完全离线。")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let reply: String = await MainActor.run {
            let repository = JSONFileLedgerRepository()
            let store = LedgerStore(repository: repository)
            return AIFinanceCopilot.plainText(AIFinanceCopilot.review(store: store))
        }
        return .result(dialog: IntentDialog(stringLiteral: reply))
    }
}

private struct DeepLinkOpenIntent {
    static func open(_ path: String) async {
        await MainActor.run {
            if let url = URL(string: "\(LedgerShared.deepLinkScheme)://\(path)") { UIApplication.shared.open(url) }
        }
    }
}

struct OpenAutoBookkeepingIntent: AppIntent {
    static var title: LocalizedStringResource = "打开自动记账 2.0"
    static var description: IntentDescription = IntentDescription("打开 Ledger 自动记账页，用支付截图 / 剪贴板 / 银行短信一次识别多笔。")
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult & ProvidesDialog {
        await DeepLinkOpenIntent.open("autobook")
        return .result(dialog: "自动记账已打开 🧾")
    }
}

struct OpenTravelModeIntent: AppIntent {
    static var title: LocalizedStringResource = "打开旅行模式"
    static var description: IntentDescription = IntentDescription("打开 Ledger 旅行 / 外币模式，查看预算环、日均可用或开启新旅程。")
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult & ProvidesDialog {
        await DeepLinkOpenIntent.open("travel")
        return .result(dialog: "旅行模式已打开 ✈️")
    }
}

struct OpenWebDAVSyncIntent: AppIntent {
    static var title: LocalizedStringResource = "打开加密同步"
    static var description: IntentDescription = IntentDescription("打开 Ledger 加密多端同步，配置 WebDAV 或通过文件 App 离线交换账本。")
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult & ProvidesDialog {
        await DeepLinkOpenIntent.open("webdav")
        return .result(dialog: "加密同步已打开 🔐")
    }
}

struct OpenFamilyShareIntent: AppIntent {
    static var title: LocalizedStringResource = "打开离线家庭共享"
    static var description: IntentDescription = IntentDescription("打开 Ledger 离线家庭共享，用二维码 / AirDrop 面对面交换账本。")
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult & ProvidesDialog {
        await DeepLinkOpenIntent.open("familyshare")
        return .result(dialog: "离线家庭共享已打开 👨‍👩‍👧")
    }
}

struct OpenAnnualStoryIntent: AppIntent {
    static var title: LocalizedStringResource = "打开年度大片"
    static var description: IntentDescription = IntentDescription("打开 Ledger 年度可视化大片 4.0，查看动态图表并生成分享海报。")
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult & ProvidesDialog {
        await DeepLinkOpenIntent.open("annualstory")
        return .result(dialog: "年度大片已打开 🎬")
    }
}

struct OpenSecurityCenterIntent: AppIntent {
    static var title: LocalizedStringResource = "打开数据安全中心"
    static var description: IntentDescription = IntentDescription("打开 Ledger 数据安全 3.0，做账本体检、自动修复或恢复本机加密保险箱。")
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult & ProvidesDialog {
        await DeepLinkOpenIntent.open("security")
        return .result(dialog: "数据安全中心已打开 🛡️")
    }
}

struct OpenUpdateCenterIntent: AppIntent {
    static var title: LocalizedStringResource = "打开版本与更新"
    static var description: IntentDescription = IntentDescription("打开 Ledger 发布与验收页，查看版本号、更新日志与检查更新。")
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult & ProvidesDialog {
        await DeepLinkOpenIntent.open("update")
        return .result(dialog: "发布与验收页已打开 🚀")
    }
}

// MARK: - v7.5 本地 AI 周报 / 异常提醒 / 工程中心

struct WeeklyCoachVoiceIntent: AppIntent {
    static var title: LocalizedStringResource = "问 Ledger 本周花了多少"
    static var description: IntentDescription = IntentDescription("在设备本地生成近 7 天消费周报与异常提醒，不修改账本、不上传数据。")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let reply: String = await MainActor.run {
            let store = LedgerStore(repository: JSONFileLedgerRepository())
            let report = LocalAICoachV75.weeklyReport(data: store.data)
            if report.transactionCount == 0 { return "本周还没有流水，记一笔后就能生成周报啦" }
            let first = report.highlights.prefix(2).joined(separator: " ")
            if let a = report.anomalies.first {
                return "本周支出 \(Money.symbol(report.expense))。\(first) 提醒：\(a.title)。"
            }
            return "本周支出 \(Money.symbol(report.expense))，收入 \(Money.symbol(report.income))。\(first)"
        }
        return .result(dialog: IntentDialog(stringLiteral: reply))
    }
}

struct AnomalyAlertIntent: AppIntent {
    static var title: LocalizedStringResource = "异常消费提醒"
    static var description: IntentDescription = IntentDescription("扫描本月的重复记账、大额单笔、预算消耗过快与分类支出飙升。")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let reply: String = await MainActor.run {
            let store = LedgerStore(repository: JSONFileLedgerRepository())
            let report = LocalAICoachV75.monthlyReport(data: store.data)
            guard let first = report.anomalies.first else { return "本月暂未发现异常消费，节奏很稳 ✨" }
            return "发现 \(report.anomalies.count) 条值得留意：\(first.title) — \(first.detail)"
        }
        return .result(dialog: IntentDialog(stringLiteral: reply))
    }
}

struct OpenV75StudioIntent: AppIntent {
    static var title: LocalizedStringResource = "打开 Ledger 工程中心"
    static var description: IntentDescription = IntentDescription("打开 v7.5 工程收官中心：iOS 27 验收、本地 AI 周报、备份轮换、同步自检与无障碍。")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await DeepLinkOpenIntent.open("v75")
        return .result(dialog: "Ledger 工程中心已打开 🧩")
    }
}

struct XiaoManShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddExpenseIntent(),
            phrases: [
                "用 \(.applicationName) 记一笔",
                "用 \(.applicationName) 记一笔消费",
                "\(.applicationName) 记一笔账",
                "用 \(.applicationName) 记早餐"
            ],
            shortTitle: "记一笔",
            systemImageName: "plus.circle.fill"
        )
        AppShortcut(
            intent: TodaySpentIntent(),
            phrases: [
                "用 \(.applicationName) 今天花了多少",
                "\(.applicationName) 今天花了多少钱"
            ],
            shortTitle: "今天花了多少",
            systemImageName: "yensign.circle.fill"
        )
        AppShortcut(
            intent: OpenMascotIntent(),
            phrases: [
                "用 \(.applicationName) 打开小鲸鱼",
                "\(.applicationName) 小鲸鱼"
            ],
            shortTitle: "打开小鲸鱼",
            systemImageName: "fish.fill"
        )
        AppShortcut(
            intent: BudgetRemainingIntent(),
            phrases: [
                "用 \(.applicationName) 本月还剩多少预算",
                "\(.applicationName) 预算还剩多少"
            ],
            shortTitle: "本月预算",
            systemImageName: "target"
        )
        AppShortcut(
            intent: OpenCashflowIntent(),
            phrases: [
                "用 \(.applicationName) 打开现金流日历",
                "\(.applicationName) 未来账单"
            ],
            shortTitle: "现金流日历",
            systemImageName: "calendar.badge.clock"
        )
        AppShortcut(
            intent: OpenScanImportIntent(),
            phrases: [
                "用 \(.applicationName) 记截图",
                "\(.applicationName) 截图记账",
                "用 \(.applicationName) 识别支付截图"
            ],
            shortTitle: "截图记账",
            systemImageName: "doc.text.viewfinder"
        )
        AppShortcut(
            intent: OpenReportStudioIntent(),
            phrases: ["用 \(.applicationName) 打开月报", "\(.applicationName) 报告工作室"],
            shortTitle: "报告工作室",
            systemImageName: "doc.richtext.fill"
        )
        AppShortcut(
            intent: OpenRulesCenterIntent(),
            phrases: ["用 \(.applicationName) 打开自动规则", "\(.applicationName) 自动分类规则"],
            shortTitle: "自动规则",
            systemImageName: "wand.and.stars"
        )
        AppShortcut(
            intent: OpenNetWorthIntent(),
            phrases: ["用 \(.applicationName) 看净资产", "\(.applicationName) 净资产走势"],
            shortTitle: "净资产",
            systemImageName: "chart.line.uptrend.xyaxis"
        )
        AppShortcut(
            intent: OpenBudgetPlanIntent(),
            phrases: ["用 \(.applicationName) 看年度预算", "\(.applicationName) 年度预算"],
            shortTitle: "年度预算",
            systemImageName: "calendar.badge.clock"
        )
        AppShortcut(
            intent: WeeklyCoachVoiceIntent(),
            phrases: ["用 \(.applicationName) 本周花了多少", "\(.applicationName) 本周周报"],
            shortTitle: "本周周报",
            systemImageName: "brain.head.profile"
        )
        AppShortcut(
            intent: AnomalyAlertIntent(),
            phrases: ["用 \(.applicationName) 异常消费提醒", "\(.applicationName) 有没有异常消费"],
            shortTitle: "异常消费",
            systemImageName: "exclamationmark.triangle.fill"
        )
        AppShortcut(
            intent: OpenV75StudioIntent(),
            phrases: ["用 \(.applicationName) 打开工程中心", "\(.applicationName) 工程收官中心"],
            shortTitle: "工程中心",
            systemImageName: "puzzlepiece.extension.fill"
        )
    }
}
