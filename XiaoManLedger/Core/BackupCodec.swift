import Foundation

// MARK: - 备份编解码（JSON 全量备份 / CSV 表格导出）

enum BackupError: LocalizedError {
    case invalidJSON
    case unsupportedVersion(Int)

    var errorDescription: String? {
        switch self {
        case .invalidJSON: return "备份文件格式不对，无法识别为 Ledger 的备份"
        case .unsupportedVersion(let v): return "备份版本（v\(v)）高于当前 App 支持的版本"
        }
    }
}

enum BackupCodec {
    static let currentVersion = 3

    static func encodeJSON(_ data: LedgerData, pretty: Bool = false) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = pretty ? [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes] : [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(data)
    }

    static func decodeJSON(_ raw: Data) throws -> LedgerData {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? decoder.decode(LedgerData.self, from: raw) else { throw BackupError.invalidJSON }
        if data.schemaVersion > currentVersion { throw BackupError.unsupportedVersion(data.schemaVersion) }
        guard !data.categories.isEmpty, !data.accounts.isEmpty else { throw BackupError.invalidJSON }
        return data
    }

    static func encodeJSONString(_ data: LedgerData) -> String {
        guard let raw = try? encodeJSON(data, pretty: true) else { return "" }
        return String(data: raw, encoding: .utf8) ?? ""
    }

    /// CSV（带 BOM，Excel / Numbers 直接打开不乱码）；字段内含逗号、引号、换行时按 RFC 4180 转义
    static func encodeCSV(_ data: LedgerData) -> String {
        var rows: [String] = ["日期,类型,分类,账户,金额,备注"]
        let ordered = data.transactions.sorted { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }
        for t in ordered {
            let fields: [String] = [
                t.date,
                t.type.title,
                t.type == .transfer ? "转账" : data.categoryName(t.categoryId),
                t.type == .transfer ? "\(data.accountName(t.accountId)) → \(data.accountName(t.toAccountId))" : data.accountName(t.accountId),
                String(format: "%.2f", t.amount),
                t.note
            ]
            rows.append(fields.map(escape).joined(separator: ","))
        }
        return "\u{FEFF}" + rows.joined(separator: "\r\n") + "\r\n"
    }

    private static func escape(_ field: String) -> String {
        if field.contains(",") || field.contains("\"") || field.contains("\n") || field.contains("\r") {
            return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return field
    }
}