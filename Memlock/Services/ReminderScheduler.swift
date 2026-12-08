import Foundation
import UserNotifications

/// Schedules one local notification per day, each at a random time inside the
/// user's chosen window (for example 9 AM to 8 PM).
///
/// iOS has no "random repeating" trigger, so we schedule individual one-off
/// notifications for the next 30 days and top them up every time the app
/// opens. (iOS allows at most 64 pending notifications per app.)
enum ReminderScheduler {
    private static let idPrefix = "memlock.daily."
    private static let daysAhead = 30
    private static var center: UNUserNotificationCenter { .current() }

    /// Kept generic on purpose: notification text shows on the lock screen,
    /// so it never includes a child's name or a photo.
    private static let messages: [(title: String, body: String)] = [
        ("Time for today's Memlock", "Take a moment to capture today."),
        ("Memory moment", "Snap a photo before today slips by."),
        ("Your daily Memlock", "One photo today, a lifetime of memories later."),
    ]

    // MARK: Turning reminders on and off

    /// Asks for permission (only shows the system prompt the first time),
    /// saves the setting and schedules reminders. Returns whether it worked.
    static func enable() async -> Bool {
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        UserDefaults.standard.set(granted, forKey: Prefs.remindersEnabled)
        if granted { await reschedule(replacingExisting: true) }
        return granted
    }

    static func disable() {
        UserDefaults.standard.set(false, forKey: Prefs.remindersEnabled)
        center.removeAllPendingNotificationRequests()
    }

    // MARK: Scheduling

    /// Call when the app becomes active: fills in any missing days.
    static func topUp() async {
        await reschedule(replacingExisting: false)
    }

    /// Call after the time window changes: picks new random times for every day.
    static func rescheduleAll() async {
        center.removeAllPendingNotificationRequests()
        await reschedule(replacingExisting: true)
    }

    /// Call after a photo is saved today, so today's reminder doesn't fire.
    static func didCaptureToday() {
        let key = dayKey(for: .now)
        UserDefaults.standard.set(key, forKey: Prefs.lastCaptureDay)
        center.removePendingNotificationRequests(withIdentifiers: [idPrefix + key])
        center.removeDeliveredNotifications(withIdentifiers: [idPrefix + key])
    }

    private static func reschedule(replacingExisting: Bool) async {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: Prefs.remindersEnabled) else { return }

        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }

        let startMinute = defaults.integer(forKey: Prefs.reminderStartHour) * 60
        let endMinute = defaults.integer(forKey: Prefs.reminderEndHour) * 60

        let alreadyPending: Set<String> = replacingExisting
            ? []
            : Set(await center.pendingNotificationRequests().map(\.identifier))

        let calendar = Calendar.current
        let now = Date.now
        let today = calendar.startOfDay(for: now)
        let capturedToday = defaults.string(forKey: Prefs.lastCaptureDay) == dayKey(for: now)

        for offset in 0..<daysAhead {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            let identifier = idPrefix + dayKey(for: day)
            if alreadyPending.contains(identifier) { continue }

            var earliest = startMinute
            if offset == 0 {
                if capturedToday { continue }
                // Today: only pick a time at least 5 minutes from now.
                let parts = calendar.dateComponents([.hour, .minute], from: now)
                earliest = max(earliest, (parts.hour ?? 0) * 60 + (parts.minute ?? 0) + 5)
            }
            guard earliest < endMinute else { continue }

            let minuteOfDay = Int.random(in: earliest..<endMinute)
            var fireDate = calendar.dateComponents([.year, .month, .day], from: day)
            fireDate.hour = minuteOfDay / 60
            fireDate.minute = minuteOfDay % 60

            let message = messages.randomElement() ?? messages[0]
            let content = UNMutableNotificationContent()
            content.title = message.title
            content.body = message.body
            content.sound = .default

            let trigger = UNCalendarNotificationTrigger(dateMatching: fireDate, repeats: false)
            let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
            try? await center.add(request)
        }
    }

    // MARK: Testing helpers (used by the Debug section in Settings)

    static func pendingReminderTimes() async -> [Date] {
        await center.pendingNotificationRequests()
            .compactMap { ($0.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() }
            .sorted()
    }

    /// Fires a reminder in 10 seconds so you can test the notification → camera flow.
    /// Lock the phone or leave the app right after tapping it.
    static func sendTestReminder() async {
        let content = UNMutableNotificationContent()
        content.title = messages[0].title
        content.body = messages[0].body
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 10, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: "memlock.test", content: content, trigger: trigger))
    }

    /// "2026-12-08" for the given date, in the user's calendar.
    private static func dayKey(for date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
