import Foundation
import CoreSpotlight
import UniformTypeIdentifiers

/// 把账单写入系统 Spotlight 索引：在 iPhone 主屏幕下拉搜索「瑞幸」「餐饮 32」就能直接点进账单。
@MainActor
enum SpotlightIndexer {
    static let domain = "com.ledger.transactions"
    private static var pendingTask: Task<Void, Never>?

    static func schedule(store: LedgerStore, delay: UInt64 = 1_200_000_000) {
        pendingTask?.cancel()
        pendingTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: delay)
            guard !Task.isCancelled else { return }
            reindex(store: store)
        }
    }

    static func reindex(store: LedgerStore) {
        let txs = Array(store.sortedTransactions.prefix(300))
        let items: [CSSearchableItem] = txs.map { tx in
            let attrs = CSSearchableItemAttributeSet(itemContentType: UTType.content.identifier)
            let cat = store.category(tx.categoryId)?.name ?? (tx.type == .transfer ? "转账" : "未分类")
            let acc = store.account(tx.accountId)?.name ?? "账户"
            let title = tx.note.isEmpty ? "\(cat) · \(Money.symbol(tx.amount))" : tx.note
            let kind = tx.type == .income ? "收入" : (tx.type == .expense ? "支出" : "转账")
            attrs.title = title
            attrs.contentDescription = "\(tx.date) · \(kind) \(cat) · \(acc) · \(Money.symbol(tx.amount))"
            attrs.keywords = ["Ledger", "账单", kind, cat, acc, Money.symbol(tx.amount), tx.note]
            attrs.contentType = UTType.text.identifier
            return CSSearchableItem(uniqueIdentifier: tx.id, domainIdentifier: domain, attributeSet: attrs)
        }
        let index = CSSearchableIndex.default()
        index.deleteSearchableItems(withDomainIdentifiers: [domain]) { _ in
            guard !items.isEmpty else { return }
            index.indexSearchableItems(items) { _ in }
        }
    }
}