import SwiftUI

/// Decides what's on screen: the lock screen or the app, and reacts to the
/// app moving between foreground and background.
struct RootView: View {
    @Environment(AppLock.self) private var appLock
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(Prefs.hasCompletedOnboarding) private var onboarded = false

    var body: some View {
        Group {
            if appLock.isLocked {
                // Removing MainView also turns the camera off and closes any open sheet.
                LockScreenView()
            } else if !onboarded {
                OnboardingView()
                    .transition(.opacity)
            } else {
                MainView()
                    .transition(.opacity)
            }
        }
        // Hide photos in the app switcher when the lock is on.
        .overlay {
            if appLock.isEnabled && !appLock.isLocked && scenePhase != .active {
                LockScreenView(showsUnlockButton: false)
            }
        }
        // memlock://camera, from the widgets.
        .onOpenURL { url in
            if url.scheme == "memlock", url.host() == "camera" {
                AppRouter.shared.openCameraRequested = true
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
        VStack(spacing: 22) {
            Spacer()
            Image(systemName: "lock.fill")
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(Theme.accent)
                .frame(width: 92, height: 92)
                .background(Theme.panel.opacity(0.6), in: Circle())
            VStack(spacing: 6) {
                Wordmark(size: .largeTitle)
                Text("Your memories are locked")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            if showsUnlockButton {
                Button("Unlock with \(appLock.methodName)") {
                    Task { await appLock.unlock() }
                }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.horizontal, 32)
                .padding(.bottom, 24)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
    }
}
