import SwiftUI

@main
@MainActor
struct XiaoManLedgerApp: App {
    @UIApplicationDelegateAdaptor(SystemEntryDelegate.self) private var appDelegate
    @State private var store: LedgerStore
    @AppStorage("xm.appearance") private var appearanceRaw: String = XMAppearance.system.rawValue

    init() {
        #if DEBUG
        // XCUITest 每次需要干净环境时设置 LEDGER_UI_TEST_RESET=1（仅 Debug 生效，不影响发布包）
        if ProcessInfo.processInfo.environment["LEDGER_UI_TEST_RESET"] == "1" {
            if let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
                try? FileManager.default.removeItem(at: support.appendingPathComponent("Ledger", isDirectory: true))
            }
            if let bundleID = Bundle.main.bundleIdentifier {
                UserDefaults.standard.removePersistentDomain(forName: bundleID)
            }
            UserDefaults.standard.synchronize()
        }
        #endif
        let repository = JSONFileLedgerRepository()
        _store = State(initialValue: LedgerStore(
            repository: repository,
            bookFileURL: BookShelfLocations.fileURL,
            autoBackupDir: BookShelfLocations.autoBackupDir
        ))
    }

    var body: some Scene {
        WindowGroup {
            A11yRootView()
                .environment(store)
                .preferredColorScheme(XMAppearance(rawValue: appearanceRaw)?.colorScheme)
        }
    }
}

/// v5.0：统一接入「减弱动态效果 / 大字模式 / 降低透明度」无障碍开关（同时尊重系统设置）
struct A11yRootView: View {
    @AppStorage("xm.a11y.reduceMotion") private var reduceMotion = false
    @AppStorage("xm.a11y.largeText") private var largeText = false
    @AppStorage("xm.a11y.boldText") private var boldText = false
    @AppStorage("xm.a11y.reduceTransparency") private var reduceTransparency = false
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.accessibilityReduceTransparency) private var systemReduceTransparency

    var body: some View {
        RootView()
            .transaction { transaction in
                if reduceMotion || systemReduceMotion { transaction.disablesAnimations = true }
            }
            .environment(\.xmReduceTransparency, reduceTransparency || systemReduceTransparency)
            .environment(\.legibilityWeight, boldText ? LegibilityWeight.bold : nil)
            .modifier(LargeTextRootModifier(enabled: largeText))
    }
}

private struct LargeTextRootModifier: ViewModifier {
    let enabled: Bool
    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content.dynamicTypeSize(.accessibility1)
        } else {
            content
        }
    }
}