import Foundation
import UIKit

// MARK: - v7.0 报销与票据档案 2.0

enum ReimburseStatusV7: String, Codable, Equatable, Sendable {
    case draft, submitted, approved, reimbursed

    var title: String {
        switch self {
        case .draft: return "待提交"
        case .submitted: return "审核中"
        case .approved: return "待打款"
        case .reimbursed: return "已到账"
        }
    }

    var emoji: String {
        switch self {
        case .draft: return "📝"
        case .submitted: return "📤"
        case .approved: return "✅"
        case .reimbursed: return "💰"
        }
    }

    var next: ReimburseStatusV7 {
        switch self {
        case .draft: return .submitted
        case .submitted: return .approved
        case .approved: return .reimbursed
        case .reimbursed: return .reimbursed
        }
    }
}

struct InvoiceArchiveV7: Identifiable, Codable, Equatable, Sendable {
    var id: String
    var title: String
    var merchant: String
    var merchantTaxId: String
    var invoiceNumber: String
    var dateKey: String
    var expenseCategoryId: String
    var amount: Double
    var tax: Double
    var taxRate: Double
    var fileName: String?
    var status: ReimburseStatusV7
    var batchId: String?
    var expectedReimburseAt: Date?
    var paidAt: Date?
    var createdAt: Date
    var note: String
}

struct ReimburseBatchV7: Identifiable, Codable, Equatable, Sendable {
    var id: String
    var title: String
    var owner: String
    var project: String
    var invoiceIds: [String]
    var amount: Double
    var status: ReimburseStatusV7
    var createdAt: Date
    var submittedAt: Date?
    var approvedAt: Date?
    var paidAt: Date?
    var note: String
}

struct InvoiceParseV7: Equatable, Sendable {
    var merchant: String
    var merchantTaxId: String
    var invoiceNumber: String
    var dateKey: String
    var amount: Double
    var tax: Double
    var taxRate: Double
    var categoryId: String
    var duplicateOf: String?
    var confidence: Int
    var isInvoice: Bool
    var summary: String
    var warnings: [String]
}

struct ReimburseSummaryV7: Equatable, Sendable {
    var totalCount: Int
    var totalAmount: Double
    var pendingCount: Int
    var pendingAmount: Double
    var reimbursedAmount: Double
    var duplicateCount: Int
    var summaryText: String
}

struct ReimburseReportV7: Equatable, Sendable {
    var id: String
    var title: String
    var owner: String
    var project: String
    var dateText: String
    var amount: Double
    var lines: [String]
}

struct InvoiceStoredStateV7: Codable, Equatable, Sendable {
    var invoices: [InvoiceArchiveV7] = []
    var batches: [ReimburseBatchV7] = []
}

enum InvoiceV7 {
    static let stateKey = "xm.invoice.archive.v7"
    private static let taxIdRegex = try! NSRegularExpression(pattern: "(?:纳税人识别号|税号|统一社会信用代码)\\s*[:：]?\\s*([0-9A-Z]{15,20})")
    private static let invoiceNoRegex = try! NSRegularExpression(pattern: "(?:发票号码|发票号|号码)\\s*[:：]?\\s*([0-9A-Za-z]{6,24})")

    static func extractTaxId(_ text: String) -> String {
        let ns = text.uppercased() as NSString
        let range = NSRange(location: 0, length: ns.length)
        if let m = taxIdRegex.firstMatch(in: ns as String, range: range), m.numberOfRanges > 1 {
            return ns.substring(with: m.range(at: 1))
        }
        return ""
    }

    static func extractInvoiceNumber(_ text: String) -> String {
        let ns = text as NSString
        let range = NSRange(location: 0, length: ns.length)
        if let m = invoiceNoRegex.firstMatch(in: text, range: range), m.numberOfRanges > 1 {
            return ns.substring(with: m.range(at: 1))
        }
        return ""
    }

    static func duplicateMatch(invoiceNumber: String, taxId: String, amount: Double, existing: [InvoiceArchiveV7]) -> InvoiceArchiveV7? {
        if !invoiceNumber.isEmpty, let same = existing.first(where: { $0.invoiceNumber == invoiceNumber }) {
            return same
        }
        guard !taxId.isEmpty else { return nil }
        return existing.first { inv in
            inv.merchantTaxId == taxId && abs(inv.amount - amount) <= 0.01
        }
    }

    static func parse(text: String, data: LedgerData, existing: [InvoiceArchiveV7] = [], now: Date = Date()) -> InvoiceParseV7 {
        let parsed = SmartReceiptV6.parse(text: text, categories: data.categories, defaultDate: now)
        let taxId = extractTaxId(text)
        let invoiceNumber = parsed.invoiceNumber ?? extractInvoiceNumber(text)
        let amount = Money.round2(parsed.netTotal > 0 ? parsed.netTotal : parsed.total)
        let tax = Money.round2(parsed.tax ?? 0)
        let rate = (tax > 0 && amount > tax) ? tax / (amount - tax) : 0
        let cleanTax = String(format: "%.2f", rate * 100) + "%"
        let categoryId = parsed.suggestedCategoryId ?? QuickParser.guessCategoryId(text, type: .expense, categories: data.categories)
        var dupOf: String?
        if !invoiceNumber.isEmpty {
            dupOf = existing.first(where: { $0.invoiceNumber == invoiceNumber })?.id
        } else if !taxId.isEmpty {
            dupOf = existing.first(where: { $0.merchantTaxId == taxId && $0.dateKey == parsed.dateKey && abs($0.amount - amount) <= 0.01 })?.id
        }
        let confidence = max(0, min(100, Int((parsed.confidence * 100).rounded())))
        let summary = amount > 0
            ? "\(parsed.merchant.isEmpty ? "未识别商户" : parsed.merchant) · \(Money.symbol(amount)) · 税 \(Money.symbol(tax))（\(cleanTax)）"
            : "没有识别到金额，请检查票据文字是否完整"
        var warnings = parsed.warnings
        if dupOf != nil { warnings.append("检测到重复票据，已自动拦截重复报销") }
        if taxId.isEmpty { warnings.append("未识别到纳税人识别号，可手动补充") }
        return InvoiceParseV7(merchant: parsed.merchant, merchantTaxId: taxId, invoiceNumber: invoiceNumber,
                              dateKey: parsed.dateKey, amount: amount, tax: tax, taxRate: rate,
                              categoryId: categoryId, duplicateOf: dupOf, confidence: confidence,
                              isInvoice: parsed.isInvoice || !invoiceNumber.isEmpty || !taxId.isEmpty,
                              summary: summary, warnings: warnings)
    }

    static func makeArchive(from parse: InvoiceParseV7, fileName: String? = nil, now: Date = Date()) -> InvoiceArchiveV7? {
        guard parse.amount > 0, parse.duplicateOf == nil else { return nil }
        let title = parse.merchant.isEmpty ? (parse.isInvoice ? "电子发票" : "小票") : parse.merchant
        return InvoiceArchiveV7(id: "inv-\(Int(now.timeIntervalSince1970))-\(Int.random(in: 1000...9999))",
                                title: title, merchant: parse.merchant, merchantTaxId: parse.merchantTaxId,
                                invoiceNumber: parse.invoiceNumber, dateKey: parse.dateKey,
                                expenseCategoryId: parse.categoryId, amount: parse.amount, tax: parse.tax,
                                taxRate: parse.taxRate, fileName: fileName, status: .draft, batchId: nil,
                                expectedReimburseAt: nil, paidAt: nil, createdAt: now, note: parse.isInvoice ? "电子发票" : "小票")
    }

    static func archiveDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("InvoiceArchiveV7", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @discardableResult
    static func saveImage(_ data: Data, fileName: String? = nil, directory: URL? = nil) -> String? {
        let dir = directory ?? archiveDirectory()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let name = fileName ?? "inv-\(Int(Date().timeIntervalSince1970))-\(Int.random(in: 1000...9999)).jpg"
        let url = dir.appendingPathComponent(name)
        let payload = UIImage(data: data)?.jpegData(compressionQuality: 0.72) ?? data
        do {
            try payload.write(to: url, options: .atomic)
            return name
        } catch {
            return nil
        }
    }

    static func imageURL(fileName: String, directory: URL? = nil) -> URL {
        (directory ?? archiveDirectory()).appendingPathComponent(fileName)
    }

    static func loadState(defaults: UserDefaults = .standard) -> InvoiceStoredStateV7 {
        guard let data = defaults.data(forKey: stateKey),
              let state = try? JSONDecoder().decode(InvoiceStoredStateV7.self, from: data) else {
            return InvoiceStoredStateV7()
        }
        return state
    }

    static func saveState(_ state: InvoiceStoredStateV7, defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(state) {
            defaults.set(data, forKey: stateKey)
        }
    }

    static func summary(invoices: [InvoiceArchiveV7], batches: [ReimburseBatchV7]) -> ReimburseSummaryV7 {
        let total = Money.round2(invoices.reduce(0) { $0 + $1.amount })
        let pending = invoices.filter { $0.status != .reimbursed }
        let pendingAmount = Money.round2(pending.reduce(0) { $0 + $1.amount })
        let reimbursed = Money.round2(invoices.filter { $0.status == .reimbursed }.reduce(0) { $0 + $1.amount })
        var seen = Set<String>()
        let dup = invoices.filter { inv in
            let key = inv.invoiceNumber.isEmpty ? "\(inv.merchantTaxId)|\(inv.dateKey)|\(Int(inv.amount * 100))" : inv.invoiceNumber
            if seen.contains(key) { return true }
            seen.insert(key)
            return false
        }.count
        let text = invoices.isEmpty
            ? "还没有归档票据，扫一张发票或小票开始吧"
            : "共 \(invoices.count) 张票据 \(Money.symbol(total))，待报销 \(pending.count) 张 \(Money.symbol(pendingAmount))，已到账 \(Money.symbol(reimbursed))"
        return ReimburseSummaryV7(totalCount: invoices.count, totalAmount: total, pendingCount: pending.count,
                                  pendingAmount: pendingAmount, reimbursedAmount: reimbursed, duplicateCount: dup, summaryText: text)
    }

    static func advance(status: ReimburseStatusV7, now: Date = Date()) -> (status: ReimburseStatusV7, submittedAt: Date?, approvedAt: Date?, paidAt: Date?) {
        let next = status.next
        switch next {
        case .submitted: return (next, now, nil, nil)
        case .approved: return (next, now, now, nil)
        case .reimbursed: return (next, now, now, now)
        case .draft: return (next, nil, nil, nil)
        }
    }

    static func makeBatch(title: String, owner: String, project: String, invoices: [InvoiceArchiveV7], note: String = "", now: Date = Date()) -> ReimburseBatchV7? {
        let picked = invoices.filter { $0.status == .draft && $0.batchId == nil }
        guard !picked.isEmpty else { return nil }
        let total = Money.round2(picked.reduce(0) { $0 + $1.amount })
        return ReimburseBatchV7(id: "rb-\(Int(now.timeIntervalSince1970))-\(Int.random(in: 1000...9999))",
                                title: title.isEmpty ? "报销单 \(DateKey.todayKey(now: now))" : title,
                                owner: owner.isEmpty ? "我" : owner, project: project, invoiceIds: picked.map { $0.id },
                                amount: total, status: .draft, createdAt: now, submittedAt: nil, approvedAt: nil,
                                paidAt: nil, note: note)
    }

    static func report(for batch: ReimburseBatchV7, invoices: [InvoiceArchiveV7], dateText: String? = nil) -> ReimburseReportV7 {
        let date = dateText ?? DateKey.dayLabel(DateKey.todayKey())
        var lines: [String] = ["报销人：\(batch.owner)", "项目：\(batch.project)", "票据数量：\(batch.invoiceIds.count) 张", "金额合计：\(Money.symbol(batch.amount))", "状态：\(batch.status.emoji) \(batch.status.title)"]
        for (idx, inv) in invoices.enumerated() {
            let taxPart = inv.merchantTaxId.isEmpty ? "" : " · 税号 \(inv.merchantTaxId)"
            lines.append("\(idx + 1). \(inv.dateKey) \(inv.title) \(Money.symbol(inv.amount))\(inv.invoiceNumber.isEmpty ? "" : " · 票号 \(inv.invoiceNumber)")\(taxPart)")
        }
        return ReimburseReportV7(id: batch.id, title: batch.title, owner: batch.owner, project: batch.project,
                                 dateText: date, amount: batch.amount, lines: lines)
    }

    static func renderPDF(_ report: ReimburseReportV7) -> Data {
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let renderer = UIGraphicsPDFRenderer(bounds: page)
        return renderer.pdfData { ctx in
            ctx.beginPage()
            let titleAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 24), .foregroundColor: UIColor(red: 0.10, green: 0.20, blue: 0.36, alpha: 1)]
            let bodyAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 13), .foregroundColor: UIColor(red: 0.16, green: 0.19, blue: 0.25, alpha: 1)]
            (report.title as NSString).draw(at: CGPoint(x: 48, y: 54), withAttributes: titleAttrs)
            ("报销单 · \(report.dateText)" as NSString).draw(at: CGPoint(x: 48, y: 90), withAttributes: [.font: UIFont.systemFont(ofSize: 12), .foregroundColor: UIColor.gray])
            var y: CGFloat = 132
            for line in report.lines {
                let box = CGRect(x: 48, y: y, width: page.width - 96, height: 42)
                (line as NSString).draw(in: box, withAttributes: bodyAttrs)
                y += line.count > 38 ? 48 : 30
                if y > page.height - 90 {
                    ctx.beginPage()
                    y = 68
                }
            }
            ("由 Ledger 本地生成 · 数据未上传" as NSString).draw(at: CGPoint(x: 48, y: page.height - 48), withAttributes: [.font: UIFont.systemFont(ofSize: 10), .foregroundColor: UIColor.lightGray])
        }
    }
}