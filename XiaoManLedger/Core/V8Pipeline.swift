import Foundation

// MARK: - v8.0 工程 2：全渠道自动记账流水线 3.0
// 统一入口：剪贴板 / 分享文本 / 通知 / 截图 OCR / PDF 文本 / CSV·Excel / 银行账单
// 先走支付凭证解析，再走账单明细解析；叠加商户模板、别名归一、批内与历史双重去重。

enum IngestChannelV8: String, CaseIterable, Identifiable, Codable, Sendable {
    case clipboard = "剪贴板"
    case share = "分享导入"
    case notification = "通知文本"
    case screenshotOCR = "截图 OCR"
    case pdfText = "PDF 文本"
    case csvExcel = "CSV / Excel"
    case bankStatement = "银行账单"
    var id: String { rawValue }

    var icon: String {
        switch self {
        case .clipboard: return "📋"
        case .share: return "📤"
        case .notification: return "🔔"
        case .screenshotOCR: return "🖼️"
        case .pdfText: return "📄"
        case .csvExcel: return "📊"
        case .bankStatement: return "🏦"
        }
    }
}

struct MerchantTemplateV8: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var keyword: String
    var categoryId: String
    var accountId: String
    var merchantAlias: String
    var createdAt: Date

    init(id: String = UUID().uuidString, keyword: String, categoryId: String, accountId: String,
         merchantAlias: String = "", createdAt: Date = Date()) {
        self.id = id
        self.keyword = keyword
        self.categoryId = categoryId
        self.accountId = accountId
        self.merchantAlias = merchantAlias
        self.createdAt = createdAt
    }
}

enum MerchantTemplateStoreV8 {
    static let defaultsKey = "xm.v8.merchantTemplates"

    static func load(defaults: UserDefaults = .standard) -> [MerchantTemplateV8] {
        guard let raw = defaults.data(forKey: defaultsKey),
              let list = try? JSONDecoder().decode([MerchantTemplateV8].self, from: raw) else { return [] }
        return list.sorted { $0.createdAt > $1.createdAt }
    }

    static func save(_ list: [MerchantTemplateV8], defaults: UserDefaults = .standard) {
        if let raw = try? JSONEncoder().encode(list) { defaults.set(raw, forKey: defaultsKey) }
    }

    @discardableResult
    static func add(keyword: String, categoryId: String, accountId: String, merchantAlias: String = "",
                    defaults: UserDefaults = .standard) -> MerchantTemplateV8? {
        let k = keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !k.isEmpty, !categoryId.isEmpty, !accountId.isEmpty else { return nil }
        var list = load(defaults: defaults).filter { $0.keyword.lowercased() != k }
        let item = MerchantTemplateV8(keyword: keyword.trimmingCharacters(in: .whitespacesAndNewlines),
                                      categoryId: categoryId, accountId: accountId, merchantAlias: merchantAlias)
        list.insert(item, at: 0)
        save(Array(list.prefix(200)), defaults: defaults)
        return item
    }
}

enum MerchantAliasV8 {
    private static let suffixes: [String] = [
        "的付款", "付款成功", "支付成功", "消费", "的交易", "账单", "有限公司", "有限责任公司",
        "股份有限公司", "旗舰店", "官方店", "专营店", "门店"
    ]
    private static let noiseWords: [String] = [
        "微信支付", "支付宝", "云闪付", "Apple Pay", "美团支付", "银联"
    ]

    static func normalize(_ raw: String) -> String {
        var s = raw.components(separatedBy: .whitespacesAndNewlines).joined()
        for key in noiseWords where s.hasPrefix(key) && s.count > key.count + 1 {
            s = String(s.dropFirst(key.count))
        }
        for suffix in suffixes where s.hasSuffix(suffix) && s.count > suffix.count + 1 {
            s = String(s.dropLast(suffix.count))
        }
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: "•·-—|:：,，。.!！()（）【】[]"))
        return s.isEmpty ? raw.trimmingCharacters(in: .whitespacesAndNewlines) : s
    }
}

struct IngestInputV8: Sendable, Equatable {
    var channel: IngestChannelV8
    var text: String
    var fileName: String = ""
    var date: Date = Date()
    var defaultAccountId: String = ""

    init(channel: IngestChannelV8, text: String, fileName: String = "",
         date: Date = Date(), defaultAccountId: String = "") {
        self.channel = channel
        self.text = text
        self.fileName = fileName
        self.date = date
        self.defaultAccountId = defaultAccountId
    }
}

struct IngestOutcomeV8: Sendable, Equatable {
    var channel: IngestChannelV8
    var drafts: [TxDraft]
    var duplicates: Int
    var skipped: Int
    var templateMatches: Int
    var parserLabel: String
    var warnings: [String]

    var totalDetected: Int { drafts.count + duplicates + skipped }
    var summary: String {
        "识别 \(drafts.count) 笔 · 去重 \(duplicates) · 跳过 \(skipped) · 模板命中 \(templateMatches)"
    }
}

struct PipelineStatsV8: Sendable, Equatable {
    var channel: IngestChannelV8
    var detected: Int
    var added: Int
    var duplicates: Int
    var templateMatches: Int
    var parserLabel: String
}

enum IngestPipelineV8 {
    static func ingest(_ input: IngestInputV8, existing: [Tx], categories: [LedgerCategory],
                       accounts: [LedgerAccount], templates: [MerchantTemplateV8]) -> IngestOutcomeV8 {
        let text = input.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 2 else {
            return IngestOutcomeV8(channel: input.channel, drafts: [], duplicates: 0, skipped: 0,
                                   templateMatches: 0, parserLabel: "空输入", warnings: ["没有可解析的文本"])
        }
        let defaultAccount = resolvedAccount(input.defaultAccountId, accounts: accounts)
        var drafts: [TxDraft] = []
        var skipped = 0
        var parserLabel = "未识别"
        var warnings: [String] = []

        let slips = PaymentSlipParser.parse(text: text, defaultDate: input.date)
        if !slips.isEmpty {
            let screened = AutoBookkeeper.screen(slips: slips, existing: existing, categories: categories)
            drafts = AutoBookkeeper.makeDrafts(slips: screened.fresh, categories: categories, accountId: defaultAccount)
            skipped += screened.duplicates.count
            parserLabel = "支付凭证"
        } else {
            let result = StatementAutoImportV5.parse(text: text, categories: categories, defaultDate: input.date)
            skipped += result.skipped
            warnings.append(contentsOf: result.warnings.prefix(3))
            if !result.rows.isEmpty {
                drafts = StatementAutoImportV5.makeDrafts(rows: result.rows, accountId: defaultAccount)
                parserLabel = result.formatLabel
            }
        }

        guard !drafts.isEmpty else {
            return IngestOutcomeV8(channel: input.channel, drafts: [], duplicates: 0, skipped: skipped,
                                   templateMatches: 0, parserLabel: parserLabel,
                                   warnings: warnings.isEmpty ? ["未识别到金额与商户，请检查文本格式"] : warnings)
        }

        // 商户别名归一 + 模板覆盖 + 有效分类/账户兜底
        let validCats = Set(categories.map(\.id))
        let validAccounts = Set(accounts.filter { $0.id != Vault.id }.map(\.id))
        var templateMatches = 0
        for i in drafts.indices {
            let rawNote = drafts[i].note
            let normalized = MerchantAliasV8.normalize(rawNote)
            drafts[i].note = normalized
            if let hit = templates.first(where: { !$0.keyword.isEmpty && normalized.lowercased().contains($0.keyword.lowercased()) }) {
                if validCats.contains(hit.categoryId) && validAccounts.contains(hit.accountId) {
                    drafts[i].categoryId = hit.categoryId
                    drafts[i].accountId = hit.accountId
                    if !hit.merchantAlias.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        drafts[i].note = hit.merchantAlias
                    }
                    templateMatches += 1
                }
            }
            if !validCats.contains(drafts[i].categoryId) {
                let fallback = QuickParser.guessCategoryId(drafts[i].note, type: drafts[i].type, categories: categories)
                drafts[i].categoryId = validCats.contains(fallback) ? fallback : (categories.first?.id ?? "")
            }
            if !validAccounts.contains(drafts[i].accountId) { drafts[i].accountId = defaultAccount }
        }

        // 与历史流水 + 批内双重去重
        var existingKeys = Set(existing.map(draftKey))
        var batchKeys = Set<String>()
        var fresh: [TxDraft] = []
        var duplicates = 0
        for d in drafts {
            let key = draftKey(d)
            let loose = looseKey(d)
            if existingKeys.contains(loose) || batchKeys.contains(key) || batchKeys.contains(loose) {
                duplicates += 1
                continue
            }
            batchKeys.insert(key)
            batchKeys.insert(loose)
            fresh.append(d)
        }
        return IngestOutcomeV8(channel: input.channel, drafts: fresh, duplicates: duplicates, skipped: skipped,
                               templateMatches: templateMatches, parserLabel: parserLabel, warnings: warnings)
    }

    static func resolvedAccount(_ preferred: String, accounts: [LedgerAccount]) -> String {
        let spendable = accounts.filter { $0.id != Vault.id }
        if !preferred.isEmpty, spendable.contains(where: { $0.id == preferred }) { return preferred }
        if let first = spendable.first { return first.id }
        return preferred.isEmpty ? "wx" : preferred
    }

    static func draftKey(_ d: TxDraft) -> String {
        let day = DateKey.key(from: d.date)
        let cents = Int((abs(d.amount) * 100).rounded())
        return "\(d.type.rawValue)|\(day)|\(cents)|\(d.note.prefix(10))"
    }

    private static func draftKey(_ tx: Tx) -> String {
        let cents = Int((abs(tx.amount) * 100).rounded())
        return "\(tx.type.rawValue)|\(tx.date)|\(cents)|\(tx.note.prefix(10))"
    }

    private static func looseKey(_ d: TxDraft) -> String {
        let day = DateKey.key(from: d.date)
        let cents = Int((abs(d.amount) * 100).rounded())
        return "loose|\(d.type.rawValue)|\(day)|\(cents)"
    }

    private static func looseKey(_ tx: Tx) -> String {
        let cents = Int((abs(tx.amount) * 100).rounded())
        return "loose|\(tx.type.rawValue)|\(tx.date)|\(cents)"
    }
}

/// App Intents / 快捷指令复用入口：只解析不落账，返回人类可读摘要。
enum IngestPreviewV8 {
    static func previewText(_ input: IngestInputV8, data: LedgerData, templates: [MerchantTemplateV8]) -> String {
        let outcome = IngestPipelineV8.ingest(input, existing: data.transactions, categories: data.categories,
                                              accounts: data.accounts, templates: templates)
        guard !outcome.drafts.isEmpty else {
            return "\(outcome.channel.rawValue)：\(outcome.warnings.first ?? "未识别到账单")"
        }
        let lines = outcome.drafts.prefix(5).map { d in
            "\(d.type.title) ¥\(TxDraft.text(from: d.amount)) · \(d.note)"
        }
        return "\(outcome.channel.rawValue) · \(outcome.parserLabel)\n" + lines.joined(separator: "\n") + "\n\(outcome.summary)"
    }
}