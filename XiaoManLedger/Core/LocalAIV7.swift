import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - v7.0 本地 AI 财务助手 4.0：端侧月报叙事 / 场景问答 / 语音多笔记账 / Apple 智能可选增强

struct LocalAIBriefV7: Equatable, Sendable {
    var headline: String
    var paragraphs: [String]
    var suggestions: [String]
    var mood: String
    var score: Int
    var plainText: String
}

struct LocalAIAnswerV7: Equatable, Sendable {
    var title: String
    var text: String
    var source: String
    var followUps: [String]
}

struct LocalVoiceResultV7: Equatable, Sendable {
    var drafts: [TxDraft]
    var count: Int
    var summary: String
    var raw: String
}

enum LocalAIV7 {

    static let quickQuestions = [
        "这个月还能花多少？",
        "哪类花得最多？",
        "帮我省点钱",
        "订阅每个月花多少？",
        "下个月会紧张吗？",
        "今年攒下多少？"
    ]

    // MARK: 月报叙事

    static func brief(data: LedgerData, now: Date = Date()) -> LocalAIBriefV7 {
        let ym = DateKey.currentYM(now: now)
        let stats = LedgerMath.monthStats(ym, txs: data.transactions)
        let prevDate = DateKey.calendar.date(byAdding: .month, value: -1, to: now) ?? now
        let prevStats = LedgerMath.monthStats(DateKey.currentYM(now: prevDate), txs: data.transactions)
        let budget = data.settings.totalBudget
        let daysInMonth = DateKey.daysInMonth(ym)
        let day = DateKey.dayOfMonth(DateKey.todayKey(now: now))
        let daysLeft = max(1, daysInMonth - day + 1)
        let remaining = budget - stats.expense
        let safePerDay = max(0, remaining / Double(daysLeft))

        let topName: String
        let topAmount: Double
        if let top = stats.byCategory.max(by: { $0.value < $1.value }) {
            topName = data.categoryName(top.key)
            topAmount = top.value
        } else {
            topName = "暂无分类"
            topAmount = 0
        }

        var score = 78
        if stats.income > 0 {
            let rate = stats.balance / stats.income
            if rate >= 0.3 { score += 12 } else if rate >= 0.1 { score += 6 } else if rate < 0 { score -= 14 }
        }
        if budget > 0 {
            let used = stats.expense / budget
            if used <= 0.7 { score += 8 } else if used > 1 { score -= 18 } else if used > 0.9 { score -= 6 }
        }
        if stats.expenseCount >= 10 { score += 4 }
        score = max(20, min(100, score))

        let mood: String
        switch score {
        case 88...100: mood = "从容"
        case 75..<88: mood = "稳健"
        case 60..<75: mood = "需要留意"
        default: mood = "该踩刹车了"
        }

        var paragraphs: [String] = []
        paragraphs.append("\(ym) 已经过了 \(day) 天：收入 \(Money.symbol(stats.income))，支出 \(Money.symbol(stats.expense))，结余 \(Money.symbol(stats.balance))。")
        if prevStats.expense > 0 {
            let diff = stats.expense - prevStats.expense
            let pct = abs(diff) / prevStats.expense * 100
            if abs(diff) < 0.01 {
                paragraphs.append("和上月同期相比支出基本持平，节奏很稳。")
            } else {
                paragraphs.append("和上月相比支出\(diff > 0 ? "多了" : "少了") \(Money.symbol(abs(diff)))，约 \(Int(pct.rounded()))%。")
            }
        } else {
            paragraphs.append("这是本月第一份复盘，继续记账后 AI 会看得更准。")
        }
        if budget > 0 {
            paragraphs.append(remaining >= 0
                ? "预算还剩 \(Money.symbol(remaining))，剩 \(daysLeft) 天每天约可花 \(Money.symbol(safePerDay))。最大支出是「\(topName)」\(Money.symbol(topAmount))。"
                : "本月已经超出预算 \(Money.symbol(-remaining))，建议先暂停非必要支出，把「\(topName)」这类弹性消费压一压。")
        } else {
            paragraphs.append("还没有设置月预算；当前最大支出是「\(topName)」\(Money.symbol(topAmount))。")
        }

        var suggestions: [String] = []
        if remaining < 0 {
            suggestions.append("把「\(topName)」未来 7 天预算减半，先追回 \(Money.symbol(min(-remaining, topAmount * 0.3)))")
        } else if topAmount > 0 && stats.expense > 0 && topAmount / stats.expense > 0.4 {
            suggestions.append("「\(topName)」占比超过 40%，给这一类单独设周预算会更稳")
        }
        if stats.byCategory["fun", default: 0] > max(200, stats.expense * 0.2) {
            suggestions.append("娱乐支出偏高，可以设一个“周末快乐额度”，花完就等下个月")
        }
        if suggestions.isEmpty {
            suggestions.append("保持当前节奏，每两天记一次账，月末复盘会更准确")
        }
        suggestions.append("发工资当天先存 10% 到目标账户，剩下的再分配")

        let plain = ([ "🧠 \(ym) 财务速读 · \(mood) \(score) 分" ] + paragraphs + ["建议："] + suggestions.map { "· \($0)" }).joined(separator: "\n")
        return LocalAIBriefV7(headline: "\(ym) · \(mood) \(score) 分", paragraphs: paragraphs,
                              suggestions: suggestions, mood: mood, score: score, plainText: plain)
    }

    // MARK: 本地问答

    static func answer(_ raw: String, data: LedgerData, now: Date = Date()) -> LocalAIAnswerV7 {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let ym = DateKey.currentYM(now: now)
        let stats = LedgerMath.monthStats(ym, txs: data.transactions)
        let budget = data.settings.totalBudget
        let day = DateKey.dayOfMonth(DateKey.todayKey(now: now))
        let daysLeft = max(1, DateKey.daysInMonth(ym) - day + 1)
        let followUps = quickQuestions

        guard !q.isEmpty else {
            return LocalAIAnswerV7(title: "问问小账", text: "可以直接问我：这个月还能花多少、哪类花得最多、订阅每个月花多少钱。", source: "本地规则", followUps: followUps)
        }
        if q.contains("还能花") || q.contains("可花") || q.contains("剩多少") {
            let remain = budget - stats.expense
            let text: String
            if budget <= 0 {
                text = "还没设置月预算，本月已花 \(Money.symbol(stats.expense))。先去「预算」设一个月度总预算，我就能帮你算每天可花额度。"
            } else if remain < 0 {
                text = "本月预算已经超了 \(Money.symbol(-remain))，接下来 \(daysLeft) 天尽量只花必要支出；可以先停掉外卖和娱乐类弹性消费。"
            } else {
                text = "本月预算 \(Money.symbol(budget))，已花 \(Money.symbol(stats.expense))，还剩 \(Money.symbol(remain))。接下来 \(daysLeft) 天每天约可花 \(Money.symbol(remain / Double(daysLeft)))。"
            }
            return LocalAIAnswerV7(title: "本月还能花多少", text: text, source: "本地计算 · 不联网", followUps: followUps)
        }
        if q.contains("哪类") || q.contains("最多") || q.contains("花哪") {
            if let top = stats.byCategory.max(by: { $0.value < $1.value }) {
                let share = stats.expense > 0 ? top.value / stats.expense * 100 : 0
                let text = "本月花得最多的是「\(data.categoryName(top.key))」\(Money.symbol(top.value))，占总支出的 \(Int(share.rounded()))%。共记了 \(stats.expenseCount) 笔支出。"
                return LocalAIAnswerV7(title: "最大支出分类", text: text, source: "本地计算 · 不联网", followUps: followUps)
            }
            return LocalAIAnswerV7(title: "最大支出分类", text: "这个月还没有支出记录，先记一笔我就能帮你分析。", source: "本地计算 · 不联网", followUps: followUps)
        }
        if q.contains("省") || q.contains("少花") {
            let topText: String
            if let top = stats.byCategory.max(by: { $0.value < $1.value }) {
                let cut = Money.symbol(top.value * 0.2)
                topText = "最容易省的是「\(data.categoryName(top.key))」：本月 \(Money.symbol(top.value))，少花 20% 就能省下约 \(cut)。"
            } else {
                topText = "先坚持记满 7 天，我会找出你的弹性支出。"
            }
            let text = topText + " 另外检查一下自动续费订阅，把连续 2 个月没用的会员先关掉，通常每月还能再省 20–80 元。"
            return LocalAIAnswerV7(title: "省钱建议", text: text, source: "本地规则", followUps: followUps)
        }
        if q.contains("订阅") || q.contains("会员") {
            let items = SubscriptionEngine.subscriptions(from: data.recurring, categories: data.categories, accounts: data.accounts)
            let monthly = SubscriptionEngine.subscriptionMonthlyTotal(items)
            let text = items.isEmpty
                ? "还没有固定的订阅记账。你可以在「分期与订阅」里添加，或到「订阅雷达 2.0」自动识别连续扣款。"
                : "当前固定订阅 \(items.count) 项，每月合计 \(Money.symbol(monthly))，一年约 \(Money.symbol(monthly * 12))。最贵的是「\(items.first?.name ?? "—")」\(Money.symbol(items.first?.amount ?? 0))。"
            return LocalAIAnswerV7(title: "订阅支出", text: text, source: "本地计算 · 不联网", followUps: followUps)
        }
        if q.contains("下个月") || q.contains("预测") || q.contains("紧张") {
            let months = data.transactions.filter { $0.type == .expense && !$0.date.hasPrefix(ym) }
            let recent = Array(months.suffix(40))
            let avg = recent.isEmpty ? stats.expense : recent.reduce(0) { $0 + $1.amount } / Double(max(1, Set(recent.map { String($0.date.prefix(7)) }).count))
            let projected = avg + data.recurring.filter { $0.enabled && $0.type == .expense }.reduce(0) { $0 + $1.amount }
            let text = "按最近流水估算，下个月固定 + 弹性支出约 \(Money.symbol(projected))。如果预算还是 \(Money.symbol(budget))，\(projected > budget ? "会有点吃紧，建议提前压缩弹性消费。" : "基本可控，预计还能结余 \(Money.symbol(max(0, budget - projected)))。") 更完整的 12 个月预测在「12 个月预测」里。"
            return LocalAIAnswerV7(title: "下月预测", text: text, source: "本地估算", followUps: followUps)
        }
        if q.contains("攒下") || q.contains("结余") {
            let yearPrefix = String(DateKey.todayKey(now: now).prefix(4))
            let yearTx = data.transactions.filter { $0.date.hasPrefix(yearPrefix) }
            let inc = yearTx.filter { $0.type == .income }.reduce(0) { $0 + $1.amount }
            let exp = yearTx.filter { $0.type == .expense }.reduce(0) { $0 + $1.amount }
            let text = "\(yearPrefix) 年至今收入 \(Money.symbol(inc))、支出 \(Money.symbol(exp))，结余 \(Money.symbol(inc - exp))。打开「年度消费故事 2.0」还能生成你的年度人格海报。"
            return LocalAIAnswerV7(title: "今年攒下多少", text: text, source: "本地计算 · 不联网", followUps: followUps)
        }
        let fallback = AIFinanceButlerV5.answer(question: q, data: data, now: now)
        return LocalAIAnswerV7(title: "本地 AI 回答", text: fallback, source: "本地规则 · 可解释", followUps: followUps)
    }

    // MARK: 语音 / 文本多笔

    static func splitVoiceSegments(_ raw: String) -> [String] {
        let normalized = raw
            .replacingOccurrences(of: "，", with: "；")
            .replacingOccurrences(of: ",", with: "；")
            .replacingOccurrences(of: "。", with: "；")
            .replacingOccurrences(of: "\n", with: "；")
        var pieces: [String] = []
        for seg in normalized.components(separatedBy: CharacterSet(charactersIn: "；;")) {
            let tokens = seg.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            var current = ""
            for token in tokens {
                let startsNumber = token.first.map { $0.isNumber } ?? false
                if startsNumber && !current.isEmpty {
                    pieces.append(current)
                    current = token
                } else {
                    current = current.isEmpty ? token : current + " " + token
                }
            }
            if !current.isEmpty { pieces.append(current) }
        }
        return pieces.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    static func voiceResult(_ raw: String, data: LedgerData, now: Date = Date()) -> LocalVoiceResultV7 {
        let segments = splitVoiceSegments(raw)
        let joined = segments.joined(separator: "；")
        let entries = SmartEntryEngine.parseBatch(joined, categories: data.categories, accounts: data.accounts,
                                                  lastAccountId: data.settings.lastAccountId, now: now)
        let drafts = entries.map { SmartEntryEngine.txDraft(from: $0) }.filter { $0.amount > 0 && !$0.categoryId.isEmpty && !$0.accountId.isEmpty }
        let summary: String
        if drafts.isEmpty {
            summary = "没有识别到金额，试试「25元午饭 12元奶茶 18元打车」。"
        } else {
            summary = "识别到 \(drafts.count) 笔：" + drafts.map { "\($0.type == .income ? "+" : "−")\(Money.symbol($0.amount)) \($0.note)" }.joined(separator: "、")
        }
        return LocalVoiceResultV7(drafts: drafts, count: drafts.count, summary: summary, raw: raw)
    }
}

// MARK: - Apple 智能可选增强（iOS 26+ 端侧 Foundation Models，低版本 / 不可用时自动回退本地规则）

enum LocalAIAppleV7 {
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available: return true
            default: return false
            }
        }
        #endif
        return false
    }

    static var availabilityTitle: String {
        isAvailable ? "Apple 智能可用 · 端侧增强" : "本地规则引擎 · 离线可用"
    }

    static func polish(prompt: String, fallback: String) async -> (text: String, usedApple: Bool) {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            do {
                let session = LanguageModelSession(instructions: "你是 Ledger 记账 App 的离线财务教练，回答简洁、具体、不超过 120 字，只使用用户提供的本地账本摘要，不编造数据。")
                let response = try await session.respond(to: prompt)
                let content = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                if !content.isEmpty { return (content, true) }
            } catch {
                return (fallback, false)
            }
        }
        #endif
        return (fallback, false)
    }
}