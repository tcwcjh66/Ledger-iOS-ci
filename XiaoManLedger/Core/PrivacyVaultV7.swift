import Foundation
import UIKit
import CryptoKit

// MARK: - v7.0 隐私保险箱 2.0 + 无障碍

struct PrivacyVaultConfigV7: Codable, Equatable, Sendable {
    var enabled: Bool = false
    var decoyEnabled: Bool = false
    var decoyCodeHash: String = ""
    var hiddenBookId: String = ""
    var sensitiveCategoryIds: [String] = ["fun", "shopping"]
    var screenshotBlur: Bool = true
    var exportWatermark: Bool = true
    var watermarkText: String = "Ledger · 仅限本人使用"
    var maskInExport: Bool = true

    init() {}
}

struct PrivacyCheckV7: Identifiable, Equatable, Sendable {
    var id: String
    var title: String
    var detail: String
    var passed: Bool
    var emoji: String
}

struct PrivacyVaultAuditV7: Equatable, Sendable {
    var score: Int
    var grade: String
    var checks: [PrivacyCheckV7]
    var summary: String
}

enum PrivacyVaultV7 {
    static let configKey = "xm.privacy.vault.v7"

    static func load(defaults: UserDefaults = .standard) -> PrivacyVaultConfigV7 {
        guard let d = defaults.data(forKey: configKey),
              let c = try? JSONDecoder().decode(PrivacyVaultConfigV7.self, from: d) else { return PrivacyVaultConfigV7() }
        return c
    }

    static func save(_ config: PrivacyVaultConfigV7, defaults: UserDefaults = .standard) {
        if let d = try? JSONEncoder().encode(config) { defaults.set(d, forKey: configKey) }
    }

    static func hash(code: String) -> String {
        let digest = SHA256.hash(data: Data(code.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func setDecoyCode(_ code: String, config: inout PrivacyVaultConfigV7) {
        let clean = code.trimmingCharacters(in: .whitespacesAndNewlines)
        config.decoyCodeHash = clean.isEmpty ? "" : hash(code: clean)
        config.decoyEnabled = !config.decoyCodeHash.isEmpty
    }

    static func verifyDecoy(_ code: String, config: PrivacyVaultConfigV7) -> Bool {
        guard config.decoyEnabled, !config.decoyCodeHash.isEmpty else { return false }
        return hash(code: code.trimmingCharacters(in: .whitespacesAndNewlines)) == config.decoyCodeHash
    }

    static func isSensitive(categoryId: String, config: PrivacyVaultConfigV7) -> Bool {
        config.enabled && config.sensitiveCategoryIds.contains(categoryId)
    }

    static func maskedNote(_ note: String, sensitive: Bool) -> String {
        guard sensitive, !note.isEmpty else { return note }
        return "••• 敏感备注已隐藏"
    }

    static func redactedForExport(data: LedgerData, config: PrivacyVaultConfigV7) -> LedgerData {
        guard config.enabled, config.maskInExport else { return data }
        var copy = data
        copy.transactions = data.transactions.map { t in
            var tx = t
            if let cid = tx.categoryId, config.sensitiveCategoryIds.contains(cid) {
                tx.note = tx.note.isEmpty ? "" : "敏感记录"
            }
            return tx
        }
        return copy
    }

    static func visibleBooks(_ books: [LedgerBook], config: PrivacyVaultConfigV7) -> [LedgerBook] {
        guard config.enabled, !config.hiddenBookId.isEmpty else { return books }
        return books.filter { $0.id != config.hiddenBookId }
    }

    static func watermarkLine(nickname: String = "", now: Date = Date()) -> String {
        let name = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = name.isEmpty ? "" : "\(name) · "
        return "\(prefix)Ledger 私人账单 · \(DateKey.todayKey(now: now))"
    }

    static func audit(data: LedgerData, books: [LedgerBook], config: PrivacyVaultConfigV7) -> PrivacyVaultAuditV7 {
        let checks = [
            PrivacyCheckV7(id: "lock", title: "隐私保险箱", detail: config.enabled ? "已开启，导出与敏感备注自动脱敏" : "尚未开启隐私保险箱", passed: config.enabled, emoji: "🔐"),
            PrivacyCheckV7(id: "sensitive", title: "敏感分类", detail: config.sensitiveCategoryIds.isEmpty ? "还没有标记敏感分类" : "已保护 \(config.sensitiveCategoryIds.count) 个分类", passed: !config.sensitiveCategoryIds.isEmpty, emoji: "🏷️"),
            PrivacyCheckV7(id: "decoy", title: "诱饵密码 / 隐藏账本", detail: config.decoyEnabled ? "诱饵密码已设置（本地哈希保存）" : "建议设置诱饵密码并隐藏一个账本", passed: config.decoyEnabled || !config.hiddenBookId.isEmpty, emoji: "🎭"),
            PrivacyCheckV7(id: "export", title: "导出水印与脱敏", detail: config.exportWatermark && config.maskInExport ? "导出自动加水印并隐藏敏感备注" : "导出保护还不完整", passed: config.exportWatermark && config.maskInExport, emoji: "💧"),
            PrivacyCheckV7(id: "clean", title: "真实账本状态", detail: data.settings.isSample ? "当前还是示例账本，建议清空后记真实数据" : "示例已清空，账本为本机真实数据", passed: !data.settings.isSample, emoji: "🧼"),
            PrivacyCheckV7(id: "hidden", title: "隐藏账本隔离", detail: config.hiddenBookId.isEmpty ? "未设置隐藏账本" : "已从账本列表隐藏 1 个账本（共 \(books.count) 个）", passed: !config.hiddenBookId.isEmpty || books.count <= 1, emoji: "🫥")
        ]
        let passed = checks.filter { $0.passed }.count
        let score = Int(Double(passed) / Double(checks.count) * 100)
        let grade: String
        switch score {
        case 80...100: grade = "A"
        case 55..<80: grade = "B"
        default: grade = "C"
        }
        let missing = checks.filter { !$0.passed }.map { $0.title }
        let summary = missing.isEmpty
            ? "隐私保险箱配置完整，\(score) 分（\(grade)）。"
            : "隐私防护 \(score) 分（\(grade)）。还可以补强：\(missing.joined(separator: "、"))。"
        return PrivacyVaultAuditV7(score: score, grade: grade, checks: checks, summary: summary)
    }

    /// 给导出的图片叠加斜向水印，便于识别泄露来源
    static func addWatermark(to imageData: Data, text: String) -> Data? {
        guard let image = UIImage(data: imageData) else { return nil }
        let size = image.size
        let renderer = UIGraphicsImageRenderer(size: size)
        let output = renderer.image { ctx in
            image.draw(at: .zero)
            let cg = ctx.cgContext
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: max(14, min(size.width, size.height) * 0.045)),
                .foregroundColor: UIColor(red: 0.10, green: 0.30, blue: 0.55, alpha: 0.26)
            ]
            cg.saveGState()
            cg.translateBy(x: size.width / 2, y: size.height / 2)
            cg.rotate(by: -.pi / 5)
            let ns = text as NSString
            let textSize = ns.size(withAttributes: attrs)
            let stepY = textSize.height + 52
            for row in -4...4 {
                let point = CGPoint(x: -textSize.width / 2, y: CGFloat(row) * stepY)
                ns.draw(at: point, withAttributes: attrs)
            }
            cg.restoreGState()
        }
        return output.jpegData(compressionQuality: 0.86) ?? imageData
    }
}