import Foundation

// MARK: - 多账本：每本账互不影响（独立流水 / 账户 / 分类预算 / 目标 / 周期），
// 由 LedgerStore 把当前账本以外的账本快照保存在一个 JSON 账本架文件里，不改动 SwiftData 表结构。

struct LedgerBook: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    var icon: String
    var colorHex: String
    var createdAt: Date
    var archived: Bool = false
    /// v3.8 场景模板（daily / travel / renovation / project / reimbursement）；旧数据为 nil
    var scene: String? = nil
}

/// 账本架文件（Application Support/Ledger/Bookshelf.json）：多账本 + 借还款 + 分期 + 汇率覆盖
struct BookShelfFile: Codable, Sendable {
    var schemaVersion: Int = 1
    var books: [LedgerBook] = []
    var activeId: String = "default"
    var payloads: [String: LedgerData] = [:]
    var debts: [Debt] = []
    var installments: [InstallmentPlan] = []
    var fxOverrides: [String: Double] = [:]

    init(books: [LedgerBook] = [], activeId: String = "default", payloads: [String: LedgerData] = [:],
         debts: [Debt] = [], installments: [InstallmentPlan] = [], fxOverrides: [String: Double] = [:]) {
        self.books = books; self.activeId = activeId; self.payloads = payloads
        self.debts = debts; self.installments = installments; self.fxOverrides = fxOverrides
    }

    /// 旧版账本架没有 debts / installments / fxOverrides 字段，缺失时补默认值
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        books = try c.decodeIfPresent([LedgerBook].self, forKey: .books) ?? []
        activeId = try c.decodeIfPresent(String.self, forKey: .activeId) ?? "default"
        payloads = try c.decodeIfPresent([String: LedgerData].self, forKey: .payloads) ?? [:]
        debts = try c.decodeIfPresent([Debt].self, forKey: .debts) ?? []
        installments = try c.decodeIfPresent([InstallmentPlan].self, forKey: .installments) ?? []
        fxOverrides = try c.decodeIfPresent([String: Double].self, forKey: .fxOverrides) ?? [:]
    }
}

enum BookShelfLocations {
    /// Application Support/Ledger/Bookshelf.json（真实 App 使用；单元测试不传路径则仅内存）
    static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Ledger", isDirectory: true).appendingPathComponent("Bookshelf.json")
    }
    static var autoBackupDir: URL { fileURL.deletingLastPathComponent().appendingPathComponent("AutoBackups", isDirectory: true) }
}

enum BookShelfCodec {
    static func encode(_ shelf: BookShelfFile) throws -> Data {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try enc.encode(shelf)
    }

    static func decode(_ raw: Data) throws -> BookShelfFile {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try dec.decode(BookShelfFile.self, from: raw)
    }

    /// 写入：先写临时文件再原子替换，避免中途断电损坏账本架
    static func write(_ shelf: BookShelfFile, to url: URL) -> Bool {
        do {
            let data = try encode(shelf)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            return true
        } catch { return false }
    }

    static func read(from url: URL) -> BookShelfFile? {
        guard let raw = try? Data(contentsOf: url) else { return nil }
        return try? decode(raw)
    }
}

enum BookFactory {
    static let defaultId = "default"
    static let defaultBook = LedgerBook(id: defaultId, name: "日常账本", icon: "🏠", colorHex: "#5AB8FF", createdAt: Date(timeIntervalSince1970: 1_700_000_000))

    /// 新建账本时的趣味图标 / 配色预设
    static let iconPresets: [String] = ["🏠", "✈️", "🏡", "🔨", "💼", "🎓", "🛍️", "💳", "🐷", "🎮", "🌴", "💍", "🎁", "📚", "🍰", "🚗"]
    static let colorPresets: [String] = ["#5AB8FF", "#5FE0C4", "#FFB07C", "#FFD45E", "#C79BFF", "#FF8FBF", "#7AD7FF", "#4CD97B"]

    static func newId() -> String { "book-" + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(8).lowercased() }

    /// 从当前账本派生一本全新的空白账本（保留昵称、外观类偏好与分类结构，清空流水并把分类预算归零）
    static func freshData(from base: LedgerData, name: String, now: Date = Date()) -> LedgerData {
        var cats = (base.categories.isEmpty ? Defaults.allCategories : base.categories).map { c -> LedgerCategory in
            var x = c; x.budget = 0; return x
        }
        if cats.isEmpty { cats = Defaults.allCategories }
        var settings = base.settings
        settings.isSample = false
        settings.totalBudget = 2000
        settings.recurringSinceYM = DateKey.currentYM(now: now)
        settings.lastBudgetAlertYM = ""
        settings.lastAccountId = "wx"
        return LedgerData(transactions: [], accounts: Defaults.accounts(sample: false), categories: cats,
                          goals: [], recurring: [], settings: settings)
    }
}
