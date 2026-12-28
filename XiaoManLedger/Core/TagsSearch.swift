import Foundation

// MARK: - 标签（写在备注里的 #标签）与全局搜索

enum TagEngine {
    private static let stopChars: Set<Character> = [" ", "\n", "\t", "#", ",", "，", "。", ".", "!", "！", "?", "？", "、", ";", "；", ":", "：", "(", ")", "（", "）"]

    /// 从备注中提取 #标签（支持中文），例："和同学 #聚餐 #AA" -> ["聚餐", "AA"]
    static func tags(in note: String) -> [String] {
        var out: [String] = []
        var cur = ""
        var reading = false
        for ch in note {
            if ch == "#" {
                if reading, !cur.isEmpty { out.append(cur) }
                cur = ""; reading = true
            } else if reading {
                if stopChars.contains(ch) || ch == "#" {
                    if !cur.isEmpty { out.append(cur) }
                    cur = ""; reading = false
                } else {
                    cur.append(ch)
                }
            }
        }
        if reading, !cur.isEmpty { out.append(cur) }
        // 去重保序、限制最多 16 个字
        var seen = Set<String>()
        return out.map { String($0.prefix(16)) }.filter { seen.insert($0).inserted }
    }

    /// 去掉 #标签 后的纯备注
    static func strippingTags(_ note: String) -> String {
        var result = note
        for t in tags(in: note) {
            result = result.replacingOccurrences(of: "#\(t)", with: "")
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 全账本标签频次统计（按次数降序、同次数按字典序）
    static func allTags(in txs: [Tx]) -> [(tag: String, count: Int)] {
        var count: [String: Int] = [:]
        for t in txs { for tag in tags(in: t.note) { count[tag, default: 0] += 1 } }
        return count.map { (tag: $0.key, count: $0.value) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.tag < $1.tag }
    }
}

struct SearchFilter: Codable, Equatable, Sendable {
    var query: String = ""
    var tag: String? = nil
    var type: TxType? = nil
    var categoryId: String? = nil
    var accountId: String? = nil
    var from: String? = nil      // yyyy-MM-dd 含
    var to: String? = nil        // yyyy-MM-dd 含
    var minAmount: Double? = nil
    var maxAmount: Double? = nil

    var isEmpty: Bool {
        query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && tag == nil && type == nil && categoryId == nil && accountId == nil && from == nil && to == nil && minAmount == nil && maxAmount == nil
    }
}

enum LedgerSearch {
    static func filter(_ txs: [Tx], filter: SearchFilter, data: LedgerData) -> [Tx] {
        let q = filter.query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return txs.filter { t in
            if let tag = filter.tag, tag != "全部", !TagEngine.tags(in: t.note).contains(tag) { return false }
            if let type = filter.type, t.type != type { return false }
            if let cid = filter.categoryId, t.categoryId != cid { return false }
            if let aid = filter.accountId, t.accountId != aid { return false }
            if let from = filter.from, t.date < from { return false }
            if let to = filter.to, t.date > to { return false }
            if let mn = filter.minAmount, t.amount < mn { return false }
            if let mx = filter.maxAmount, t.amount > mx { return false }
            if !q.isEmpty {
                let hay = [t.note, data.categoryName(t.categoryId), data.accountName(t.accountId), data.accountName(t.toAccountId),
                           String(format: "%.2f", t.amount), t.date, t.currency ?? ""].joined(separator: " ").lowercased()
                if !hay.contains(q) { return false }
            }
            return true
        }.sorted { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }
    }
}
