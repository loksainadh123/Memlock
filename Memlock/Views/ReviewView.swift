import SwiftUI
import SwiftData
import CoreLocation

/// A photo waiting to be saved: from the camera or imported from the library.
struct PhotoDraft: Identifiable {
    let id = UUID()
    let image: UIImage
    var date: Date
    let isImported: Bool
    /// City for the stamp, e.g. "Boston, MA". Filled in later if it isn't known yet.
    var place: String? = nil
    /// GPS position read from an imported photo, used only to look up `place`.
    var sourceLocation: CLLocation? = nil
}

/// Shown right after taking (or importing) a photo: preview, optional caption, Save.
struct ReviewView: View {
    static let maxCaptionLength = 280

    /// Called with the saved photo (stamped, if the stamp is on).
    var onSaved: (UIImage) -> Void = { _ in }

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(LocationService.self) private var location
    @AppStorage(Prefs.stampPhotos) private var stampEnabled = true

    @State private var draft: PhotoDraft
    @State private var caption = ""
    @State private var isSaving = false
    @State private var confirmDiscard = false
    @State private var saveFailed = false
    /// The photo with its stamp drawn on, exactly as it will be saved.
    @State private var stampedPreview: UIImage?
    @FocusState private var captionFocused: Bool

    init(draft: PhotoDraft, onSaved: @escaping (UIImage) -> Void = { _ in }) {
        _draft = State(initialValue: draft)
        self.onSaved = onSaved
    }

    private var title: String {
        if Calendar.current.isDateInToday(draft.date) { return "Today's memory" }
        return draft.date.formatted(.dateTime.month(.wide).day().year())
    }

    /// The stamp for this photo, or nil if stamping is off.
    /// Without location access only the date and time are shown.
    private var stamp: PhotoStamp? {
        guard stampEnabled else { return nil }
        return PhotoStamp(date: draft.date, place: location.isAuthorized ? draft.place : nil)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(uiImage: stampedPreview ?? draft.image)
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
        .task(id: stamp) {
            guard let stamp else { stampedPreview = nil; return }
            stampedPreview = await ImageProcessor.stampedPreview(draft.image, stamp: stamp)
        }
        .task { await fillInPlace() }
        // A fresh camera photo may be taken a moment before the city is known.
        .onChange(of: location.currentCity) { _, city in
            if !draft.isImported, draft.place == nil { draft.place = city }
        }
    }

    /// Camera photos use the phone's current city; imported photos use their own GPS data.
    private func fillInPlace() async {
        guard draft.place == nil, location.isAuthorized else { return }
        if draft.isImported {
            if let source = draft.sourceLocation {
                draft.place = await LocationService.city(for: source)
            }
        } else {
            location.start()
            draft.place = location.currentCity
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

        guard let output = await ImageProcessor.process(draft.image, stamp: stamp) else {
            saveFailed = true
            return
        }

        let memory = Memory(
            createdAt: draft.date,
            caption: caption.trimmingCharacters(in: .whitespacesAndNewlines),
            placeName: location.isAuthorized ? (draft.place ?? "") : "",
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
        onSaved(stampedPreview ?? draft.image)
        dismiss()
    }
}
