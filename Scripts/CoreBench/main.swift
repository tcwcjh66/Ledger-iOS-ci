import Foundation

// v3.7 性能基准：1 万笔流水的核心路径耗时（Linux / macOS 均可运行）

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
txs.reserveCapacity(10000)
for i in 0..<10000 {
    let isIncome = i % 40 == 0
    let cat = isIncome ? "salary" : cats[(i % 4)].id
    let date = DateKey.key(from: DateKey.addDays(-(i % 730), to: now))
    let note = isIncome ? "兼职工资" : merchants[i % merchants.count]
    txs.append(Tx(id: "perf-\(i)", type: isIncome ? .income : .expense, amount: isIncome ? 3000 : Double(10 + (i % 90)),
                  categoryId: cat, accountId: i % 2 == 0 ? "wx" : "bank", toAccountId: nil, date: date,
                  note: note, goalId: nil, recurringId: nil, createdAt: now))
}
let data = LedgerData(transactions: txs, accounts: accounts, categories: cats, goals: [], recurring: [], settings: LedgerSettings(totalBudget: 3000))

func ms(_ label: String, _ runs: Int, _ block: () -> Void) {
    let start = DispatchTime.now().uptimeNanoseconds
    for _ in 0..<runs { block() }
    let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000.0
    print(String(format: "%-28@ %6.1f ms total · %5.2f ms / run", label as NSString, elapsed, elapsed / Double(runs)))
}

ms("monthStats × 100", 100) { _ = LedgerMath.monthStats("2026-12", txs: txs) }
ms("expenseSlices × 100", 100) { _ = LedgerMath.expenseSlices(LedgerMath.monthStats("2026-12", txs: txs), categories: cats) }
ms("naturalQuery × 50", 50) { _ = NaturalQueryEngine.answer("本月餐饮花了多少", data: data, now: now) }
ms("naturalQuery top × 50", 50) { _ = NaturalQueryEngine.answer("今年花得最多的分类", data: data, now: now) }
ms("subscription histories × 20", 20) { _ = SubscriptionIntelligence.histories(txs: txs, now: now) }
ms("netWorth trend × 20", 20) { _ = NetWorthEngine.trend(data: data, investments: [], debts: [], months: 12, now: now) }
// v3.8：索引预聚合 / 自然语言记账 2.0
let idx38 = LedgerIndex(txs: txs)
ms("v3.8 index build × 10", 10) { _ = LedgerIndex(txs: txs).buildMilliseconds }
ms("v3.8 index stats × 100", 100) { _ = idx38.monthStats(ym: "2026-12") }
ms("v3.8 smart entry × 50", 50) { _ = SmartEntryEngine.parseBatch(SmartEntryEngine.batchExample, categories: cats, accounts: accounts, lastAccountId: "wx", now: now) }

// v3.8：10 万笔压力基准（只跑一次，观察索引构建与单月统计）
var bigTxs: [Tx] = []
bigTxs.reserveCapacity(100000)
for i in 0..<100000 {
    let isIncome = i % 40 == 0
    let date = DateKey.key(from: DateKey.addDays(-(i % 730), to: now))
    bigTxs.append(Tx(id: "big-\(i)", type: isIncome ? .income : .expense, amount: isIncome ? 3000 : Double(10 + (i % 90)),
                     categoryId: isIncome ? "salary" : cats[i % 4].id, accountId: i % 2 == 0 ? "wx" : "bank", toAccountId: nil,
                     date: date, note: isIncome ? "兼职工资" : merchants[i % merchants.count], goalId: nil, recurringId: nil, createdAt: now))
}
let bigStart = DispatchTime.now().uptimeNanoseconds
let bigIndex = LedgerIndex(txs: bigTxs)
let bigMs = Double(DispatchTime.now().uptimeNanoseconds - bigStart) / 1_000_000.0
let qStart = DispatchTime.now().uptimeNanoseconds
let qRes = bigIndex.search(keyword: "瑞幸")
let qMs = Double(DispatchTime.now().uptimeNanoseconds - qStart) / 1_000_000.0
print(String(format: "v3.8 100k index build %.1f ms · search %d hits in %.2f ms · buildMilliseconds %.1f", bigMs, qRes.count, qMs, bigIndex.buildMilliseconds))
print("BENCH DONE · 10000 tx + 100000 tx")
