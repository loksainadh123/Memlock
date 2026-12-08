import SwiftUI
import SwiftData
import PhotosUI

/// The Memories tab. Pinch in to zoom out from Days → Weeks → Months → Years,
/// pinch out to go back, just like the iPhone Photos app.
struct MemoriesScreen: View {
    var openCamera: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Memory.createdAt, order: .reverse) private var memories: [Memory]

    @AppStorage(Prefs.memoriesZoomLevel) private var levelRaw = ZoomLevel.day.rawValue
    @State private var position = ScrollPosition(idType: String.self)
    @State private var pinchScale: CGFloat = 1
    @State private var path: [Memory] = []

    @State private var libraryItem: PhotosPickerItem?
    @State private var draft: PhotoDraft?
    @State private var isImporting = false
    @State private var pendingDelete: Memory?
    @State private var timelapse: TimelapseRequest?
    @State private var showSavedToPhotos = false
    @State private var photosDenied = false
    @State private var photosFailed = false
    @AppStorage(Prefs.dismissedRecap) private var dismissedRecap = ""
    @Namespace private var zoomNamespace

    private var level: ZoomLevel { ZoomLevel(rawValue: levelRaw) ?? .day }
    private var groups: [MemoryGroup] { MemoryGrouping.groups(memories, level: level) }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 14) {
                header
                if memories.isEmpty {
                    emptyState
                } else {
                    ZoomLevelPicker(selection: level) { change(to: $0, focus: nil) }
                        .padding(.horizontal, 20)
                    timeline
                }
            }
            .padding(.top, 8)
            .background(Theme.background.ignoresSafeArea())
            .statusBarBacking()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Memory.self) { memory in
                MemoryPagerView(startingAt: memory, zoomNamespace: zoomNamespace)
            }
        }
        .fullScreenCover(item: $draft) { draft in
            ReviewView(draft: draft)
        }
        .sheet(item: $timelapse) { request in
            TimelapseView(request: request)
        }
        .onChange(of: libraryItem) {
            Task { await importLibraryPhoto() }
        }
        .overlay {
            if isImporting {
                ProgressView("Loading photo…")
                    .padding(20)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
        }
        .confirmationDialog("Delete this memory?", isPresented: deleteDialogShown, titleVisibility: .visible,
                            presenting: pendingDelete) { memory in
            Button("Delete", role: .destructive) {
                modelContext.delete(memory)
                try? modelContext.save()
            }
        } message: { _ in
            Text("This photo will be removed from Memlock. This can't be undone.")
        }
        .overlay(alignment: .bottom) {
            if showSavedToPhotos {
                Label("Saved to Photos", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Theme.accent, in: Capsule())
                    .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
                    .padding(.bottom, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .task(id: showSavedToPhotos) {
            guard showSavedToPhotos else { return }
            try? await Task.sleep(for: .seconds(2))
            withAnimation(.easeOut) { showSavedToPhotos = false }
        }
        .sensoryFeedback(.success, trigger: showSavedToPhotos) { _, new in new }
        .photoSaveAlerts(denied: $photosDenied, failed: $photosFailed)
        .sensoryFeedback(.selection, trigger: levelRaw)
    }

    // MARK: Header

    private var header: some View {
        ScreenHeader(title: "Memories", subtitle: subtitle) {
            // PhotosPicker runs outside the app, so it needs no photo-library permission.
            PhotosPicker(selection: $libraryItem, matching: .images) {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 44, height: 44)
                    .background(Theme.card, in: Circle())
            }
            .accessibilityLabel("Add from Library")
        }
        .padding(.horizontal, 20)
    }

    private var subtitle: String? {
        guard !memories.isEmpty else { return nil }
        return memories.count == 1 ? "1 memory" : "\(memories.count) memories"
    }

    // MARK: Timeline

    private var timeline: some View {
        let actions = MemoriesActions(
            zoomIn: { newLevel, period in change(to: newLevel, focus: period) },
            delete: { pendingDelete = $0 },
            saveToPhotos: { saveToPhotos($0) },
            timelapse: { group in
                let month = MonthRecap(interval: group.interval, memories: group.memories)
                timelapse = TimelapseRequest(title: month.title, interval: group.interval,
                                             memories: month.timelapseMemories)
            },
            zoomNamespace: zoomNamespace
        )
        return ScrollView {
            LazyVStack(spacing: level == .day ? 28 : 16) {
                if let recap = MonthRecap.lastMonth(from: memories), recap.id != dismissedRecap {
                    MonthlyRecapCard(
                        recap: recap,
                        onPlay: {
                            timelapse = TimelapseRequest(title: recap.title, interval: recap.interval,
                                                         memories: recap.timelapseMemories)
                        },
                        onOpen: { change(to: .month, focus: recap.interval) },
                        onDismiss: { withAnimation(.smooth) { dismissedRecap = recap.id } }
                    )
                    .padding(.horizontal, 16)
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
                }
                ForEach(groups) { group in
                    // The padding goes inside the id'd view so each scroll target is
                    // full width. Otherwise scrolling to one shifts the page sideways.
                    groupView(group, actions: actions)
                        .padding(.horizontal, 16)
                        .id(group.id)
                }
            }
            .scrollTargetLayout()
            // A little live stretch while pinching, so the gesture feels connected.
            .scaleEffect(1 + (min(max(pinchScale, 0.8), 1.2) - 1) * 0.25, anchor: .top)
            .padding(.top, 4)
            .padding(.bottom, 24)
            .id(level)   // A fresh layout per level, so the switch animates as a whole.
            .transition(.asymmetric(
                insertion: .opacity.combined(with: .scale(scale: 0.96, anchor: .top)),
                removal: .opacity
            ))
        }
        .scrollPosition($position, anchor: .top)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .simultaneousGesture(
            MagnifyGesture()
                .onChanged { pinchScale = $0.magnification }
                .onEnded { value in
                    let scale = value.magnification
                    if scale < 0.85, let coarser = level.coarser {
                        change(to: coarser, focus: nil)
                    } else if scale > 1.18, let finer = level.finer {
                        change(to: finer, focus: nil)
                    }
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { pinchScale = 1 }
                }
        )
    }

    @ViewBuilder
    private func groupView(_ group: MemoryGroup, actions: MemoriesActions) -> some View {
        switch group.level {
        case .day: DayGroupView(group: group, actions: actions)
        case .week: WeekGroupView(group: group, actions: actions)
        case .month: MonthGroupView(group: group, actions: actions)
        case .year: YearGroupView(group: group, actions: actions)
        }
    }

    /// Long-press → Save to Camera Roll.
    private func saveToPhotos(_ memory: Memory) {
        guard let data = memory.imageData else { return }
        let date = memory.createdAt
        Task {
            switch await PhotoLibrarySaver.save(jpeg: data, takenAt: date) {
            case .saved: withAnimation(.spring) { showSavedToPhotos = true }
            case .denied: photosDenied = true
            case .failed: photosFailed = true
            }
        }
    }

    /// Switches level and keeps your place: the new view scrolls to the period
    /// you were looking at (or tapped).
    private func change(to newLevel: ZoomLevel, focus: DateInterval?) {
        guard newLevel != level else { return }
        let visibleID = position.viewID(type: String.self)
        let anchor = focus ?? groups.first { $0.id == visibleID }?.interval

        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
            levelRaw = newLevel.rawValue
        }

        let newGroups = MemoryGrouping.groups(memories, level: newLevel)
        guard let anchor, let target = newGroups.first(where: { $0.interval.overlaps(anchor) }) else {
            position.scrollTo(edge: .top)
            return
        }
        // Wait one frame so the new layout exists before scrolling.
        Task { @MainActor in
            await Task.yield()
            position.scrollTo(id: target.id, anchor: .top)
        }
    }

    // MARK: Empty state

    private var emptyState: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "leaf.fill")
                .font(.system(size: 36))
                .foregroundStyle(Theme.accent)
                .frame(width: 92, height: 92)
                .background(Theme.panel.opacity(0.6), in: Circle())
            VStack(spacing: 8) {
                Text("No memories yet")
                    .font(Theme.display(.title2, weight: .medium))
                    .foregroundStyle(Theme.ink)
                Text("Take today's photo and it will appear here. One a day becomes a story.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
            }
            VStack(spacing: 10) {
                Button("Open Camera", action: openCamera)
                    .buttonStyle(PrimaryButtonStyle())
                PhotosPicker(selection: $libraryItem, matching: .images) {
                    Text("Add from Library")
                }
                .buttonStyle(SecondaryButtonStyle())
            }
            .padding(.top, 6)
            Spacer()
            Spacer()
        }
        .padding(.horizontal, 32)
    }

    // MARK: Helpers

    private var deleteDialogShown: Binding<Bool> {
        Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })
    }

    private func importLibraryPhoto() async {
        guard let item = libraryItem else { return }
        libraryItem = nil
        isImporting = true
        defer { isImporting = false }
        guard
            let data = try? await item.loadTransferable(type: Data.self),
            let image = UIImage(data: data)
        else { return }
        draft = PhotoDraft(
            image: image,
            date: ImageProcessor.captureDate(from: data) ?? .now,
            isImported: true,
            sourceLocation: ImageProcessor.captureLocation(from: data)
        )
    }
}

/// Days | Weeks | Months | Years, with a sliding olive highlight.
private struct ZoomLevelPicker: View {
    let selection: ZoomLevel
    let onSelect: (ZoomLevel) -> Void
    @Namespace private var highlight

    var body: some View {
        HStack(spacing: 2) {
            ForEach(ZoomLevel.allCases) { level in
                let isSelected = level == selection
                Button {
                    onSelect(level)
                } label: {
                    Text(level.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isSelected ? Theme.onAccent : Theme.ink.opacity(0.7))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(Theme.accent)
                                    .matchedGeometryEffect(id: "highlight", in: highlight)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Theme.card, in: Capsule())
    }
}
