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

    init(startingAt memory: Memory) {
        _selection = State(initialValue: memory.persistentModelID)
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

    var body: some View {
        if memory.isDeleted {
            Color.clear
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    MemoryPhoto(memory: memory, maxPixel: 2048, contentMode: .fit)
                        .aspectRatio(memory.aspectRatio, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                        .shadow(color: .black.opacity(0.1), radius: 14, y: 6)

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
                    }
                    .padding(.horizontal, 4)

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
