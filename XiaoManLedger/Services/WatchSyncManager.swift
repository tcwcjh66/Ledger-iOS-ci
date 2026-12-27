import Foundation
import WatchConnectivity

// MARK: - iPhone 端 Apple Watch 同步（与 WatchApp/LedgerWatch/WatchPayload.swift 协议一致）
// 下行：把 WatchSnapshot 通过 updateApplicationContext（后台可达）+ sendMessage（前台即时）推给手表
// 上行：接收手表 "quickExpense" 快速记账 → 写入当前账本 → 回传 ackedExpenseIds 让手表清空待同步队列

@MainActor
final class WatchSyncManager: NSObject {
    static let shared = WatchSyncManager()

    private weak var store: LedgerStore?
    private var session: WCSession? { WCSession.isSupported() ? WCSession.default : nil }
    private var started = false

    private override init() { super.init() }

    func start(store: LedgerStore) {
        self.store = store
        guard let session, !started else { return }
        started = true
        session.delegate = self
        session.activate()
    }

    func push(store: LedgerStore? = nil, now: Date = Date()) {
        if let store { self.store = store }
        guard let store, let session, session.activationState == .activated else { return }
        let snap = Self.snapshot(from: store, now: now)
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        guard let raw = try? enc.encode(snap) else { return }
        try? session.updateApplicationContext(["snapshot": raw])
        if session.isReachable {
            session.sendMessage(["snapshot": raw], replyHandler: nil, errorHandler: nil)
        }
    }

    static func snapshot(from store: LedgerStore, now: Date = Date()) -> WatchSnapshot {
        let ym = DateKey.currentYM(now: now)
        let st = store.monthStats(ym)
        let nw = store.netWorth()
        let saved = store.goals.reduce(0.0) { $0 + store.goalSaved($1.id) }
        let target = store.goals.reduce(0.0) { $0 + $1.target }
        let today = DateKey.todayKey(now: now)
        let todayExpense = store.data.transactions
            .filter { $0.type == .expense && $0.date == today && $0.goalId == nil }
            .reduce(0.0) { $0 + $1.amount }
        let baseDate = DateKey.date(from: today)
        let recent7: [Double] = stride(from: 6, through: 0, by: -1).map { back in
            let key = DateKey.key(from: DateKey.addDays(-back, to: baseDate))
            return store.data.transactions
                .filter { $0.type == .expense && $0.date == key && $0.goalId == nil }
                .reduce(0.0) { $0 + $1.amount }
        }
        let trip = TravelModeManager.shared.activeTrip
        let travelStats = trip.map { TravelMath.stats(trip: $0, all: store.data.transactions, now: now) }
        return WatchSnapshot(monthTitle: "\(DateKey.month(of: ym))月", monthExpense: st.expense, monthIncome: st.income,
                             totalBudget: store.settings.totalBudget, netWorth: nw.net,
                             topCategoryName: LedgerMath.expenseSlices(st, categories: store.categories).first?.name ?? "",
                             goalSaved: saved, goalTarget: target, updatedAt: now, isSample: store.settings.isSample,
                             mascotLevel: FunStore.shared.level, streakDays: FunStore.shared.mascot.streakDays, fishCount: FunStore.shared.mascot.fish,
                             todayExpense: todayExpense, recent7Days: recent7,
                             travelName: trip?.destination, travelCurrency: trip?.currencyCode,
                             travelBudgetProgress: travelStats?.progress)
    }

    private func receiveQuickExpense(_ message: [String: Any]) {
        guard let amount = message["amount"] as? Double, amount > 0 else { return }
        guard let store else { return }
        let rawCat = message["categoryId"] as? String ?? "other"
        let note = message["note"] as? String ?? ""
        let nameMap: [String: String] = ["food": "餐饮", "transport": "交通", "shopping": "购物", "daily": "日用", "fun": "娱乐", "other": "其他"]
        let wanted = nameMap[rawCat] ?? "其他"
        let isIncome = (message["kind"] as? String) == "income"
        let cats = store.data.categories.filter { $0.type == (isIncome ? .income : .expense) }
        let categoryId = cats.first { $0.name == wanted }?.id
            ?? cats.first { $0.name.contains(wanted) || wanted.contains($0.name) }?.id
            ?? QuickParser.guessCategoryId(wanted + note, type: isIncome ? .income : .expense, categories: store.data.categories)
        let accounts = store.data.spendableAccounts
        let accountId = store.settings.lastAccountId.flatMap { id in accounts.first { $0.id == id }?.id } ?? accounts.first?.id ?? store.data.accounts.first?.id ?? ""
        let dateKey = message["date"] as? String ?? DateKey.todayKey()
        var draft = TxDraft.new(type: isIncome ? .income : .expense, categoryId: categoryId, accountId: accountId, date: DateKey.date(from: dateKey))
        draft.amountText = String(format: "%.2f", amount)
        draft.note = note.isEmpty ? (isIncome ? "Apple Watch 快速入账" : "Apple Watch 快速记账") : "⌚️ " + note
        let error = store.saveTransaction(draft)
        if let id = message["id"] as? String, error == nil {
            let ack: [String: Any] = ["ackedExpenseIds": [id]]
            guard let session, session.activationState == .activated else { return }
            if session.isReachable {
                session.sendMessage(ack, replyHandler: nil, errorHandler: nil)
            } else {
                session.transferUserInfo(ack)
            }
        }
        push(store: store)
    }
}

extension WatchSyncManager: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in
            if activationState == .activated { self.push() }
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in
            if session.isReachable { self.push() }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        Task { @MainActor in
            if (message["type"] as? String) == "quickExpense" { self.receiveQuickExpense(message) }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        Task { @MainActor in
            if (userInfo["type"] as? String) == "quickExpense" { self.receiveQuickExpense(userInfo) }
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }
}
