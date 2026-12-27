import Foundation

// MARK: - v3.7 资产行情 2.0：批量粘贴行情更新 + 汇率历史快照（纯 Foundation）

struct QuoteImportResult: Equatable, Sendable {
    var holdings: [InvestmentHolding]
    var updated: [String]
    var skipped: [String]
    var report: String
    var updatedCount: Int { updated.count }
}

enum QuoteCenterEngine {

    /// 解析 "AAPL=189.5"、"000001,1.2345"、"USD 7.12"，每行一条；代码统一大写
    static func parse(_ raw: String) -> [String: Double] {
        var out: [String: Double] = [:]
        let lines = raw.replacingOccurrences(of: "；", with: "\n")
            .replacingOccurrences(of: ";", with: "\n")
            .components(separatedBy: .newlines)
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            var code = ""
            var priceText = ""
            let normalized = trimmed.replacingOccurrences(of: "=", with: " ")
                .replacingOccurrences(of: ":", with: " ")
                .replacingOccurrences(of: "\t", with: " ")
            let parts = normalized.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true).map(String.init)
            if parts.count >= 2 {
                code = parts[0]
                priceText = parts[1]
            } else if let idx = trimmed.firstIndex(where: { $0 == "," || $0 == "，" }) {
                code = String(trimmed[..<idx])
                priceText = String(trimmed[trimmed.index(after: idx)...])
            } else {
                continue
            }
            code = code.trimmingCharacters(in: CharacterSet(charactersIn: " \"“”")).uppercased()
            priceText = priceText.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "¥", with: "").replacingOccurrences(of: "$", with: "")
                .replacingOccurrences(of: ",", with: "").replacingOccurrences(of: "元", with: "")
            guard !code.isEmpty, let price = Double(priceText), price.isFinite, price > 0 else { continue }
            out[code] = price
        }
        return out
    }

    static func preview(_ raw: String) -> String {
        let map = parse(raw)
        guard !map.isEmpty else { return "没有识别到有效行情，请按「代码=价格」每行一条填写。" }
        return map.keys.sorted().map { "\($0) → \(String(format: "%.4f", map[$0] ?? 0))" }.joined(separator: "\n")
    }

    /// 按代码匹配持仓（基金/股票/其他；定存不参与），更新现价；没有代码的旧持仓原样保留
    static func apply(_ raw: String, to holdings: [InvestmentHolding], now: Date = Date()) -> QuoteImportResult {
        let map = parse(raw)
        guard !map.isEmpty else {
            return QuoteImportResult(holdings: holdings, updated: [], skipped: [],
                                     report: "没有识别到有效行情（格式：代码=价格，每行一条）。")
        }
        var out = holdings
        var updated: [String] = []
        var matchedCodes = Set<String>()
        for i in out.indices where out[i].kind != .deposit {
            let code = out[i].code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            guard !code.isEmpty, let price = map[code] else { continue }
            out[i].currentPrice = price
            out[i].updatedAt = now
            updated.append(out[i].name.isEmpty ? code : out[i].name)
            matchedCodes.insert(code)
        }
        let skipped = map.keys.filter { !matchedCodes.contains($0) }.sorted()
        let report: String
        if updated.isEmpty {
            report = "没有匹配到持仓代码，跳过：\(skipped.joined(separator: "、"))。请检查持仓代码是否与行情代码一致。"
        } else {
            let skipText = skipped.isEmpty ? "" : "；未匹配：\(skipped.joined(separator: "、"))"
            report = "已更新 \(updated.count) 个持仓：\(updated.joined(separator: "、"))\(skipText)。"
        }
        return QuoteImportResult(holdings: out, updated: updated, skipped: skipped, report: report)
    }
}

struct FXRateSnapshot: Codable, Hashable, Identifiable, Sendable {
    var code: String
    var rate: Double
    var dateKey: String
    var id: String { "\(code)-\(dateKey)" }
}

enum FXHistoryEngine {
    static func record(code: String, rate: Double, dateKey: String = DateKey.todayKey(), into snapshots: [FXRateSnapshot], limit: Int = 180) -> [FXRateSnapshot] {
        let c = code.uppercased()
        guard c != "CNY", rate.isFinite, rate > 0 else { return snapshots }
        var out = snapshots.filter { !($0.code == c && $0.dateKey == dateKey) }
        out.append(FXRateSnapshot(code: c, rate: rate, dateKey: dateKey))
        out.sort { ($0.code, $0.dateKey) < ($1.code, $1.dateKey) }
        if out.count > limit { out = Array(out.suffix(limit)) }
        return out
    }

    static func series(code: String, in snapshots: [FXRateSnapshot]) -> [FXRateSnapshot] {
        let c = code.uppercased()
        return snapshots.filter { $0.code == c }.sorted { $0.dateKey < $1.dateKey }
    }

    static func change(code: String, in snapshots: [FXRateSnapshot], current: Double) -> (delta: Double, percent: Double)? {
        guard let first = series(code: code, in: snapshots).first, first.rate > 0 else { return nil }
        let delta = current - first.rate
        return (delta, delta / first.rate)
    }
}
