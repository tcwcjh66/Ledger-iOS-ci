import Foundation

@MainActor
final class TravelModeManager: ObservableObject {
    static let shared = TravelModeManager()

    @Published var activeTrip: TravelTrip?
    @Published var history: [TravelTrip] = []

    private let defaults = UserDefaults.standard

    init() {
        if let raw = defaults.data(forKey: TravelModeStoreKeys.active),
           let trip = try? JSONDecoder().decode(TravelTrip.self, from: raw) {
            activeTrip = trip
        }
        if let raw = defaults.data(forKey: TravelModeStoreKeys.history),
           let list = try? JSONDecoder().decode([TravelTrip].self, from: raw) {
            history = list
        }
    }

    var isTraveling: Bool { activeTrip != nil }

    @discardableResult
    func start(destination: String, currencyCode: String, budgetCNY: Double, startDate: Date, endDate: Date?, note: String = "") -> String? {
        let name = destination.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return "先填写目的地" }
        guard budgetCNY > 0, budgetCNY.isFinite else { return "预算要大于 0" }
        if let end = endDate, DateKey.key(from: end) < DateKey.key(from: startDate) {
            return "返程日期不能早于出发日期"
        }
        if let old = activeTrip { archive(old, endedAt: Date()) }
        let trip = TravelTrip(
            destination: name, currencyCode: currencyCode, budgetCNY: Money.round2(budgetCNY),
            startDate: startDate, endDate: endDate, note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            isActive: true
        )
        activeTrip = trip
        persistActive()
        return nil
    }

    func endTrip(now: Date = Date()) {
        guard let trip = activeTrip else { return }
        archive(trip, endedAt: now)
        activeTrip = nil
        persistActive()
    }

    private func archive(_ trip: TravelTrip, endedAt: Date) {
        var done = trip
        done.isActive = false
        done.endedAt = endedAt
        history.removeAll { $0.id == done.id }
        history.insert(done, at: 0)
        if history.count > 12 { history = Array(history.prefix(12)) }
        if let raw = try? JSONEncoder().encode(history) { defaults.set(raw, forKey: TravelModeStoreKeys.history) }
    }

    func deleteHistory(_ id: UUID) {
        history.removeAll { $0.id == id }
        if let raw = try? JSONEncoder().encode(history) { defaults.set(raw, forKey: TravelModeStoreKeys.history) }
    }

    private func persistActive() {
        if let trip = activeTrip, let raw = try? JSONEncoder().encode(trip) {
            defaults.set(raw, forKey: TravelModeStoreKeys.active)
        } else {
            defaults.removeObject(forKey: TravelModeStoreKeys.active)
        }
    }
}