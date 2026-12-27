import UIKit

// MARK: - v4.0 系统级快捷入口：长按桌面图标 Quick Actions 路由

final class SystemEntryDelegate: NSObject, UIApplicationDelegate {
    static let pendingKey = "xm.pendingDeepLink"

    private static let routes: [String: String] = [
        "com.xiaoman.ledger.shortcut.add": "add",
        "com.xiaoman.ledger.shortcut.autobook": "autobook?clipboard=1",
        "com.xiaoman.ledger.shortcut.travel": "travel",
        "com.xiaoman.ledger.shortcut.story": "annualstory"
    ]

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        if let item = launchOptions?[.shortcutItem] as? UIApplicationShortcutItem {
            route(item)
        }
        return true
    }

    func application(_ application: UIApplication,
                     performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        completionHandler(route(shortcutItem))
    }

    @discardableResult
    private func route(_ item: UIApplicationShortcutItem) -> Bool {
        guard let path = Self.routes[item.type] else { return false }
        UserDefaults.standard.set(path, forKey: Self.pendingKey)
        if let url = URL(string: "\(LedgerShared.deepLinkScheme)://\(path)") {
            DispatchQueue.main.async {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
            }
        }
        return true
    }
}