import Foundation
import SwiftData

// MARK: - 仓储边界
//
// LedgerStore 只依赖 LedgerRepository 协议；默认实现是 SwiftDataLedgerRepository。
// 未来接入 CloudKit / 多端同步 / 增量写入时，只需替换或扩展这层，不动 UI 与 Core。

@MainActor
protocol LedgerRepository {
    func load() throws -> LedgerData?
    func save(_ data: LedgerData) throws
    func clear() throws
}

/// 纯文件持久化：把账本写成 Application Support/Ledger/Ledger.json。
/// 相比 SwiftData 整库删插，原子写文件在免费签名侧载、跨 iOS 版本升级时更稳，
/// 不会因模型迁移失败退回内存库导致「示例数据清不掉、记账重启后消失」。
@MainActor
final class JSONFileLedgerRepository: LedgerRepository {
    private let fileURL: URL

    init(fileURL: URL = LedgerFileLocations.ledgerDataURL) {
        self.fileURL = fileURL
    }

    func load() throws -> LedgerData? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        let raw = try Data(contentsOf: fileURL)
        guard !raw.isEmpty else { return nil }
        return try BackupCodec.decodeJSON(raw)
    }

    func save(_ data: LedgerData) throws {
        let raw = try BackupCodec.encodeJSON(data, pretty: false)
        let dir = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try raw.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func clear() throws {
        if FileManager.default.fileExists(atPath: fileURL.path) {
            try FileManager.default.removeItem(at: fileURL)
        }
    }
}

enum LedgerFileLocations {
    static var supportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("Ledger", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    static var ledgerDataURL: URL { supportDirectory.appendingPathComponent("Ledger.json") }
}

enum LedgerModelContainer {
    static let schema = Schema([
        SettingsEntity.self, AccountEntity.self, CategoryEntity.self,
        TxEntity.self, GoalEntity.self, RecurringEntity.self
    ])

    @MainActor
    static func make(inMemory: Bool = false) -> ModelContainer {
        let config = ModelConfiguration("XiaoManLedger", schema: schema, isStoredInMemoryOnly: inMemory)
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            // 数据库无法打开（极端情况，如磁盘损坏）时退回内存库，保证 App 仍可用
            let memory = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            do { return try ModelContainer(for: schema, configurations: [memory]) }
            catch { fatalError("无法创建本地数据库：\(error)") }
        }
    }
}

/// SwiftData 实现：因为单机账本数据量小（示例数据 600+ 笔），
/// 采用「整库替换」写入——每次变更在一个事务里删旧插新，逻辑简单且天然原子。
/// 规模上来后可以在此处平滑切换为增量 upsert（接口不变）。
@MainActor
final class SwiftDataLedgerRepository: LedgerRepository {
    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    func load() throws -> LedgerData? {
        let settingsRows = try context.fetch(FetchDescriptor<SettingsEntity>())
        guard let settings = settingsRows.first else { return nil }

        let accounts = try context.fetch(FetchDescriptor<AccountEntity>())
            .sorted { $0.sortIndex < $1.sortIndex }.map(\.domain)
        let categories = try context.fetch(FetchDescriptor<CategoryEntity>())
            .sorted { $0.sortIndex < $1.sortIndex }.map(\.domain)
        let txs = try context.fetch(FetchDescriptor<TxEntity>())
            .map(\.domain).sorted { ($0.createdAt) < ($1.createdAt) }
        let goals = try context.fetch(FetchDescriptor<GoalEntity>())
            .sorted { $0.createdAt < $1.createdAt }.map(\.domain)
        let rules = try context.fetch(FetchDescriptor<RecurringEntity>())
            .sorted { $0.createdAt < $1.createdAt }.map(\.domain)

        return LedgerData(transactions: txs, accounts: accounts, categories: categories,
                          goals: goals, recurring: rules, settings: settings.domain)
    }

    func save(_ data: LedgerData) throws {
        try context.delete(model: TxEntity.self)
        try context.delete(model: AccountEntity.self)
        try context.delete(model: CategoryEntity.self)
        try context.delete(model: GoalEntity.self)
        try context.delete(model: RecurringEntity.self)
        try context.delete(model: SettingsEntity.self)

        context.insert(SettingsEntity(data.settings))
        for (i, a) in data.accounts.enumerated() { context.insert(AccountEntity(a, sortIndex: i)) }
        for (i, c) in data.categories.enumerated() { context.insert(CategoryEntity(c, sortIndex: i)) }
        for t in data.transactions { context.insert(TxEntity(t)) }
        for g in data.goals { context.insert(GoalEntity(g)) }
        for r in data.recurring { context.insert(RecurringEntity(r)) }

        try context.save()
    }

    func clear() throws {
        try context.delete(model: TxEntity.self)
        try context.delete(model: AccountEntity.self)
        try context.delete(model: CategoryEntity.self)
        try context.delete(model: GoalEntity.self)
        try context.delete(model: RecurringEntity.self)
        try context.delete(model: SettingsEntity.self)
        try context.save()
    }
}