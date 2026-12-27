import UIKit

// MARK: - v3.6 PDF 月报生成（UIGraphicsPDFRenderer，本机生成，不上传）

enum ReportPDFService {

    static func fileName(for ym: String) -> String {
        "Ledger-月报-\(ym).pdf"
    }

    /// A4 单页月报：概要、预算进度、分类排行、洞察、投资摘要
    static func makeMonthlyPDF(model: MonthlyReportModel, nickname: String, investments: [InvestmentHolding],
                               now: Date = Date()) -> Data {
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let renderer = UIGraphicsPDFRenderer(bounds: page)
        let blue = UIColor(red: 0.24, green: 0.58, blue: 0.97, alpha: 1)
        let deep = UIColor(red: 0.11, green: 0.19, blue: 0.34, alpha: 1)
        let gray = UIColor(red: 0.42, green: 0.48, blue: 0.57, alpha: 1)
        let lightBlue = UIColor(red: 0.91, green: 0.96, blue: 1.0, alpha: 1)
        let divider = UIColor(red: 0.88, green: 0.92, blue: 0.96, alpha: 1)

        func font(_ size: CGFloat, _ weight: UIFont.Weight = .regular) -> UIFont {
            UIFont.systemFont(ofSize: size, weight: weight)
        }
        func attrs(_ f: UIFont, _ color: UIColor, align: NSTextAlignment = .left, lineSpacing: CGFloat = 2) -> [NSAttributedString.Key: Any] {
            let p = NSMutableParagraphStyle()
            p.alignment = align
            p.lineSpacing = lineSpacing
            p.lineBreakMode = .byWordWrapping
            return [.font: f, .foregroundColor: color, .paragraphStyle: p]
        }
        func draw(_ text: String, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, f: UIFont, color: UIColor,
                  align: NSTextAlignment = .left, lineSpacing: CGFloat = 2) {
            (text as NSString).draw(in: CGRect(x: x, y: y, width: w, height: h), withAttributes: attrs(f, color, align: align, lineSpacing: lineSpacing))
        }

        let data = renderer.pdfData { ctx in
            ctx.beginPage()
            // 白色底
            UIColor.white.setFill()
            UIBezierPath(rect: page).fill()

            // 顶部渐变感蓝色头图（两段蓝）
            blue.setFill()
            UIBezierPath(rect: CGRect(x: 0, y: 0, width: 595, height: 180)).fill()
            UIColor(red: 0.47, green: 0.78, blue: 0.99, alpha: 1).setFill()
            UIBezierPath(roundedRect: CGRect(x: 360, y: -60, width: 300, height: 260), cornerRadius: 130).fill()

            draw("Ledger · 小得盈满", x: 36, y: 28, w: 360, h: 20, f: font(12, .bold), color: UIColor.white.withAlphaComponent(0.9))
            draw("\(DateKey.year(of: model.ym)) 年 \(DateKey.month(of: model.ym)) 月账单月报", x: 36, y: 52, w: 500, h: 38, f: font(25, .heavy), color: .white)
            draw("\(nickname) · 生成于 \(DateKey.dayLabel(DateKey.key(from: now)))", x: 36, y: 96, w: 400, h: 18, f: font(11, .medium), color: UIColor.white.withAlphaComponent(0.88))

            // 三个核心数字
            let cards: [(String, String, String)] = [
                ("本月支出", Money.symbol(model.expense), "共 \(model.count) 笔支出"),
                ("本月收入", Money.symbol(model.income), "结余 \(Money.symbol(model.balance))"),
                ("本月结余", Money.symbol(model.balance), model.budgetTotal > 0 ? "预算使用 \(Int(min(999, model.budgetPct * 100)))%" : "未设月预算")
            ]
            for (i, c) in cards.enumerated() {
                let x = 36 + CGFloat(i) * 178
                let rect = CGRect(x: x, y: 124, width: 165, height: 74)
                UIColor.white.withAlphaComponent(0.18).setFill()
                UIBezierPath(roundedRect: rect, cornerRadius: 14).fill()
                draw(c.0, x: x + 12, y: 134, w: 140, h: 15, f: font(10.5, .semibold), color: UIColor.white.withAlphaComponent(0.86))
                draw(c.1, x: x + 12, y: 152, w: 145, h: 26, f: font(20, .heavy), color: .white)
                draw(c.2, x: x + 12, y: 178, w: 143, h: 13, f: font(9, .medium), color: UIColor.white.withAlphaComponent(0.82))
            }

            // 预算进度
            draw("预算进度", x: 36, y: 204, w: 200, h: 20, f: font(13, .bold), color: deep)
            let budgetText: String
            if model.budgetTotal > 0 {
                let over = model.expense > model.budgetTotal
                budgetText = over ? "已超支 \(Money.symbol(model.expense - model.budgetTotal))" : "剩余 \(Money.symbol(max(0, model.budgetLeft))) / 总预算 \(Money.symbol(model.budgetTotal))"
            } else { budgetText = "还没有设置月度总预算" }
            draw(budgetText, x: 36, y: 226, w: 520, h: 16, f: font(10.5, .medium), color: gray)
            divider.setFill()
            UIBezierPath(roundedRect: CGRect(x: 36, y: 248, width: 523, height: 9), cornerRadius: 4.5).fill()
            let pct = CGFloat(min(1, max(0, model.budgetPct)))
            if pct > 0 {
                (model.budgetPct > 1 ? UIColor.systemRed : blue).setFill()
                UIBezierPath(roundedRect: CGRect(x: 36, y: 248, width: 523 * pct, height: 9), cornerRadius: 4.5).fill()
            }

            // 分类排行
            draw("支出分类排行", x: 36, y: 280, w: 220, h: 22, f: font(14, .bold), color: deep)
            if model.topSlices.isEmpty {
                draw("本月还没有支出记录，下个月继续认真生活。", x: 36, y: 310, w: 520, h: 18, f: font(11, .regular), color: gray)
            } else {
                for (i, s) in model.topSlices.prefix(5).enumerated() {
                    let y = 310 + CGFloat(i) * 34
                    draw("\(s.icon) \(s.name)", x: 36, y: y, w: 240, h: 18, f: font(11.5, .semibold), color: deep)
                    draw(Money.symbol(s.amount), x: 390, y: y, w: 169, h: 18, f: font(11.5, .bold), color: deep, align: .right)
                    divider.setFill()
                    UIBezierPath(roundedRect: CGRect(x: 36, y: y + 21, width: 523, height: 6), cornerRadius: 3).fill()
                    blue.setFill()
                    UIBezierPath(roundedRect: CGRect(x: 36, y: y + 21, width: max(4, 523 * CGFloat(min(1, max(0, s.ratio)))), height: 6), cornerRadius: 3).fill()
                }
            }

            // 洞察
            draw("本月小洞察", x: 36, y: 498, w: 220, h: 22, f: font(14, .bold), color: deep)
            if model.insights.isEmpty {
                draw("再多记几笔，就能看到你的消费节奏和超支预警。", x: 36, y: 528, w: 520, h: 18, f: font(11, .regular), color: gray)
            } else {
                for (i, ins) in model.insights.prefix(4).enumerated() {
                    let card = CGRect(x: 36, y: 530 + CGFloat(i) * 44, width: 523, height: 36)
                    lightBlue.setFill()
                    UIBezierPath(roundedRect: card, cornerRadius: 9).fill()
                    draw("\(ins.icon)  \(ins.text)", x: 46, y: 538 + CGFloat(i) * 44, w: 503, h: 24, f: font(10.5, .medium), color: deep)
                }
            }

            // 投资摘要
            let inv = InvestmentEngine.summary(investments, now: now)
            let invY: CGFloat = 726
            let invRect = CGRect(x: 36, y: invY, width: 523, height: 54)
            UIColor(red: 0.95, green: 0.97, blue: 1.0, alpha: 1).setFill()
            UIBezierPath(roundedRect: invRect, cornerRadius: 12).fill()
            draw("📈 投资资产", x: 48, y: invY + 9, w: 140, h: 16, f: font(11, .bold), color: deep)
            draw(investments.isEmpty ? "还没有投资持仓，可在「资产 → 投资资产」里添加" : "总市值 \(Money.symbol(inv.marketValue)) · 成本 \(Money.symbol(inv.cost)) · 浮盈 \(Money.symbol(inv.profit, showsPlus: true))（\(String(format: "%+.2f%%", inv.profitRate * 100))）",
                 x: 48, y: invY + 28, w: 500, h: 16, f: font(10.5, .medium), color: gray)

            // 页脚
            draw("Ledger v3.6 · 所有数据仅在本机生成，不经过任何服务器", x: 36, y: 803, w: 523, h: 16, f: font(9, .medium), color: UIColor.lightGray, align: .center)
        }
        return data
    }
}
