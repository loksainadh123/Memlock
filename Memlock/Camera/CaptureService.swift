import AVFoundation
import UIKit

/// What the UI needs to know about the active camera.
nonisolated struct CameraInfo: Sendable, Equatable {
    var position: AVCaptureDevice.Position
    var hasFlash: Bool
    /// The zoom factor that looks like "1×" to the user. On iPhones with an
    /// ultra-wide lens the camera starts at 0.5×, so 1× is a higher raw factor.
    var baseZoom: CGFloat
    var minZoom: CGFloat
    var maxZoom: CGFloat
}

enum CameraError: Error {
    case notRunning, captureFailed
}

/// Owns the AVFoundation capture session. All work happens on a private serial
/// queue because starting a session or switching lenses can take a moment and
/// must never block the UI.
nonisolated final class CaptureService: NSObject, @unchecked Sendable {
    let session = AVCaptureSession()

    private let queue = DispatchQueue(label: "memlock.camera.session")
    private let photoOutput = AVCapturePhotoOutput()
    private var input: AVCaptureDeviceInput?
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var isConfigured = false
    /// Photo delegates must stay alive until their capture finishes.
    private var inFlight: [Int64: PhotoCaptureDelegate] = [:]

    // MARK: Lifecycle

    /// Sets up the session the first time, then starts it.
    func start(position: AVCaptureDevice.Position) async -> CameraInfo? {
        await perform { [self] in
            if !isConfigured {
                guard configure(position: position) else { return nil }
            }
            if !session.isRunning { session.startRunning() }
            return currentInfo()
        }
    }

    func stop() {
        queue.async { [self] in
            if session.isRunning { session.stopRunning() }
        }
    }

    /// Switches between the front and back camera.
    func switchCamera(to position: AVCaptureDevice.Position) async -> CameraInfo? {
        await perform { [self] in
            guard isConfigured, let device = Self.bestDevice(for: position),
                  let newInput = try? AVCaptureDeviceInput(device: device) else { return currentInfo() }

            session.beginConfiguration()
            if let input { session.removeInput(input) }
            if session.canAddInput(newInput) {
                session.addInput(newInput)
                input = newInput
            } else if let input {
                session.addInput(input)   // Put the old camera back.
            }
            session.commitConfiguration()

            prepare(device: input?.device)
            return currentInfo()
        }
    }

    // MARK: Controls

    func setZoom(_ factor: CGFloat) {
        queue.async { [self] in
            guard let device = input?.device, (try? device.lockForConfiguration()) != nil else { return }
            device.videoZoomFactor = min(max(factor, device.minAvailableVideoZoomFactor),
                                         min(device.maxAvailableVideoZoomFactor, 15))
            device.unlockForConfiguration()
        }
    }

    /// Focuses and sets exposure at a point in the camera's own coordinates (0...1).
    func focus(at point: CGPoint) {
        queue.async { [self] in
            guard let device = input?.device, (try? device.lockForConfiguration()) != nil else { return }
            if device.isFocusPointOfInterestSupported, device.isFocusModeSupported(.autoFocus) {
                device.focusPointOfInterest = point
                device.focusMode = .autoFocus
            }
            if device.isExposurePointOfInterestSupported, device.isExposureModeSupported(.autoExpose) {
                device.exposurePointOfInterest = point
                device.exposureMode = .autoExpose
            }
            device.isSubjectAreaChangeMonitoringEnabled = true
            device.unlockForConfiguration()
        }
    }

    // MARK: Capture

    /// Takes a photo and returns its encoded data (HEIC or JPEG).
    func capturePhoto(flash: AVCaptureDevice.FlashMode) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [self] in
                guard isConfigured, session.isRunning, let device = input?.device else {
                    continuation.resume(throwing: CameraError.notRunning)
                    return
                }

                let settings = AVCapturePhotoSettings()
                if photoOutput.supportedFlashModes.contains(flash) {
                    settings.flashMode = flash
                }
                settings.photoQualityPrioritization = .balanced

                if let connection = photoOutput.connection(with: .video) {
                    // Keep the photo upright even if the phone is held sideways.
                    let angle = rotationCoordinator?.videoRotationAngleForHorizonLevelCapture ?? 90
                    if connection.isVideoRotationAngleSupported(angle) {
                        connection.videoRotationAngle = angle
                    }
                    // Save selfies the way they looked in the preview (mirrored).
                    if connection.isVideoMirroringSupported {
                        connection.automaticallyAdjustsVideoMirroring = false
                        connection.isVideoMirrored = device.position == .front
                    }
                }

                let id = settings.uniqueID
                let delegate = PhotoCaptureDelegate { [weak self] result in
                    self?.queue.async { self?.inFlight[id] = nil }
                    continuation.resume(with: result)
                }
                inFlight[id] = delegate
                photoOutput.capturePhoto(with: settings, delegate: delegate)
            }
        }
    }

    // MARK: Setup (always called on `queue`)

    private func configure(position: AVCaptureDevice.Position) -> Bool {
        guard let device = Self.bestDevice(for: position) ?? Self.bestDevice(for: position == .back ? .front : .back),
              let newInput = try? AVCaptureDeviceInput(device: device) else { return false }

        session.beginConfiguration()
        defer { session.commitConfiguration() }

        session.sessionPreset = .photo
        guard session.canAddInput(newInput), session.canAddOutput(photoOutput) else { return false }
        session.addInput(newInput)
        session.addOutput(photoOutput)
        photoOutput.maxPhotoQualityPrioritization = .balanced
        input = newInput
        isConfigured = true
        prepare(device: device)
        return true
    }

    /// Resets zoom to "1×" and creates the helper that tracks how the phone is held.
    private func prepare(device: AVCaptureDevice?) {
        guard let device else { return }
        rotationCoordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
        if (try? device.lockForConfiguration()) != nil {
            device.videoZoomFactor = Self.baseZoom(for: device)
            if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
            device.unlockForConfiguration()
        }
    }

    private func currentInfo() -> CameraInfo? {
        guard let device = input?.device else { return nil }
        return CameraInfo(
            position: device.position,
            hasFlash: photoOutput.supportedFlashModes.contains(.on),
            baseZoom: Self.baseZoom(for: device),
            minZoom: device.minAvailableVideoZoomFactor,
            maxZoom: min(device.maxAvailableVideoZoomFactor, 15)
        )
    }

    /// Prefers the multi-lens cameras so pinch-to-zoom moves smoothly between
    /// the ultra-wide, wide and telephoto lenses.
    private static func bestDevice(for position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        let types: [AVCaptureDevice.DeviceType] = position == .back
            ? [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera]
            : [.builtInTrueDepthCamera, .builtInWideAngleCamera]
        let discovery = AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: position)
        // `devices` comes back in the order of `types`, best first.
        return discovery.devices.first
    }

    private static func baseZoom(for device: AVCaptureDevice) -> CGFloat {
        // On a multi-lens camera, the first switch-over point is the normal wide lens (1×).
        if device.deviceType == .builtInTripleCamera || device.deviceType == .builtInDualWideCamera {
            return CGFloat(truncating: device.virtualDeviceSwitchOverVideoZoomFactors.first ?? 1)
        }
        return 1
    }

    /// Runs `work` on the session queue and returns its result.
    private func perform<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: work()) }
        }
    }
}

/// Receives one photo from AVFoundation and hands back its data.
nonisolated private final class PhotoCaptureDelegate: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    private let completion: @Sendable (Result<Data, Error>) -> Void
    private var data: Data?
    private var error: Error?

    init(completion: @escaping @Sendable (Result<Data, Error>) -> Void) {
        self.completion = completion
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error { self.error = error } else { data = photo.fileDataRepresentation() }
    }

    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
                     error: Error?) {
        if let data {
            completion(.success(data))
        } else {
            completion(.failure(error ?? self.error ?? CameraError.captureFailed))
        }
    }
}
