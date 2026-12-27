import Foundation
import UIKit

// MARK: - v5.0 报表与导出中心：月度/年度 PDF、HTML、CSV、JSON 一键生成

enum ReportPackPeriodKind: String, CaseIterable, Identifiable, Sendable {
    case month
    case year
    var id: String { rawValue }
    var title: String { self == .month ? "月度报表" : "年度报表" }
}

struct ReportCategoryLine: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var name: String
    var icon: String
    var colorHex: String
    var amount: Double
    var share: Double
    var kind: String
}

struct ReportLineItem: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var date: String
    var type: String
    var category: String
    var amount: Double
    var account: String
    var note: String
}

struct ReportPackSummary: Codable, Equatable, Sendable {
    var title: String
    var periodLabel: String
    var generatedAt: String
    var income: Double
    var expense: Double
    var net: Double
    var txCount: Int
    var savingsRate: Double
    var topCategoryName: String
    var topMerchantName: String
    var maxExpense: Double
    var categories: [ReportCategoryLine]
    var topItems: [ReportLineItem]
    var allItems: [ReportLineItem]
}

enum ReportPackService {

    // MARK: 汇总

    static func summary(data: LedgerData, kind: ReportPackPeriodKind, ym: String, year: Int,
                        nickname: String = "", now: Date = Date()) -> ReportPackSummary {
        let prefix = kind == .month ? ym : "\(year)-"
        let periodTx = data.transactions.filter { $0.date.hasPrefix(prefix) }.sorted { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }
        let catMap = Dictionary(uniqueKeysWithValues: data.categories.map { ($0.id, $0) })
        let accMap = Dictionary(uniqueKeysWithValues: data.accounts.map { ($0.id, $0) })
        let expenseTx = periodTx.filter { $0.type == .expense && $0.goalId == nil }
        let incomeTx = periodTx.filter { $0.type == .income && $0.goalId == nil }
        let expense = Money.round2(expenseTx.reduce(0) { $0 + $1.amount })
        let income = Money.round2(incomeTx.reduce(0) { $0 + $1.amount })
        let net = Money.round2(income - expense)

        var totals: [String: Double] = [:]
        for tx in expenseTx { totals[tx.categoryId ?? "other", default: 0] += tx.amount }
        let categories: [ReportCategoryLine] = totals.map { id, amount in
            let c = catMap[id]
            return ReportCategoryLine(id: id, name: c?.name ?? "未分类", icon: c?.icon ?? "✨", colorHex: c?.colorHex ?? "#5E8BFF",
                                      amount: Money.round2(amount), share: expense > 0 ? amount / expense : 0, kind: "expense")
        }
        .sorted { $0.amount > $1.amount }

        var merchantTotals: [String: Double] = [:]
        for tx in expenseTx {
            let key = tx.note.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty else { continue }
            merchantTotals[String(key.prefix(10)), default: 0] += tx.amount
        }
        let topMerchant = merchantTotals.max { $0.value < $1.value }?.key ?? "暂无"

        func line(_ tx: Tx) -> ReportLineItem {
            let c = tx.categoryId.flatMap { catMap[$0] }
            let account = tx.type == .transfer
                ? "\(accMap[tx.accountId]?.name ?? "账户") → \(accMap[tx.toAccountId ?? ""]?.name ?? "账户")"
                : (accMap[tx.accountId]?.name ?? "账户")
            return ReportLineItem(id: tx.id, date: tx.date, type: tx.type.title,
                                  category: c.map { "\($0.icon) \($0.name)" } ?? "—",
                                  amount: Money.round2(tx.amount), account: account, note: tx.note)
        }
        let allItems = periodTx.map(line)
        let topItems = expenseTx.sorted { $0.amount > $1.amount }.prefix(10).map(line)

        let title: String
        let periodLabel: String
        if kind == .month {
            let parts = ym.components(separatedBy: "-")
            let mo = parts.count > 1 ? (Int(parts[1]) ?? 1) : 1
            title = "\(parts.first ?? "") 年 \(mo) 月财务报表"
            periodLabel = ym
        } else {
            title = "\(year) 年度财务报表"
            periodLabel = "\(year)-01 ~ \(year)-12"
        }
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"

        return ReportPackSummary(title: title, periodLabel: periodLabel, generatedAt: formatter.string(from: now),
                                 income: income, expense: expense, net: net, txCount: periodTx.count,
                                 savingsRate: income > 0 ? net / income : 0,
                                 topCategoryName: categories.first?.name ?? "暂无",
                                 topMerchantName: topMerchant,
                                 maxExpense: Money.round2(expenseTx.map { $0.amount }.max() ?? 0),
                                 categories: categories, topItems: Array(topItems), allItems: allItems)
    }

    // MARK: CSV

    static func csv(summary: ReportPackSummary) -> String {
        func esc(_ s: String) -> String {
            let clean = s.replacingOccurrences(of: "\"", with: "\"\"")
            return "\"\(clean)\""
        }
        var lines: [String] = []
        lines.append("Ledger 财务报表,\(esc(summary.title)),周期,\(summary.periodLabel),生成时间,\(summary.generatedAt)")
        lines.append("总收入,\(String(format: "%.2f", summary.income)),总支出,\(String(format: "%.2f", summary.expense)),结余,\(String(format: "%.2f", summary.net)),笔数,\(summary.txCount)")
        lines.append("")
        lines.append("分类汇总")
        lines.append("分类,金额,占比")
        for c in summary.categories {
            lines.append("\(esc(c.icon + " " + c.name)),\(String(format: "%.2f", c.amount)),\(String(format: "%.1f%%", c.share * 100))")
        }
        lines.append("")
        lines.append("交易明细")
        lines.append("日期,类型,分类,金额,账户,备注")
        for item in summary.allItems {
            lines.append("\(item.date),\(esc(item.type)),\(esc(item.category)),\(String(format: "%.2f", item.amount)),\(esc(item.account)),\(esc(item.note))")
        }
        return "\u{FEFF}" + lines.joined(separator: "\r\n")
    }

    // MARK: HTML

    static func html(summary: ReportPackSummary, nickname: String = "") -> String {
        func esc(_ s: String) -> String {
            s.replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
                .replacingOccurrences(of: "\"", with: "&quot;")
        }
        let categoryRows = summary.categories.map { c in
            let pct = Int((c.share * 100).rounded())
            return """
            <div class="cat-row">
              <div class="cat-head"><span>\(esc(c.icon)) \(esc(c.name))</span><span>¥\(String(format: "%.2f", c.amount)) · \(pct)%</span></div>
              <div class="bar"><div class="fill" style="width:\(pct)%;background:\(esc(c.colorHex));"></div></div>
            </div>
            """
        }.joined(separator: "\n")
        let txRows = summary.allItems.prefix(200).map { item in
            let color = item.type == "收入" ? "#1FA971" : (item.type == "支出" ? "#E85D75" : "#6B7A99")
            return "<tr><td>\(esc(item.date))</td><td style=\"color:\(color);font-weight:700\">\(esc(item.type))</td><td>\(esc(item.category))</td><td class=\"num\">¥\(String(format: "%.2f", item.amount))</td><td>\(esc(item.account))</td><td>\(esc(item.note))</td></tr>"
        }.joined(separator: "\n")
        let who = nickname.isEmpty ? "Ledger 用户" : esc(nickname)
        return """
        <!DOCTYPE html>
        <html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
        <title>\(esc(summary.title))</title>
        <style>
        *{box-sizing:border-box} body{margin:0;font-family:-apple-system,BlinkMacSystemFont,"PingFang SC","Helvetica Neue",sans-serif;color:#16233B;background:linear-gradient(160deg,#FFFFFF 0%,#EAF5FF 46%,#B9DEFF 100%);min-height:100vh;padding:28px 18px 60px}
        .page{max-width:860px;margin:0 auto;background:rgba(255,255,255,.72);backdrop-filter:blur(24px);border:1px solid rgba(255,255,255,.9);border-radius:28px;padding:30px;box-shadow:0 24px 60px rgba(64,130,220,.18)}
        h1{font-size:28px;margin:0 0 6px} .sub{color:#6B7F9E;font-size:14px;margin-bottom:24px}
        .hero{display:grid;grid-template-columns:repeat(3,1fr);gap:12px;margin-bottom:22px}
        .card{border-radius:20px;padding:18px;background:linear-gradient(145deg,rgba(255,255,255,.95),rgba(226,243,255,.9));border:1px solid rgba(255,255,255,.95);box-shadow:0 10px 26px rgba(72,134,220,.12)}
        .card .label{font-size:13px;color:#6B7F9E} .card .value{font-size:24px;font-weight:800;margin-top:6px;font-variant-numeric:tabular-nums}
        .income{color:#1FA971}.expense{color:#E85D75}.net{color:#3F7BFF}
        h2{font-size:18px;margin:26px 0 12px}
        .cat-row{margin-bottom:12px}.cat-head{display:flex;justify-content:space-between;font-size:14px;margin-bottom:5px}
        .bar{height:10px;border-radius:6px;background:rgba(120,160,220,.16);overflow:hidden}.fill{height:100%;border-radius:6px}
        table{width:100%;border-collapse:collapse;font-size:13px;background:rgba(255,255,255,.7);border-radius:16px;overflow:hidden}
        th{text-align:left;padding:10px 8px;background:rgba(220,238,255,.8);color:#42577A;font-size:12px}
        td{padding:9px 8px;border-top:1px solid rgba(150,185,230,.22)} .num{text-align:right;font-variant-numeric:tabular-nums;font-weight:700}
        .foot{margin-top:26px;color:#8193AE;font-size:12px;text-align:center}
        @media(max-width:620px){.hero{grid-template-columns:1fr}.page{padding:20px}table{font-size:12px}}
        @media print{body{background:#fff;padding:0}.page{box-shadow:none;border:none;background:#fff}}
        </style></head><body><div class="page">
        <h1>\(esc(summary.title))</h1><div class="sub">\(who) · 周期 \(esc(summary.periodLabel)) · 生成于 \(esc(summary.generatedAt))</div>
        <div class="hero">
          <div class="card"><div class="label">总收入</div><div class="value income">¥\(String(format: "%.2f", summary.income))</div></div>
          <div class="card"><div class="label">总支出</div><div class="value expense">¥\(String(format: "%.2f", summary.expense))</div></div>
          <div class="card"><div class="label">结余</div><div class="value net">¥\(String(format: "%.2f", summary.net))</div></div>
        </div>
        <div class="sub">共 \(summary.txCount) 笔交易 · 储蓄率 \(Int((summary.savingsRate * 100).rounded()))% · 最大单笔 ¥\(String(format: "%.2f", summary.maxExpense)) · 支出最多：\(esc(summary.topCategoryName))</div>
        <h2>分类支出</h2>
        \(categoryRows.isEmpty ? "<div class=\"sub\">本期暂无支出记录。</div>" : categoryRows)
        <h2>交易明细（最多展示 200 笔）</h2>
        <table><thead><tr><th>日期</th><th>类型</th><th>分类</th><th style="text-align:right">金额</th><th>账户</th><th>备注</th></tr></thead><tbody>
        \(txRows.isEmpty ? "<tr><td colspan=\"6\">本期暂无交易</td></tr>" : txRows)
        </tbody></table>
        <div class="foot">由 Ledger 报表与导出中心生成 · 可直接打印为 PDF 或分享</div>
        </div></body></html>
        """
    }

    // MARK: JSON

    static func json(summary: ReportPackSummary) -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? encoder.encode(summary)
    }

    // MARK: PDF（UIGraphicsPDFRenderer，A4 竖版）

    static func pdf(summary: ReportPackSummary) -> Data {
        let pageRect = CGRect(x: 0, y: 0, width: 595, height: 842)
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)
        let ink = UIColor(red: 0.086, green: 0.137, blue: 0.231, alpha: 1)
        let subInk = UIColor(red: 0.42, green: 0.50, blue: 0.62, alpha: 1)
        let blue = UIColor(red: 0.247, green: 0.482, blue: 1.0, alpha: 1)
        let green = UIColor(red: 0.122, green: 0.663, blue: 0.443, alpha: 1)
        let red = UIColor(red: 0.91, green: 0.365, blue: 0.459, alpha: 1)

        return renderer.pdfData { ctx in
            var y: CGFloat = 42
            let left: CGFloat = 40
            let width: CGFloat = 515

            func newPage() {
                ctx.beginPage()
                y = 46
            }
            func ensure(_ h: CGFloat) {
                if y + h > 796 { newPage() }
            }
            @discardableResult
            func draw(_ text: String, x: CGFloat, size: CGFloat, weight: UIFont.Weight = .regular,
                      color: UIColor, width w: CGFloat, align: NSTextAlignment = .left) -> CGFloat {
                let para = NSMutableParagraphStyle()
                para.alignment = align
                para.lineBreakMode = .byWordWrapping
                let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: size, weight: weight),
                                                            .foregroundColor: color, .paragraphStyle: para]
                let ns = text as NSString
                let rect = ns.boundingRect(with: CGSize(width: w, height: 2000), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attrs, context: nil)
                let h = ceil(rect.height)
                ns.draw(with: CGRect(x: x, y: y, width: w, height: h + 2), options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attrs, context: nil)
                return h
            }

            newPage()
            // 顶部渐变感卡片（纯色块叠层模拟）
            let headerRect = CGRect(x: left, y: y, width: width, height: 92)
            UIColor(red: 0.925, green: 0.965, blue: 1.0, alpha: 1).setFill()
            UIBezierPath(roundedRect: headerRect, cornerRadius: 18).fill()
            blue.withAlphaComponent(0.14).setFill()
            UIBezierPath(roundedRect: CGRect(x: left, y: y, width: width, height: 46), cornerRadius: 18).fill()
            y += 16
            draw(summary.title, x: left + 18, size: 20, weight: .heavy, color: ink, width: width - 36)
            y += 2
            draw("周期 \(summary.periodLabel) · 生成于 \(summary.generatedAt)", x: left + 18, size: 10, weight: .medium, color: subInk, width: width - 36)
            y = headerRect.maxY + 18

            // 三张指标卡
            let cardW = (width - 20) / 3
            let items: [(String, Double, UIColor)] = [("总收入", summary.income, green), ("总支出", summary.expense, red), ("结余", summary.net, blue)]
            for (i, item) in items.enumerated() {
                let rect = CGRect(x: left + CGFloat(i) * (cardW + 10), y: y, width: cardW, height: 64)
                UIColor(red: 0.965, green: 0.982, blue: 1.0, alpha: 1).setFill()
                UIBezierPath(roundedRect: rect, cornerRadius: 12).fill()
                let savedY = y
                y += 12
                draw(item.0, x: rect.minX + 12, size: 10, weight: .medium, color: subInk, width: cardW - 24)
                y += 1
                draw("¥" + String(format: "%.2f", item.1), x: rect.minX + 12, size: 16, weight: .bold, color: item.2, width: cardW - 24)
                y = savedY + 64
            }
            y += 14
            draw("共 \(summary.txCount) 笔交易 · 储蓄率 \(Int((summary.savingsRate * 100).rounded()))% · 最大单笔 ¥\(String(format: "%.2f", summary.maxExpense)) · 支出最多：\(summary.topCategoryName) · 最高频商户：\(summary.topMerchantName)", x: left, size: 10, color: subInk, width: width)
            y += 10

            // 分类支出
            if !summary.categories.isEmpty {
                ensure(40)
                y += 12
                y += draw("分类支出 Top \(min(8, summary.categories.count))", x: left, size: 14, weight: .bold, color: ink, width: width) + 8
                for c in summary.categories.prefix(8) {
                    ensure(30)
                    let name = "\(c.icon) \(c.name)"
                    draw(name, x: left, size: 11, weight: .semibold, color: ink, width: 260)
                    draw("¥\(String(format: "%.2f", c.amount)) · \(Int((c.share * 100).rounded()))%", x: left + 300, size: 11, weight: .semibold, color: subInk, width: 215, align: .right)
                    y += 16
                    let track = CGRect(x: left, y: y, width: width, height: 7)
                    UIColor(red: 0.90, green: 0.94, blue: 0.98, alpha: 1).setFill()
                    UIBezierPath(roundedRect: track, cornerRadius: 3.5).fill()
                    let ratio = CGFloat(min(1, max(0.02, c.share)))
                    let fill = CGRect(x: left, y: y, width: max(4, width * ratio), height: 7)
                    blue.setFill()
                    UIBezierPath(roundedRect: fill, cornerRadius: 3.5).fill()
                    y += 16
                }
            }

            // 交易明细
            ensure(50)
            y += 16
            let list = Array(summary.allItems.prefix(60))
            y += draw("交易明细（最多展示 60 笔）", x: left, size: 14, weight: .bold, color: ink, width: width) + 8
            if list.isEmpty {
                y += draw("本期暂无交易记录。", x: left, size: 11, color: subInk, width: width)
            } else {
                ensure(26)
                UIColor(red: 0.90, green: 0.94, blue: 0.98, alpha: 1).setFill()
                UIBezierPath(roundedRect: CGRect(x: left, y: y, width: width, height: 22), cornerRadius: 6).fill()
                let baseY = y
                y += 5
                draw("日期", x: left + 8, size: 9, weight: .bold, color: subInk, width: 80)
                draw("类型", x: left + 90, size: 9, weight: .bold, color: subInk, width: 40)
                draw("分类", x: left + 132, size: 9, weight: .bold, color: subInk, width: 110)
                draw("金额", x: left + 250, size: 9, weight: .bold, color: subInk, width: 90, align: .right)
                draw("备注 / 账户", x: left + 350, size: 9, weight: .bold, color: subInk, width: 160)
                y = baseY + 22
                for item in list {
                    ensure(24)
                    let rowTop = y
                    draw(item.date, x: left + 8, size: 9, color: ink, width: 80)
                    let typeColor: UIColor = item.type == "收入" ? green : (item.type == "支出" ? red : subInk)
                    draw(item.type, x: left + 90, size: 9, weight: .semibold, color: typeColor, width: 40)
                    draw(item.category, x: left + 132, size: 9, color: ink, width: 112)
                    draw("¥" + String(format: "%.2f", item.amount), x: left + 248, size: 9, weight: .bold, color: ink, width: 92, align: .right)
                    let memo = item.note.isEmpty ? item.account : "\(item.note) · \(item.account)"
                    draw(memo, x: left + 350, size: 8.5, color: subInk, width: 160)
                    y = rowTop + 21
                    UIColor(red: 0.92, green: 0.95, blue: 0.985, alpha: 1).setFill()
                    UIBezierPath(rect: CGRect(x: left, y: y - 2, width: width, height: 0.6)).fill()
                }
            }

            ensure(30)
            y += 12
            draw("由 Ledger 报表与导出中心生成 · 数据仅保存在本机", x: left, size: 9, color: subInk, width: width, align: .center)
        }
    }
}