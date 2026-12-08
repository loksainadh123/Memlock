import SwiftData
import SwiftUI
import ImageIO
import UIKit

/// Decodes images at the size they're shown, which keeps memory use low and
/// scrolling smooth even with years of photos.
nonisolated enum ImageDecoder {
    static func downsample(_ data: Data, maxPixel: Int) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ] as CFDictionary
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return UIImage(cgImage: image)
    }
}

/// Keeps recently shown images in memory. iOS empties it automatically when
/// memory runs low.
@MainActor
final class ImageCache {
    static let shared = ImageCache()
    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.countLimit = 500
    }

    func image(for key: String) -> UIImage? { cache.object(forKey: key as NSString) }
    func insert(_ image: UIImage, for key: String) { cache.setObject(image, forKey: key as NSString) }

    static func key(for memory: Memory, size: String) -> String {
        "\(size)|\(String(describing: memory.persistentModelID))"
    }

    /// The small stored thumbnail, decoded once and cached.
    func thumbnail(for memory: Memory) -> UIImage? {
        guard !memory.isDeleted else { return nil }
        let key = Self.key(for: memory, size: "thumb")
        if let cached = image(for: key) { return cached }
        guard let data = memory.thumbnailData, let image = UIImage(data: data) else { return nil }
        insert(image, for: key)
        return image
    }

    /// The photo decoded at `maxPixel`, from the cache or decoded in the background.
    func sharpImage(for memory: Memory, maxPixel: Int) async -> UIImage? {
        let key = Self.key(for: memory, size: "\(maxPixel)")
        if let cached = image(for: key) { return cached }
        guard !memory.isDeleted, let data = memory.imageData else { return nil }
        let decoded = await Task.detached(priority: .userInitiated) {
            ImageDecoder.downsample(data, maxPixel: maxPixel)
        }.value
        if let decoded { insert(decoded, for: key) }
        return decoded
    }
}

/// A square-cropped thumbnail that fills whatever frame it's given.
struct MemoryThumbnail: View {
    let memory: Memory

    var body: some View {
        Color.clear
            .overlay {
                if let image = ImageCache.shared.thumbnail(for: memory) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Theme.empty
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }
}

/// A sharp version of the photo. Shows the thumbnail right away, then swaps in
/// the full-quality image once it has been decoded in the background.
struct MemoryPhoto: View {
    let memory: Memory
    var maxPixel = 1400
    var contentMode: ContentMode = .fill

    @State private var sharp: UIImage?

    private var key: String { ImageCache.key(for: memory, size: "\(maxPixel)") }

    var body: some View {
        Color.clear
            .overlay {
                if let image = sharp ?? ImageCache.shared.image(for: key) ?? ImageCache.shared.thumbnail(for: memory) {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: contentMode)
                } else {
                    Theme.empty
                }
            }
            .clipped()
            .task(id: key) {
                let decoded = await ImageCache.shared.sharpImage(for: memory, maxPixel: maxPixel)
                guard let decoded, !Task.isCancelled else { return }
                sharp = decoded
            }
            .accessibilityHidden(true)
    }
}

extension Memory {
    /// Width ÷ height of the photo, read from the cached thumbnail.
    @MainActor
    var aspectRatio: CGFloat {
        guard let size = ImageCache.shared.thumbnail(for: self)?.size, size.height > 0 else { return 3 / 4 }
        return size.width / size.height
    }
}
