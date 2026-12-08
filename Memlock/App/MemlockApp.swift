import SwiftUI
import SwiftData

@main
struct MemlockApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var appLock = AppLock()

    init() {
        Prefs.registerDefaults()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appLock)
                .environment(AppRouter.shared)
        }
        // Creates the on-device database. For iCloud in v2 this becomes a
        // ModelConfiguration with `cloudKitDatabase: .private(...)`.
        .modelContainer(for: Memory.self)
    }
}
