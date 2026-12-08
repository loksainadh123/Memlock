import SwiftUI
import SwiftData

@main
struct MemlockApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var appLock = AppLock()
    @State private var camera = CameraModel()
    @State private var location = LocationService()
    @State private var baby = BabyProfile()

    init() {
        Prefs.registerDefaults()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appLock)
                .environment(AppRouter.shared)
                .environment(camera)
                .environment(location)
                .environment(baby)
                .tint(Theme.accent)
        }
        // Creates the on-device database. For iCloud in v2 this becomes a
        // ModelConfiguration with `cloudKitDatabase: .private(...)`.
        .modelContainer(for: Memory.self)
    }
}
