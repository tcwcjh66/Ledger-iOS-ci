import Foundation

// MARK: - 自动本地备份：每天首次改动时写一份快照，滚动保留最近 7 天

enum AutoBackup {
    static let keepDays = 7
    static let filePrefix = "Ledger-auto-"

    static func fileName(now: Date = Date()) -> String { "\(filePrefix)\(DateKey.key(from: now)).json" }

    static func isBackupFile(_ url: URL) -> Bool {
        url.lastPathComponent.hasPrefix(filePrefix) && url.pathExtension == "json"
    }

    /// 写入当天快照（同一天覆盖）并清理超过保留天数的旧快照；返回写入的文件 URL
    @discardableResult
    static func write(_ data: LedgerData, to dir: URL, now: Date = Date()) -> URL? {
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let url = dir.appendingPathComponent(fileName(now: now))
            let raw = try BackupCodec.encodeJSON(data, pretty: false)
            try raw.write(to: url, options: .atomic)
            prune(in: dir)
            return url
        } catch { return nil }
    }

    static func list(in dir: URL) -> [URL] {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return [] }
        return files.filter(isBackupFile).sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    /// 只保留最近 keep 个文件（按文件名里的日期倒序）
    static func prune(in dir: URL, keep: Int = keepDays) {
        let files = list(in: dir)
        guard files.count > keep else { return }
        for old in files.dropFirst(keep) { try? FileManager.default.removeItem(at: old) }
    }
}
