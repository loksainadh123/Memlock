import UIKit
import UserNotifications

/// SwiftUI apps don't need an AppDelegate for much, but notification taps
/// are delivered through `UNUserNotificationCenterDelegate`, which has to be
/// set before launch finishes.
@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }
}

// These methods run on the main actor on purpose. If they finish on a background
// thread, iOS calls its internal completion handler off the main thread and
// UIKit crashes ("_performBlockAfterCATransactionCommitSynchronizes").
extension AppDelegate: @preconcurrency UNUserNotificationCenterDelegate {
    /// The user tapped a reminder: open the camera.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        AppRouter.shared.openCameraRequested = true
    }

    /// A reminder fired while the app is open: still show the banner.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
