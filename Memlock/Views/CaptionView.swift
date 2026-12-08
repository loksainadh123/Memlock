import SwiftUI
import SwiftData

/// A photo waiting to be saved: from the camera or imported from the library.
struct PhotoDraft: Identifiable {
    let id = UUID()
    let image: UIImage
    var date: Date
    let isImported: Bool
}

/// Shown right after taking a photo: preview, optional caption, Save.
struct CaptionView: View {
    static let maxCaptionLength = 280

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var draft: PhotoDraft
    @State private var caption = ""
    @State private var isSaving = false
    @State private var confirmDiscard = false
    @State private var saveFailed = false

    init(draft: PhotoDraft) {
        _draft = State(initialValue: draft)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Image(uiImage: draft.image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: 360)
                        .listRowInsets(EdgeInsets())
                }

                Section("Caption") {
                    TextField("Add a caption (optional)", text: $caption, axis: .vertical)
                        .lineLimit(1...4)
                        .onChange(of: caption) { _, newValue in
                            if newValue.count > Self.maxCaptionLength {
                                caption = String(newValue.prefix(Self.maxCaptionLength))
                            }
                        }
                }

                // Imported photos may be from another day, so let the user fix the date.
                if draft.isImported {
                    Section {
                        DatePicker("Date", selection: $draft.date, in: ...Date.now)
                    }
                }
            }
            .navigationTitle("New Memory")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Discard") { confirmDiscard = true }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("Save") { Task { await save() } }
                    }
                }
            }
            .interactiveDismissDisabled()   // No accidental swipe-away losing the photo.
            .confirmationDialog("Discard this photo?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Discard Photo", role: .destructive) { dismiss() }
            }
            .alert("Couldn't save this photo", isPresented: $saveFailed) {
                Button("OK", role: .cancel) {}
            }
        }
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
        dismiss()
    }
}
