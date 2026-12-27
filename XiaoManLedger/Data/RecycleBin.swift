import Foundation

/// 已删除账单（保留 30 天，可一键恢复）
struct DeletedTx: Codable, Identifiable {
    let tx: Tx
    let deletedAt: Date
    var id: String { tx.id }
}

enum RecycleBinCodec {
    static func decode(_ data: Data) -> [DeletedTx] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([DeletedTx].self, from: data)) ?? []
    }

    static func encode(_ items: [DeletedTx]) -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return (try? encoder.encode(items)) ?? Data()
    }
}