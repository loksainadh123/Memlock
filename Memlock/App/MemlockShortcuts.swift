import AppIntents

/// Siri and Shortcuts phrases. These appear in the Shortcuts app automatically,
/// with no setup: "Hey Siri, take today's memory in Memlock".
struct MemlockShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenCameraIntent(),
            phrases: [
                "Take today's memory in \(.applicationName)",
                "Open \(.applicationName) camera",
                "Take a \(.applicationName) photo",
            ],
            shortTitle: "Take Today's Memory",
            systemImageName: "camera.fill"
        )
    }
}
