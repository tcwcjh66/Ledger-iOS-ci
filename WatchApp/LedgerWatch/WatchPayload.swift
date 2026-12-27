import Foundation
import Combine
import WatchConnectivity

// MARK: - iPhone → Watch 的轻量快照与 Watch → iPhone 的待入账队列（WatchConnectivity）

struct WatchSnapshot: Codable, Equatable {
    var monthTitle: String = "12月"
    var monthExpense: Double = 0
    var monthIncome: Double = 0
    var totalBudget: Double = 0
    var netWorth: Double = 0
    var topCategoryName: String = ""
    var goalSaved: Double = 0
    var goalTarget: Double = 0
    var updatedAt: Date = Date()
    var isSample: Bool = true
    // v3.4 小鲸鱼与连续记账（可选，旧快照解码时自动为 nil）
    var mascotLevel: Int? = nil
    var streakDays: Int? = nil
    var fishCount: Int? = nil
    // v4.0 Watch 独立端 2.0（可选，旧快照解码自动为 nil）
    var todayExpense: Double? = nil
    var recent7Days: [Double]? = nil
    var travelName: String? = nil
    var travelCurrency: String? = nil
    var travelBudgetProgress: Double? = nil

    var budgetProgress: Double { totalBudget > 0 ? min(1.5, max(0, monthExpense / totalBudget)) : 0 }
    var budgetRemaining: Double { totalBudget - monthExpense }
    var dailyAvailable: Double {
        let cal = Calendar.current
        let dim = cal.range(of: .day, in: .month, for: updatedAt)?.count ?? 30
        let day = cal.component(.day, from: updatedAt)
        return budgetRemaining > 0 ? budgetRemaining / Double(max(1, dim - day + 1)) : 0
    }

    static let placeholder = WatchSnapshot(monthTitle: "12月", monthExpense: 1827.89, monthIncome: 2000, totalBudget: 2200,
                                           netWorth: 4274.29, topCategoryName: "餐饮", goalSaved: 0, goalTarget: 0,
                                           updatedAt: Date(), isSample: true)
}

struct WatchQuickExpense: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var amount: Double
    var categoryId: String
    var note: String
    var dateKey: String
    var createdAt: Date = Date()
    /// v4.0："expense"（默认）或 "income"
    var kind: String = "expense"
}

enum WatchStore {
    private static let snapshotKey = "ledger.watch.snapshot"
    private static let pendingKey = "ledger.watch.pendingExpenses"
    private static let appGroupSuite = "group.com.xiaoman.ledger"

    static func loadSnapshot() -> WatchSnapshot? {
        let raw = UserDefaults(suiteName: appGroupSuite)?.data(forKey: snapshotKey)
            ?? UserDefaults.standard.data(forKey: snapshotKey)
        guard let raw else { return nil }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(WatchSnapshot.self, from: raw)
    }

    static func saveSnapshot(_ snapshot: WatchSnapshot) {
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        guard let raw = try? enc.encode(snapshot) else { return }
        UserDefaults.standard.set(raw, forKey: snapshotKey)
        // 表盘小组件扩展通过 App Group 读取快照；免费签名未开通 App Group 时自动回退到标准存储
        UserDefaults(suiteName: appGroupSuite)?.set(raw, forKey: snapshotKey)
    }

    static func loadPending() -> [WatchQuickExpense] {
        guard let raw = UserDefaults.standard.data(forKey: pendingKey) else { return [] }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        return (try? dec.decode([WatchQuickExpense].self, from: raw)) ?? []
    }

    static func savePending(_ items: [WatchQuickExpense]) {
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        if let raw = try? enc.encode(items) { UserDefaults.standard.set(raw, forKey: pendingKey) }
    }

    static func enqueue(_ expense: WatchQuickExpense) -> [WatchQuickExpense] {
        var items = loadPending()
        items.append(expense)
        savePending(items)
        return items
    }

    static func clearPending(ids: [String]) {
        savePending(loadPending().filter { !ids.contains($0.id) })
    }
}

// MARK: - iPhone 端也复用同一份协议 key（放入 App target 的 WatchSyncManager 使用）
// WatchConnectivity 需要双方 WCSessionDelegate；这里只在手表侧实现，iPhone 端见 Comments。

@MainActor
final class WatchModel: NSObject, ObservableObject, WCSessionDelegate {
    static let shared = WatchModel()

    @Published var snapshot: WatchSnapshot = WatchStore.loadSnapshot() ?? .placeholder
    @Published var pendingCount: Int = WatchStore.loadPending().count
    @Published var reachable = false

    private var session: WCSession? { WCSession.isSupported() ? WCSession.default : nil }

    func activate() {
        guard let session else { return }
        session.delegate = self
        session.activate()
    }

    /// 手表端快速记一笔：先存本地队列，iPhone 可达时立刻发，否则用 transferUserInfo 离线排队
    func quickAdd(amount: Double, categoryId: String, note: String, kind: String = "expense") {
        let key = Self.dayFormatter.string(from: Date())
        let expense = WatchQuickExpense(amount: amount, categoryId: categoryId, note: note, dateKey: key, kind: kind)
        _ = WatchStore.enqueue(expense)
        pendingCount = WatchStore.loadPending().count
        guard let session, session.activationState == .activated else { return }
        let payload: [String: Any] = ["type": "quickExpense", "id": expense.id, "amount": expense.amount,
                                       "categoryId": expense.categoryId, "note": expense.note,
                                       "date": expense.dateKey, "kind": expense.kind]
        if session.isReachable {
            session.sendMessage(payload, replyHandler: nil, errorHandler: nil)
        } else {
            session.transferUserInfo(payload)
        }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {}

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let raw = applicationContext["snapshot"] as? Data else { return }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        guard let snap = try? dec.decode(WatchSnapshot.self, from: raw) else { return }
        Task { @MainActor in
            WatchStore.saveSnapshot(snap)
            self.snapshot = snap
            self.reachable = session.isReachable
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard let raw = message["snapshot"] as? Data else { return }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        guard let snap = try? dec.decode(WatchSnapshot.self, from: raw) else { return }
        Task { @MainActor in
            WatchStore.saveSnapshot(snap)
            self.snapshot = snap
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard let acked = userInfo["ackedExpenseIds"] as? [String] else { return }
        Task { @MainActor in
            WatchStore.clearPending(ids: acked)
            self.pendingCount = WatchStore.loadPending().count
        }
    }

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
}
