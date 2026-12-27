import Foundation

// MARK: - v3.3 报销 / 退款管理（按流水 ID 记录状态，独立文件，不改数据库表结构）

enum ReimburseStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case pending, done, refunding, refunded
    var id: String { rawValue }
    var title: String {
        switch self {
        case .pending: return "待报销"
        case .done: return "已报销"
        case .refunding: return "退款中"
        default: return "已退款"
        }
    }
    var shortTitle: String {
        switch self {
        case .pending: return "报销"
        case .done: return "已报销"
        case .refunding: return "退款"
        default: return "已退款"
        }
    }
    var emoji: String {
        switch self {
        case .pending: return "🧾"
        case .done: return "✅"
        case .refunding: return "📮"
        default: return "💰"
        }
    }
    var colorHex: String {
        switch self {
        case .pending: return "#FF9F0A"
        case .done: return "#34C759"
        case .refunding: return "#5AC8FA"
        default: return "#5856D6"
        }
    }
    var isSettled: Bool { self == .done || self == .refunded }
}

enum ReimburseEngine {
    static func total(_ map: [String: ReimburseStatus], statuses: [ReimburseStatus], txs: [Tx]) -> Double {
        let ids = Set(map.filter { statuses.contains($0.value) }.keys)
        return Money.round2(txs.filter { ids.contains($0.id) }.reduce(0) { $0 + ($1.type == .expense ? $1.amount : 0) })
    }
    static func count(_ map: [String: ReimburseStatus], status: ReimburseStatus) -> Int {
        map.values.filter { $0 == status }.count
    }
    static func parse(_ raw: String) -> ReimburseStatus? { ReimburseStatus(rawValue: raw) }
}

enum ReimburseFile {
    static func encode(_ map: [String: String]) -> Data {
        (try? JSONEncoder().encode(map)) ?? Data()
    }
    static func decode(_ raw: Data) -> [String: String] {
        (try? JSONDecoder().decode([String: String].self, from: raw)) ?? [:]
    }
}
