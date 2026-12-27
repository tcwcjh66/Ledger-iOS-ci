import Foundation

/// 记一笔 / 编辑流水的表单草稿（金额用字符串保存，方便自定义键盘逐位输入）
struct TxDraft: Equatable, Sendable {
    var id: String?
    var type: TxType = .expense
    var amountText: String = ""
    var categoryId: String = ""
    var accountId: String = ""
    var toAccountId: String = ""
    var date: Date = Date()
    var note: String = ""

    var amount: Double { Double(amountText) ?? 0 }

    static func new(type: TxType = .expense, categoryId: String = "", accountId: String = "", date: Date = Date()) -> TxDraft {
        TxDraft(id: nil, type: type, amountText: "", categoryId: categoryId, accountId: accountId, toAccountId: "", date: date, note: "")
    }

    static func editing(_ tx: Tx, accounts: [LedgerAccount]) -> TxDraft {
        TxDraft(
            id: tx.id,
            type: tx.type,
            amountText: Self.text(from: tx.amount),
            categoryId: tx.categoryId ?? "",
            accountId: tx.accountId,
            toAccountId: tx.toAccountId ?? "",
            date: DateKey.date(from: tx.date),
            note: tx.note
        )
    }

    static func text(from amount: Double) -> String {
        if amount == amount.rounded() { return String(format: "%.0f", amount) }
        var s = String(format: "%.2f", amount)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }

    /// 自定义键盘输入规则：最多 8 位整数 + 2 位小数，不允许前导 0（"0." 除外）
    mutating func press(_ key: String) {
        switch key {
        case "⌫":
            if !amountText.isEmpty { amountText.removeLast() }
        case ".":
            if amountText.isEmpty { amountText = "0." }
            else if !amountText.contains(".") { amountText += "." }
        default:
            guard key.count == 1, key >= "0", key <= "9" else { return }
            if let dot = amountText.firstIndex(of: ".") {
                let decimals = amountText.distance(from: amountText.index(after: dot), to: amountText.endIndex)
                if decimals >= 2 { return }
            } else {
                if amountText == "0" { amountText = key; return }
                if amountText.count >= 8 { return }
            }
            amountText += key
        }
    }
}