import Foundation

/// The little summary the app writes for the widgets: streak, last photo date
/// and the baby's details. The latest photo is saved next to it as a small JPEG.
/// Both live in a folder shared by the app and its widgets (an App Group).
nonisolated struct WidgetSnapshot: Codable, Sendable {
    /// Days in a row with a photo, counted back from `streakLastDay`.
    var streakCount = 0
    /// Start of the most recent day with a photo.
    var streakLastDay: Date?
    var latestPhotoDate: Date?
    var babyName = ""
    var babyBirthday: Date?
    /// True when the app lock is on: widgets then never show a photo.
    var hidePhoto = false

    static let appGroup = "group.com.memlock.app.dev22h6"

    private static var folder: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
    }
    static var photoURL: URL? { folder?.appending(path: "widget-photo.jpg") }
    private static var snapshotURL: URL? { folder?.appending(path: "widget.json") }

    static func load() -> WidgetSnapshot {
        guard let url = snapshotURL, let data = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else { return WidgetSnapshot() }
        return snapshot
    }

    func save() {
        guard let url = Self.snapshotURL, let data = try? JSONEncoder().encode(self) else { return }
        try? data.write(to: url, options: .atomic)
    }

    // MARK: Reading it on a given day

    /// The streak as of `date`: still alive if the last photo was today or yesterday.
    func streak(on date: Date, calendar: Calendar = .current) -> Int {
        guard let last = streakLastDay,
              let gap = calendar.dateComponents([.day], from: calendar.startOfDay(for: last),
                                                to: calendar.startOfDay(for: date)).day else { return 0 }
        return gap <= 1 ? streakCount : 0
    }

    func capturedToday(on date: Date, calendar: Calendar = .current) -> Bool {
        latestPhotoDate.map { calendar.isDate($0, inSameDayAs: date) } ?? false
    }

    func babyAge(on date: Date) -> String? {
        babyBirthday.flatMap { BabyAge.text(birthday: $0, at: date) }
    }
}
