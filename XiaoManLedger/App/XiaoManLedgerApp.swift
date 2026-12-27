import SwiftUI
import SwiftData

@main
@MainActor
struct XiaoManLedgerApp: App {
    private let container: ModelContainer
    @State private var store: LedgerStore
    @AppStorage("xm.appearance") private var appearanceRaw: String = XMAppearance.system.rawValue

    init() {
        let container = LedgerModelContainer.make()
        self.container = container
        let repository = SwiftDataLedgerRepository(context: container.mainContext)
        _store = State(initialValue: LedgerStore(repository: repository, bookFileURL: BookShelfLocations.fileURL, autoBackupDir: BookShelfLocations.autoBackupDir))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .preferredColorScheme(XMAppearance(rawValue: appearanceRaw)?.colorScheme)
        }
        .modelContainer(container)
    }
}