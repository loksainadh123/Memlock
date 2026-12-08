import CoreLocation
import SwiftUI

/// Three short welcome screens on first launch: hello, your baby, and
/// permissions with a plain reason for each (before any system prompt appears).
struct OnboardingView: View {
    @Environment(BabyProfile.self) private var baby
    @Environment(CameraModel.self) private var camera
    @Environment(LocationService.self) private var location
    @Environment(\.openURL) private var openURL

    @AppStorage(Prefs.hasCompletedOnboarding) private var completed = false
    @AppStorage(Prefs.remindersEnabled) private var remindersEnabled = false
    @AppStorage(Prefs.reminderStartHour) private var startHour = Prefs.defaultStartHour
    @AppStorage(Prefs.reminderEndHour) private var endHour = Prefs.defaultEndHour

    private enum Step: Int, CaseIterable { case welcome, baby, permissions }

    @State private var step = Step.welcome
    @State private var name = ""
    @State private var birthday = Date.now
    @State private var photo: UIImage?
    @State private var remindersDenied = false

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch step {
                case .welcome: welcome
                case .baby: babyStep
                case .permissions: permissions
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .move(edge: .leading).combined(with: .opacity)))
            .id(step)

            footer
        }
        .background(Theme.background.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .sensoryFeedback(.selection, trigger: step)
        .onAppear {
            name = baby.name
            birthday = baby.birthday ?? .now
            photo = baby.photo
            camera.refreshStatus()
        }
    }

    // MARK: Steps

    private var welcome: some View {
        VStack(spacing: 28) {
            Spacer()
            ZStack {
                Circle().fill(Theme.panel.opacity(0.45)).frame(width: 220, height: 220)
                Circle().fill(Theme.card).frame(width: 156, height: 156)
                Image(systemName: "leaf.fill")
                    .font(.system(size: 64, weight: .medium))
                    .foregroundStyle(Theme.leaf)
                    .rotationEffect(.degrees(-20))
            }
            VStack(spacing: 14) {
                Wordmark(size: .largeTitle)
                Text("One photo a day.\nA lifetime of memories.")
                    .font(Theme.display(.title2, weight: .medium))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
                Text("A gentle daily nudge to capture your little one, kept private on this iPhone.")
                    .font(.body)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
            }
            Spacer()
        }
        .padding(.horizontal, 28)
    }

    private var babyStep: some View {
        ScrollView {
            VStack(spacing: 26) {
                stepTitle("Who are we capturing?",
                          message: "Add a name and birthday to see their age on every photo.")
                BabyProfileForm(name: $name, birthday: $birthday, photo: $photo)
            }
            .padding(.horizontal, 24)
            .padding(.top, 48)
        }
    }

    private var permissions: some View {
        ScrollView {
            VStack(spacing: 26) {
                stepTitle("A few quick things",
                          message: "Memlock only asks for what it needs. You can change these anytime.")
                VStack(spacing: 12) {
                    PermissionRow(icon: "camera.fill", title: "Camera",
                                  message: "To take your daily photo.",
                                  state: cameraState) {
                        Task { await camera.requestAccess() }
                    }
                    PermissionRow(icon: "location.fill", title: "Location",
                                  message: "Adds the city to your photo's date stamp. Only the city name is saved.",
                                  state: locationState) {
                        location.requestAccessIfNeeded()
                    }
                    PermissionRow(icon: "bell.fill", title: "Daily reminder",
                                  message: "A gentle nudge at a random time between \(hour(startHour)) and \(hour(endHour)).",
                                  state: reminderState, allowLabel: "Turn On") {
                        Task { remindersDenied = !(await ReminderScheduler.enable()) }
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 48)
        }
    }

    private func stepTitle(_ title: String, message: String) -> some View {
        VStack(spacing: 10) {
            Text(title)
                .font(Theme.display(.largeTitle, weight: .medium))
                .foregroundStyle(Theme.ink)
            Text(message)
                .font(.body)
                .foregroundStyle(Theme.muted)
        }
        .multilineTextAlignment(.center)
    }

    // MARK: Footer

    private var footer: some View {
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                ForEach(Step.allCases, id: \.self) { item in
                    Capsule()
                        .fill(item == step ? Theme.accent : Theme.panel)
                        .frame(width: item == step ? 22 : 8, height: 8)
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: step)
            .accessibilityElement()
            .accessibilityLabel("Step \(step.rawValue + 1) of \(Step.allCases.count)")

            Button(primaryTitle, action: next)
                .buttonStyle(PrimaryButtonStyle())

            // Keeps the layout steady: only the baby step can be skipped.
            Button("Skip for now") { advance() }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.accent)
                .opacity(step == .baby ? 1 : 0)
                .disabled(step != .baby)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
    }

    private var primaryTitle: String {
        switch step {
        case .welcome: "Get Started"
        case .baby: "Continue"
        case .permissions: "Start Capturing"
        }
    }

    private func next() {
        switch step {
        case .welcome:
            advance()
        case .baby:
            if !name.trimmingCharacters(in: .whitespaces).isEmpty || baby.hasProfile {
                baby.update(name: name, birthday: birthday, photo: photo)
            }
            advance()
        case .permissions:
            withAnimation(.easeInOut(duration: 0.4)) { completed = true }
        }
    }

    private func advance() {
        guard let nextStep = Step(rawValue: step.rawValue + 1) else { return }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.88)) { step = nextStep }
    }

    // MARK: Permission states

    private var cameraState: PermissionRow.State {
        switch camera.status {
        case .ready: .allowed
        case .denied: .denied
        case .unavailable: .unavailable
        default: .notAsked
        }
    }

    private var locationState: PermissionRow.State {
        switch location.authorization {
        case .authorizedWhenInUse, .authorizedAlways: .allowed
        case .notDetermined: .notAsked
        default: .denied
        }
    }

    private var reminderState: PermissionRow.State {
        if remindersEnabled { return .allowed }
        return remindersDenied ? .denied : .notAsked
    }

    private func hour(_ hour: Int) -> String {
        let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }
}

/// One permission card: icon, reason, and an Allow button that becomes a check.
private struct PermissionRow: View {
    enum State { case notAsked, allowed, denied, unavailable }

    let icon: String
    let title: String
    let message: String
    let state: State
    var allowLabel = "Allow"
    let onAllow: () -> Void

    @Environment(\.openURL) private var openURL

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 46, height: 46)
                .background(Theme.background.opacity(0.8), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .animation(.snappy, value: state)
    }

    @ViewBuilder
    private var trailing: some View {
        switch state {
        case .allowed:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 26))
                .foregroundStyle(Theme.accent)
                .transition(.scale.combined(with: .opacity))
                .accessibilityLabel("Allowed")
        case .notAsked:
            Button(allowLabel, action: onAllow)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.onAccent)
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(Theme.accent, in: Capsule())
                .buttonStyle(PressableStyle())
        case .denied:
            Button("Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.accent)
        case .unavailable:
            Text("Not available")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
    }
}
