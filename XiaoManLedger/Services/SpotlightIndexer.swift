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
        // v8.0 系统融合 3.0：账单 + 账户 + 分类 + 存钱目标全库索引（合计上限 300 条）
        let entries = SystemFusionV8.spotlightEntries(data: store.data)
        let items: [CSSearchableItem] = entries.map { entry in
            let attrs = CSSearchableItemAttributeSet(itemContentType: UTType.content.identifier)
            attrs.title = entry.title
            attrs.contentDescription = entry.description
            attrs.keywords = entry.keywords
            attrs.contentType = UTType.text.identifier
            if entry.id.hasPrefix("v8:") {
                attrs.contentURL = URL(string: "\(LedgerShared.deepLinkScheme)://v8?focus=\(entry.route)")
            }
            return CSSearchableItem(uniqueIdentifier: entry.id, domainIdentifier: domain, attributeSet: attrs)
        }
        let index = CSSearchableIndex.default()
        index.deleteSearchableItems(withDomainIdentifiers: [domain]) { _ in
            guard !items.isEmpty else { return }
            index.indexSearchableItems(items) { _ in }
        }
    }
}