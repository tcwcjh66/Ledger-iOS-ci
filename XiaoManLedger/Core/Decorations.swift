import Foundation

// MARK: - 账单贴纸与心情（按账单 id 存在本机 Decorations.json，不改 SwiftData 表结构）

struct TxDecoration: Codable, Hashable, Sendable {
    var sticker: String = ""
    var mood: String = ""
    var updatedAt: Date = Date()

    var isEmpty: Bool { sticker.isEmpty && mood.isEmpty }
    var display: String {
        [sticker, mood].filter { !$0.isEmpty }.joined(separator: " ")
    }
}

enum DecorationCatalog {
    static let stickers: [String] = ["🍜", "🧋", "🍰", "🎁", "🚌", "💄", "🎮", "📚", "🏠", "🐳", "✨", "🌧️"]
    static let moods: [(emoji: String, name: String)] = [
        ("😋", "满足"), ("🥳", "超开心"), ("😌", "踏实"), ("🤑", "剁手快感"), ("😭", "肉疼"), ("😤", "有点气"), ("🤔", "纠结"), ("😐", "无感")
    ]

    static func moodName(_ emoji: String) -> String {
        moods.first { $0.emoji == emoji }?.name ?? ""
    }
}

enum DecorationFile {
    static func encode(_ map: [String: TxDecoration]) -> Data {
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        return (try? enc.encode(map)) ?? Data("{}".utf8)
    }
    static func decode(_ raw: Data) -> [String: TxDecoration] {
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        return (try? dec.decode([String: TxDecoration].self, from: raw)) ?? [:]
    }
    static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Ledger", isDirectory: true).appendingPathComponent("Decorations.json")
    }
}

/// 消费人格 / 成就分享海报上的装饰渐变索引
enum FunGradientIndex {
    static func clamp(_ i: Int, count: Int = 6) -> Int { ((i % count) + count) % count }
}
