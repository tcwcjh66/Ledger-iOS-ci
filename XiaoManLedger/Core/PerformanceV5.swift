import Foundation

// MARK: - v5.0 性能与体验：单遍聚合 / 压力测试 / 本地诊断日志

enum PerformanceSettingsKeys {
    static let reduceMotion = "xm.a11y.reduceMotion"
    static let largeText = "xm.a11y.largeText"
    static let boldText = "xm.a11y.boldText"
    static let reduceTransparency = "xm.a11y.reduceTransparency"
}

struct LedgerAggregateV5: Equatable, Sendable {
    var txCount: Int
    var expense: Double
    var income: Double
    var net: Double
    var categoryTotals: [String: Double]
    var monthTotals: [String: Double]
    var activeDays: Int
}

struct PerformanceBenchmarkV5: Equatable, Sendable {
    var label: String
    var txCount: Int
    var elapsedMs: Double
    var expense: Double
    var categoryCount: Int
    var passed: Bool
    var budgetMs: Double
}

enum LedgerFastAggregate {

    /// 单遍遍历：同时算出总支出/收入、分类汇总、月度汇总、活跃天数
    static func snapshot(data: LedgerData) -> LedgerAggregateV5 {
        var expense = 0.0
        var income = 0.0
        var categoryTotals: [String: Double] = [:]
        var monthTotals: [String: Double] = [:]
        var days = Set<String>()
        for tx in data.transactions {
            let ym = String(tx.date.prefix(7))
            switch tx.type {
            case .expense:
                if tx.goalId == nil {
                    expense += tx.amount
                    categoryTotals[tx.categoryId ?? "other", default: 0] += tx.amount
                    monthTotals[ym, default: 0] += tx.amount
                }
            case .income:
                if tx.goalId == nil { income += tx.amount }
            case .transfer:
                break
            }
            days.insert(tx.date)
        }
        return LedgerAggregateV5(txCount: data.transactions.count, expense: Money.round2(expense), income: Money.round2(income),
                                 net: Money.round2(income - expense), categoryTotals: categoryTotals, monthTotals: monthTotals,
                                 activeDays: days.count)
    }

    static func benchmark(data: LedgerData, label: String = "当前账本", budgetMs: Double = 800) -> PerformanceBenchmarkV5 {
        let start = CFAbsoluteTimeGetCurrent()
        let agg = snapshot(data: data)
        let elapsed = (CFAbsoluteTimeGetCurrent() - start) * 1000
        return PerformanceBenchmarkV5(label: label, txCount: agg.txCount, elapsedMs: Money.round2(elapsed),
                                      expense: agg.expense, categoryCount: agg.categoryTotals.count,
                                      passed: elapsed <= budgetMs, budgetMs: budgetMs)
    }

    /// 生成 10,000 笔确定性测试数据（不写入真实账本）
    static func makeStressData(count: Int = 10_000, now: Date = Date()) -> LedgerData {
        var data = LedgerData()
        let cats = ["c_food", "c_transport", "c_shop", "c_fun", "c_home"]
        let accounts = ["a_wechat"]
        let cal = Calendar(identifier: .gregorian)
        let formatter = DateFormatter()
        formatter.calendar = cal
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        var txs: [Tx] = []
        txs.reserveCapacity(count)
        for i in 0..<count {
            let type: TxType = i % 11 == 0 ? .income : .expense
            let amount = Double(5 + (i * 37) % 480) + Double(i % 100) / 100.0
            let daysAgo = i % 365
            let date = cal.date(byAdding: .day, value: -daysAgo, to: now) ?? now
            let tx = Tx(id: "bench-\(i)", type: type, amount: amount,
                        categoryId: type == .income ? "c_salary" : cats[i % cats.count],
                        accountId: accounts[0], toAccountId: nil, date: formatter.string(from: date),
                        note: type == .income ? "工资" : "压力测试消费 \(i % 40)", goalId: nil,
                        recurringId: nil, createdAt: date, currency: nil, originalAmount: nil)
            txs.append(tx)
        }
        data.transactions = txs
        return data
    }
}

// MARK: - 本地诊断日志（非致命事件 + 崩溃痕迹）

struct DiagnosticEventV5: Codable, Identifiable, Equatable, Sendable {
    var id: String
    var date: Date
    var category: String
    var message: String
}

enum DiagnosticsV5 {
    private static let key = "xm.diagnostics.events.v5"
    private static let maxCount = 120

    static func record(category: String, message: String, now: Date = Date()) {
        var list = events()
        list.insert(DiagnosticEventV5(id: UUID().uuidString, date: now, category: category, message: message), at: 0)
        if list.count > maxCount { list = Array(list.prefix(maxCount)) }
        if let data = try? JSONEncoder().encode(list) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    static func events() -> [DiagnosticEventV5] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let list = try? JSONDecoder().decode([DiagnosticEventV5].self, from: data) else { return [] }
        return list
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }

    /// 导出给用户/客服的诊断文本：自动脱敏邮箱、手机号、银行卡号与货币金额。
    static func exportText() -> String {
        let list = events()
        let formatter = ISO8601DateFormatter()
        let lines = list.map { "[\(formatter.string(from: $0.date))] [\($0.category)] \(DiagnosticsRedactorV73.redact($0.message))" }
        return "Ledger 诊断日志（\(list.count) 条）\n" + (lines.isEmpty ? "暂无记录" : lines.joined(separator: "\n"))
    }
}