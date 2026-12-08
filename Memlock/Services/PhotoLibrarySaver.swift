import Photos

/// Copies a memory into the iPhone's Photos app. Uses "add only" access, so
/// Memlock can add photos but never see the rest of the library.
///
/// `nonisolated` on purpose: Photos runs the `performChanges` block on its own
/// queue, and a main-actor closure there would crash.
nonisolated enum PhotoLibrarySaver {
    enum Outcome: Sendable { case saved, denied, failed }

    static func save(jpeg data: Data, takenAt date: Date) async -> Outcome {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { return .denied }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .photo, data: data, options: nil)
                // Files it under the day it was taken, not the day it was saved.
                request.creationDate = date
            }
            return .saved
        } catch {
            return .failed
        }
    }
}

import SwiftUI

extension View {
    /// The two messages shown when saving to Photos doesn't work.
    /// Shared by the photo viewer button and the long-press menu.
    func photoSaveAlerts(denied: Binding<Bool>, failed: Binding<Bool>) -> some View {
        modifier(PhotoSaveAlerts(denied: denied, failed: failed))
    }
}

private struct PhotoSaveAlerts: ViewModifier {
    @Binding var denied: Bool
    @Binding var failed: Bool
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content
            .alert("Allow Memlock to add photos", isPresented: $denied) {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("To save to your camera roll, turn on Photos access for Memlock in Settings. Memlock can only add photos, never see your library.")
            }
            .alert("Couldn't save the photo", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Please try again.")
            }
    }
}
