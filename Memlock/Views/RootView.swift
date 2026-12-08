import SwiftUI

/// Decides what's on screen: the lock screen or the app, and reacts to the
/// app moving between foreground and background.
struct RootView: View {
    @Environment(AppLock.self) private var appLock
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if appLock.isLocked {
                // Removing MemoriesView also closes any open camera or sheet.
                LockScreenView()
            } else {
                MemoriesView()
            }
        }
        // Hide photos in the app switcher when the lock is on.
        .overlay {
            if appLock.isEnabled && !appLock.isLocked && scenePhase != .active {
                LockScreenView(showsUnlockButton: false)
            }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active:
                appLock.sceneBecameActive()
                Task { await ReminderScheduler.topUp() }
            case .background:
                appLock.lockIfNeeded()
            default:
                break
            }
        }
    }
}

struct LockScreenView: View {
    var showsUnlockButton = true
    @Environment(AppLock.self) private var appLock

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "lock.fill")
                .font(.system(size: 48))
                .foregroundStyle(.tint)
            Text("Memlock")
                .font(.title.bold())
            if showsUnlockButton {
                Button("Unlock with \(appLock.methodName)") {
                    Task { await appLock.unlock() }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemBackground))
    }
}
