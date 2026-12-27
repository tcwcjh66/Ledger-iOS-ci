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
            RootView()
                .environment(store)
                .preferredColorScheme(XMAppearance(rawValue: appearanceRaw)?.colorScheme)
        }
    }
}