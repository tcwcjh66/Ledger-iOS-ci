import Foundation
import PDFKit

// MARK: - v3.4 银行 / 信用卡电子账单 PDF 解析（PDFKit 提取文字 → BankStatementParser）

enum PDFStatementService {
    static func extractText(from url: URL) -> String? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let doc = PDFDocument(url: url) else { return nil }
        var parts: [String] = []
        let count = min(doc.pageCount, 40)
        for i in 0..<count {
            if let s = doc.page(at: i)?.string, !s.isEmpty { parts.append(s) }
        }
        return parts.isEmpty ? nil : parts.joined(separator: "\n")
    }

    /// 解析失败（未识别到任何「日期 + 金额」行）返回空数组，由界面提示用户改用 CSV / 截图导入
    static func parse(url: URL) -> [ImportedTx] {
        guard let text = extractText(from: url), !text.isEmpty else { return [] }
        return BankStatementParser.parse(text: text)
    }

    static func parse(text: String) -> [ImportedTx] {
        BankStatementParser.parse(text: text)
    }
}