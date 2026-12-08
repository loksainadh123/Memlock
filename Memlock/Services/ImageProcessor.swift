import UIKit
import ImageIO

/// Turns a captured `UIImage` into the JPEG data we store.
enum ImageProcessor {
    struct Output: Sendable {
        let fullData: Data
        let thumbnailData: Data
    }

    /// Resizes and re-encodes off the main thread.
    /// Re-encoding also strips the original metadata (such as GPS location),
    /// so we never store where a child was photographed.
    static func process(_ image: UIImage) async -> Output? {
        await Task.detached(priority: .userInitiated) {
            guard
                let full = resized(image, maxDimension: 2048).jpegData(compressionQuality: 0.85),
                let thumb = resized(image, maxDimension: 400).jpegData(compressionQuality: 0.7)
            else { return nil }
            return Output(fullData: full, thumbnailData: thumb)
        }.value
    }

    /// Scales the image down so its longest side is at most `maxDimension` pixels.
    /// Drawing through a renderer also bakes in the photo's rotation.
    nonisolated static func resized(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let scale = min(1, maxDimension / max(size.width, size.height))
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }

    /// Reads the date a photo was originally taken from its EXIF data, if present.
    /// Used when importing an older photo from the library.
    static func captureDate(from data: Data) -> Date? {
        guard
            let source = CGImageSourceCreateWithData(data as CFData, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any],
            let dateString = exif[kCGImagePropertyExifDateTimeOriginal] as? String
        else { return nil }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.date(from: dateString)
    }
}
