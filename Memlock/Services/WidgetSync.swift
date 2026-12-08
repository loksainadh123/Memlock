import SwiftData
import SwiftUI
import WidgetKit

/// Keeps the widgets up to date: writes the shared summary and the latest photo,
/// then asks iOS to redraw the widgets.
@MainActor
enum WidgetSync {
    /// `memories` must be newest first.
    static func update(memories: [Memory], baby: BabyProfile) {
        let calendar = Calendar.current
        var snapshot = WidgetSnapshot()
        snapshot.latestPhotoDate = memories.first?.createdAt
        snapshot.babyName = baby.name
        snapshot.babyBirthday = baby.birthday
        snapshot.hidePhoto = UserDefaults.standard.bool(forKey: Prefs.appLockEnabled)

        // Days in a row with a photo, ending on the most recent photo's day.
        if let latest = memories.first {
            let days = Set(memories.map { calendar.startOfDay(for: $0.createdAt) })
            var day = calendar.startOfDay(for: latest.createdAt)
            snapshot.streakLastDay = day
            var count = 0
            while days.contains(day) {
                count += 1
                guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
                day = previous
            }
            snapshot.streakCount = count
        }
        snapshot.save()

        let photoData = snapshot.hidePhoto ? nil : memories.first?.imageData
        Task.detached(priority: .utility) {
            writePhoto(photoData)
            await MainActor.run { WidgetCenter.shared.reloadAllTimelines() }
        }
    }

    nonisolated private static func writePhoto(_ data: Data?) {
        guard let url = WidgetSnapshot.photoURL else { return }
        guard let data, let image = ImageDecoder.downsample(data, maxPixel: 800),
              let jpeg = image.jpegData(compressionQuality: 0.8) else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        try? jpeg.write(to: url, options: .atomic)
    }
}

/// Invisible helper in MainView that refreshes the widgets whenever photos,
/// the baby's details or the app lock change, and when the app goes to the background.
struct WidgetSyncer: View {
    @Query(sort: \Memory.createdAt, order: .reverse) private var memories: [Memory]
    @Environment(BabyProfile.self) private var baby
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(Prefs.appLockEnabled) private var lockEnabled = false

    private var key: String {
        [
            "\(memories.count)",
            "\(memories.first?.createdAt.timeIntervalSince1970 ?? 0)",
            baby.name,
            "\(baby.birthday?.timeIntervalSince1970 ?? 0)",
            "\(lockEnabled)",
        ].joined(separator: "|")
    }

    var body: some View {
        Color.clear
            .task(id: key) { WidgetSync.update(memories: memories, baby: baby) }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { WidgetSync.update(memories: memories, baby: baby) }
            }
    }
}
