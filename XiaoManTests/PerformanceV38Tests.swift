import XCTest
@testable import XiaoManLedger

// MARK: - v3.8 性能基准：10 万笔流水的索引构建 / 预聚合读取 / 关键词检索与自然语言批量解析

@MainActor
final class PerformanceV38Tests: XCTestCase {

    private func makeData(count: Int) -> (LedgerData, Date) {
        let now = DateKey.calendar.date(from: DateComponents(year: 2026, month: 12, day: 27, hour: 10))!
        let cats = [
            LedgerCategory(id: "food", name: "餐饮", icon: "🍜", colorHex: "#FF9F0A", type: .expense),
            LedgerCategory(id: "traffic", name: "交通", icon: "🚇", colorHex: "#5AB8FF", type: .expense),
            LedgerCategory(id: "fun", name: "娱乐", icon: "🎮", colorHex: "#B69CFF", type: .expense),
            LedgerCategory(id: "shop", name: "购物", icon: "🛍️", colorHex: "#FF8FBF", type: .expense),
            LedgerCategory(id: "salary", name: "工资", icon: "💰", colorHex: "#56D6B8", type: .income)
        ]
        let accounts = [
            LedgerAccount(id: "wx", name: "微信钱包", type: .virtual, icon: "💬", colorHex: "#5AB8FF", initial: 2000, creditLimit: 0),
            LedgerAccount(id: "bank", name: "银行卡", type: .debit, icon: "🏦", colorHex: "#56D6B8", initial: 8000, creditLimit: 0)
        ]
        let merchants = ["瑞幸咖啡", "美团外卖", "地铁", "视频会员", "便利店", "公交", "奶茶", "超市"]
        var txs: [Tx] = []
        txs.reserveCapacity(count)
        for i in 0..<count {
            let isIncome = i % 40 == 0
            let date = DateKey.key(from: DateKey.addDays(-(i % 730), to: now))
            txs.append(Tx(id: "perf38-\(i)", type: isIncome ? .income : .expense, amount: isIncome ? 3000 : Double(10 + (i % 90)),
                          categoryId: isIncome ? "salary" : cats[i % 4].id, accountId: i % 2 == 0 ? "wx" : "bank", toAccountId: nil,
                          date: date, note: isIncome ? "兼职工资" : merchants[i % merchants.count], goalId: nil, recurringId: nil, createdAt: now))
        }
        let data = LedgerData(transactions: txs, accounts: accounts, categories: cats, goals: [], recurring: [], settings: LedgerSettings(totalBudget: 3000))
        return (data, now)
    }

    func testIndexBuild100kTransactions() {
        let (data, _) = makeData(count: 100000)
        measure { _ = LedgerIndex(txs: data.transactions) }
    }

    func testIndexMonthStats100kTransactions() {
        let (data, _) = makeData(count: 100000)
        let index = LedgerIndex(txs: data.transactions)
        measure { _ = index.monthStats(ym: "2026-12") }
    }

    func testIndexSearch100kTransactions() {
        let (data, _) = makeData(count: 100000)
        let index = LedgerIndex(txs: data.transactions)
        measure { _ = index.search(keyword: "瑞幸") }
    }

    func testSmartEntryBatchParse50Times() {
        let (data, now) = makeData(count: 1000)
        measure {
            for _ in 0..<50 {
                _ = SmartEntryEngine.parseBatch(SmartEntryEngine.batchExample, categories: data.categories, accounts: data.accounts, lastAccountId: "wx", now: now)
            }
        }
    }
}