import SwiftUI
import WidgetKit

struct MemlockEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let photo: UIImage?

    var capturedToday: Bool { snapshot.capturedToday(on: date) }
    var streak: Int { snapshot.streak(on: date) }
    var age: String? { snapshot.babyAge(on: date) }

    static let sample: MemlockEntry = {
        var snapshot = WidgetSnapshot()
        snapshot.streakCount = 12
        snapshot.streakLastDay = Calendar.current.startOfDay(for: .now)
        snapshot.latestPhotoDate = .now
        snapshot.babyName = "Leo"
        snapshot.babyBirthday = Calendar.current.date(byAdding: .day, value: -40, to: .now)
        return MemlockEntry(date: .now, snapshot: snapshot, photo: nil)
    }()
}

/// Reads what the app last wrote. Refreshes just after midnight, when "today"
/// and the streak change; the app also refreshes it whenever a photo is saved.
struct MemlockProvider: TimelineProvider {
    func placeholder(in context: Context) -> MemlockEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (MemlockEntry) -> Void) {
        let entry = current(at: .now)
        completion(context.isPreview && entry.snapshot.streakLastDay == nil ? .sample : entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MemlockEntry>) -> Void) {
        let now = Date.now
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        let midnight = tomorrow.addingTimeInterval(60)
        let entries = [current(at: now), current(at: midnight)]
        completion(Timeline(entries: entries, policy: .after(midnight)))
    }

    private func current(at date: Date) -> MemlockEntry {
        let snapshot = WidgetSnapshot.load()
        var photo: UIImage?
        if !snapshot.hidePhoto, let url = WidgetSnapshot.photoURL, let data = try? Data(contentsOf: url) {
            photo = UIImage(data: data)
        }
        return MemlockEntry(date: date, snapshot: snapshot, photo: photo)
    }
}

extension URL {
    static let memlockCamera = URL(string: "memlock://camera")!
}
