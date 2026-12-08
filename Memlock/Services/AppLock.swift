import Foundation
import LocalAuthentication
import Observation

/// Optional Face ID / Touch ID / passcode lock for the whole app.
/// When it's on, the app locks every time it goes to the background.
@MainActor
@Observable
final class AppLock {
    private(set) var isEnabled: Bool
    private(set) var isLocked: Bool

    private var isAuthenticating = false
    /// Show the Face ID prompt automatically once after each lock, but not again
    /// if the user cancels (that would loop forever).
    private var shouldAutoPrompt: Bool

    init() {
        let enabled = UserDefaults.standard.bool(forKey: Prefs.appLockEnabled)
        isEnabled = enabled
        isLocked = enabled
        shouldAutoPrompt = enabled
    }

    /// False if the device has no passcode set, in which case the lock can't be turned on.
    var isAvailable: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    /// "Face ID", "Touch ID", "Optic ID" or "Passcode", for labels.
    var methodName: String {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return "Passcode"
        }
    }

    /// Turning the lock on requires a successful Face ID check first.
    func setEnabled(_ enabled: Bool) async {
        if enabled {
            guard await authenticate(reason: "Turn on the Memlock app lock") else { return }
        }
        isEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Prefs.appLockEnabled)
    }

    func lockIfNeeded() {
        guard isEnabled else { return }
        isLocked = true
        shouldAutoPrompt = true
    }

    /// Called whenever the app comes to the foreground.
    func sceneBecameActive() {
        guard isLocked, shouldAutoPrompt else { return }
        shouldAutoPrompt = false
        Task { await unlock() }
    }

    func unlock() async {
        guard isLocked else { return }
        // If the user has since removed their device passcode there's nothing to check.
        guard isAvailable else {
            isLocked = false
            return
        }
        if await authenticate(reason: "Unlock your memories") {
            isLocked = false
        }
    }

    private func authenticate(reason: String) async -> Bool {
        guard !isAuthenticating else { return false }
        isAuthenticating = true
        defer { isAuthenticating = false }

        // .deviceOwnerAuthentication = Face ID, with the device passcode as a fallback.
        let context = LAContext()
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch {
            return false
        }
    }
}
