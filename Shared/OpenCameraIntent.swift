import AppIntents

/// "Take today's memory": opens Memlock on the camera. Used by the Control Center
/// button, the widgets and Siri / Shortcuts. It's built into both the app and the
/// widgets, so the system can open the app and run it there.
nonisolated struct OpenCameraIntent: AppIntent {
    static let title: LocalizedStringResource = "Take Today's Memory"
    static let description = IntentDescription("Opens Memlock straight to the camera.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        AppRouter.shared.openCameraRequested = true
        #endif
        return .result()
    }
}
