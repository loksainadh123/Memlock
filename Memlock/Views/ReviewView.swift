import SwiftUI
import SwiftData

/// A photo waiting to be saved: from the camera or imported from the library.
struct PhotoDraft: Identifiable {
    let id = UUID()
    let image: UIImage
    var date: Date
    let isImported: Bool
}

/// Shown right after taking (or importing) a photo: preview, optional caption, Save.
struct ReviewView: View {
    static let maxCaptionLength = 280

    var onSaved: () -> Void = {}

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var draft: PhotoDraft
    @State private var caption = ""
    @State private var isSaving = false
    @State private var confirmDiscard = false
    @State private var saveFailed = false
    @FocusState private var captionFocused: Bool

    init(draft: PhotoDraft, onSaved: @escaping () -> Void = {}) {
        _draft = State(initialValue: draft)
        self.onSaved = onSaved
    }

    private var title: String {
        if Calendar.current.isDateInToday(draft.date) { return "Today's memory" }
        return draft.date.formatted(.dateTime.month(.wide).day().year())
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(uiImage: draft.image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                    .frame(maxHeight: 470)
                    .shadow(color: .black.opacity(0.12), radius: 16, y: 8)
                    .padding(.top, 4)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Caption")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.muted)
                    TextField("What made today special?", text: $caption, axis: .vertical)
                        .lineLimit(1...5)
                        .focused($captionFocused)
                        .foregroundStyle(Theme.ink)
                        .onChange(of: caption) { _, newValue in
                            if newValue.count > Self.maxCaptionLength {
                                caption = String(newValue.prefix(Self.maxCaptionLength))
                            }
                        }
                    if !caption.isEmpty {
                        Text("\(caption.count)/\(Self.maxCaptionLength)")
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
                .cardStyle()
                .contentShape(Rectangle())
                .onTapGesture { captionFocused = true }

                // Imported photos may be from another day, so let the user fix the date.
                if draft.isImported {
                    DatePicker("Date", selection: $draft.date, in: ...Date.now)
                        .foregroundStyle(Theme.ink)
                        .cardStyle(padding: 14)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .top, spacing: 8) { header }
        .safeAreaInset(edge: .bottom, spacing: 0) { saveBar }
        .interactiveDismissDisabled()
        .confirmationDialog("Discard this photo?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard Photo", role: .destructive) { dismiss() }
        }
        .alert("Couldn't save this photo", isPresented: $saveFailed) {
            Button("OK", role: .cancel) {}
        }
    }

    private var header: some View {
        ZStack {
            Text(title)
                .font(Theme.display(.title3, weight: .medium))
                .foregroundStyle(Theme.ink)
            HStack {
                Button(draft.isImported ? "Cancel" : "Retake") {
                    // Only ask if there's something to lose.
                    if caption.isEmpty { dismiss() } else { confirmDiscard = true }
                }
                .font(.body.weight(.medium))
                .foregroundStyle(Theme.accent)
                Spacer()
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(Theme.background)
    }

    private var saveBar: some View {
        Button {
            Task { await save() }
        } label: {
            if isSaving {
                ProgressView().tint(Theme.onAccent)
            } else {
                Label("Save memory", systemImage: "leaf.fill")
            }
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(isSaving)
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(Theme.background)
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }

        guard let output = await ImageProcessor.process(draft.image) else {
            saveFailed = true
            return
        }

        let memory = Memory(
            createdAt: draft.date,
            caption: caption.trimmingCharacters(in: .whitespacesAndNewlines),
            imageData: output.fullData,
            thumbnailData: output.thumbnailData
        )
        modelContext.insert(memory)

        do {
            try modelContext.save()
        } catch {
            modelContext.delete(memory)
            saveFailed = true
            return
        }

        if Calendar.current.isDateInToday(draft.date) {
            ReminderScheduler.didCaptureToday()
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        onSaved()
        dismiss()
    }
}
