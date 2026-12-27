import Foundation

// MARK: - v3.3 存钱挑战游戏化：365 天 / 52 周 / 盲盒存钱 / 愿望清单

enum ChallengeKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case daily365, weekly52, blindBox
    var id: String { rawValue }
    var title: String {
        switch self {
        case .daily365: return "365 天存钱"
        case .weekly52: return "52 周挑战"
        default: return "盲盒存钱"
        }
    }
    var emoji: String {
        switch self {
        case .daily365: return "📅"
        case .weekly52: return "🗓️"
        default: return "🎁"
        }
    }
    var subtitle: String {
        switch self {
        case .daily365: return "每天存 1–365 元，一年最多攒下 66795 元"
        case .weekly52: return "每周递增 10 元，一年坚持下来 13780 元"
        default: return "每天拆一个 5–88 元的随机金额盲盒，惊喜又没压力"
        }
    }
    var unit: String { self == .weekly52 ? "周" : "天" }
}

struct ChallengeStamp: Codable, Hashable, Sendable {
    var dayKey: String
    var kind: String
    var amount: Double
    var note: String = ""
    var createdAt: Date = Date()
}

struct WishItem: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    var emoji: String
    var target: Double
    var saved: Double
    var createdAt: Date = Date()
    var progress: Double { target > 0 ? min(1, max(0, saved / target)) : 0 }
    var remaining: Double { max(0, Money.round2(target - saved)) }
    var isDone: Bool { target > 0 && saved >= target - 0.001 }
}

struct SavingsChallengeState: Codable, Equatable, Sendable {
    var stamps: [ChallengeStamp] = []
    var wishes: [WishItem] = []
}

enum SavingsChallengeEngine {
    static let daily365Max = 365
    static let weekly52Max = 52

    static func dayOfYear(for dayKey: String) -> Int {
        let cal = DateKey.calendar
        let d = DateKey.date(from: dayKey)
        let day = cal.ordinality(of: .day, in: .year, for: d) ?? 1
        return min(365, max(1, day))
    }

    static func weekNumber(for dayKey: String) -> Int {
        min(weekly52Max, max(1, (dayOfYear(for: dayKey) - 1) / 7 + 1))
    }

    /// 当天建议存入金额：365 天法按打乱的 1–365 顺序；52 周法按 10 的倍数递增
    static func suggestedAmount(kind: ChallengeKind, dayKey: String) -> Double {
        switch kind {
        case .daily365:
            let n = dayOfYear(for: dayKey)
            let shuffled = ((n * 137 + 29) % 365) + 1
            return Double(shuffled)
        case .weekly52:
            return Double(weekNumber(for: dayKey) * 10)
        case .blindBox:
            return blindBoxAmount(seed: dayKey)
        }
    }

    static func periodIndex(kind: ChallengeKind, dayKey: String) -> Int {
        switch kind {
        case .daily365: return dayOfYear(for: dayKey)
        case .weekly52: return weekNumber(for: dayKey)
        case .blindBox: return dayOfYear(for: dayKey)
        }
    }

    static func totalPeriods(_ kind: ChallengeKind) -> Int {
        kind == .weekly52 ? weekly52Max : daily365Max
    }

    /// 确定性伪随机盲盒金额（5–88 元，保留到整数或 .5，仅使用字符串内容保证跨设备一致）
    static func blindBoxAmount(seed: String) -> Double {
        var hash: UInt64 = 5381
        for scalar in seed.unicodeScalars {
            hash = (hash &* 33) &+ UInt64(scalar.value)
        }
        let span = 168 // 5.0 ... 88.0，每 0.5 一档
        let step = Int(hash % UInt64(span))
        return 5.0 + Double(step) * 0.5
    }

    static func hasStamp(_ state: SavingsChallengeState, kind: ChallengeKind, dayKey: String) -> Bool {
        state.stamps.contains { $0.kind == kind.rawValue && $0.dayKey == dayKey }
    }

    @discardableResult
    static func addStamp(_ state: inout SavingsChallengeState, kind: ChallengeKind, dayKey: String, amount: Double, note: String = "", now: Date = Date()) -> Bool {
        guard amount > 0, !hasStamp(state, kind: kind, dayKey: dayKey) else { return false }
        state.stamps.append(ChallengeStamp(dayKey: dayKey, kind: kind.rawValue, amount: Money.round2(amount), note: note, createdAt: now))
        return true
    }

    static func stamps(_ state: SavingsChallengeState, kind: ChallengeKind) -> [ChallengeStamp] {
        state.stamps.filter { $0.kind == kind.rawValue }.sorted { $0.dayKey < $1.dayKey }
    }

    static func totalSaved(_ state: SavingsChallengeState) -> Double {
        Money.round2(state.stamps.reduce(0) { $0 + $1.amount })
    }

    static func totalSaved(_ state: SavingsChallengeState, kind: ChallengeKind) -> Double {
        Money.round2(stamps(state, kind: kind).reduce(0) { $0 + $1.amount })
    }

    static func currentStreak(_ state: SavingsChallengeState, today: String) -> Int {
        var count = 0
        var cursor = today
        let kinds = Set(state.stamps.map { $0.dayKey })
        if !kinds.contains(cursor) {
            cursor = DateKey.key(from: DateKey.addDays(-1, to: DateKey.date(from: today)))
            if !kinds.contains(cursor) { return 0 }
        }
        while kinds.contains(cursor), count < 400 {
            count += 1
            cursor = DateKey.key(from: DateKey.addDays(-1, to: DateKey.date(from: cursor)))
        }
        return count
    }

    // MARK: 愿望清单

    static func addWish(_ state: inout SavingsChallengeState, name: String, emoji: String, target: Double, now: Date = Date()) -> WishItem? {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, target > 0 else { return nil }
        let item = WishItem(id: "wish-\(Int(now.timeIntervalSince1970 * 1000))-\(state.wishes.count)", name: clean,
                            emoji: emoji.isEmpty ? "🎁" : emoji, target: Money.round2(target), saved: 0, createdAt: now)
        state.wishes.insert(item, at: 0)
        return item
    }

    @discardableResult
    static func saveToWish(_ state: inout SavingsChallengeState, id: String, amount: Double) -> Bool {
        guard amount > 0, let idx = state.wishes.firstIndex(where: { $0.id == id }) else { return false }
        state.wishes[idx].saved = max(0, Money.round2(state.wishes[idx].saved + amount))
        return true
    }

    static func deleteWish(_ state: inout SavingsChallengeState, id: String) {
        state.wishes.removeAll { $0.id == id }
    }

    static func encode(_ state: SavingsChallengeState) -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        return (try? enc.encode(state)) ?? Data()
    }

    static func decode(_ raw: Data) -> SavingsChallengeState {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return (try? dec.decode(SavingsChallengeState.self, from: raw)) ?? SavingsChallengeState()
    }
}
