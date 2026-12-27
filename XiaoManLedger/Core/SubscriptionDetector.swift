import Foundation

// MARK: - v3.4 订阅自动发现 / 周期扣款体检（纯 Foundation，可 Linux 冒烟）

struct DetectedSubscription: Identifiable, Hashable, Sendable {
    var id: String
    var title: String
    var amount: Double
    var occurrences: Int
    var day: Int
    var intervalDays: Int
    var confidence: Double      // 0...1
    var categoryId: String
    var accountId: String
    var lastDate: String
    var alreadyTracked: Bool
}

enum SubscriptionDetector {

    /// 归一化商户 / 备注：小写、去空白与标点，保留文字与字母数字
    static func normalize(_ note: String) -> String {
        let lowered = note.lowercased()
        var out = ""
        for u in lowered.unicodeScalars {
            if (u.value >= 97 && u.value <= 122) || isCJK(u) {
                out.unicodeScalars.append(u)
            }
        }
        return out
    }

    private static func isCJK(_ u: Unicode.Scalar) -> Bool {
        (0x4E00...0x9FFF).contains(u.value) || (0x3400...0x4DBF).contains(u.value)
    }

    /// 从历史支出里找「金额相近、每月一次、连续 ≥ 3 次」的扣款
    static func detect(txs: [Tx], categories: [LedgerCategory], existing: [RecurringRule], now: Date = Date()) -> [DetectedSubscription] {
        let cal = DateKey.calendar
        var groups: [String: [Tx]] = [:]
        for tx in txs where tx.type == .expense && tx.goalId == nil && tx.recurringId == nil {
            let key = normalize(tx.note)
            let groupKey = key.isEmpty ? "cat:\(tx.categoryId ?? "none")" : key
            groups[groupKey, default: []].append(tx)
        }
        var found: [DetectedSubscription] = []
        for (key, raw) in groups {
            guard raw.count >= 3 else { continue }
            let asc = raw.sorted { ($0.date, $0.createdAt) < ($1.date, $1.createdAt) }
            // 只看最后 8 笔，避免太久以前的记录干扰
            let recent = Array(asc.suffix(8))
            let amounts = recent.map(\.amount)
            guard let minA = amounts.min(), let maxA = amounts.max(), minA > 0, maxA / minA <= 1.08 else { continue }
            var gaps: [Int] = []
            for i in 1..<recent.count {
                let d0 = DateKey.date(from: recent[i - 1].date)
                let d1 = DateKey.date(from: recent[i].date)
                let days = cal.dateComponents([.day], from: d0, to: d1).day ?? 0
                gaps.append(days)
            }
            guard gaps.count >= 2 else { continue }
            let monthlyGaps = gaps.filter { (25...35).contains($0) }
            guard monthlyGaps.count == gaps.count else { continue }
            let avgGap = Int((Double(gaps.reduce(0, +)) / Double(gaps.count)).rounded())
            let avgAmount = Money.round2(amounts.reduce(0, +) / Double(amounts.count))
            let latest = recent.last!
            let day = DateKey.dayOfMonth(latest.date)
            let tracked = existing.contains { rule in
                normalize(rule.note) == normalize(latest.note) && abs(rule.amount - latest.amount) <= max(1.0, latest.amount * 0.05)
            }
            let cat = categories.first { $0.id == latest.categoryId }
            let title = normalize(latest.note).isEmpty ? (cat?.name ?? "未命名支出") : latest.note.trimmingCharacters(in: .whitespacesAndNewlines)
            let regularity = Double(monthlyGaps.count) / Double(max(1, gaps.count))
            let confidence = min(0.99, 0.55 + 0.07 * Double(recent.count) + 0.14 * regularity)
            found.append(DetectedSubscription(id: "det-\(key)", title: title, amount: avgAmount,
                                              occurrences: recent.count, day: day, intervalDays: avgGap,
                                              confidence: Money.round2(confidence * 100) / 100,
                                              categoryId: latest.categoryId ?? "", accountId: latest.accountId,
                                              lastDate: latest.date, alreadyTracked: tracked))
        }
        return found.sorted { ($0.confidence, $0.amount) > ($1.confidence, $1.amount) }
    }

    /// 订阅健康分（0–100）：固定订阅占月收入比例越低越健康
    static func healthScore(items: [SubscriptionItem], monthlyIncome: Double) -> Int {
        guard monthlyIncome > 0 else { return items.isEmpty ? 100 : 70 }
        let monthly = SubscriptionEngine.subscriptionMonthlyTotal(items)
        let ratio = monthly / monthlyIncome
        if ratio <= 0.05 { return 96 }
        if ratio <= 0.10 { return 88 }
        if ratio <= 0.15 { return 78 }
        if ratio <= 0.25 { return 64 }
        if ratio <= 0.35 { return 48 }
        return 30
    }

    static func healthLabel(score: Int) -> String {
        switch score {
        case 85...100: return "订阅结构很健康"
        case 65..<85: return "有点多，可以精简"
        case 45..<65: return "固定支出偏高，留意涨价"
        default: return "订阅压力较大，建议体检"
        }
    }
}