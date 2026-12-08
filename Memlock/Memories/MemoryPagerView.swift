import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// Full-size photos you can swipe through, oldest on the left and newest on
/// the right (like Photos). Each page shows the date and caption.
struct MemoryPagerView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Memory.createdAt) private var memories: [Memory]

    @State private var selection: PersistentIdentifier?
    @State private var editing: Memory?
    @State private var confirmDelete = false
    private let startID: PersistentIdentifier
    private let zoomNamespace: Namespace.ID

    init(startingAt memory: Memory, zoomNamespace: Namespace.ID) {
        _selection = State(initialValue: memory.persistentModelID)
        startID = memory.persistentModelID
        self.zoomNamespace = zoomNamespace
    }

    private var current: Memory? {
        memories.first { $0.persistentModelID == selection }
    }

    var body: some View {
        TabView(selection: $selection) {
            ForEach(memories) { memory in
                MemoryPage(memory: memory) { editing = memory }
                    .tag(Optional(memory.persistentModelID))
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .background(Theme.background.ignoresSafeArea())
        // Opens by zooming out of the tapped card, and closes by zooming back into
        // whichever photo you swiped to. Swiping down also closes it, like Photos.
        .navigationTransition(.zoom(sourceID: selection ?? startID, in: zoomNamespace))
        .navigationTitle(current.map { $0.createdAt.formatted(.dateTime.month(.abbreviated).day().year()) } ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(Theme.background, for: .navigationBar)
        .toolbar {
            if let current, let data = current.imageData {
                ToolbarItem(placement: .topBarTrailing) {
                    let preview = ImageCache.shared.thumbnail(for: current).map { Image(uiImage: $0) } ?? Image(systemName: "photo")
                    ShareLink(item: SharedPhoto(data: data),
                              preview: SharePreview("Memlock photo", image: preview))
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Delete", systemImage: "trash") { confirmDelete = true }
            }
        }
        .sheet(item: $editing) { memory in
            CaptionEditor(memory: memory)
        }
        .confirmationDialog("Delete this memory?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive, action: deleteCurrent)
        } message: {
            Text("This photo will be removed from Memlock. This can't be undone.")
        }
    }

    /// Moves to a neighbor first, then deletes, so no page ever shows a deleted photo.
    private func deleteCurrent() {
        guard let memory = current, let index = memories.firstIndex(of: memory) else { return }
        let neighbor = index + 1 < memories.count ? memories[index + 1] : (index > 0 ? memories[index - 1] : nil)

        if let neighbor {
            withAnimation { selection = neighbor.persistentModelID }
        } else {
            dismiss()
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            modelContext.delete(memory)
            try? modelContext.save()
        }
    }
}

private struct MemoryPage: View {
    let memory: Memory
    let onEditCaption: () -> Void
    @Environment(BabyProfile.self) private var baby
    @State private var isZoomed = false

    var body: some View {
        if memory.isDeleted {
            Color.clear
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ZoomablePhoto(memory: memory, isZoomed: $isZoomed)
                        .aspectRatio(memory.aspectRatio, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                        .shadow(color: .black.opacity(0.1), radius: 14, y: 6)
                        .zIndex(1)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(memory.createdAt.formatted(.dateTime.weekday(.wide).month(.wide).day().year()))
                            .font(Theme.display(.title3, weight: .medium))
                            .foregroundStyle(Theme.ink)
                        HStack(spacing: 10) {
                            Text(memory.createdAt.formatted(date: .omitted, time: .shortened))
                            if !memory.placeName.isEmpty {
                                Label(memory.placeName, systemImage: "location.fill")
                                    .labelStyle(.titleAndIcon)
                                    .imageScale(.small)
                            }
                        }
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                        if let age = baby.fullAge(at: memory.createdAt) {
                            Label(age, systemImage: "leaf.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.accent)
                                .padding(.top, 4)
                        }
                    }
                    .padding(.horizontal, 4)

                    SaveToCameraRollButton(memory: memory)

                    Button(action: onEditCaption) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(memory.caption.isEmpty ? "Add a caption" : memory.caption)
                                .foregroundStyle(memory.caption.isEmpty ? Theme.muted : Theme.ink)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 12)
                            Image(systemName: "pencil")
                                .foregroundStyle(Theme.accent)
                        }
                        .cardStyle()
                    }
                    .buttonStyle(PressableStyle(scale: 0.98))
                    .accessibilityLabel(memory.caption.isEmpty ? "Add a caption" : "Caption: \(memory.caption). Edit")
                }
                .padding(20)
            }
            .scrollDisabled(isZoomed)
        }
    }
}

/// "Save to Camera Roll": copies the photo (with its date stamp) into Photos.
private struct SaveToCameraRollButton: View {
    let memory: Memory

    private enum Phase { case idle, saving, saved }
    @State private var phase = Phase.idle
    @State private var showDenied = false
    @State private var showFailed = false

    var body: some View {
        Button(action: save) {
            HStack(spacing: 8) {
                switch phase {
                case .idle:
                    Image(systemName: "arrow.down.to.line")
                    Text("Save to Camera Roll")
                case .saving:
                    ProgressView().tint(Theme.accent)
                    Text("Saving…")
                case .saved:
                    Image(systemName: "checkmark.circle.fill")
                    Text("Saved to Photos")
                }
            }
            .contentTransition(.opacity)
        }
        .buttonStyle(SecondaryButtonStyle())
        .disabled(phase != .idle || memory.imageData == nil)
        .sensoryFeedback(.success, trigger: phase) { _, new in new == .saved }
        .photoSaveAlerts(denied: $showDenied, failed: $showFailed)
    }

    private func save() {
        guard let data = memory.imageData else { return }
        let date = memory.createdAt
        withAnimation(.smooth) { phase = .saving }
        Task {
            let outcome = await PhotoLibrarySaver.save(jpeg: data, takenAt: date)
            switch outcome {
            case .saved:
                withAnimation(.smooth) { phase = .saved }
                try? await Task.sleep(for: .seconds(2.5))
                withAnimation(.smooth) { phase = .idle }
            case .denied:
                phase = .idle
                showDenied = true
            case .failed:
                phase = .idle
                showFailed = true
            }
        }
    }
}

/// Small sheet for writing or changing a caption.
private struct CaptionEditor: View {
    let memory: Memory
    @Environment(\.dismiss) private var dismiss
    @State private var text: String

    init(memory: Memory) {
        self.memory = memory
        _text = State(initialValue: memory.caption)
    }

    var body: some View {
        NavigationStack {
            VStack {
                TextField("What made this day special?", text: $text, axis: .vertical)
                    .lineLimit(3...8)
                    .foregroundStyle(Theme.ink)
                    .cardStyle()
                Spacer()
            }
            .padding(20)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Caption")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if !memory.isDeleted {
                            memory.caption = String(text.trimmingCharacters(in: .whitespacesAndNewlines)
                                .prefix(ReviewView.maxCaptionLength))
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium])
        .presentationBackground(Theme.background)
    }
}

/// Lets the share sheet send the stored JPEG without decoding it first.
struct SharedPhoto: Transferable {
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .jpeg) { $0.data }
    }
}
