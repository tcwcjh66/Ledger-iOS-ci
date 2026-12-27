import Foundation

// MARK: - 旅行 / 外币模式（纯数据模型 + 统计；UI 在 TravelModeView）

struct TravelTrip: Codable, Identifiable, Equatable, Sendable {
    var id: UUID = UUID()
    var destination: String
    var currencyCode: String
    var budgetCNY: Double
    var startDate: Date
    var endDate: Date?
    var note: String = ""
    var createdAt: Date = Date()
    var endedAt: Date?
    var isActive: Bool = true

    var tag: String { "#旅行·\(destination)" }
    var currency: CurrencyInfo { CurrencyBook.info(currencyCode) }
    var startDayKey: String { DateKey.key(from: startDate) }
    var endDayKey: String? { endDate.map { DateKey.key(from: $0) } }
}

struct TravelStats: Equatable, Sendable {
    var spentCNY: Double
    var budgetCNY: Double
    var remainingCNY: Double
    var progress: Double
    var daysElapsed: Int
    var daysLeft: Int
    var dailyAverageCNY: Double
    var dailyAllowanceCNY: Double
    var foreignSpent: Double
    var txCount: Int
    var recent: [Tx]
    var budgetInForeign: Double
    var foreignSymbol: String
    var currencyCode: String
}

enum TravelMath {
    /// 过滤本趟旅行账：日期区间内 +（备注含旅行标签 或 原币为旅行币种）
    static func tripTransactions(trip: TravelTrip, all: [Tx], now: Date = Date()) -> [Tx] {
        let startKey = trip.startDayKey
        let endKey = trip.endDayKey ?? DateKey.key(from: now)
        let upper = max(startKey, endKey)
        let tag = trip.tag
        let code = trip.currencyCode.uppercased()
        return all.filter { tx in
            guard tx.type == .expense, tx.date >= startKey, tx.date <= upper else { return false }
            if tx.note.contains(tag) { return true }
            return (tx.currency ?? "CNY").uppercased() == code && code != "CNY"
        }
    }

    static func stats(trip: TravelTrip, all: [Tx], overrides: [String: Double] = [:], now: Date = Date()) -> TravelStats {
        let txs = tripTransactions(trip: trip, all: all, now: now).sorted { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }
        let spent = Money.round2(txs.reduce(0) { $0 + $1.amount })
        let budget = max(0, trip.budgetCNY)
        let nowKey = DateKey.key(from: now)
        let startKey = trip.startDayKey
        let cal = DateKey.calendar
        let startDate = DateKey.date(from: startKey)
        let todayDate = DateKey.date(from: nowKey)
        let elapsed = max(1, (cal.dateComponents([.day], from: startDate, to: todayDate).day ?? 0) + 1)
        var left = 0
        if let end = trip.endDate {
            let endKey = DateKey.key(from: end)
            left = max(0, (cal.dateComponents([.day], from: todayDate, to: DateKey.date(from: endKey)).day ?? 0) + 1)
        }
        let remaining = Money.round2(budget - spent)
        let foreign = Money.round2(txs.filter { ($0.currency ?? "CNY").uppercased() == trip.currencyCode.uppercased() }.reduce(0) { $0 + ($1.originalAmount ?? 0) })
        let avg = Money.round2(spent / Double(elapsed))
        let allowance = left > 0 ? Money.round2(max(0, remaining) / Double(left)) : 0
        return TravelStats(
            spentCNY: spent, budgetCNY: budget, remainingCNY: remaining,
            progress: budget > 0 ? spent / budget : 0,
            daysElapsed: elapsed, daysLeft: left, dailyAverageCNY: avg, dailyAllowanceCNY: allowance,
            foreignSpent: foreign, txCount: txs.count, recent: Array(txs.prefix(8)),
            budgetInForeign: CurrencyBook.fromCNY(budget, code: trip.currencyCode, overrides: overrides),
            foreignSymbol: trip.currency.symbol, currencyCode: trip.currencyCode
        )
    }
}

enum TravelModeStoreKeys {
    static let active = "xm.travel.active"
    static let history = "xm.travel.history"
}