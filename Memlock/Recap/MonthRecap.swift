import Foundation

/// A look back at one month: which days have photos and the best streak.
struct MonthRecap: Identifiable {
    let interval: DateInterval
    /// Newest first, like everywhere else in the app.
    let memories: [Memory]

    var id: String { Self.key(for: interval.start) }
    var monthName: String { interval.start.formatted(.dateTime.month(.wide)) }
    var title: String { interval.start.formatted(.dateTime.month(.wide).year()) }

    var capturedDays: [Date] {
        Set(memories.map { Calendar.current.startOfDay(for: $0.createdAt) }).sorted()
    }

    var dayCount: Int {
        MemoryGrouping.days(in: interval).count
    }

    /// Longest run of back-to-back days with a photo.
    var longestStreak: Int {
        let calendar = Calendar.current
        var best = 0
        var run = 0
        var previous: Date?
        for day in capturedDays {
            if let previous, calendar.dateComponents([.day], from: previous, to: day).day == 1 {
                run += 1
            } else {
                run = 1
            }
            best = max(best, run)
            previous = day
        }
        return best
    }

    /// One photo per day, oldest first: what the time-lapse plays.
    var timelapseMemories: [Memory] {
        MemoryGrouping.latestPerDay(memories).sorted { $0.key < $1.key }.map(\.value)
    }

    /// The last finished month, offered for the first two weeks of the new one.
    static func lastMonth(from memories: [Memory], now: Date = .now) -> MonthRecap? {
        let calendar = Calendar.current
        guard calendar.component(.day, from: now) <= 14,
              let thisMonth = calendar.dateInterval(of: .month, for: now),
              let previous = calendar.dateInterval(of: .month, for: thisMonth.start.addingTimeInterval(-1))
        else { return nil }
        let inMonth = memories.filter { previous.contains($0.createdAt) && $0.createdAt < previous.end }
        let recap = MonthRecap(interval: previous, memories: inMonth)
        return recap.capturedDays.count >= 2 ? recap : nil
    }

    static func key(for date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", parts.year ?? 0, parts.month ?? 0)
    }
}
