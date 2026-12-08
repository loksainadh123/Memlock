import SwiftUI
import SwiftData
import PhotosUI

/// The main screen: every memory, grouped by day, newest first.
struct MemoriesView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @Environment(AppRouter.self) private var router

    @Query(sort: \Memory.createdAt, order: .reverse) private var memories: [Memory]
    @AppStorage(Prefs.remindersEnabled) private var remindersEnabled = false

    @State private var showCamera = false
    @State private var cameraImage: UIImage?
    @State private var draft: PhotoDraft?
    @State private var libraryItem: PhotosPickerItem?
    @State private var showSettings = false
    @State private var showCameraDenied = false
    @State private var isImporting = false

    var body: some View {
        NavigationStack {
            Group {
                if memories.isEmpty {
                    emptyState
                } else {
                    timeline
                }
            }
            .navigationTitle("Memlock")
            .navigationDestination(for: Memory.self) { memory in
                MemoryDetailView(memory: memory)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Settings", systemImage: "gearshape") { showSettings = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    // PhotosPicker runs outside the app, so it needs no photo-library permission.
                    PhotosPicker(selection: $libraryItem, matching: .images) {
                        Label("Add from Library", systemImage: "photo.badge.plus")
                    }
                }
            }
            .safeAreaInset(edge: .bottom) { captureButton }
            .overlay {
                if isImporting {
                    ProgressView("Loading photo…")
                        .padding()
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
        // Step 1: camera. When it closes with a photo, step 2: caption sheet.
        .fullScreenCover(isPresented: $showCamera, onDismiss: showCaptionForCameraPhoto) {
            CameraPicker(image: $cameraImage)
                .ignoresSafeArea()
        }
        .sheet(item: $draft) { draft in
            CaptionView(draft: draft)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .onChange(of: libraryItem) {
            Task { await importLibraryPhoto() }
        }
        // A reminder notification was tapped.
        .onChange(of: router.openCameraRequested, initial: true) { _, requested in
            guard requested else { return }
            router.openCameraRequested = false
            Task { await openCamera() }
        }
        .alert("Camera access is off", isPresented: $showCameraDenied) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Allow camera access for Memlock in Settings to take photos.")
        }
    }

    // MARK: Pieces of the screen

    private var timeline: some View {
        List {
            ForEach(memoriesByDay, id: \.day) { group in
                Section(Self.dayTitle(for: group.day)) {
                    ForEach(group.memories) { memory in
                        NavigationLink(value: memory) {
                            MemoryRow(memory: memory)
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets {
                            modelContext.delete(group.memories[index])
                        }
                    }
                }
            }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No memories yet", systemImage: "photo.stack")
        } description: {
            Text("Take your first photo to start your timeline.")
        } actions: {
            if !remindersEnabled {
                Button("Turn On Daily Reminders") {
                    Task { _ = await ReminderScheduler.enable() }
                }
            }
        }
    }

    private var captureButton: some View {
        Button {
            Task { await openCamera() }
        } label: {
            Label(CameraPicker.isAvailable ? "Take a Photo" : "Camera Not Available",
                  systemImage: "camera.fill")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(!CameraPicker.isAvailable)
        .padding()
    }

    // MARK: Data helpers

    /// Groups the (already newest-first) memories by calendar day.
    private var memoriesByDay: [(day: Date, memories: [Memory])] {
        let calendar = Calendar.current
        let groups = Dictionary(grouping: memories) { calendar.startOfDay(for: $0.createdAt) }
        return groups.keys.sorted(by: >).map { (day: $0, memories: groups[$0] ?? []) }
    }

    private static func dayTitle(for day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(date: .complete, time: .omitted)
    }

    // MARK: Actions

    private func openCamera() async {
        guard CameraPicker.isAvailable else { return }
        if await CameraPermission.request() {
            showCamera = true
        } else {
            showCameraDenied = true
        }
    }

    private func showCaptionForCameraPhoto() {
        guard let image = cameraImage else { return }
        cameraImage = nil
        draft = PhotoDraft(image: image, date: .now, isImported: false)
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
            isImported: true
        )
    }
}

/// One row in the timeline: thumbnail, caption, time.
struct MemoryRow: View {
    let memory: Memory

    var body: some View {
        HStack(spacing: 12) {
            Color.secondary.opacity(0.15)
                .frame(width: 72, height: 72)
                .overlay {
                    if let data = memory.thumbnailData, let thumbnail = UIImage(data: data) {
                        Image(uiImage: thumbnail)
                            .resizable()
                            .scaledToFill()
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 4) {
                Text(memory.caption.isEmpty ? "No caption" : memory.caption)
                    .foregroundStyle(memory.caption.isEmpty ? .secondary : .primary)
                    .lineLimit(2)
                Text(memory.createdAt, style: .time)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
