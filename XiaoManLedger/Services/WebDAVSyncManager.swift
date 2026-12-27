import Foundation
import UIKit

// MARK: - 加密 WebDAV 双向同步（零第三方库，AES-256-GCM + 同步信封合并）

struct WebDAVHistoryEntry: Codable, Identifiable, Equatable, Sendable {
    var id: UUID = UUID()
    var fileName: String
    var date: Date
    var txCount: Int
    var deviceName: String
    var note: String
}

enum WebDAVSyncMode: String, CaseIterable, Identifiable {
    case twoWay = "双向同步"
    case pullOnly = "仅拉取合并"
    case pushOnly = "仅上传本机"
    var id: String { rawValue }
}

@MainActor
final class WebDAVSyncManager: ObservableObject {
    static let shared = WebDAVSyncManager()

    @Published var config: WebDAVConfig {
        didSet { persistConfig() }
    }
    @Published var password: String {
        didSet { persistPassword() }
    }
    @Published var isSyncing = false
    @Published var statusText = "尚未同步"
    @Published var errorText: String?
    @Published var lastSyncAt: Date?
    @Published var history: [WebDAVHistoryEntry] = []

    private let defaults = UserDefaults.standard
    private let configKey = "xm.webdav.config"
    private let lastSyncKey = "xm.webdav.lastSync"
    private let historyIndexKey = "xm.webdav.historyIndex"
    private let keychainService = "com.xiaoman.ledger.webdav"
    private let keychainAccount = "app-password"
    private let transport: any WebDAVTransporting

    init(transport: any WebDAVTransporting = URLSessionWebDAVTransport()) {
        self.transport = transport
        if let raw = defaults.data(forKey: configKey),
           let saved = try? JSONDecoder().decode(WebDAVConfig.self, from: raw) {
            config = saved
        } else {
            config = WebDAVConfig()
        }
        password = KeychainBox.getString(service: keychainService, account: keychainAccount) ?? ""
        if let t = defaults.object(forKey: lastSyncKey) as? Date { lastSyncAt = t }
        if let raw = defaults.data(forKey: historyIndexKey),
           let saved = try? JSONDecoder().decode([WebDAVHistoryEntry].self, from: raw) {
            history = saved
        }
    }

    private func persistConfig() {
        if let raw = try? JSONEncoder().encode(config) { defaults.set(raw, forKey: configKey) }
    }

    private func persistPassword() {
        if password.isEmpty {
            KeychainBox.delete(service: keychainService, account: keychainAccount)
        } else {
            _ = KeychainBox.setString(password, service: keychainService, account: keychainAccount)
        }
    }

    var isReady: Bool { config.isConfigured && !password.isEmpty }

    // MARK: 测试连接
    func testConnection() async throws -> String {
        guard isReady, let url = WebDAVRequestFactory.url(config: config, remote: "") else { throw WebDAVError.invalidConfig }
        let req = WebDAVRequestFactory.request(method: .propfind, url: url, config: config, password: password, depth: "0")
        let resp = try await transport.send(req)
        switch resp.status {
        case 200...299, 301, 302, 404: return "连接成功，可以读取目录"
        default: throw WebDAVError.badStatus(resp.status, Self.snippet(resp.data))
        }
    }

    // MARK: 主同步入口
    func sync(store: LedgerStore, mode: WebDAVSyncMode = .twoWay) async {
        guard !isSyncing else { return }
        errorText = nil
        guard config.isConfigured, !password.isEmpty, let fileURL = WebDAVRequestFactory.fileURL(config: config) else {
            errorText = WebDAVError.invalidConfig.localizedDescription
            statusText = "请先填写 WebDAV 配置"
            return
        }
        isSyncing = true
        defer { isSyncing = false }

        do {
            switch mode {
            case .pushOnly:
                try await upload(store: store)
                finish("已上传本机账本（\(store.data.transactions.count) 笔）")
            case .pullOnly:
                if try await saveHistorySnapshot(store: store) {
                    statusText = "已保存同步前快照"
                }
                let report = try await pullAndMerge(store: store, fileURL: fileURL)
                finish(report ?? "远端还没有账本，本次未合并")
            case .twoWay:
                let report = try await pullAndMerge(store: store, fileURL: fileURL)
                try await upload(store: store)
                finish(report.map { "\($0) · 已上传合并结果（\(store.data.transactions.count) 笔）" }
                    ?? "远端为空 · 已上传本机账本（\(store.data.transactions.count) 笔）")
            }
        } catch {
            errorText = error.localizedDescription
            statusText = "同步失败"
            store.showToast("WebDAV 同步失败：\(error.localizedDescription)", style: .warning)
        }
    }

    private func finish(_ text: String) {
        statusText = text
        lastSyncAt = Date()
        defaults.set(lastSyncAt, forKey: lastSyncKey)
    }

    // MARK: 拉取 + 合并
    private func pullAndMerge(store: LedgerStore, fileURL: URL) async throws -> String? {
        let getReq = WebDAVRequestFactory.request(method: .get, url: fileURL, config: config, password: password)
        let resp = try await transport.send(getReq)
        if resp.status == 404 { return nil }
        guard resp.status == 200 || resp.status == 206 else {
            throw WebDAVError.badStatus(resp.status, Self.snippet(resp.data))
        }
        guard !resp.data.isEmpty else { throw WebDAVError.emptyPayload }
        // 先给本机存一份同步前快照，方便在历史里一键回滚
        _ = try? await saveHistorySnapshot(store: store)
        let plain: Data
        do {
            plain = try BackupCrypto.decrypt(resp.data, password: password)
        } catch {
            throw WebDAVError.decryption
        }
        let remote: SyncBundle
        do {
            remote = try SyncBundleCodec.decode(plain)
        } catch {
            throw WebDAVError.decryption
        }
        let result = store.mergeRemoteBundle(remote)
        return "远端「\(remote.deviceName)」：\(result.report.summary)"
    }

    // MARK: 上传
    private func upload(store: LedgerStore) async throws {
        guard let fileURL = WebDAVRequestFactory.fileURL(config: config) else { throw WebDAVError.invalidConfig }
        let device = UIDevice.current.name
        let bundle = store.makeSyncBundle(deviceName: device)
        let json = try SyncBundleCodec.encode(bundle)
        let sealed = try BackupCrypto.encrypt(json, password: password)

        // 逐级创建远端目录
        for collection in WebDAVRequestFactory.collectionURLs(config: config) {
            let mk = WebDAVRequestFactory.request(method: .mkcol, url: collection, config: config, password: password)
            let r = try await transport.send(mk)
            if ![200, 201, 204, 301, 302, 405, 409].contains(r.status) && !(200...299).contains(r.status) {
                throw WebDAVError.badStatus(r.status, Self.snippet(r.data))
            }
        }
        let put = WebDAVRequestFactory.request(
            method: .put, url: fileURL, config: config, password: password,
            body: sealed, contentType: "application/octet-stream"
        )
        let pr = try await transport.send(put)
        if !(200...299).contains(pr.status) {
            // 有些服务端要求父目录先建好，409 时重试一次 MKCOL 全部目录
            guard pr.status == 409 else {
                throw WebDAVError.badStatus(pr.status, Self.snippet(pr.data))
            }
            for collection in WebDAVRequestFactory.collectionURLs(config: config) {
                let mk = WebDAVRequestFactory.request(method: .mkcol, url: collection, config: config, password: password)
                _ = try? await transport.send(mk)
            }
            let retry = try await transport.send(put)
            guard (200...299).contains(retry.status) else {
                throw WebDAVError.badStatus(retry.status, Self.snippet(retry.data))
            }
        }
    }

    // MARK: 本地历史快照（最近 5 份，加密保存）
    private var historyDir: URL {
        let base = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Ledger/WebDAVHistory", isDirectory: true)
    }

    @discardableResult
    private func saveHistorySnapshot(store: LedgerStore) async throws -> Bool {
        guard let raw = store.exportJSON(), !raw.isEmpty, !password.isEmpty else { return false }
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: historyDir, withIntermediateDirectories: true)
            let sealed = try BackupCrypto.encrypt(raw, password: password)
            let name = "snap-\(Int(Date().timeIntervalSince1970 * 1000)).lgb"
            try sealed.write(to: historyDir.appendingPathComponent(name), options: .atomic)
            let entry = WebDAVHistoryEntry(
                fileName: name, date: Date(), txCount: store.data.transactions.count,
                deviceName: UIDevice.current.name, note: "同步前快照"
            )
            history.insert(entry, at: 0)
            pruneHistory()
            persistHistoryIndex()
            return true
        } catch {
            return false
        }
    }

    private func pruneHistory() {
        let fm = FileManager.default
        while history.count > 5 {
            let old = history.removeLast()
            try? fm.removeItem(at: historyDir.appendingPathComponent(old.fileName))
        }
        // 清理磁盘上不在索引里的孤儿快照
        if let files = try? fm.contentsOfDirectory(atPath: historyDir.path) {
            let keep = Set(history.map { $0.fileName })
            for f in files where f.hasSuffix(".lgb") && !keep.contains(f) {
                try? fm.removeItem(at: historyDir.appendingPathComponent(f))
            }
        }
    }

    private func persistHistoryIndex() {
        if let raw = try? JSONEncoder().encode(history) { defaults.set(raw, forKey: historyIndexKey) }
    }

    /// 用历史快照整体恢复账本（真回滚），返回 nil 成功 / 错误文案
    @discardableResult
    func restoreHistory(_ entry: WebDAVHistoryEntry, store: LedgerStore) -> String? {
        let url = historyDir.appendingPathComponent(entry.fileName)
        guard let sealed = try? Data(contentsOf: url) else { return "快照文件已不存在" }
        do {
            let plain = try BackupCrypto.decrypt(sealed, password: password)
            if let err = store.importJSON(plain) { return err }
            store.showToast("已恢复到 \(entry.date.formatted(date: .abbreviated, time: .shortened)) 的快照", style: .success)
            return nil
        } catch {
            return "快照解密失败，请确认当前 App 密码与当时一致"
        }
    }

    func clearHistory() {
        let fm = FileManager.default
        for e in history { try? fm.removeItem(at: historyDir.appendingPathComponent(e.fileName)) }
        history = []
        persistHistoryIndex()
    }

    private static func snippet(_ data: Data) -> String {
        let s = String(data: data, encoding: .utf8) ?? ""
        return s.replacingOccurrences(of: "\n", with: " ").prefix(80).trimmingCharacters(in: .whitespaces)
    }
}