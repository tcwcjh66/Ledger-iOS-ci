import XCTest
import SwiftData
@testable import XiaoManLedger

private func fixedNow() -> Date {
    var comps = DateComponents()
    comps.year = 2026; comps.month = 12; comps.day = 27; comps.hour = 10; comps.minute = 30
    return DateKey.calendar.date(from: comps) ?? Date()
}

// MARK: - 纯引擎测试（与网页版基准数据 1:1 对齐）

@MainActor
final class LedgerEngineTests: XCTestCase {

    func testSampleDataMatchesWebBaseline() {
        let now = fixedNow()
        var data = Defaults.sampleState(now: now)
        XCTAssertEqual(data.transactions.count, 588, "基础示例流水应为 588 笔")

        let added = RecurringEngine.materialize(
            rules: data.recurring, txs: data.transactions,
            sinceYM: data.settings.recurringSinceYM,
            todayKey: DateKey.key(from: now), currentYM: DateKey.currentYM(now: now)
        )
        data.transactions += added
        XCTAssertEqual(data.transactions.count, 606, "补周期后应为 606 笔")

        // 幂等：再跑一次不应新增
        let again = RecurringEngine.materialize(
            rules: data.recurring, txs: data.transactions,
            sinceYM: data.settings.recurringSinceYM,
            todayKey: DateKey.key(from: now), currentYM: DateKey.currentYM(now: now)
        )
        XCTAssertTrue(again.isEmpty)

        let expected: [(String, Double, Double, Int)] = [
            ("2026-07", 1759.41, 2000, 106),
            ("2026-08", 1634.02, 2000, 105),
            ("2026-09", 1976.37, 2000, 98),
            ("2026-10", 2084.84, 2000, 102),
            ("2026-11", 1943.18, 2300, 103),
            ("2026-12", 1827.89, 2200, 92)
        ]
        for (ym, expense, income, count) in expected {
            let st = LedgerMath.monthStats(ym, txs: data.transactions)
            XCTAssertEqual(st.expense, expense, accuracy: 0.0001, "\(ym) 支出")
            XCTAssertEqual(st.income, income, accuracy: 0.0001, "\(ym) 收入")
            XCTAssertEqual(st.count, count, "\(ym) 笔数")
        }

        var balances: [String: Double] = [:]
        for a in data.accounts { balances[a.id] = LedgerMath.accountBalance(a, in: data.transactions) }
        XCTAssertEqual(balances["bank"] ?? 0, 1955.07, accuracy: 0.0001)
        XCTAssertEqual(balances["wx"] ?? 0, 1776.23, accuracy: 0.0001)
        XCTAssertEqual(balances["alipay"] ?? 0, 428.73, accuracy: 0.0001)
        XCTAssertEqual(balances["cash"] ?? 0, 114.26, accuracy: 0.0001)
        XCTAssertEqual(balances["credit"] ?? 0, 0, accuracy: 0.0001)

        let nw = LedgerMath.netWorth(accounts: data.accounts, txs: data.transactions)
        XCTAssertEqual(nw.net, 4274.29, accuracy: 0.0001)
        XCTAssertEqual(nw.debt, 0, accuracy: 0.0001)

        let texts = LedgerMath.insights(ym: "2026-12", data: data, now: now).map(\.text)
        XCTAssertEqual(texts, [
            "本月支出比上月少了 ¥115.29（↓6%）",
            "最大开销是餐饮，共 ¥851.50，占总支出 47%",
            "预算已用 91%，还剩 ¥172.11，接下来 5 天日均可用 ¥34.42",
            "最大的一笔：12月4日「服饰」¥175.61（运动鞋）",
            "本月结余 ¥372.11，储蓄率 17%"
        ])
    }

    func testQuickParser() {
        let data = Defaults.sampleState(now: fixedNow())
        func parse(_ text: String) -> QuickDraft {
            QuickParser.parse(text, categories: data.categories, accounts: data.accounts,
                              lastAccountId: "wx", now: fixedNow())
        }

        let lunch = parse("午饭 25 微信")
        XCTAssertEqual(lunch.type, .expense)
        XCTAssertEqual(lunch.amount, 25)
        XCTAssertEqual(lunch.categoryId, "food")
        XCTAssertEqual(lunch.accountId, "wx")
        XCTAssertEqual(lunch.dateKey, "2026-12-27")
        XCTAssertEqual(lunch.note, "午饭")

        let coffee = parse("昨天 瑞幸 9.9 支付宝")
        XCTAssertEqual(coffee.amount, 9.9)
        XCTAssertEqual(coffee.categoryId, "food")
        XCTAssertEqual(coffee.accountId, "alipay")
        XCTAssertEqual(coffee.dateKey, "2026-12-26")
        XCTAssertEqual(coffee.note, "瑞幸")

        let parttime = parse("兼职 300 微信")
        XCTAssertEqual(parttime.type, .income)
        XCTAssertEqual(parttime.categoryId, "parttime")
        XCTAssertEqual(parttime.amount, 300)

        let taxi = parse("12月20日 打车 18 现金")
        XCTAssertEqual(taxi.categoryId, "transport")
        XCTAssertEqual(taxi.accountId, "cash")
        XCTAssertEqual(taxi.dateKey, "2026-12-20")

        let salary = parse("工资 5000 银行卡")
        XCTAssertEqual(salary.type, .income)
        XCTAssertEqual(salary.categoryId, "salary")
        XCTAssertEqual(salary.accountId, "bank")

        let yuan = parse("25元 火锅")
        XCTAssertEqual(yuan.amount, 25)
        XCTAssertEqual(yuan.categoryId, "food")

        let noAmount = parse("奶茶")
        XCTAssertEqual(noAmount.amount, 0)
        XCTAssertEqual(noAmount.categoryId, "food")
        XCTAssertFalse(noAmount.isValid)
    }

    func testGoalMathAndVaultExclusion() {
        let data = Defaults.sampleState(now: fixedNow())
        var txs: [Tx] = [
            Tx(id: "t1", type: .transfer, amount: 200, categoryId: nil, accountId: "wx", toAccountId: Vault.id,
               date: "2026-12-27", note: "存钱", goalId: "g1", recurringId: nil, createdAt: fixedNow()),
            Tx(id: "t2", type: .transfer, amount: 50, categoryId: nil, accountId: Vault.id, toAccountId: "bank",
               date: "2026-12-27", note: "取回", goalId: "g1", recurringId: nil, createdAt: fixedNow())
        ]
        XCTAssertEqual(LedgerMath.goalSaved(goalId: "g1", txs: txs), 150)

        let goal = Goal(id: "g1", name: "新耳机", target: 500, icon: "🎧", colorHex: "#5856D6", deadline: nil, createdAt: fixedNow())
        let summary = LedgerMath.goalsSummary(goals: [goal], txs: txs)
        XCTAssertEqual(summary.saved, 150)
        XCTAssertEqual(summary.doneCount, 0)

        // 存钱只是账户间转账：不算支出，净资产不变
        let accounts = Defaults.accounts(sample: false) + [LedgerAccount(id: Vault.id, name: Vault.name, type: .debit, icon: "🐷", colorHex: "#FF9F0A", initial: 0, creditLimit: 0)]
        let withVault = txs + [Tx(id: "t0", type: .income, amount: 1000, categoryId: "allowance", accountId: "wx", toAccountId: nil, date: "2026-12-01", note: "", goalId: nil, recurringId: nil, createdAt: fixedNow())]
        var before = withVault
        before.removeAll { $0.goalId != nil }
        let nwBefore = LedgerMath.netWorth(accounts: accounts, txs: before).net
        let nwAfter = LedgerMath.netWorth(accounts: accounts, txs: withVault).net
        XCTAssertEqual(nwBefore, 1000, accuracy: 0.0001)
        XCTAssertEqual(nwAfter, nwBefore, accuracy: 0.0001)
        // t1：wx → 存钱罐 200；t2：存钱罐 → 储蓄卡 50；所以 wx = 1000 - 200 = 800，存钱罐 = 150，储蓄卡 = 50
        XCTAssertEqual(LedgerMath.accountBalance(accounts[1], in: withVault), 800, accuracy: 0.0001)
        XCTAssertEqual(LedgerMath.accountBalance(accounts[5], in: withVault), 150, accuracy: 0.0001)

        _ = data
    }

    func testTxDraftKeypadAndBackupRoundTrip() {
        var draft = TxDraft.new()
        for key in ["1", "2", ".", "3", "4", "5", "6"] { draft.press(key) }
        XCTAssertEqual(draft.amountText, "12.34")
        draft.press("0"); draft.press("9")
        XCTAssertEqual(draft.amountText, "12.34", "最多两位小数")
        for key in ["⌫", "⌫", "⌫", "⌫", "⌫"] { draft.press(key) }
        XCTAssertEqual(draft.amountText, "")
        draft.press("."); XCTAssertEqual(draft.amountText, "0.")
        draft.press("0"); draft.press("0"); draft.press("0"); draft.press("5")
        XCTAssertEqual(draft.amountText, "0.00")
        draft.press("⌫"); draft.press("5")
        XCTAssertEqual(draft.amountText, "0.05")

        let data = Defaults.sampleState(now: fixedNow())
        XCTAssertNoThrow(try BackupCodec.decodeJSON(try BackupCodec.encodeJSON(data)))
        let csv = BackupCodec.encodeCSV(data)
        XCTAssertTrue(csv.hasPrefix("\u{FEFF}日期,类型,分类,账户,金额,备注"))
        XCTAssertEqual(csv.components(separatedBy: "\r\n").filter { !$0.isEmpty }.count, data.transactions.count + 1)

        XCTAssertThrowsError(try BackupCodec.decodeJSON(Data("not json".utf8)))
    }
}

// MARK: - Store 行为测试（内存 SwiftData 容器）

@MainActor
final class LedgerStoreTests: XCTestCase {

    private func makeStore() -> LedgerStore {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("LedgerStoreTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let repo = JSONFileLedgerRepository(fileURL: dir.appendingPathComponent("Ledger.json"))
        return LedgerStore(repository: repo, now: { fixedNow() },
                           bookFileURL: dir.appendingPathComponent("Bookshelf.json"))
    }

    func testFreshInstallSeedsSampleThenClear() {
        // v3.9+ 新用户默认空白账本，不再自动灌入示例；手动重置示例可载入 606 笔，再清空必须彻底
        let store = makeStore()
        XCTAssertFalse(store.settings.isSample)
        XCTAssertTrue(store.data.transactions.isEmpty)
        XCTAssertTrue(store.accounts.allSatisfy { $0.initial == 0 })
        XCTAssertEqual(store.categories.count, 18)

        store.resetSample()
        XCTAssertTrue(store.settings.isSample)
        XCTAssertEqual(store.data.transactions.count, 606)

        store.clearSample()
        XCTAssertFalse(store.settings.isSample)
        XCTAssertTrue(store.data.transactions.isEmpty)
        XCTAssertTrue(store.accounts.allSatisfy { $0.initial == 0 })
        XCTAssertFalse(store.accounts.contains { $0.id == Vault.id })
        XCTAssertEqual(store.categories.count, 18)
    }

    func testGoalLifecycleKeepsNetWorthAndRefundsOnDelete() {
        let store = makeStore()
        store.clearSample()
        store.saveAccount(id: nil, name: "测试钱包", type: .debit, icon: "💵", colorHex: "#0A7CFF", initial: 500, creditLimit: 0)
        guard let wallet = store.spendableAccounts.first(where: { $0.name == "测试钱包" }) else {
            return XCTFail("账户未创建")
        }
        let nw0 = store.netWorth().net
        XCTAssertEqual(nw0, 500, accuracy: 0.0001)

        XCTAssertNil(store.saveGoal(id: nil, name: "新耳机", target: 300, icon: "🎧", colorHex: "#5856D6", deadline: nil))
        guard let goal = store.goals.first else { return XCTFail("目标未创建") }

        // 存 200：未达成
        XCTAssertEqual(store.saveToGoal(goalId: goal.id, amount: 200, fromAccountId: wallet.id), .ok(completed: false))
        XCTAssertEqual(store.goalSaved(goal.id), 200)
        XCTAssertEqual(store.balance(wallet), 300, accuracy: 0.0001)
        XCTAssertEqual(store.netWorth().net, nw0, accuracy: 0.0001, "存钱不应改变净资产")
        XCTAssertNotNil(store.vaultAccount)
        XCTAssertEqual(store.monthStats(DateKey.currentYM(now: fixedNow())).expense, 0, "存钱不应算支出")

        // 余额不足
        if case .insufficient(let message) = store.saveToGoal(goalId: goal.id, amount: 5000, fromAccountId: wallet.id) {
            XCTAssertTrue(message.contains("余额不足"))
        } else {
            XCTFail("应拦截余额不足")
        }
        XCTAssertEqual(store.goalSaved(goal.id), 200)

        // 再存 150：跨过目标线 → 达成
        XCTAssertEqual(store.saveToGoal(goalId: goal.id, amount: 150, fromAccountId: wallet.id), .ok(completed: true))
        XCTAssertEqual(store.goalSaved(goal.id), 350)
        XCTAssertEqual(store.goalsSummary().doneCount, 1)

        // 取回超额被拦截，取回 100 正常
        if case .failure = store.withdrawFromGoal(goalId: goal.id, amount: 999, toAccountId: wallet.id) {} else { XCTFail("应拦截超额取回") }
        XCTAssertEqual(store.withdrawFromGoal(goalId: goal.id, amount: 100, toAccountId: wallet.id), .ok(completed: false))
        XCTAssertEqual(store.goalSaved(goal.id), 250)
        XCTAssertEqual(store.balance(wallet), 250, accuracy: 0.0001)

        // 存钱流水不允许直接编辑/删除
        let goalTx = store.data.transactions.first { $0.goalId == goal.id }
        XCTAssertNotNil(store.deleteTransaction(id: goalTx?.id ?? ""))
        var editDraft = TxDraft.editing(goalTx!, accounts: store.accounts)
        editDraft.note = "改一下"
        XCTAssertNotNil(store.saveTransaction(editDraft))

        // 存钱罐有钱时不可删除
        XCTAssertNotNil(store.deleteAccount(id: Vault.id))

        // 删除目标 → 已存 250 按规则退回「第一个非信用卡资金账户」（这里是默认的储蓄卡），存钱罐清零并移除
        store.deleteGoal(id: goal.id)
        XCTAssertTrue(store.goals.isEmpty)
        XCTAssertEqual(store.balance(wallet), 250, accuracy: 0.0001)
        XCTAssertEqual(store.balance(accountId: "bank"), 250, accuracy: 0.0001)
        XCTAssertNil(store.vaultAccount)
        XCTAssertEqual(store.netWorth().net, nw0, accuracy: 0.0001)
        let refund = store.data.transactions.first { $0.note == "目标取消退回 · 新耳机" }
        XCTAssertEqual(refund?.type, .transfer)
        XCTAssertEqual(refund?.amount, 250)
        XCTAssertNil(refund?.goalId, "退回流水不再挂 goalId，避免被算进已存金额")
    }

    func testBudgetAndRecurringAndImport() {
        let store = makeStore()
        store.clearSample()
        store.setTotalBudget(1500)
        XCTAssertEqual(store.settings.totalBudget, 1500)
        store.setCategoryBudget(categoryId: "food", amount: 600)
        XCTAssertEqual(store.category("food")?.budget, 600)
        store.removeCategoryBudget(categoryId: "food")
        XCTAssertEqual(store.category("food")?.budget, 0)

        // 周期规则：新建后立即补出本月已到日期的流水
        XCTAssertNil(store.saveRecurring(id: nil, type: .expense, amount: 39, categoryId: "phone", accountId: "alipay", day: 10, note: "话费", enabled: true))
        XCTAssertEqual(store.data.transactions.filter { $0.recurringId != nil }.count, 1, "12 月 10 日的话费应已补生")

        // 导入备份还原
        let backup = store.exportJSON() ?? Data()
        store.clearSample()
        XCTAssertTrue(store.data.transactions.isEmpty)
        XCTAssertNil(store.importJSON(backup))
        XCTAssertEqual(store.data.transactions.count, 1)
        XCTAssertEqual(store.settings.totalBudget, 1500)
        XCTAssertNotNil(store.importJSON(Data("oops".utf8)))
    }
}