import SwiftData
import SwiftUI

/// What tapping things in the timeline does. Passed down from MemoriesScreen.
struct MemoriesActions {
    /// Zoom in to a day, week or month.
    var zoomIn: (_ level: ZoomLevel, _ period: DateInterval) -> Void
    var delete: (Memory) -> Void
    /// Copy a photo into the iPhone's Photos app.
    var saveToPhotos: (Memory) -> Void
    /// Play a month as a time-lapse video.
    var timelapse: (MemoryGroup) -> Void
    /// Lets a tapped photo zoom open into the full-screen viewer (and back).
    var zoomNamespace: Namespace.ID
}

private struct GroupHeader: View {
    let group: MemoryGroup
    var large = false
    var onPlay: (() -> Void)?
    @Environment(BabyProfile.self) private var baby

    /// The baby's age for this day, week or month ("Day 23 · 3 weeks old", "4 months old").
    private var age: String? {
        guard let birthday = baby.birthday, group.level != .year, group.interval.end > birthday else { return nil }
        let date = max(group.interval.start, birthday)
        return group.level == .day ? baby.fullAge(at: date) : baby.age(at: date)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(group.title)
                    .font(Theme.display(large ? .title : .title3, weight: .medium))
                    .foregroundStyle(Theme.ink)
                if let age {
                    Text(age)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                }
            }
            Spacer()
            if !group.subtitle.isEmpty {
                Text(group.subtitle)
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
            if let onPlay {
                Button(action: onPlay) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.onAccent)
                        .frame(width: 30, height: 30)
                        .background(Theme.accent, in: Circle())
                }
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
                .accessibilityLabel("Play \(group.title) as a time-lapse")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Days: every photo, big, with its caption

struct DayGroupView: View {
    let group: MemoryGroup
    let actions: MemoriesActions

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            GroupHeader(group: group)
                .padding(.horizontal, 4)
            ForEach(group.memories) { memory in
                NavigationLink(value: memory) {
                    DayMemoryCard(memory: memory)
                        .matchedTransitionSource(id: memory.persistentModelID, in: actions.zoomNamespace) { source in
                            source.clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                        }
                }
                .buttonStyle(PressableStyle(scale: 0.98))
                .contextMenu {
                    Button("Save to Camera Roll", systemImage: "arrow.down.to.line") { actions.saveToPhotos(memory) }
                    Divider()
                    Button("Delete", systemImage: "trash", role: .destructive) { actions.delete(memory) }
                } preview: {
                    MemoryPhoto(memory: memory, maxPixel: 1400, contentMode: .fit)
                        .aspectRatio(memory.aspectRatio, contentMode: .fit)
                        .frame(width: 320)
                }
            }
        }
    }
}

private struct DayMemoryCard: View {
    let memory: Memory

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The photo's own shape, so nothing is cropped (including the date stamp).
            MemoryPhoto(memory: memory)
                .aspectRatio(memory.aspectRatio, contentMode: .fit)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(memory.caption.isEmpty ? "No caption" : memory.caption)
                    .font(.body)
                    .foregroundStyle(memory.caption.isEmpty ? Theme.muted : Theme.ink)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Text(memory.createdAt.formatted(date: .omitted, time: .shortened))
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
            .padding(16)
        }
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(memory.caption.isEmpty
                            ? "Photo, \(memory.createdAt.formatted(date: .omitted, time: .shortened))"
                            : memory.caption)
    }
}

// MARK: - Weeks: a strip of seven days

struct WeekGroupView: View {
    let group: MemoryGroup
    let actions: MemoriesActions

    var body: some View {
        let calendar = Calendar.current
        let byDay = MemoryGrouping.latestPerDay(group.memories)
        let today = calendar.startOfDay(for: .now)

        VStack(alignment: .leading, spacing: 14) {
            GroupHeader(group: group)
            HStack(spacing: 6) {
                ForEach(MemoryGrouping.days(in: group.interval), id: \.self) { day in
                    VStack(spacing: 6) {
                        Text(day.formatted(.dateTime.weekday(.narrow)))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(day == today ? Theme.accent : Theme.muted)
                        DayTile(memory: byDay[day], day: day, isFuture: day > today, radius: 10,
                                aspect: 3 / 4, showsNumber: true) {
                            actions.zoomIn(.day, DateInterval(start: day, duration: 86_400))
                        }
                    }
                }
            }
        }
        .cardStyle(padding: 16)
    }
}

// MARK: - Months: a calendar of faces

struct MonthGroupView: View {
    let group: MemoryGroup
    let actions: MemoriesActions

    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 7)

    var body: some View {
        let calendar = Calendar.current
        let byDay = MemoryGrouping.latestPerDay(group.memories)
        let days = MemoryGrouping.days(in: group.interval)
        let today = calendar.startOfDay(for: .now)
        let leadingBlanks = ((calendar.component(.weekday, from: group.interval.start) - calendar.firstWeekday) + 7) % 7

        VStack(alignment: .leading, spacing: 14) {
            GroupHeader(group: group, onPlay: byDay.count >= 2 ? { actions.timelapse(group) } : nil)
            LazyVGrid(columns: Self.columns, spacing: 5) {
                ForEach(Array(Self.weekdaySymbols(calendar).enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Theme.muted)
                }
                ForEach(0..<leadingBlanks, id: \.self) { _ in
                    Color.clear.aspectRatio(1, contentMode: .fit)
                }
                ForEach(days, id: \.self) { day in
                    DayTile(memory: byDay[day], day: day, isFuture: day > today, radius: 8,
                            aspect: 1, showsNumber: true) {
                        actions.zoomIn(.day, DateInterval(start: day, duration: 86_400))
                    }
                }
            }
        }
        .cardStyle(padding: 16)
    }

    /// "S M T W T F S", starting on the user's first day of the week.
    private static func weekdaySymbols(_ calendar: Calendar) -> [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }
}

// MARK: - Years: one tile per month

struct YearGroupView: View {
    let group: MemoryGroup
    let actions: MemoriesActions

    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)

    var body: some View {
        let months = monthsToShow()
        VStack(alignment: .leading, spacing: 14) {
            GroupHeader(group: group, large: true)
            LazyVGrid(columns: Self.columns, spacing: 8) {
                ForEach(months, id: \.interval.start) { month in
                    MonthTile(interval: month.interval, memories: month.memories) {
                        actions.zoomIn(.month, month.interval)
                    }
                }
            }
        }
        .cardStyle(padding: 16)
    }

    /// From the first month with a photo up to December (or this month, this year),
    /// so empty months show up as gaps.
    private func monthsToShow() -> [(interval: DateInterval, memories: [Memory])] {
        let calendar = Calendar.current
        let byMonth = Dictionary(grouping: group.memories) {
            calendar.dateInterval(of: .month, for: $0.createdAt)?.start ?? $0.createdAt
        }
        guard let firstMonth = byMonth.keys.min() else { return [] }
        let end = min(group.interval.end, calendar.dateInterval(of: .month, for: .now)?.end ?? group.interval.end)

        var result: [(interval: DateInterval, memories: [Memory])] = []
        var monthStart = firstMonth
        while monthStart < end, let interval = calendar.dateInterval(of: .month, for: monthStart) {
            result.append((interval: interval, memories: byMonth[monthStart] ?? []))
            monthStart = interval.end
        }
        return Array(result.reversed())   // Newest month first, like the rest of the timeline.
    }
}

private struct MonthTile: View {
    let interval: DateInterval
    let memories: [Memory]
    let action: () -> Void

    var body: some View {
        let name = interval.start.formatted(.dateTime.month(.abbreviated))
        if let cover = memories.first {
            Button(action: action) {
                MemoryThumbnail(memory: cover)
                    .aspectRatio(1, contentMode: .fit)
                    .overlay(alignment: .bottomLeading) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(name).font(.subheadline.weight(.bold))
                            Text("\(memories.count)").font(.caption2.weight(.medium)).opacity(0.85)
                        }
                        .foregroundStyle(.white)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(LinearGradient(colors: [.clear, .black.opacity(0.45)],
                                                   startPoint: .top, endPoint: .bottom))
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(PressableStyle(scale: 0.95))
            .accessibilityLabel("\(interval.start.formatted(.dateTime.month(.wide))), \(memories.count) photos")
        } else {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Theme.empty)
                .aspectRatio(1, contentMode: .fit)
                .overlay(alignment: .bottomLeading) {
                    Text(name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.muted)
                        .padding(8)
                }
                .accessibilityLabel("\(interval.start.formatted(.dateTime.month(.wide))), no photos")
        }
    }
}

// MARK: - Shared day tile

/// One day in a week strip or month calendar: the day's photo, or an empty
/// pastel slot.
private struct DayTile: View {
    let memory: Memory?
    let day: Date
    let isFuture: Bool
    let radius: CGFloat
    let aspect: CGFloat
    let showsNumber: Bool
    let action: () -> Void

    private var isToday: Bool { Calendar.current.isDateInToday(day) }
    private var number: String { day.formatted(.dateTime.day()) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        Group {
            if let memory {
                Button(action: action) {
                    MemoryThumbnail(memory: memory)
                        .aspectRatio(aspect, contentMode: .fit)
                        .overlay(alignment: .bottomLeading) {
                            if showsNumber {
                                Text(number)
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.white)
                                    .shadow(color: .black.opacity(0.5), radius: 2)
                                    .padding(4)
                            }
                        }
                        .clipShape(shape)
                }
                .buttonStyle(PressableStyle(scale: 0.9))
                .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).month(.wide).day()))
            } else {
                shape
                    .fill(Theme.empty.opacity(isFuture ? 0.45 : 1))
                    .aspectRatio(aspect, contentMode: .fit)
                    .overlay {
                        if showsNumber {
                            Text(number)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(Theme.muted.opacity(isFuture ? 0.5 : 1))
                        }
                    }
                    .accessibilityLabel("\(day.formatted(.dateTime.month(.wide).day())), no photo")
            }
        }
        .overlay {
            if isToday {
                shape.strokeBorder(Theme.accent, lineWidth: 2)
            }
        }
    }
}
