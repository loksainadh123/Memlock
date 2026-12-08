import SwiftUI
import WidgetKit

/// Home Screen widget: today's photo (or a nudge to take it) and the streak.
struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TodayWidget", provider: MemlockProvider()) { entry in
            TodayWidgetView(entry: entry)
        }
        .configurationDisplayName("Today's Memory")
        .description("Your latest photo, your streak, and one tap to the camera.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct TodayWidgetView: View {
    let entry: MemlockEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if family == .systemMedium { medium } else { small }
        }
        .widgetURL(.memlockCamera)
    }

    // MARK: Small: the photo fills the widget

    private var small: some View {
        VStack(alignment: .leading, spacing: 3) {
            if entry.photo == nil {
                Image(systemName: "leaf.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Theme.leaf)
                    .rotationEffect(.degrees(-20))
            }
            Spacer(minLength: 0)
            Text(entry.capturedToday ? "Today ✓" : "Today's\nmemory")
                .font(Theme.display(.headline, weight: .semibold))
                .foregroundStyle(entry.photo == nil ? Theme.ink : Theme.cream)
            StreakLabel(streak: entry.streak, onPhoto: entry.photo != nil)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(for: .widget) {
            if let photo = entry.photo {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFill()
                    .overlay {
                        LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
                    }
            } else {
                Theme.background
            }
        }
    }

    // MARK: Medium: photo on the left, details on the right

    private var medium: some View {
        HStack(spacing: 14) {
            Group {
                if let photo = entry.photo {
                    Image(uiImage: photo)
                        .resizable()
                        .scaledToFill()
                } else {
                    Theme.panel.opacity(0.6)
                        .overlay {
                            Image(systemName: "camera.fill")
                                .font(.system(size: 26, weight: .medium))
                                .foregroundStyle(Theme.accent)
                        }
                }
            }
            .frame(width: 118, height: 118)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(entry.snapshot.babyName.isEmpty ? "Memlock" : entry.snapshot.babyName)
                    .font(Theme.display(.title2, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                if let age = entry.age {
                    Text(age)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                }
                Spacer(minLength: 0)
                Text(entry.capturedToday ? "Today's memory saved ✓" : "Take today's memory")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.ink)
                StreakLabel(streak: entry.streak, onPhoto: false)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .containerBackground(Theme.background, for: .widget)
    }
}

private struct StreakLabel: View {
    let streak: Int
    let onPhoto: Bool

    var body: some View {
        Label(streak > 0 ? "\(streak)-day streak" : "Start a streak", systemImage: "leaf.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(onPhoto ? Theme.cream.opacity(0.9) : Theme.accent)
            .labelStyle(.titleAndIcon)
    }
}
