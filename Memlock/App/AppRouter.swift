import Observation

/// Tiny shared object that lets the notification handler (in AppDelegate)
/// tell the SwiftUI views to open the camera.
@MainActor
@Observable
final class AppRouter {
    static let shared = AppRouter()

    /// Set to true when the user taps a reminder; the timeline opens the camera and resets it.
    var openCameraRequested = false
}
