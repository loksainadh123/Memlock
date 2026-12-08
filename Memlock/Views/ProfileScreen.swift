import SwiftUI
import CoreLocation
import SwiftData

/// Your stats and settings: streak, reminders, app lock and privacy.
struct ProfileScreen: View {
    @Environment(\.openURL) private var openURL
    @Environment(AppLock.self) private var appLock
    @Environment(LocationService.self) private var location
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Memory.createdAt, order: .reverse) private var memories: [Memory]

    @AppStorage(Prefs.remindersEnabled) private var remindersEnabled = false
    @AppStorage(Prefs.reminderStartHour) private var startHour = Prefs.defaultStartHour
    @AppStorage(Prefs.reminderEndHour) private var endHour = Prefs.defaultEndHour
    @AppStorage(Prefs.stampPhotos) private var stampEnabled = true

    @State private var notificationsDenied = false
    @State private var pendingReminders: [Date] = []

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 16) {
                    ScreenHeader(title: "Profile", subtitle: sinceText)
                    BabyCard()
                    StatsRow(stats: MemoryStats(memories: memories))
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 4, trailing: 4))
                .listRowBackground(Color.clear)
            }
            remindersSection
            if notificationsDenied { notificationsDeniedSection }
            stampSection
            lockSection
            privacySection
            #if DEBUG
            debugSection
            #endif
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(18)
        .scrollContentBackground(.hidden)
        .contentMargins(.top, 4, for: .scrollContent)
        .background(Theme.background.ignoresSafeArea())
        .statusBarBacking()
        .foregroundStyle(Theme.ink)
        .onChange(of: startHour) {
            if endHour <= startHour { endHour = startHour + 1 }
            rescheduleReminders()
        }
        .onChange(of: endHour) { rescheduleReminders() }
    }

    private var sinceText: String? {
        guard let first = memories.last?.createdAt else { return "Your daily photo journal" }
        return "Capturing since \(first.formatted(.dateTime.month(.wide).day().year()))"
    }

    // MARK: Sections

    private var remindersSection: some View {
        Section {
            Toggle("Daily reminder", isOn: remindersBinding)
            if remindersEnabled {
                Picker("Earliest", selection: $startHour) {
                    ForEach(0..<23, id: \.self) { hour in
                        Text(Self.hourLabel(hour)).tag(hour)
                    }
                }
                Picker("Latest", selection: $endHour) {
                    ForEach((startHour + 1)...23, id: \.self) { hour in
                        Text(Self.hourLabel(hour)).tag(hour)
                    }
                }
            }
        } header: {
            SectionTitle("Reminders")
        } footer: {
            Text("Each day, Memlock reminds you at a random time between these hours. If you've already taken a photo that day, the reminder is skipped.")
        }
        .listRowBackground(Theme.card)
    }

    private var notificationsDeniedSection: some View {
        Section {
            Text("Notifications are turned off for Memlock.")
            Button("Open Notification Settings") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            }
            .foregroundStyle(Theme.accent)
        }
        .listRowBackground(Theme.card)
    }

    private var stampSection: some View {
        Section {
            Toggle("Date & time stamp", isOn: $stampEnabled)
            if stampEnabled {
                HStack {
                    Text("Add city")
                    Spacer()
                    locationControl
                }
            }
        } header: {
            SectionTitle("Photo Stamp")
        } footer: {
            Text(stampEnabled
                 ? "New photos get the date (MM-DD-YYYY), the time (24-hour) and, with location on, the city. Photos you've already saved don't change."
                 : "New photos are saved without a stamp. Photos you've already saved don't change.")
        }
        .listRowBackground(Theme.card)
    }

    @ViewBuilder
    private var locationControl: some View {
        switch location.authorization {
        case .authorizedWhenInUse, .authorizedAlways:
            Text(location.currentCity ?? "On")
                .foregroundStyle(Theme.muted)
        case .notDetermined:
            Button("Allow") { location.requestAccessIfNeeded() }
                .foregroundStyle(Theme.accent)
        default:
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .foregroundStyle(Theme.accent)
        }
    }

    private var lockSection: some View {
        Section {
            Toggle("Lock with \(appLock.methodName)", isOn: lockBinding)
                .disabled(!appLock.isAvailable)
        } header: {
            SectionTitle("App Lock")
        } footer: {
            Text(appLock.isAvailable
                 ? "Require \(appLock.methodName) to open Memlock."
                 : "Set a passcode on this iPhone to use the app lock.")
        }
        .listRowBackground(Theme.card)
    }

    private var privacySection: some View {
        Section {
            Label {
                Text("Your photos, captions and stamp cities are stored only on this iPhone. Exact locations are never saved. Memlock has no accounts, no ads and no analytics, and photos are never uploaded anywhere.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            } icon: {
                Image(systemName: "lock.shield.fill")
                    .foregroundStyle(Theme.accent)
            }
        } header: {
            SectionTitle("Privacy")
        }
        .listRowBackground(Theme.card)
    }

    #if DEBUG
    /// Only in Debug builds (running from Xcode). It never ships to the App Store.
    private var debugSection: some View {
        Section {
            Button("Send Test Reminder in 10 Seconds") {
                Task { await ReminderScheduler.sendTestReminder() }
            }
            .foregroundStyle(Theme.accent)
            #if targetEnvironment(simulator)
            Button("Add 5 Months of Sample Photos") {
                Task { await SampleData.insert(into: modelContext) }
            }
            .foregroundStyle(Theme.accent)
            #endif
            LabeledContent("Scheduled reminders", value: "\(pendingReminders.count)")
            if let next = pendingReminders.first {
                LabeledContent("Next", value: next.formatted(date: .abbreviated, time: .shortened))
            }
        } header: {
            SectionTitle("Debug")
        }
        .listRowBackground(Theme.card)
        .task(id: remindersEnabled) {
            pendingReminders = await ReminderScheduler.pendingReminderTimes()
        }
    }
    #endif

    // MARK: Bindings and helpers

    /// Turning reminders on asks for notification permission first.
    private var remindersBinding: Binding<Bool> {
        Binding(
            get: { remindersEnabled },
            set: { wantsOn in
                Task {
                    if wantsOn {
                        notificationsDenied = !(await ReminderScheduler.enable())
                    } else {
                        ReminderScheduler.disable()
                        notificationsDenied = false
                    }
                }
            }
        )
    }

    /// Turning the lock on asks for Face ID first.
    private var lockBinding: Binding<Bool> {
        Binding(
            get: { appLock.isEnabled },
            set: { wantsOn in Task { await appLock.setEnabled(wantsOn) } }
        )
    }

    private func rescheduleReminders() {
        guard remindersEnabled else { return }
        Task { await ReminderScheduler.rescheduleAll() }
    }

    private static func hourLabel(_ hour: Int) -> String {
        let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }
}

private struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.muted)
            .textCase(nil)
    }
}

// MARK: - Stats

struct MemoryStats {
    let total: Int
    let daysCaptured: Int
    /// Days in a row with a photo, ending today (or yesterday, if today's
    /// photo hasn't been taken yet).
    let streak: Int

    init(memories: [Memory], calendar: Calendar = .current) {
        let days = Set(memories.map { calendar.startOfDay(for: $0.createdAt) })
        total = memories.count
        daysCaptured = days.count

        var day = calendar.startOfDay(for: .now)
        if !days.contains(day), let yesterday = calendar.date(byAdding: .day, value: -1, to: day) {
            day = yesterday
        }
        var count = 0
        while days.contains(day) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        streak = count
    }
}

private struct StatsRow: View {
    let stats: MemoryStats

    var body: some View {
        HStack(spacing: 10) {
            StatTile(value: stats.streak, label: "Day streak", icon: "leaf.fill",
                     highlighted: true)
            StatTile(value: stats.total, label: stats.total == 1 ? "Memory" : "Memories", icon: "photo.stack.fill")
            StatTile(value: stats.daysCaptured, label: stats.daysCaptured == 1 ? "Day" : "Days", icon: "calendar")
        }
    }
}

private struct StatTile: View {
    let value: Int
    let label: String
    let icon: String
    var highlighted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .frame(height: 20)
                .foregroundStyle(highlighted ? Theme.onAccent : Theme.accent)
            Text("\(value)")
                .font(Theme.display(.title, weight: .semibold))
                .foregroundStyle(highlighted ? Theme.onAccent : Theme.ink)
                .contentTransition(.numericText())
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(highlighted ? Theme.onAccent.opacity(0.85) : Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(highlighted ? Theme.accent : Theme.card,
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
