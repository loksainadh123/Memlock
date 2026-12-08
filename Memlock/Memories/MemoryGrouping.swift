import SwiftData
import Foundation

/// How far "zoomed out" the Memories timeline is. Pinching moves between these,
/// like the Days / Months / Years views in the iPhone Photos app.
enum ZoomLevel: Int, CaseIterable, Identifiable {
    case day, week, month, year

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .day: "Days"
        case .week: "Weeks"
        case .month: "Months"
        case .year: "Years"
        }
    }

    var component: Calendar.Component {
        switch self {
        case .day: .day
        case .week: .weekOfYear
        case .month: .month
        case .year: .year
        }
    }

    /// One step more detailed (pinch out).
    var finer: ZoomLevel? { ZoomLevel(rawValue: rawValue - 1) }
    /// One step more zoomed out (pinch in).
    var coarser: ZoomLevel? { ZoomLevel(rawValue: rawValue + 1) }
}

/// All the memories in one day, week, month or year.
struct MemoryGroup: Identifiable {
    let id: String
    let level: ZoomLevel
    let interval: DateInterval
    /// Newest first.
    let memories: [Memory]
}

extension DateInterval {
    /// True if the two periods share any time. (`intersects` also counts
    /// periods that only touch at their edges, which we don't want.)
    func overlaps(_ other: DateInterval) -> Bool {
        start < other.end && other.start < end
    }
}

enum MemoryGrouping {
    /// Splits memories (sorted newest first) into periods, newest period first.
    static func groups(_ memories: [Memory], level: ZoomLevel, calendar: Calendar = .current) -> [MemoryGroup] {
        var result: [MemoryGroup] = []
        var interval: DateInterval?
        var bucket: [Memory] = []

        func flush() {
            guard let interval, !bucket.isEmpty else { return }
            let id = "\(level.rawValue)-\(Int(interval.start.timeIntervalSinceReferenceDate))"
            result.append(MemoryGroup(id: id, level: level, interval: interval, memories: bucket))
        }

        for memory in memories {
            if let current = interval, memory.createdAt >= current.start, memory.createdAt < current.end {
                bucket.append(memory)
            } else {
                flush()
                bucket = [memory]
                interval = calendar.dateInterval(of: level.component, for: memory.createdAt)
            }
        }
        flush()
        return result
    }

    /// The newest memory of each day, keyed by the start of that day.
    static func latestPerDay(_ memories: [Memory], calendar: Calendar = .current) -> [Date: Memory] {
        var result: [Date: Memory] = [:]
        for memory in memories {
            let day = calendar.startOfDay(for: memory.createdAt)
            if result[day] == nil { result[day] = memory }
        }
        return result
    }

    /// Every day in a period, in order.
    static func days(in interval: DateInterval, calendar: Calendar = .current) -> [Date] {
        var days: [Date] = []
        var day = calendar.startOfDay(for: interval.start)
        while day < interval.end {
            days.append(day)
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return days
    }
}

// MARK: - Labels

extension MemoryGroup {
    var title: String {
        let calendar = Calendar.current
        let start = interval.start
        let sameYear = calendar.isDate(start, equalTo: .now, toGranularity: .year)

        switch level {
        case .day:
            if calendar.isDateInToday(start) { return "Today" }
            if calendar.isDateInYesterday(start) { return "Yesterday" }
            let format = Date.FormatStyle.dateTime.weekday(.wide).month(.wide).day()
            return sameYear ? start.formatted(format) : start.formatted(format.year())

        case .week:
            if interval.contains(.now) { return "This Week" }
            if let lastWeek = calendar.date(byAdding: .day, value: -7, to: .now), interval.contains(lastWeek) {
                return "Last Week"
            }
            let end = calendar.date(byAdding: .day, value: -1, to: interval.end) ?? interval.end
            let startText = start.formatted(.dateTime.month(.abbreviated).day())
            let endText = calendar.isDate(start, equalTo: end, toGranularity: .month)
                ? end.formatted(.dateTime.day())
                : end.formatted(.dateTime.month(.abbreviated).day())
            let yearText = sameYear ? "" : ", " + end.formatted(.dateTime.year())
            return "\(startText) – \(endText)\(yearText)"

        case .month:
            return start.formatted(.dateTime.month(.wide).year())

        case .year:
            return start.formatted(.dateTime.year())
        }
    }

    var subtitle: String {
        let dayCount = Set(memories.map { Calendar.current.startOfDay(for: $0.createdAt) }).count
        switch level {
        case .day:
            return memories.count == 1 ? "" : "\(memories.count) memories"
        case .week:
            return "\(dayCount) of 7 days"
        case .month:
            return Self.count(dayCount, "day", "days") + " captured"
        case .year:
            return Self.count(memories.count, "memory", "memories") + " · " + Self.count(dayCount, "day", "days")
        }
    }

    private static func count(_ n: Int, _ singular: String, _ plural: String) -> String {
        "\(n) \(n == 1 ? singular : plural)"
    }
}
