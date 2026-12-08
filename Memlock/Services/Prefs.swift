import Foundation

/// Keys for the few small settings kept in UserDefaults.
/// Photos and captions never go here: they live in SwiftData.
enum Prefs {
    static let remindersEnabled = "remindersEnabled"
    static let reminderStartHour = "reminderStartHour"
    static let reminderEndHour = "reminderEndHour"
    static let appLockEnabled = "appLockEnabled"
    /// "yyyy-MM-dd" of the last day a photo was saved; used to skip that day's reminder.
    static let lastCaptureDay = "lastCaptureDay"

    static let defaultStartHour = 9   // 9 AM
    static let defaultEndHour = 20    // 8 PM

    /// Call once at launch so `UserDefaults.integer(forKey:)` returns the
    /// defaults above instead of 0 before the user has changed anything.
    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            reminderStartHour: defaultStartHour,
            reminderEndHour: defaultEndHour,
        ])
    }
}
