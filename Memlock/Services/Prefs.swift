import Foundation

/// Keys for the few small settings kept in UserDefaults.
/// Photos and captions never go here: they live in SwiftData.
enum Prefs {
    static let remindersEnabled = "remindersEnabled"
    static let reminderStartHour = "reminderStartHour"
    static let reminderEndHour = "reminderEndHour"
    static let appLockEnabled = "appLockEnabled"
    /// "front" or "back": the camera opens on whichever was used last.
    static let cameraPosition = "cameraPosition"
    /// Days, Weeks, Months or Years in Memories, remembered between launches.
    static let memoriesZoomLevel = "memoriesZoomLevel"
    /// Burn the date, 24-hour time and city into new photos. On by default.
    static let stampPhotos = "stampPhotos"
    /// Show a faint copy of the last photo over the camera, to line up the same shot.
    static let ghostOverlay = "ghostOverlay"
    /// Set once the welcome screens have been finished (or skipped).
    static let hasCompletedOnboarding = "hasCompletedOnboarding"
    /// Baby's name, and birthday as seconds since 1970 (0 = not set).
    static let babyName = "babyName"
    static let babyBirthday = "babyBirthday"
    /// "yyyy-MM" of the monthly recap the user closed, so it stays hidden.
    static let dismissedRecap = "dismissedRecap"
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
            stampPhotos: true,
        ])
    }
}
