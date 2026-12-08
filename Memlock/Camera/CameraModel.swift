import AVFoundation
import Observation
import UIKit

/// Everything the camera screen shows and does: permission, front/back,
/// flash, self-timer, zoom and taking the photo.
@MainActor
@Observable
final class CameraModel {
    enum Status: Equatable {
        case checking
        case needsPermission   // Not asked yet: show our friendly explanation first.
        case denied            // Turned off in Settings.
        case unavailable       // No camera (for example the Simulator).
        case ready
    }

    enum SelfTimer: Int, CaseIterable {
        case off = 0, three = 3, ten = 10

        var next: SelfTimer {
            switch self {
            case .off: .three
            case .three: .ten
            case .ten: .off
            }
        }
    }

    private(set) var status: Status = .checking
    private(set) var info: CameraInfo?
    private(set) var isRunning = false
    private(set) var isCapturing = false
    /// Seconds left on the self-timer while it's counting down.
    private(set) var countdown: Int?

    var flashMode: AVCaptureDevice.FlashMode = .off
    var selfTimer: SelfTimer = .off
    /// Zoom as the user sees it: 1 = "1×", 0.5 = ultra-wide.
    private(set) var displayZoom: CGFloat = 1

    let service = CaptureService()

    private var wantsRunning = false
    private var captureTask: Task<UIImage?, Never>?

    /// The Simulator has no camera, so it gets a fake one for testing the flow.
    static let isSimulator: Bool = {
        #if targetEnvironment(simulator)
        true
        #else
        false
        #endif
    }()

    private var position: AVCaptureDevice.Position {
        get {
            UserDefaults.standard.string(forKey: Prefs.cameraPosition) == "front" ? .front : .back
        }
        set {
            UserDefaults.standard.set(newValue == .front ? "front" : "back", forKey: Prefs.cameraPosition)
        }
    }

    // MARK: Permission

    func refreshStatus() {
        if Self.isSimulator {
            status = .ready
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: status = .ready
        case .notDetermined: status = .needsPermission
        default: status = .denied
        }
    }

    func requestAccess() async {
        let granted = await AVCaptureDevice.requestAccess(for: .video)
        status = granted ? .ready : .denied
        if granted, wantsRunning { await start() }
    }

    // MARK: Running

    func start() async {
        wantsRunning = true
        refreshStatus()
        guard status == .ready, !isRunning else { return }

        if Self.isSimulator {
            info = CameraInfo(position: position, hasFlash: true, baseZoom: 1, minZoom: 1, maxZoom: 5)
            isRunning = true
            return
        }

        guard let newInfo = await service.start(position: position) else {
            status = .unavailable
            return
        }
        // The user may have left the camera while it was starting.
        guard wantsRunning else {
            service.stop()
            return
        }
        info = newInfo
        displayZoom = 1
        isRunning = true
    }

    func stop() {
        wantsRunning = false
        cancelCapture()
        guard isRunning else { return }
        isRunning = false
        if !Self.isSimulator { service.stop() }
    }

    // MARK: Controls

    func flip() async {
        let newPosition: AVCaptureDevice.Position = (info?.position ?? position) == .back ? .front : .back
        position = newPosition
        displayZoom = 1
        if Self.isSimulator {
            info?.position = newPosition
            return
        }
        if let newInfo = await service.switchCamera(to: newPosition) {
            info = newInfo
        }
    }

    func cycleFlash() {
        flashMode = switch flashMode {
        case .off: .auto
        case .auto: .on
        default: .off
        }
    }

    var flashIcon: String {
        switch flashMode {
        case .auto: "bolt.badge.automatic.fill"
        case .on: "bolt.fill"
        default: "bolt.slash.fill"
        }
    }

    var flashLabel: String {
        switch flashMode {
        case .auto: "Flash auto"
        case .on: "Flash on"
        default: "Flash off"
        }
    }

    /// Sets zoom from a pinch. `display` is what the user sees (0.5×, 1×, 2×…).
    func setZoom(display: CGFloat) {
        guard let info else { return }
        let minDisplay = info.minZoom / info.baseZoom
        let maxDisplay = info.maxZoom / info.baseZoom
        displayZoom = min(max(display, minDisplay), maxDisplay)
        if !Self.isSimulator {
            service.setZoom(displayZoom * info.baseZoom)
        }
    }

    var canZoomOut: Bool {
        guard let info else { return false }
        return info.minZoom < info.baseZoom
    }

    // MARK: Capture

    /// Takes a photo, after the self-timer if one is set. Returns nil if it was
    /// cancelled or failed.
    func capture() async -> UIImage? {
        guard !isCapturing, isRunning else { return nil }
        isCapturing = true
        let task = Task { () -> UIImage? in
            defer {
                isCapturing = false
                countdown = nil
            }
            if selfTimer != .off {
                for remaining in stride(from: selfTimer.rawValue, to: 0, by: -1) {
                    countdown = remaining
                    try? await Task.sleep(for: .seconds(1))
                    if Task.isCancelled { return nil }
                }
                countdown = nil
            }
            return await takePhoto()
        }
        captureTask = task
        return await task.value
    }

    func cancelCapture() {
        captureTask?.cancel()
        captureTask = nil
    }

    private func takePhoto() async -> UIImage? {
        if Self.isSimulator {
            return Self.samplePhoto(front: info?.position == .front)
        }
        guard let data = try? await service.capturePhoto(flash: info?.hasFlash == true ? flashMode : .off) else {
            return nil
        }
        return UIImage(data: data)
    }

    /// A stand-in photo for the Simulator, which has no camera.
    private static func samplePhoto(front: Bool) -> UIImage {
        let size = CGSize(width: 1200, height: 1600)
        return UIGraphicsImageRenderer(size: size).image { context in
            let colors = front
                ? [UIColor(red: 0.96, green: 0.85, blue: 0.78, alpha: 1), UIColor(red: 0.72, green: 0.78, blue: 0.64, alpha: 1)]
                : [UIColor(red: 0.72, green: 0.78, blue: 0.64, alpha: 1), UIColor(red: 0.96, green: 0.95, blue: 0.89, alpha: 1)]
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                      colors: colors.map(\.cgColor) as CFArray, locations: [0, 1])!
            context.cgContext.drawLinearGradient(gradient, start: .zero,
                                                 end: CGPoint(x: size.width, y: size.height), options: [])
            let text = Date.now.formatted(date: .abbreviated, time: .shortened) as NSString
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 64, weight: .semibold),
                .foregroundColor: UIColor(red: 0.32, green: 0.44, blue: 0.25, alpha: 1),
            ]
            let textSize = text.size(withAttributes: attributes)
            text.draw(at: CGPoint(x: (size.width - textSize.width) / 2, y: (size.height - textSize.height) / 2),
                      withAttributes: attributes)
        }
    }
}
