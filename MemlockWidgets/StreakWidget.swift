import SwiftUI
import WidgetKit

/// Lock Screen widgets: the streak, and whether today's photo is done.
struct StreakWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "StreakWidget", provider: MemlockProvider()) { entry in
            StreakWidgetView(entry: entry)
                .containerBackground(for: .widget) { Color.clear }
                .widgetURL(.memlockCamera)
        }
        .configurationDisplayName("Memlock Streak")
        .description("Your daily photo streak on the Lock Screen.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct StreakWidgetView: View {
    let entry: MemlockEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: entry.capturedToday ? "checkmark" : "leaf.fill")
                        .font(.system(size: 12, weight: .bold))
                    Text("\(entry.streak)")
                        .font(.system(.title2, design: .serif, weight: .semibold))
                        .minimumScaleFactor(0.6)
                }
            }
            .accessibilityLabel("\(entry.streak) day streak")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Label(entry.streak > 0 ? "\(entry.streak)-day streak" : "Start a streak", systemImage: "leaf.fill")
                    .font(.headline)
                    .widgetAccentable()
                Text(entry.capturedToday ? "Today's memory saved" : "Take today's memory")
                    .font(.caption)
                if let age = entry.age {
                    Text([entry.snapshot.babyName, age].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default:
            Label(entry.capturedToday ? "Today's memory ✓" : "\(entry.streak)-day streak", systemImage: "leaf.fill")
        }
    }
}
