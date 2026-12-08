import AVFoundation
import SwiftUI
import UIKit

/// Shows the live camera feed and handles the camera gestures:
/// tap to focus, double-tap to flip, pinch to zoom.
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession?
    var onFocus: (_ viewPoint: CGPoint, _ devicePoint: CGPoint) -> Void
    var onDoubleTap: () -> Void
    var onPinch: (_ state: UIGestureRecognizer.State, _ scale: CGFloat) -> Void

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.backgroundColor = session == nil ? .clear : .black
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill

        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.doubleTapped))
        doubleTap.numberOfTapsRequired = 2
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        tap.require(toFail: doubleTap)
        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pinched(_:)))
        [doubleTap, tap, pinch].forEach(view.addGestureRecognizer)
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {
        context.coordinator.parent = self
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject {
        var parent: CameraPreview

        init(parent: CameraPreview) { self.parent = parent }

        @objc func tapped(_ recognizer: UITapGestureRecognizer) {
            guard let view = recognizer.view as? PreviewView else { return }
            let point = recognizer.location(in: view)
            let devicePoint = view.previewLayer.captureDevicePointConverted(fromLayerPoint: point)
            parent.onFocus(point, devicePoint)
        }

        @objc func doubleTapped() {
            parent.onDoubleTap()
        }

        @objc func pinched(_ recognizer: UIPinchGestureRecognizer) {
            parent.onPinch(recognizer.state, recognizer.scale)
        }
    }
}

final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}
