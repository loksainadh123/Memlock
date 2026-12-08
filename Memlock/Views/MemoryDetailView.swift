import SwiftUI
import SwiftData

/// Full-size photo with an editable caption, share and delete.
struct MemoryDetailView: View {
    @Bindable var memory: Memory

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var fullImage: UIImage?
    @State private var confirmDelete = false
    @State private var deleteOnDisappear = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Group {
                    if let fullImage {
                        Image(uiImage: fullImage)
                            .resizable()
                            .scaledToFit()
                    } else {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 300)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))

                Text(memory.createdAt.formatted(date: .long, time: .shortened))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                // Edits save automatically: @Bindable writes straight into SwiftData.
                TextField("Add a caption", text: $memory.caption, axis: .vertical)
                    .lineLimit(1...6)
                    .textFieldStyle(.roundedBorder)
            }
            .padding()
        }
        .navigationTitle(memory.createdAt.formatted(date: .abbreviated, time: .omitted))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let fullImage {
                ToolbarItem(placement: .topBarTrailing) {
                    let image = Image(uiImage: fullImage)
                    ShareLink(item: image, preview: SharePreview("Memlock photo", image: image))
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Delete", systemImage: "trash", role: .destructive) { confirmDelete = true }
            }
        }
        .confirmationDialog("Delete this memory?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                // Leave the screen first, then delete, so the view never shows a deleted object.
                deleteOnDisappear = true
                dismiss()
            }
        } message: {
            Text("This photo will be removed from Memlock. This can't be undone.")
        }
        .onDisappear {
            if deleteOnDisappear { modelContext.delete(memory) }
        }
        .task {
            // Decode the large image before showing it, so scrolling stays smooth.
            guard let data = memory.imageData, let image = UIImage(data: data) else { return }
            fullImage = await image.byPreparingForDisplay() ?? image
        }
    }
}
