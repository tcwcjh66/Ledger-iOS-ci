import Foundation

// MARK: - v8.0 工程 4：同步 4.0
// 操作日志增量同步 + 向量时钟 + 删除墓碑 + LWW 冲突自动合并 + 可调度静默同步。
// 兼容现有 SyncBundle/schema 3 账本，不改 LedgerData 编码结构。

struct VectorClockV8: Codable, Hashable, Sendable {
    var counters: [String: Int] = [:]

    mutating func increment(_ deviceId: String) -> Int {
        let next = (counters[deviceId] ?? 0) + 1
        counters[deviceId] = next
        return next
    }

    func dominates(_ other: VectorClockV8) -> Bool {
        var strictlyGreater = false
        for (device, value) in other.counters {
            let mine = counters[device] ?? 0
            if mine < value { return false }
            if mine > value { strictlyGreater = true }
        }
        for (device, value) in counters where value > 0 && (other.counters[device] ?? 0) == 0 {
            strictlyGreater = true
            _ = device
        }
        return strictlyGreater
    }

    func concurrent(with other: VectorClockV8) -> Bool {
        !dominates(other) && !other.dominates(self) && self != other
    }

    static func merge(_ lhs: VectorClockV8, _ rhs: VectorClockV8) -> VectorClockV8 {
        var result = lhs
        for (device, value) in rhs.counters {
            result.counters[device] = max(result.counters[device] ?? 0, value)
        }
        return result
    }
}

enum SyncEntityV8: String, Codable, CaseIterable, Sendable {
    case transaction, account, category, goal, recurring, settings
}

enum SyncOpKindV8: String, Codable, Sendable {
    case upsert, delete
}

struct SyncOperationV8: Codable, Hashable, Identifiable, Sendable {
    var entity: SyncEntityV8
    var entityId: String
    var kind: SyncOpKindV8
    var updatedAt: Date
    var deviceId: String
    var lamport: Int
    var vector: VectorClockV8
    var payload: String

    var id: String { "\(entity.rawValue)|\(entityId)|\(kind.rawValue)|\(deviceId)|\(lamport)" }
    var storageKey: String { "\(entity.rawValue)|\(entityId)" }
}

struct SyncDeltaEnvelopeV8: Codable, Hashable, Sendable {
    var schemaVersion: Int = 4
    var deviceId: String
    var sentAt: Date
    var operations: [SyncOperationV8]
}

struct SyncStateV4: Codable, Sendable, Equatable {
    var deviceId: String
    var clock: VectorClockV8 = VectorClockV8()
    var tombstones: [String: Date] = [:]
    var lastSnapshot: Data? = nil
    var lastSyncAt: Date? = nil
    var lastRemoteDevice: String? = nil
}

struct SyncApplyReportV4: Sendable, Equatable {
    var applied: Int
    var conflicts: Int
    var duplicates: Int
    var tombstonesApplied: Int
    var conflictNotes: [String]
    var summary: String {
        "应用 \(applied) 条 · 自动合并冲突 \(conflicts) 条 · 重复跳过 \(duplicates) 条 · 墓碑 \(tombstonesApplied) 条"
    }
}

enum SyncEntitySnapshotV4 {
    static func encode<T: Encodable>(_ value: T) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(value), let string = String(data: data, encoding: .utf8) else { return "" }
        return string
    }

    static func decode<T: Decodable>(_ type: T.Type, from string: String) -> T? {
        guard let data = string.data(using: .utf8) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(type, from: data)
    }

    static func snapshot(data: LedgerData) -> [String: String] {
        var map: [String: String] = [:]
        for tx in data.transactions { map["\(SyncEntityV8.transaction.rawValue)|\(tx.id)"] = encode(tx) }
        for account in data.accounts { map["\(SyncEntityV8.account.rawValue)|\(account.id)"] = encode(account) }
        for category in data.categories { map["\(SyncEntityV8.category.rawValue)|\(category.id)"] = encode(category) }
        for goal in data.goals { map["\(SyncEntityV8.goal.rawValue)|\(goal.id)"] = encode(goal) }
        for rule in data.recurring { map["\(SyncEntityV8.recurring.rawValue)|\(rule.id)"] = encode(rule) }
        map["\(SyncEntityV8.settings.rawValue)|settings"] = encode(data.settings)
        return map
    }

    static func localTimestamp(key: String, in snapshot: [String: String]) -> Date {
        guard let payload = snapshot[key], let pipe = key.firstIndex(of: "|"),
              let entity = SyncEntityV8(rawValue: String(key[..<pipe])) else { return Date(timeIntervalSince1970: 0) }
        switch entity {
        case .transaction:
            return decode(Tx.self, from: payload)?.createdAt ?? Date(timeIntervalSince1970: 0)
        case .goal:
            return decode(Goal.self, from: payload)?.createdAt ?? Date(timeIntervalSince1970: 0)
        case .recurring:
            return decode(RecurringRule.self, from: payload)?.createdAt ?? Date(timeIntervalSince1970: 0)
        case .account, .category, .settings:
            return Date(timeIntervalSince1970: 0)
        }
    }

    static func apply(payload: String, entity: SyncEntityV8, entityId: String, to data: inout LedgerData) -> Bool {
        switch entity {
        case .transaction:
            guard let value = decode(Tx.self, from: payload) else { return false }
            if let idx = data.transactions.firstIndex(where: { $0.id == entityId }) { data.transactions[idx] = value }
            else { data.transactions.append(value) }
        case .account:
            guard let value = decode(LedgerAccount.self, from: payload) else { return false }
            if let idx = data.accounts.firstIndex(where: { $0.id == entityId }) { data.accounts[idx] = value }
            else { data.accounts.append(value) }
        case .category:
            guard let value = decode(LedgerCategory.self, from: payload) else { return false }
            if let idx = data.categories.firstIndex(where: { $0.id == entityId }) { data.categories[idx] = value }
            else { data.categories.append(value) }
        case .goal:
            guard let value = decode(Goal.self, from: payload) else { return false }
            if let idx = data.goals.firstIndex(where: { $0.id == entityId }) { data.goals[idx] = value }
            else { data.goals.append(value) }
        case .recurring:
            guard let value = decode(RecurringRule.self, from: payload) else { return false }
            if let idx = data.recurring.firstIndex(where: { $0.id == entityId }) { data.recurring[idx] = value }
            else { data.recurring.append(value) }
        case .settings:
            guard let value = decode(LedgerSettings.self, from: payload) else { return false }
            data.settings = value
        }
        return true
    }

    static func remove(entity: SyncEntityV8, entityId: String, from data: inout LedgerData) -> Bool {
        switch entity {
        case .transaction:
            guard let idx = data.transactions.firstIndex(where: { $0.id == entityId }) else { return false }
            data.transactions.remove(at: idx)
        case .account:
            guard let idx = data.accounts.firstIndex(where: { $0.id == entityId }) else { return false }
            data.accounts.remove(at: idx)
        case .category:
            guard let idx = data.categories.firstIndex(where: { $0.id == entityId }) else { return false }
            data.categories.remove(at: idx)
        case .goal:
            guard let idx = data.goals.firstIndex(where: { $0.id == entityId }) else { return false }
            data.goals.remove(at: idx)
        case .recurring:
            guard let idx = data.recurring.firstIndex(where: { $0.id == entityId }) else { return false }
            data.recurring.remove(at: idx)
        case .settings:
            return false
        }
        return true
    }
}

enum DeltaSyncV8 {
    static func exportDelta(data: LedgerData, state: SyncStateV4, now: Date = Date()) -> (envelope: SyncDeltaEnvelopeV8, state: SyncStateV4) {
        var next = state
        let oldMap: [String: String] = {
            guard let raw = state.lastSnapshot,
                  let map = try? JSONDecoder().decode([String: String].self, from: raw) else { return [:] }
            return map
        }()
        let newMap = SyncEntitySnapshotV4.snapshot(data: data)
        var operations: [SyncOperationV8] = []
        var handledKeys = Set<String>()

        // 1) 墓碑优先：本地删除事件
        for (key, deletedAt) in state.tombstones.sorted(by: { $0.key < $1.key }) {
            let parts = key.split(separator: "|", maxSplits: 1).map(String.init)
            guard parts.count == 2, let entity = SyncEntityV8(rawValue: parts[0]) else { continue }
            let lamport = next.clock.increment(next.deviceId)
            operations.append(SyncOperationV8(
                entity: entity, entityId: parts[1], kind: .delete, updatedAt: deletedAt,
                deviceId: next.deviceId, lamport: lamport, vector: next.clock, payload: ""
            ))
            handledKeys.insert(key)
        }

        // 2) 快照差异：新增 / 修改 / 删除
        for key in newMap.keys.sorted() where oldMap[key] != newMap[key] {
            guard !handledKeys.contains(key) else { continue }
            guard let entity = entity(from: key) else { continue }
            let entityId = id(from: key)
            let lamport = next.clock.increment(next.deviceId)
            operations.append(SyncOperationV8(
                entity: entity, entityId: entityId, kind: .upsert, updatedAt: now,
                deviceId: next.deviceId, lamport: lamport, vector: next.clock, payload: newMap[key] ?? ""
            ))
        }
        for key in oldMap.keys.sorted() where newMap[key] == nil && !handledKeys.contains(key) {
            guard let entity = entity(from: key) else { continue }
            let entityId = id(from: key)
            if entity == .settings { continue }
            let lamport = next.clock.increment(next.deviceId)
            operations.append(SyncOperationV8(
                entity: entity, entityId: entityId, kind: .delete, updatedAt: now,
                deviceId: next.deviceId, lamport: lamport, vector: next.clock, payload: ""
            ))
        }

        next.tombstones = [:]
        if let raw = try? JSONEncoder().encode(newMap) { next.lastSnapshot = raw }
        if operations.isEmpty { next.lastSyncAt = now }
        let envelope = SyncDeltaEnvelopeV8(deviceId: next.deviceId, sentAt: now, operations: operations)
        return (envelope, next)
    }

    static func apply(_ envelope: SyncDeltaEnvelopeV8, to data: LedgerData, state: SyncStateV4,
                      localDeviceId: String? = nil, now: Date = Date()) -> (data: LedgerData, report: SyncApplyReportV4, state: SyncStateV4) {
        var result = data
        var next = state
        let localId = localDeviceId ?? state.deviceId
        next.deviceId = localId
        let before = SyncEntitySnapshotV4.snapshot(data: data)
        var current = before
        var applied = 0
        var conflicts = 0
        var duplicates = 0
        var tombstones = 0
        var notes: [String] = []

        for op in envelope.operations.sorted(by: { lhs, rhs in
            if lhs.lamport != rhs.lamport { return lhs.lamport < rhs.lamport }
            if lhs.deviceId != rhs.deviceId { return lhs.deviceId < rhs.deviceId }
            return lhs.entityId < rhs.entityId
        }) {
            next.clock = VectorClockV8.merge(next.clock, op.vector)
            next.clock.counters[op.deviceId] = max(next.clock.counters[op.deviceId] ?? 0, op.lamport)
            next.clock.counters[localId] = max(next.clock.counters[localId] ?? 0, (next.clock.counters[localId] ?? 0))
            let key = op.storageKey

            if op.kind == .delete {
                if let tomb = next.tombstones[key], tomb >= op.updatedAt { duplicates += 1; continue }
                let removed = SyncEntitySnapshotV4.remove(entity: op.entity, entityId: op.entityId, from: &result)
                current[key] = nil
                next.tombstones[key] = op.updatedAt
                if removed { applied += 1; tombstones += 1 } else { tombstones += 1 }
                continue
            }

            if let tomb = next.tombstones[key], tomb > op.updatedAt {
                conflicts += 1
                notes.append("\(op.entity.rawValue):\(op.entityId) 本地删除晚于远端更新，保留删除")
                continue
            }
            if let existing = current[key] {
                if existing == op.payload { duplicates += 1; continue }
                let localStamp = SyncEntitySnapshotV4.localTimestamp(key: key, in: current)
                let remoteWins = op.updatedAt > localStamp || (op.updatedAt == localStamp && op.deviceId > localId)
                if !remoteWins {
                    conflicts += 1
                    notes.append("\(op.entity.rawValue):\(op.entityId) 保留本机较新版本")
                    continue
                }
            }
            if SyncEntitySnapshotV4.apply(payload: op.payload, entity: op.entity, entityId: op.entityId, to: &result) {
                current[key] = op.payload
                applied += 1
            }
        }
        if let raw = try? JSONEncoder().encode(current) { next.lastSnapshot = raw }
        next.lastSyncAt = now
        next.lastRemoteDevice = envelope.deviceId
        let report = SyncApplyReportV4(applied: applied, conflicts: conflicts, duplicates: duplicates,
                                       tombstonesApplied: tombstones, conflictNotes: notes)
        return (result, report, next)
    }

    static func entity(from key: String) -> SyncEntityV8? {
        guard let pipe = key.firstIndex(of: "|") else { return nil }
        return SyncEntityV8(rawValue: String(key[..<pipe]))
    }

    static func id(from key: String) -> String {
        guard let pipe = key.firstIndex(of: "|") else { return key }
        return String(key[key.index(after: pipe)...])
    }

    static func encodeEnvelope(_ envelope: SyncDeltaEnvelopeV8) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(envelope), let text = String(data: data, encoding: .utf8) else { return "" }
        return text
    }

    static func decodeEnvelope(_ text: String) -> SyncDeltaEnvelopeV8? {
        guard let data = text.trimmingCharacters(in: .whitespacesAndNewlines).data(using: .utf8) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(SyncDeltaEnvelopeV8.self, from: data)
    }
}

enum SyncStateStoreV4 {
    static let stateKey = "xm.v8.syncState"
    static let deviceKey = "xm.v8.deviceId"

    static func deviceId(defaults: UserDefaults = .standard) -> String {
        if let saved = defaults.string(forKey: deviceKey), !saved.isEmpty { return saved }
        let created = "iphone-\(UUID().uuidString.prefix(8))"
        defaults.set(String(created), forKey: deviceKey)
        return String(created)
    }

    static func load(defaults: UserDefaults = .standard) -> SyncStateV4 {
        let did = deviceId(defaults: defaults)
        if let raw = defaults.data(forKey: stateKey),
           var saved = try? JSONDecoder().decode(SyncStateV4.self, from: raw) {
            if saved.deviceId.isEmpty { saved.deviceId = did }
            return saved
        }
        return SyncStateV4(deviceId: did)
    }

    static func save(_ state: SyncStateV4, defaults: UserDefaults = .standard) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let raw = try? encoder.encode(state) { defaults.set(raw, forKey: stateKey) }
    }

    /// LedgerStore 删除流水时调用：记录删除墓碑，下一次增量导出自动带上 delete 操作。
    static func recordTombstone(entity: SyncEntityV8, entityId: String, at date: Date = Date(), defaults: UserDefaults = .standard) {
        var state = load(defaults: defaults)
        state.tombstones["\(entity.rawValue)|\(entityId)"] = date
        save(state, defaults: defaults)
    }

    static func clearTombstone(entity: SyncEntityV8, entityId: String, defaults: UserDefaults = .standard) {
        var state = load(defaults: defaults)
        state.tombstones.removeValue(forKey: "\(entity.rawValue)|\(entityId)")
        save(state, defaults: defaults)
    }
}

enum SyncSchedulerV4 {
    static let interval: TimeInterval = 15 * 60

    static func nextSyncDate(lastSync: Date?, now: Date, interval: TimeInterval = SyncSchedulerV4.interval) -> Date {
        guard let lastSync else { return now }
        return lastSync.addingTimeInterval(interval)
    }

    static func shouldRun(lastSync: Date?, now: Date, interval: TimeInterval = SyncSchedulerV4.interval) -> Bool {
        guard let lastSync else { return true }
        return now.timeIntervalSince(lastSync) >= interval
    }
}

enum SyncChannelV4: String, CaseIterable, Identifiable, Sendable {
    case webdav = "WebDAV 加密同步"
    case iCloudDrive = "iCloud Drive / 文件 App"
    case localDelta = "离线增量包（隔空 / 剪贴板）"
    var id: String { rawValue }

    var detail: String {
        switch self {
        case .webdav: return "复用既有 AES-256-GCM 双向同步通道，可上传合并后的完整账本"
        case .iCloudDrive: return "通过系统 iCloud 容器与文件 App 交接加密备份"
        case .localDelta: return "无网络时导出/粘贴 JSON 增量包，向量时钟自动合并"
        }
    }
}

struct SyncSchedulerBadgeV4: Sendable, Equatable {
    var title: String
    var detail: String
    var dueNow: Bool
}

extension SyncSchedulerV4 {
    static func badge(lastSync: Date?, now: Date = Date(), autoEnabled: Bool = true) -> SyncSchedulerBadgeV4 {
        guard autoEnabled else {
            return SyncSchedulerBadgeV4(title: "自动静默同步已关闭", detail: "可手动导出或应用增量包", dueNow: false)
        }
        guard let lastSync else {
            return SyncSchedulerBadgeV4(title: "等待首次同步", detail: "已就绪，回到前台时自动检查", dueNow: true)
        }
        let next = nextSyncDate(lastSync: lastSync, now: now)
        let due = shouldRun(lastSync: lastSync, now: now)
        let remaining = max(0, Int(next.timeIntervalSince(now) / 60))
        return SyncSchedulerBadgeV4(
            title: due ? "已到同步窗口" : "后台静默同步已排队",
            detail: due ? "下次回到 App 或系统唤醒时自动同步" : "约 \(remaining) 分钟后再次同步",
            dueNow: due
        )
    }
}