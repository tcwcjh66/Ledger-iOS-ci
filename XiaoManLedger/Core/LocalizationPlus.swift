import Foundation

// MARK: - v3.8 完整双语 2.0：随语言切换的金额 / 日期 / 星期 / 百分比格式化（纯 Foundation，Linux 可测）
// 运行时界面文案由 String Catalog + L10n.t 提供；这里补齐“看起来仍像中文”的数字与日期区域格式。

enum LedgerLocale {

    static func isEnglish(_ lang: String) -> Bool { lang == AppLanguage.en.rawValue }

    static func localeIdentifier(_ lang: String) -> String { isEnglish(lang) ? "en_US" : "zh_CN" }

    static func locale(_ lang: String) -> Locale { Locale(identifier: localeIdentifier(lang)) }

    /// 货币符号：英文下 CNY 显示 ¥（与商店文案一致），USD 显示 $，JPY 显示 ¥，EUR 显示 €，GBP 显示 £，HKD 显示 HK$
    static func currencySymbol(_ code: String, lang: String) -> String {
        let c = code.uppercased()
        switch c {
        case "CNY", "RMB": return "¥"
        case "USD": return "$"
        case "JPY": return "¥"
        case "EUR": return "€"
        case "GBP": return "£"
        case "HKD": return isEnglish(lang) ? "HK$" : "HK$"
        case "SGD": return isEnglish(lang) ? "S$" : "S$"
        case "AUD": return isEnglish(lang) ? "A$" : "A$"
        case "KRW": return "₩"
        case "THB": return "฿"
        default: return c + " "
        }
    }

    static func formatMoney(_ amount: Double, code: String = "CNY", lang: String, showsPlus: Bool = false) -> String {
        let safe = amount.isFinite ? amount : 0
        let nf = NumberFormatter()
        nf.locale = locale(lang)
        nf.numberStyle = .decimal
        nf.minimumFractionDigits = 2
        nf.maximumFractionDigits = 2
        nf.usesGroupingSeparator = true
        let body = nf.string(from: NSNumber(value: abs(safe))) ?? String(format: "%.2f", abs(safe))
        let sign = safe < 0 ? "-" : (showsPlus && safe > 0 ? "+" : "")
        return sign + currencySymbol(code, lang: lang) + body
    }

    static func formatCompactMoney(_ amount: Double, lang: String) -> String {
        let safe = amount.isFinite ? amount : 0
        let absV = abs(safe)
        let en = isEnglish(lang)
        if absV >= 100_000_000 { return en ? String(format: "%.2fB", safe / 100_000_000) : String(format: "%.2f亿", safe / 100_000_000) }
        if absV >= 10_000 { return en ? String(format: "%.1fK", safe / 10_000) : String(format: "%.2f万", safe / 10_000) }
        let nf = NumberFormatter(); nf.locale = locale(lang); nf.numberStyle = .decimal; nf.maximumFractionDigits = 0
        return currencySymbol("CNY", lang: lang) + (nf.string(from: NSNumber(value: safe)) ?? String(format: "%.0f", safe))
    }

    static func formatPercent(_ ratio: Double, lang: String, decimals: Int = 1) -> String {
        let safe = ratio.isFinite ? ratio : 0
        return String(format: "%.\(max(0, min(3, decimals)))f%%", safe * 100)
    }

    private static let monthNamesEN = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    private static let weekdayNamesEN = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    private static let weekdayNamesZH = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]

    /// "2026-12-27" → "Dec 27" / "12月27日"
    static func formatDate(_ dayKey: String, lang: String) -> String {
        guard DateKey.isValidKey(dayKey) else { return dayKey }
        let m = DateKey.month(of: String(dayKey.prefix(7)))
        let d = DateKey.dayOfMonth(dayKey)
        if isEnglish(lang) { return "\(monthNamesEN[max(0, min(11, m - 1))]) \(d)" }
        return "\(m)月\(d)日"
    }

    /// "2026-12-27" → "Dec 27, 2026" / "2026年12月27日"
    static func formatFullDate(_ dayKey: String, lang: String) -> String {
        guard DateKey.isValidKey(dayKey) else { return dayKey }
        let y = String(dayKey.prefix(4))
        if isEnglish(lang) { return "\(formatDate(dayKey, lang: lang)), \(y)" }
        return "\(y)年\(formatDate(dayKey, lang: lang))"
    }

    /// "2026-12" → "Dec 2026" / "2026年12月"
    static func formatMonth(_ ym: String, lang: String) -> String {
        let y = DateKey.year(of: ym), m = DateKey.month(of: ym)
        if isEnglish(lang) { return "\(monthNamesEN[max(0, min(11, m - 1))]) \(y)" }
        return "\(y)年\(m)月"
    }

    static func monthName(_ month: Int, lang: String) -> String {
        let m = max(1, min(12, month))
        return isEnglish(lang) ? monthNamesEN[m - 1] : "\(m)月"
    }

    /// weekdayIndex: 1 = 周日 ... 7 = 周六
    static func weekdayName(index: Int, lang: String) -> String {
        let i = max(0, min(6, index - 1))
        return isEnglish(lang) ? weekdayNamesEN[i] : weekdayNamesZH[i]
    }

    static func weekdayName(dayKey: String, lang: String) -> String {
        weekdayName(index: DateKey.weekdayIndex(dayKey), lang: lang)
    }

    /// 相对日：今天 / 昨天 / 明天（英文 Today / Yesterday / Tomorrow），其他返回格式化日期
    static func relativeDate(_ dayKey: String, lang: String, now: Date = Date()) -> String {
        let today = DateKey.todayKey(now: now)
        let en = isEnglish(lang)
        if dayKey == today { return en ? "Today" : "今天" }
        if let d = DateKey.calendar.dateComponents([.day], from: DateKey.date(from: dayKey), to: DateKey.date(from: today)).day {
            if d == 1 { return en ? "Yesterday" : "昨天" }
            if d == -1 { return en ? "Tomorrow" : "明天" }
        }
        return formatDate(dayKey, lang: lang)
    }

    /// 金额输入 / 展示时的统一小数位文本（与语言无关，避免小数点变逗号导致解析失败）
    static func plainAmount(_ amount: Double) -> String {
        TxDraft.text(from: amount)
    }
}

// MARK: - v3.8 新页面中英文案表（以中文原文为 key；完整短句覆盖 v3.8 新增界面）

extension L10n {
    static let v38Table: [String: String] = [
        "提醒中心": "Reminders", "账单雷达": "Bill Radar", "智能提醒": "Smart Reminders",
        "自然语言记账": "Smart Entry", "一句话记账 2.0": "Quick Entry 2.0", "批量识别": "Batch Parse",
        "预算 4.0": "Budget 4.0", "月末预测": "Month-End Forecast", "今日可花": "Safe to Spend Today", "超支风险": "Overspend Risk",
        "规则 3.0": "Rules 3.0", "规则沙盒": "Rule Sandbox", "优先级": "Priority", "上移": "Move Up", "下移": "Move Down", "试运行": "Dry Run", "应用到历史": "Apply to History", "撤销": "Undo",
        "报告 3.0": "Reports 3.0", "商户榜": "Merchant Ranking", "同比": "YoY", "环比": "MoM", "年度亮点": "Annual Highlights",
        "多场景账本": "Scene Books", "旅行账本": "Travel", "装修账本": "Renovation", "项目账本": "Project", "报销账本": "Reimbursement", "日常账本": "Everyday",
        "备份体检": "Backup Checkup", "恢复演练": "Restore Drill", "数据体检": "Data Audit", "校验和": "Checksum", "完整归档": "Full Archive",
        "同步 3.0": "Sync 3.0", "自动锁定": "Auto Lock", "立即锁定": "Lock Now",
        "健康": "Healthy", "有提醒": "Needs Attention", "严重": "Severe", "全部正常": "All Good",
        "高": "High", "中": "Medium", "低": "Low", "暂无数据": "No Data Yet", "暂无提醒": "No Reminders", "示例": "Examples",
        "已识别": "Parsed", "确认入账": "Confirm & Add", "撤销上一笔": "Undo Last", "识别失败": "Could Not Parse", "补充金额": "Add an amount", "选择分类": "Choose a category"
    ]

    static func t38(_ key: String, _ lang: String) -> String {
        guard lang == AppLanguage.en.rawValue else { return key }
        return v38Table[key] ?? table[key] ?? v73Table[key] ?? key
    }
}
