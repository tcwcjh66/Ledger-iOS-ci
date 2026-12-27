import SwiftUI

// Ledger · watchOS 伴侣 App 入口
// 集成方式见 WatchApp/README.md：在 Xcode 新建 watchOS App target「LedgerWatch」，把本目录文件加入 target。

@main
struct LedgerWatchApp: App {
    @StateObject private var model = WatchModel.shared

    var body: some Scene {
        WindowGroup {
            WatchHomeView()
                .environmentObject(model)
                .task { model.activate() }
        }
    }
}
