import SwiftUI
import UIKit
import AVFoundation

/// Wraps Apple's built-in camera screen (UIImagePickerController) for SwiftUI.
///
/// It already handles front/back switching, flash, focus and rotation, so it's
/// the most reliable option for v1. When your custom camera design is ready,
/// replace this file with an AVFoundation camera that also hands back a
/// `UIImage`: nothing else in the app has to change.
struct CameraPicker: UIViewControllerRepresentable {
    @Binding var image: UIImage?
    @Environment(\.dismiss) private var dismiss

    /// False in the Simulator, which has no camera.
    static var isAvailable: Bool {
        UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.cameraDevice = .rear   // The user can flip to the front camera in the camera UI.
        picker.delegate = context.coordinator
        // Photos taken here are NOT saved to the user's Photos library.
        // They only exist inside Memlock.
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    @MainActor
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let parent: CameraPicker

        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            parent.image = info[.originalImage] as? UIImage
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

/// Camera permission check. The system prompt shows the text from
/// `NSCameraUsageDescription` (set in the target's Info settings).
enum CameraPermission {
    static func request() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return true
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .video)
        default:
            return false   // Denied or restricted: the user must change it in Settings.
        }
    }
}
