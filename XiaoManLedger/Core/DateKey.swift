import Foundation

// MARK: - 账本日键工具（纯 Foundation，可跨平台单测）
//
// 整个工程用 "yyyy-MM-dd" 字符串表示“账本日”，用 "yyyy-MM" 表示账期，
// 所有统计/筛选/周期记账都基于这两个键，避免夏令时或时区换算造成跨日漂移。

enum DateKey {
    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "zh_CN")
        c.timeZone = .current
        return c
    }

    static func key(from date: Date) -> String { dayFormatter.string(from: date) }

    static func date(from key: String) -> Date {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return Date() }
        var comps = DateComponents()
        comps.year = parts[0]; comps.month = parts[1]; comps.day = parts[2]
        comps.hour = 12
        return calendar.date(from: comps) ?? Date()
    }

    /// 严格校验 "yyyy-MM-dd"（含 2 月 30 日这类不存在日期）
    static func isValidKey(_ key: String) -> Bool {
        let parts = key.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              (1...12).contains(m), (1...31).contains(d) else { return false }
        var comps = DateComponents()
        comps.year = y; comps.month = m; comps.day = d; comps.hour = 12
        guard let date = calendar.date(from: comps) else { return false }
        return DateKey.key(from: date) == key
    }

    static func ym(from date: Date) -> String { String(key(from: date).prefix(7)) }

    static func ym(fromDayKey key: String) -> String { String(key.prefix(7)) }

    static func todayKey(now: Date = Date()) -> String { key(from: now) }

    static func currentYM(now: Date = Date()) -> String { ym(from: now) }

    static func year(of ym: String) -> Int { Int(ym.prefix(4)) ?? 2026 }

    static func month(of ym: String) -> Int {
        let parts = ym.split(separator: "-")
        return parts.count > 1 ? (Int(parts[1]) ?? 1) : 1
    }

    static func makeYM(year: Int, month: Int) -> String {
        // 先换算出“从公元 0 年 1 月起的累计月数”，负数月份按向下取整，避免 Swift 截断除法产生 00 月
        let total = year * 12 + (month - 1)
        let y = total >= 0 ? total / 12 : (total - 11) / 12
        let m = total - y * 12 + 1
        return String(format: "%04d-%02d", y, m)
    }

    static func shiftMonth(_ ym: String, by delta: Int) -> String {
        makeYM(year: year(of: ym), month: month(of: ym) + delta)
    }

    static func daysInMonth(_ ym: String) -> Int {
        let c = calendar
        let first = date(from: ym + "-01")
        return c.range(of: .day, in: .month, for: first)?.count ?? 30
    }

    static func addDays(_ days: Int, to date: Date) -> Date {
        calendar.date(byAdding: .day, value: days, to: date) ?? date
    }

    static func dayOfMonth(_ dayKey: String) -> Int {
        Int(dayKey.suffix(2)) ?? 1
    }

    /// 1 = 周日, 2 = 周一 ... 7 = 周六（与 JS getDay() 对齐）
    static func weekdayIndex(_ dayKey: String) -> Int {
        let w = calendar.component(.weekday, from: date(from: dayKey))
        return w
    }

    static func weekdayShort(_ dayKey: String) -> String {
        ["周日", "周一", "周二", "周三", "周四", "周五", "周六"][max(0, min(6, weekdayIndex(dayKey) - 1))]
    }

    static func dayLabel(_ dayKey: String) -> String {
        "\(month(of: ym(fromDayKey: dayKey)))月\(dayOfMonth(dayKey))日"
    }

    /// 当月已过天数（用于日均可用计算；历史月份返回整月天数）
    static func daysElapsed(in ym: String, now: Date = Date()) -> Int {
        let cur = currentYM(now: now)
        if ym == cur { return calendar.component(.day, from: now) }
        if ym < cur { return daysInMonth(ym) }
        return 0
    }

    static func daysLeft(in ym: String, now: Date = Date()) -> Int {
        let cur = currentYM(now: now)
        guard ym == cur else { return 0 }
        // 含今天在内，和“今天起日均可用”的口径一致（12/27 → 5 天）
        return max(0, daysInMonth(ym) - calendar.component(.day, from: now) + 1)
    }

    static func monthTitle(_ ym: String) -> String {
        "\(year(of: ym))年\(month(of: ym))月"
    }

    static func dateAt(dayKey: String, hour: Int, minute: Int) -> Date {
        var comps = DateComponents()
        comps.year = year(of: dayKey)
        let md = dayKey.split(separator: "-")
        comps.month = md.count > 1 ? Int(md[1]) : 1
        comps.day = md.count > 2 ? Int(md[2]) : 1
        comps.hour = hour; comps.minute = minute
        return calendar.date(from: comps) ?? date(from: dayKey)
    }
}