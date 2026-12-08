import UIKit
import ImageIO
import CoreLocation

/// The date/time/city stamp drawn onto a photo.
nonisolated struct PhotoStamp: Sendable, Equatable {
    let date: Date
    let place: String?

    /// "12-08-2026  14:32": month-day-year and a 24-hour clock, whatever the phone's region.
    var dateLine: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.dateFormat = "MM-dd-yyyy  HH:mm"
        return formatter.string(from: date)
    }
}

/// Turns a captured `UIImage` into the JPEG data we store.
enum ImageProcessor {
    struct Output: Sendable {
        let fullData: Data
        let thumbnailData: Data
    }

    /// Resizes, stamps (if asked) and re-encodes off the main thread.
    /// Re-encoding also strips the original metadata (such as GPS coordinates),
    /// so we never store exactly where a child was photographed.
    /// The thumbnail is left unstamped: at that size the text would be unreadable clutter.
    static func process(_ image: UIImage, stamp: PhotoStamp?) async -> Output? {
        await Task.detached(priority: .userInitiated) {
            let full = resized(image, maxDimension: 2048)
            let finalFull = stamp.map { stamped(full, with: $0) } ?? full
            guard
                let fullData = finalFull.jpegData(compressionQuality: 0.85),
                let thumb = resized(full, maxDimension: 400).jpegData(compressionQuality: 0.7)
            else { return nil }
            return Output(fullData: fullData, thumbnailData: thumb)
        }.value
    }

    /// A smaller stamped copy for the review screen. The stamp is sized relative
    /// to the photo, so this looks exactly like the saved result.
    static func stampedPreview(_ image: UIImage, stamp: PhotoStamp) async -> UIImage {
        await Task.detached(priority: .userInitiated) {
            stamped(resized(image, maxDimension: 1400), with: stamp)
        }.value
    }

    /// Draws the stamp in the bottom-right corner: date and time, with the city underneath.
    /// Cream text with a soft shadow stays readable on both bright and dark photos.
    nonisolated static func stamped(_ image: UIImage, with stamp: PhotoStamp) -> UIImage {
        let size = image.size
        let short = min(size.width, size.height)
        let margin = short * 0.045

        let shadow = NSShadow()
        shadow.shadowColor = UIColor.black.withAlphaComponent(0.6)
        shadow.shadowBlurRadius = short * 0.01
        shadow.shadowOffset = CGSize(width: 0, height: short * 0.002)

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .right

        let cream = UIColor(red: 0.984, green: 0.973, blue: 0.933, alpha: 1)
        let text = NSMutableAttributedString(string: stamp.dateLine, attributes: [
            .font: UIFont.monospacedDigitSystemFont(ofSize: short * 0.042, weight: .semibold),
            .foregroundColor: cream,
            .shadow: shadow,
            .paragraphStyle: paragraph,
            .kern: short * 0.001,
        ])
        if let place = stamp.place, !place.isEmpty {
            text.append(NSAttributedString(string: "\n" + place, attributes: [
                .font: UIFont.systemFont(ofSize: short * 0.034, weight: .semibold),
                .foregroundColor: cream,
                .shadow: shadow,
                .paragraphStyle: paragraph,
            ]))
        }

        let maxWidth = size.width - margin * 2
        let bounds = text.boundingRect(with: CGSize(width: maxWidth, height: .greatestFiniteMagnitude),
                                       options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        let textRect = CGRect(x: margin, y: size.height - margin - ceil(bounds.height),
                              width: maxWidth, height: ceil(bounds.height))

        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
            text.draw(with: textRect, options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        }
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

    /// Reads where a library photo was taken from its GPS data, if present.
    /// Only used to look up the city name; the coordinates themselves are never saved.
    static func captureLocation(from data: Data) -> CLLocation? {
        guard
            let source = CGImageSourceCreateWithData(data as CFData, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let gps = properties[kCGImagePropertyGPSDictionary] as? [CFString: Any],
            let latitude = gps[kCGImagePropertyGPSLatitude] as? Double,
            let longitude = gps[kCGImagePropertyGPSLongitude] as? Double
        else { return nil }
        let south = (gps[kCGImagePropertyGPSLatitudeRef] as? String) == "S"
        let west = (gps[kCGImagePropertyGPSLongitudeRef] as? String) == "W"
        return CLLocation(latitude: south ? -latitude : latitude, longitude: west ? -longitude : longitude)
    }
}
