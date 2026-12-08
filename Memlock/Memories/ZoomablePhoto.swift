import SwiftData
import SwiftUI
import UIKit

/// A photo you can pinch or double-tap to zoom, like in the Photos app.
/// Give it a frame with the photo's aspect ratio.
struct ZoomablePhoto: View {
    let memory: Memory
    /// True while zoomed in, so the page can stop scrolling and paging.
    @Binding var isZoomed: Bool

    @State private var sharp: UIImage?

    var body: some View {
        ZoomableImageView(image: sharp ?? ImageCache.shared.thumbnail(for: memory), isZoomed: $isZoomed)
            .task(id: memory.persistentModelID) {
                sharp = await ImageCache.shared.sharpImage(for: memory, maxPixel: 2048)
            }
            .accessibilityLabel("Photo")
            .accessibilityHint("Double-tap with two fingers to zoom")
    }
}

/// UIKit's scroll view gives the same zoom feel as Photos: rubber-banding,
/// momentum, and zooming around your fingers.
private struct ZoomableImageView: UIViewRepresentable {
    let image: UIImage?
    @Binding var isZoomed: Bool

    func makeUIView(context: Context) -> ZoomScrollView {
        let view = ZoomScrollView()
        view.onZoomChange = { zoomed in
            if isZoomed != zoomed { isZoomed = zoomed }
        }
        return view
    }

    func updateUIView(_ view: ZoomScrollView, context: Context) {
        if view.imageView.image !== image {
            view.imageView.image = image
        }
        view.onZoomChange = { zoomed in
            if isZoomed != zoomed { isZoomed = zoomed }
        }
    }
}

final class ZoomScrollView: UIScrollView, UIScrollViewDelegate {
    let imageView = UIImageView()
    var onZoomChange: ((Bool) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = 4
        bouncesZoom = true
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        decelerationRate = .fast
        // Not zoomed: let swipes reach the pager and the page's own scrolling.
        isScrollEnabled = false

        imageView.contentMode = .scaleAspectFit
        imageView.isUserInteractionEnabled = true
        addSubview(imageView)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        if zoomScale <= minimumZoomScale, imageView.frame.size != bounds.size {
            imageView.frame = bounds
            contentSize = bounds.size
        }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        let zoomed = zoomScale > minimumZoomScale + 0.01
        isScrollEnabled = zoomed
        onZoomChange?(zoomed)
    }

    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        if zoomScale > minimumZoomScale {
            setZoomScale(minimumZoomScale, animated: true)
        } else {
            // Zoom in around the tapped point.
            let point = gesture.location(in: imageView)
            let scale: CGFloat = 2.5
            let size = CGSize(width: bounds.width / scale, height: bounds.height / scale)
            zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                            width: size.width, height: size.height), animated: true)
        }
    }
}
