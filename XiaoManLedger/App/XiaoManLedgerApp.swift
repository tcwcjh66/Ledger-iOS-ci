import SwiftUI

@main
@MainActor
struct XiaoManLedgerApp: App {
    @UIApplicationDelegateAdaptor(SystemEntryDelegate.self) private var appDelegate
    @State private var store: LedgerStore
    @AppStorage("xm.appearance") private var appearanceRaw: String = XMAppearance.system.rawValue

    init() {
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

/// v5.0：统一接入「减弱动态效果 / 大字模式」无障碍开关（同时尊重系统设置）
struct A11yRootView: View {
    @AppStorage("xm.a11y.reduceMotion") private var reduceMotion = false
    @AppStorage("xm.a11y.largeText") private var largeText = false
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    var body: some View {
        RootView()
            .transaction { transaction in
                if reduceMotion || systemReduceMotion { transaction.disablesAnimations = true }
            }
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