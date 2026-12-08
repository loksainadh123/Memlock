import AVFoundation
import CoreVideo
import UIKit

/// Turns a set of photos into a short MP4: a title card, then each photo for
/// a moment with a soft crossfade into the next. Runs entirely on the device.
nonisolated enum TimelapseMaker {
    struct Photo: Sendable {
        let data: Data
        /// Small line in the corner, e.g. "Nov 3 · 2 weeks old".
        let label: String
    }

    enum Failure: Error { case couldNotStart, noFrames }

    static let size = CGSize(width: 1080, height: 1440)
    static let fps: Int32 = 30

    // Timing, in frames at 30 fps.
    private static let titleHold = 42
    private static let titleFade = 10
    private static let photoHold = 11
    private static let photoFade = 6
    private static let lastHold = 36

    /// Builds the video and returns its file URL (in the temporary folder).
    /// `progress` runs on a background thread with values from 0 to 1.
    static func make(photos: [Photo], title: String, subtitle: String,
                     progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        guard !photos.isEmpty else { throw Failure.noFrames }

        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("Timelapse-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("Memlock \(title).mp4")

        let writer = try FrameWriter(url: url, size: size, fps: fps)
        do {
            var previous = renderTitleCard(title: title, subtitle: subtitle)
            try await writer.hold(previous, frames: titleHold)

            for (index, photo) in photos.enumerated() {
                try Task.checkCancellation()
                guard let next = renderPhoto(photo) else { continue }
                try await writer.crossfade(from: previous, to: next, frames: index == 0 ? titleFade : photoFade)
                let isLast = index == photos.count - 1
                try await writer.hold(next, frames: isLast ? lastHold : photoHold)
                previous = next
                progress(Double(index + 1) / Double(photos.count))
            }
            try await writer.finish()
            return url
        } catch {
            writer.cancel()
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    // MARK: Frames

    private static func renderer() -> UIGraphicsImageRenderer {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format)
    }

    private static let cream = UIColor(red: 0xF5 / 255, green: 0xF2 / 255, blue: 0xE4 / 255, alpha: 1)
    private static let ink = UIColor(red: 0x2C / 255, green: 0x35 / 255, blue: 0x24 / 255, alpha: 1)
    private static let accent = UIColor(red: 0x52 / 255, green: 0x70 / 255, blue: 0x3F / 255, alpha: 1)
    private static let leaf = UIColor(red: 0x9C / 255, green: 0xC2 / 255, blue: 0x7A / 255, alpha: 1)

    private static func serif(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = base.fontDescriptor.withDesign(.serif) else { return base }
        return UIFont(descriptor: descriptor, size: size)
    }

    private static func drawCentered(_ text: String, font: UIFont, color: UIColor, y: CGFloat) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: paragraph]
        let rect = CGRect(x: 60, y: y, width: size.width - 120, height: font.lineHeight * 2.2)
        (text as NSString).draw(with: rect, options: [.usesLineFragmentOrigin], attributes: attributes, context: nil)
    }

    private static func renderTitleCard(title: String, subtitle: String) -> CGImage {
        renderer().image { context in
            cream.setFill()
            context.fill(CGRect(origin: .zero, size: size))

            let config = UIImage.SymbolConfiguration(pointSize: 110, weight: .semibold)
            if let leafImage = UIImage(systemName: "leaf.fill", withConfiguration: config)?
                .withTintColor(leaf, renderingMode: .alwaysOriginal) {
                let leafSize = leafImage.size
                let cg = context.cgContext
                cg.saveGState()
                cg.translateBy(x: size.width / 2, y: 470)
                cg.rotate(by: -.pi / 9)
                leafImage.draw(in: CGRect(x: -leafSize.width / 2, y: -leafSize.height / 2,
                                          width: leafSize.width, height: leafSize.height))
                cg.restoreGState()
            }
            drawCentered(title, font: serif(96, .semibold), color: ink, y: 600)
            if !subtitle.isEmpty {
                drawCentered(subtitle, font: .systemFont(ofSize: 46, weight: .semibold), color: accent, y: 740)
            }
            drawCentered("Memlock", font: serif(40, .medium), color: accent.withAlphaComponent(0.7), y: size.height - 150)
        }.cgImage!
    }

    /// The photo cropped to fill the frame, with its label in the corner.
    private static func renderPhoto(_ photo: Photo) -> CGImage? {
        guard let image = downsample(photo.data, maxPixel: Int(size.height)) else { return nil }
        return renderer().image { context in
            UIColor.black.setFill()
            context.fill(CGRect(origin: .zero, size: size))

            let scale = max(size.width / image.size.width, size.height / image.size.height)
            let drawn = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            image.draw(in: CGRect(x: (size.width - drawn.width) / 2, y: (size.height - drawn.height) / 2,
                                  width: drawn.width, height: drawn.height))

            guard !photo.label.isEmpty else { return }
            // Soft shade at the bottom so the label reads on any photo.
            let colors = [UIColor.black.withAlphaComponent(0).cgColor, UIColor.black.withAlphaComponent(0.45).cgColor]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]) {
                context.cgContext.drawLinearGradient(gradient, start: CGPoint(x: 0, y: size.height - 320),
                                                     end: CGPoint(x: 0, y: size.height), options: [])
            }
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 44, weight: .semibold),
                .foregroundColor: UIColor.white,
            ]
            (photo.label as NSString).draw(at: CGPoint(x: 64, y: size.height - 130), withAttributes: attributes)
        }.cgImage
    }

    private static func downsample(_ data: Data, maxPixel: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ] as CFDictionary
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// Wraps AVAssetWriter: draws frames into pixel buffers and appends them in order.
nonisolated private final class FrameWriter {
    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private let size: CGSize
    private let fps: Int32
    private var frameIndex: Int64 = 0

    init(url: URL, size: CGSize, fps: Int32) throws {
        self.size = size
        self.fps = fps
        writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height),
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 8_000_000],
        ])
        input.expectsMediaDataInRealTime = false
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(size.width),
            kCVPixelBufferHeightKey as String: Int(size.height),
        ])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? TimelapseMaker.Failure.couldNotStart }
        writer.startSession(atSourceTime: .zero)
    }

    func hold(_ image: CGImage, frames: Int) async throws {
        for _ in 0..<frames {
            try await append { $0.draw(image, in: CGRect(origin: .zero, size: self.size)) }
        }
    }

    func crossfade(from old: CGImage, to new: CGImage, frames: Int) async throws {
        for step in 1...max(frames, 1) {
            let progress = CGFloat(step) / CGFloat(frames + 1)
            try await append { context in
                let rect = CGRect(origin: .zero, size: self.size)
                context.draw(old, in: rect)
                context.setAlpha(progress)
                context.draw(new, in: rect)
            }
        }
    }

    func finish() async throws {
        input.markAsFinished()
        await writer.finishWriting()
        if writer.status != .completed { throw writer.error ?? TimelapseMaker.Failure.couldNotStart }
    }

    func cancel() {
        if writer.status == .writing { writer.cancelWriting() }
    }

    private func append(_ draw: (CGContext) -> Void) async throws {
        while !input.isReadyForMoreMediaData {
            try Task.checkCancellation()
            try await Task.sleep(for: .milliseconds(4))
        }
        try Task.checkCancellation()
        guard let pool = adaptor.pixelBufferPool else { throw writer.error ?? TimelapseMaker.Failure.couldNotStart }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
        guard let buffer else { throw TimelapseMaker.Failure.couldNotStart }

        CVPixelBufferLockBaseAddress(buffer, [])
        if let context = CGContext(data: CVPixelBufferGetBaseAddress(buffer),
                                   width: Int(size.width), height: Int(size.height),
                                   bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                   space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) {
            draw(context)
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])

        guard adaptor.append(buffer, withPresentationTime: CMTime(value: frameIndex, timescale: fps)) else {
            throw writer.error ?? TimelapseMaker.Failure.couldNotStart
        }
        frameIndex += 1
    }
}
