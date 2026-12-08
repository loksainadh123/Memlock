import SwiftUI

/// Shown at the top of Memories early in a month: last month at a glance,
/// with a button to play it as a time-lapse.
struct MonthlyRecapCard: View {
    let recap: MonthRecap
    var onPlay: () -> Void
    var onOpen: () -> Void
    var onDismiss: () -> Void

    @Environment(BabyProfile.self) private var baby

    private var collage: [Memory] {
        let picks = recap.timelapseMemories
        guard picks.count > 4 else { return picks }
        // Spread across the month: first, two from the middle, last.
        let last = picks.count - 1
        return [0, last / 3, (last * 2) / 3, last].map { picks[$0] }
    }

    private var babyLine: String? {
        guard baby.hasProfile, let age = baby.age(at: recap.interval.end.addingTimeInterval(-1)) else { return nil }
        let name = baby.name.isEmpty ? "Your baby" : baby.name
        return "\(name) was \(age) at the end of \(recap.monthName)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Your \(recap.monthName) recap")
                        .font(Theme.display(.title3, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    if let babyLine {
                        Text(babyLine)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                    }
                }
                Spacer()
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.muted)
                        .frame(width: 30, height: 30)
                        .background(Theme.background.opacity(0.7), in: Circle())
                }
                .accessibilityLabel("Hide recap")
            }

            Button(action: onOpen) {
                HStack(spacing: 6) {
                    ForEach(collage) { memory in
                        MemoryThumbnail(memory: memory)
                            .aspectRatio(3 / 4, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous))
                    }
                }
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Open \(recap.title)")

            HStack(spacing: 18) {
                stat(value: "\(recap.capturedDays.count)", label: "of \(recap.dayCount) days")
                stat(value: "\(recap.longestStreak)", label: "day best streak")
                Spacer()
            }

            Button(action: onPlay) {
                Label("Play Time-lapse", systemImage: "play.fill")
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .cardStyle(padding: 16)
    }

    private func stat(value: String, label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(value)
                .font(Theme.display(.title2, weight: .semibold))
                .foregroundStyle(Theme.ink)
            Text(label)
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
        .accessibilityElement(children: .combine)
    }
}
