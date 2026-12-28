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

    /// v7.4：支持四则运算表达式（12+8、35-6、12×3、100÷4），纯数字行为与旧版一致
    var expression: LedgerExpressionResultV74 { LedgerExpressionV74.evaluate(amountText) }
    var amount: Double { expression.value }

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

    /// v7.4：普通数字保持最多 8 位整数 + 2 位小数；额外支持 + − × ÷ 表达式与 AC 清空
    mutating func press(_ key: String) {
        amountText = LedgerExpressionV74.append(key, to: amountText)
    }
}