import Foundation
import Combine
import CloudKit
import UIKit

// MARK: - v3.5 CloudKit 云同步 + 家庭共享账本
//
// 设计目标：
// 1. 私有数据库同步：拉取远端 → 与本机合并 → 再上传合并后的结果（不会用旧数据覆盖另一台设备的新流水）。
// 2. 家庭共享账本：6 位共享码作为 AES-256-GCM 口令，把 SyncBundle 加密后存到 CloudKit 公共库记录 `family-<码>`；
//    每个成员「拉取 → 合并 → 回传」，适合情侣 / 家庭异步共享；云端看不到明文。
// 3. 免费 Apple ID 侧载默认没有 iCloud capability：所有 CloudKit 调用失败都会被兜住并给出明确提示，
//    仍可继续使用「附近设备合并 / 加密传输 / 自动备份」，不会崩溃。
//
// 开启 CloudKit 的步骤见 Docs/iCloud同步.md（需要付费 Apple Developer 账号 + Xcode iCloud Capability）。

@MainActor
final class CloudSyncManager: ObservableObject {

    static let shared = CloudSyncManager()

    static let containerIdentifier = "iCloud.com.xiaoman.ledger"
    static let autoCloudKey = "xm.cloud.auto"
    static let autoFamilyKey = "xm.family.auto"
    static let familyCodeKey = "xm.family.code"

    private static let privateRecordName = "current"
    private static let privateRecordType = "LedgerSnapshot"
    private static let familyRecordType = "FamilySnapshot"

    @Published var statusText = "尚未同步"
    @Published var isSyncing = false
    @Published var lastSyncAt: Date?
    @Published var iCloudAvailable = false
    @Published var availabilityHint = "点一下「检查 iCloud 状态」"
    @Published var familyCode: String
    @Published var familyStatus = "还没有加入共享账本"

    private let container: CKContainer?
    private var autoTask: Task<Void, Never>?

    /// 免费 Apple ID 侧载的签名不含 iCloud 容器 entitlement；
    /// 直接创建 CKContainer 会触发 CloudKit 内部 SIGTRAP，必须在初始化前检查。
    private static var hasCloudKitEntitlement: Bool {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .isoLatin1) ?? String(data: data, encoding: .utf8),
              let start = text.range(of: "<?xml"),
              let end = text.range(of: "</plist>") else { return false }
        let xml = String(text[start.lowerBound..<end.upperBound])
        guard let xmlData = xml.data(using: .utf8),
              let obj = try? PropertyListSerialization.propertyList(from: xmlData, options: [], format: nil),
              let plist = obj as? [String: Any],
              let ents = plist["Entitlements"] as? [String: Any],
              let containers = ents["com.apple.developer.icloud-container-identifiers"] as? [String] else {
            return false
        }
        return containers.contains(containerIdentifier)
    }

    private init() {
        if CloudSyncManager.hasCloudKitEntitlement {
            self.container = CKContainer(identifier: CloudSyncManager.containerIdentifier)
        } else {
            self.container = nil
        }
        self.familyCode = UserDefaults.standard.string(forKey: CloudSyncManager.familyCodeKey) ?? ""
    }

    // MARK: - iCloud 可用性

    @discardableResult
    func refreshAvailability() async -> Bool {
        guard let container = container else {
            iCloudAvailable = false
            availabilityHint = "当前签名未启用 iCloud 能力（免费 Apple ID 侧载）。可继续用「附近设备合并 / 加密传输 / 自动备份」；开启 CloudKit 见 Docs/iCloud同步.md"
            return false
        }
        do {
            let status = try await container.accountStatus()
            switch status {
            case .available:
                iCloudAvailable = true
                availabilityHint = "iCloud 已登录 · 使用你的私有数据库"
                return true
            case .noAccount:
                iCloudAvailable = false
                availabilityHint = "系统还没有登录 iCloud：到「设置 → Apple 账户」登录后再试"
                return false
            case .restricted:
                iCloudAvailable = false
                availabilityHint = "iCloud 被系统限制（家长控制或设备管理），暂时不能云同步"
                return false
            default:
                iCloudAvailable = false
                availabilityHint = "iCloud 暂时不可用，请稍后再试"
                return false
            }
        } catch {
            iCloudAvailable = false
            availabilityHint = "当前签名未启用 iCloud 能力或容器不可用。免费 Apple ID 侧载可继续用「附近设备合并 / 加密传输 / 自动备份」；开启 CloudKit 见 Docs/iCloud同步.md"
            return false
        }
    }

    func checkAvailability() async {
        _ = await refreshAvailability()
    }

    // MARK: - 私有库双向同步

    /// 拉取远端 → 合并进本机 → 上传合并结果；任何一步失败都会返回可读原因
    @discardableResult
    func syncNow(store: LedgerStore) async -> String {
        guard !isSyncing else { return statusText }
        guard await refreshAvailability(), let container = container else {
            statusText = availabilityHint
            return statusText
        }
        let privateDB = container.privateCloudDatabase
        isSyncing = true
        defer { isSyncing = false }
        do {
            var mergeNote = ""
            if let remoteRaw = try await fetchPayload(from: privateDB, recordID: CKRecord.ID(recordName: Self.privateRecordName)) {
                let remote = try SyncBundleCodec.decode(remoteRaw)
                let result = store.mergeRemoteBundle(remote)
                if result.changed { mergeNote = " · 合并：\(result.report.summary)" }
            }
            let bundle = store.makeSyncBundle(deviceName: UIDevice.current.name)
            let payload = try SyncBundleCodec.encode(bundle)
            try await upsertPayload(payload, recordType: Self.privateRecordType,
                                    recordID: CKRecord.ID(recordName: Self.privateRecordName),
                                    database: privateDB)
            let now = Date()
            lastSyncAt = now
            statusText = "同步完成\(mergeNote) · \(timeLabel(now))"
            if UserDefaults.standard.bool(forKey: Self.autoFamilyKey),
               let code = FamilyLedgerCode.normalize(familyCode) {
                _ = await syncFamilyInternal(code: code, store: store, container: container)
            }
            return statusText
        } catch {
            statusText = "同步失败：\(friendly(error))"
            return statusText
        }
    }

    /// 只上传（首次迁移或重置远端时用）
    @discardableResult
    func pushNow(store: LedgerStore) async -> String {
        guard !isSyncing else { return statusText }
        guard await refreshAvailability(), let container = container else {
            statusText = availabilityHint
            return statusText
        }
        let privateDB = container.privateCloudDatabase
        isSyncing = true
        defer { isSyncing = false }
        do {
            let bundle = store.makeSyncBundle(deviceName: UIDevice.current.name)
            let payload = try SyncBundleCodec.encode(bundle)
            try await upsertPayload(payload, recordType: Self.privateRecordType,
                                    recordID: CKRecord.ID(recordName: Self.privateRecordName),
                                    database: privateDB)
            let now = Date()
            lastSyncAt = now
            statusText = "本机账本已上传到 iCloud · \(timeLabel(now))"
            return statusText
        } catch {
            statusText = "上传失败：\(friendly(error))"
            return statusText
        }
    }

    /// 自动同步：设置开关打开时，回前台 / 数据改动后 2.5 秒防抖同步
    func syncOnForeground(store: LedgerStore) async {
        guard UserDefaults.standard.bool(forKey: Self.autoCloudKey) else { return }
        _ = await syncNow(store: store)
    }

    func scheduleAutoSync(store: LedgerStore) {
        guard UserDefaults.standard.bool(forKey: Self.autoCloudKey) else { return }
        autoTask?.cancel()
        autoTask = Task { [weak self, weak store] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard !Task.isCancelled, let self, let store else { return }
            _ = await self.syncNow(store: store)
        }
    }

    // MARK: - 家庭共享账本（共享码）

    func generateFamilyCode() {
        familyCode = FamilyLedgerCode.generate()
        UserDefaults.standard.set(familyCode, forKey: Self.familyCodeKey)
        familyStatus = "新共享码已生成，点「同步共享账本」上传第一份加密账本"
    }

    func setFamilyCode(_ raw: String) {
        familyCode = raw.uppercased()
        UserDefaults.standard.set(familyCode, forKey: Self.familyCodeKey)
        if FamilyLedgerCode.normalize(raw) == nil {
            familyStatus = "共享码需要 6 位大写字母或数字（不含 0 O 1 I）"
        } else {
            familyStatus = "共享码已填好，点「同步共享账本」加入"
        }
    }

    func clearFamilyCode() {
        familyCode = ""
        UserDefaults.standard.removeObject(forKey: Self.familyCodeKey)
        familyStatus = "已退出共享账本，本机数据不受影响"
    }

    /// 拉取共享账本 → 合并 → 回传（首次加入时自动创建远端记录）
    @discardableResult
    func syncFamily(store: LedgerStore) async -> String {
        guard !isSyncing else { return familyStatus }
        guard let code = FamilyLedgerCode.normalize(familyCode) else {
            familyStatus = "共享码格式不对：需要 6 位大写字母/数字（不含 0 O 1 I）"
            return familyStatus
        }
        guard await refreshAvailability(), let container = container else {
            familyStatus = "云同步不可用：\(availabilityHint)"
            return familyStatus
        }
        isSyncing = true
        defer { isSyncing = false }
        familyCode = code
        UserDefaults.standard.set(code, forKey: Self.familyCodeKey)
        return await syncFamilyInternal(code: code, store: store, container: container)
    }

    private func syncFamilyInternal(code: String, store: LedgerStore, container: CKContainer) async -> String {
        let publicDB = container.publicCloudDatabase
        do {
            let recID = CKRecord.ID(recordName: FamilyLedgerCode.recordName(for: code))
            var mergeNote = ""
            if let raw = try await fetchPayload(from: publicDB, recordID: recID) {
                let remote = try FamilyLedgerCodec.decrypt(raw, code: code)
                let result = store.mergeRemoteBundle(remote)
                if result.changed { mergeNote = " · 合并：\(result.report.summary)" }
            }
            let bundle = store.makeSyncBundle(deviceName: UIDevice.current.name)
            let sealed = try FamilyLedgerCodec.encrypt(bundle, code: code)
            try await upsertPayload(sealed, recordType: Self.familyRecordType, recordID: recID, database: publicDB)
            familyStatus = "共享账本已同步（AES-256 加密）\(mergeNote) · \(timeLabel(Date()))"
            return familyStatus
        } catch {
            familyStatus = "共享账本同步失败：\(friendly(error))"
            return familyStatus
        }
    }

    // MARK: - CloudKit 读写

    private func fetchPayload(from database: CKDatabase, recordID: CKRecord.ID) async throws -> Data? {
        do {
            let record = try await database.record(for: recordID)
            guard let asset = record["payload"] as? CKAsset, let url = asset.fileURL else { return nil }
            return try Data(contentsOf: url)
        } catch {
            if let ck = error as? CKError, ck.code == .unknownItem { return nil }
            throw error
        }
    }

    private func upsertPayload(_ payload: Data, recordType: String, recordID: CKRecord.ID, database: CKDatabase) async throws {
        let record: CKRecord
        do {
            record = try await database.record(for: recordID)
        } catch {
            if let ck = error as? CKError, ck.code == .unknownItem {
                record = CKRecord(recordType: recordType, recordID: recordID)
            } else {
                throw error
            }
        }

        // CKAsset 需要磁盘文件；保存完成后立刻删除临时目录
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ledger-cloud-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let fileURL = dir.appendingPathComponent("snapshot.json")
        try payload.write(to: fileURL, options: .atomic)

        record["payload"] = CKAsset(fileURL: fileURL)
        record["updatedAt"] = Date()
        _ = try await database.save(record)
    }

    // MARK: - 错误文案

    private func friendly(_ error: Error) -> String {
        if let ck = error as? CKError {
            switch ck.code {
            case .networkUnavailable, .networkFailure:
                return "网络不可用，稍后再试"
            case .notAuthenticated:
                return "请先登录 iCloud"
            case .quotaExceeded:
                return "iCloud 空间不足"
            case .permissionFailure:
                return "CloudKit 公共数据库权限不足，请在 Cloud Console 允许读写"
            default:
                break
            }
        }
        if let localized = error as? LocalizedError, let desc = localized.errorDescription {
            return desc
        }
        return error.localizedDescription
    }

    private func timeLabel(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "HH:mm:ss"
        return f.string(from: date)
    }
}