import AVKit
import SwiftUI

/// What to turn into a video: a month (from the recap card or a month group).
struct TimelapseRequest: Identifiable {
    let id = UUID()
    let title: String
    let interval: DateInterval
    /// Oldest first, one per day.
    let memories: [Memory]
}

/// Builds the time-lapse, then plays it on a loop with a Share button
/// (the share sheet includes Save Video).
struct TimelapseView: View {
    let request: TimelapseRequest

    @Environment(\.dismiss) private var dismiss
    @Environment(BabyProfile.self) private var baby
    @State private var progress = 0.0
    @State private var videoURL: URL?
    @State private var failed = false
    @State private var player = LoopingPlayer()

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if let videoURL {
                    VideoPlayer(player: player.player)
                        .aspectRatio(3 / 4, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                        .onAppear { player.play(videoURL) }
                        .onDisappear { player.stop() }
                    ShareLink(item: videoURL) {
                        Label("Share or Save Video", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    Text("\(request.memories.count) photos · stays on your iPhone until you share it")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                } else if failed {
                    Spacer()
                    ContentUnavailableView("Couldn't make the video", systemImage: "exclamationmark.triangle",
                                           description: Text("Please try again."))
                    Spacer()
                } else {
                    Spacer()
                    VStack(spacing: 16) {
                        Image(systemName: "film.stack")
                            .font(.system(size: 40))
                            .foregroundStyle(Theme.accent)
                            .symbolEffect(.pulse)
                        Text("Making your time-lapse…")
                            .font(Theme.display(.title3, weight: .medium))
                            .foregroundStyle(Theme.ink)
                        ProgressView(value: progress)
                            .tint(Theme.accent)
                            .frame(maxWidth: 240)
                    }
                    Spacer()
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle(request.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .task { await build() }
    }

    private var subtitle: String {
        let end = min(request.interval.end.addingTimeInterval(-1), .now)
        guard let age = baby.age(at: end) else { return "" }
        return baby.name.isEmpty ? age : "\(baby.name) · \(age)"
    }

    private func build() async {
        guard videoURL == nil else { return }
        let photos: [TimelapseMaker.Photo] = request.memories.compactMap { memory in
            guard let data = memory.imageData ?? memory.thumbnailData else { return nil }
            var label = memory.createdAt.formatted(.dateTime.month(.abbreviated).day())
            if let age = baby.age(at: memory.createdAt) { label += " · \(age)" }
            return TimelapseMaker.Photo(data: data, label: label)
        }
        let title = request.title
        let subtitle = subtitle
        do {
            let job = Task.detached(priority: .userInitiated) {
                try await TimelapseMaker.make(photos: photos, title: title, subtitle: subtitle) { value in
                    Task { @MainActor in progress = value }
                }
            }
            // Closing the sheet stops the work.
            let url = try await withTaskCancellationHandler {
                try await job.value
            } onCancel: {
                job.cancel()
            }
            withAnimation(.smooth) { videoURL = url }
        } catch is CancellationError {
        } catch {
            failed = true
        }
    }
}

/// Plays a file over and over.
@Observable
final class LoopingPlayer {
    let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?

    func play(_ url: URL) {
        guard looper == nil else { return }
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        player.isMuted = true
        player.play()
    }

    func stop() {
        player.pause()
    }
}
